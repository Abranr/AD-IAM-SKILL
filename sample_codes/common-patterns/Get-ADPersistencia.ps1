<#
.SYNOPSIS
  Lugares poco vigilados de AD donde puede quedar un acceso oculto. Solo lectura.
.DESCRIPTION
  Revisa credenciales de clave (msDS-KeyCredentialLink), mapeos de certificado (altSecurityIdentities),
  pertenencia por grupo principal, entidades sombra, claves raiz KDS, registros DNS comodin y wpad,
  objetos dinamicos y atributos de contrasena que deberian ser confidenciales.
  Un hallazgo no prueba una intrusion: casi todos tienen un uso legitimo. Confirme con el responsable.
  Ejecutelo en una sesion elevada: sin privilegios algunos atributos no se leen y se veria incompleto.
.EXAMPLE
  .\Get-ADPersistencia.ps1 | Where-Object Severidad -ne 'Informativa' | Format-Table -AutoSize -Wrap
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param([string]$Dominio = (Get-ADDomain).DNSRoot)

$ErrorActionPreference = 'Stop'
$dom    = Get-ADDomain -Identity $Dominio -Server $Dominio
$dc     = $dom.PDCEmulator
$rootDse = Get-ADRootDSE -Server $dc
$cfg    = $rootDse.configurationNamingContext
$esq    = $rootDse.schemaNamingContext
$sidD   = $dom.DomainSID.Value

function New-Hallazgo([string]$Tipo, [string]$Severidad, [string]$Objeto, [string]$Detalle, [string]$DN) {
    [pscustomobject]@{ Tipo = $Tipo; Severidad = $Severidad; Objeto = $Objeto; Detalle = $Detalle; DN = $DN }
}
function Invoke-Revision([string]$Tipo, [scriptblock]$Codigo) {
    try { & $Codigo } catch { New-Hallazgo $Tipo 'NoEvaluado' '' $_.Exception.Message '' }
}

$elevada = (New-Object System.Security.Principal.WindowsPrincipal([System.Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $elevada) { Write-Warning 'Sesion sin elevar: la ausencia de hallazgos no es concluyente.' }

# 1. Credenciales de clave: Windows Hello las usa en usuarios y equipos. En administradores y DC, justificar
Invoke-Revision 'Credencial de clave' {
    $otros = 0
    foreach ($o in Get-ADObject -LDAPFilter '(msDS-KeyCredentialLink=*)' -Server $dc -Properties 'msDS-KeyCredentialLink', adminCount, primaryGroupID, sAMAccountName) {
        $n = @($o.'msDS-KeyCredentialLink').Count
        if ($o.primaryGroupID -in 516, 521) { New-Hallazgo 'Credencial de clave' 'Alta' $o.sAMAccountName "Controlador de dominio con $n claves. Comprobar quien las agrego" $o.DistinguishedName }
        elseif ($o.adminCount -eq 1) { New-Hallazgo 'Credencial de clave' 'Alta' $o.sAMAccountName "Cuenta protegida con $n claves. Confirmar que usa Windows Hello" $o.DistinguishedName }
        else { $otros++ }
    }
    if ($otros) { New-Hallazgo 'Credencial de clave' 'Informativa' "$otros cuentas no privilegiadas" 'Esperable si se usa Windows Hello para empresas' '' }
}

# 2. Mapeo explicito de certificados (KB5014754: <SR>, <SKI> y <SHA1-PUKEY> son fuertes)
Invoke-Revision 'Mapeo de certificado' {
    foreach ($o in Get-ADObject -LDAPFilter '(altSecurityIdentities=*)' -Server $dc -Properties altSecurityIdentities, adminCount, sAMAccountName) {
        $debiles = @($o.altSecurityIdentities | Where-Object { $_ -notmatch '<SR>|<SKI>|<SHA1-PUKEY>' }).Count
        $sev = if ($o.adminCount -eq 1) { 'Alta' } elseif ($debiles) { 'Media' } else { 'Informativa' }
        New-Hallazgo 'Mapeo de certificado' $sev $o.sAMAccountName "$(@($o.altSecurityIdentities).Count) mapeos, $debiles que no son X.509 fuertes" $o.DistinguishedName
    }
}

# 3. Grupo principal privilegiado: no aparece en memberOf ni en el atributo member
Invoke-Revision 'Grupo principal privilegiado' {
    Get-ADObject -LDAPFilter '(&(objectCategory=person)(objectClass=user)(|(primaryGroupID=512)(primaryGroupID=516)(primaryGroupID=518)(primaryGroupID=519)(primaryGroupID=520)))' -Server $dc -Properties primaryGroupID, sAMAccountName |
        ForEach-Object { New-Hallazgo 'Grupo principal privilegiado' 'Alta' $_.sAMAccountName "primaryGroupID $($_.primaryGroupID) ($sidD-$($_.primaryGroupID)): pertenencia que muchos informes omiten" $_.DistinguishedName }
}

# 4. Entidades sombra: sus miembros reciben el SID de un grupo de otro bosque
Invoke-Revision 'Entidad sombra' {
    Get-ADObject -SearchBase "CN=Services,$cfg" -LDAPFilter '(objectClass=msDS-ShadowPrincipal)' -Server $dc -Properties 'msDS-ShadowPrincipalSid', member |
        ForEach-Object { New-Hallazgo 'Entidad sombra' 'Alta' $_.Name "SID $($_.'msDS-ShadowPrincipalSid'), $(@($_.member | Where-Object { $_ }).Count) miembros. Solo es normal en un bosque de administracion con PAM" $_.DistinguishedName }
}

# 5. Claves raiz KDS: de ellas se derivan las contrasenas de gMSA y dMSA
Invoke-Revision 'Clave raiz KDS' {
    $k = @(Get-ADObject -SearchBase "CN=Group Key Distribution Service,CN=Services,$cfg" -LDAPFilter '(objectClass=msKds-ProvRootKey)' -Server $dc -Properties whenCreated)
    foreach ($x in $k) { New-Hallazgo 'Clave raiz KDS' $(if ($k.Count -gt 1) { 'Media' } else { 'Informativa' }) $x.Name "Creada $($x.whenCreated). $($k.Count) en el bosque: cada una debe corresponder a un cambio conocido" $x.DistinguishedName }
}

# 6. DNS: por defecto cualquier usuario autenticado puede crear registros en zonas integradas
foreach ($base in "DC=DomainDnsZones,$($dom.DistinguishedName)", "DC=ForestDnsZones,$($rootDse.rootDomainNamingContext)", "CN=MicrosoftDNS,CN=System,$($dom.DistinguishedName)") {
    Invoke-Revision "Registro DNS ($base)" {
        Get-ADObject -SearchBase $base -LDAPFilter '(&(objectClass=dnsNode)(|(name=\2a)(name=wpad)(name=isatap)))' -Server $dc -Properties dNSTombstoned, whenCreated, nTSecurityDescriptor |
            Where-Object { -not $_.dNSTombstoned } |
            ForEach-Object { New-Hallazgo 'Registro DNS sensible' 'Media' $_.Name "Creado $($_.whenCreated), propietario $($_.nTSecurityDescriptor.Owner). Puede ser un bloqueo intencionado o un desvio de trafico" $_.DistinguishedName }
    }
}

# 7. Objetos dinamicos: desaparecen solos, sin pasar por la papelera
Invoke-Revision 'Objeto dinamico' {
    Get-ADObject -LDAPFilter '(objectClass=dynamicObject)' -Server $dc -Properties 'msDS-Entry-Time-To-Die', whenCreated |
        ForEach-Object { New-Hallazgo 'Objeto dinamico' 'Alta' $_.Name "Clase $($_.ObjectClass), creado $($_.whenCreated), caduca $($_.'msDS-Entry-Time-To-Die')" $_.DistinguishedName }
}

# 8. Atributos de contrasena sin el bit confidencial (128): los leeria cualquiera con lectura
Invoke-Revision 'Atributo no confidencial' {
    Get-ADObject -SearchBase $esq -LDAPFilter '(|(lDAPDisplayName=ms-Mcs-AdmPwd)(lDAPDisplayName=msLAPS-Password)(lDAPDisplayName=msLAPS-EncryptedPassword)(lDAPDisplayName=msLAPS-EncryptedPasswordHistory)(lDAPDisplayName=msLAPS-EncryptedDSRMPassword)(lDAPDisplayName=msLAPS-EncryptedDSRMPasswordHistory)(lDAPDisplayName=msFVE-RecoveryPassword))' -Server $dc -Properties lDAPDisplayName, searchFlags |
        Where-Object { -not ($_.searchFlags -band 128) } |
        ForEach-Object { New-Hallazgo 'Atributo no confidencial' 'Critica' $_.lDAPDisplayName "searchFlags $($_.searchFlags): falta el bit 128" $_.DistinguishedName }
}

<#
.SYNOPSIS
  Controles de configuracion del bosque y del dominio que no dependen de una cuenta concreta.
.DESCRIPTION
  Solo lectura. Devuelve una fila por control con Estado: Revisar, Correcto, Informativo o NoEvaluado.
  Revisa dSHeuristics, Pre-Windows 2000, cuota de equipos, directiva de contrasenas, papelera, krbtgt,
  antiguedad de copias, confianzas, propietario y contrasena de los DC, DnsAdmins y Seamless SSO.
  Los umbrales son criterios de revision, no limites oficiales: ajustelos con los parametros.
.EXAMPLE
  .\Get-ADConfiguracionDominio.ps1 | Where-Object Estado -ne 'Correcto' | Format-Table -AutoSize -Wrap
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [string]$Dominio = (Get-ADDomain).DNSRoot,
    [int]$DiasKrbtgt = 180,
    [int]$DiasCopia = 7,
    [int]$DiasContrasenaDC = 45,
    [int]$LongitudMinima = 14,
    [int]$DiasSeamlessSSO = 30
)

$ErrorActionPreference = 'Stop'
$dom = Get-ADDomain -Identity $Dominio -Server $Dominio
$dc  = $dom.PDCEmulator
$sid = $dom.DomainSID.Value
$cfg = (Get-ADRootDSE -Server $dc).configurationNamingContext

function New-Control([string]$Area, [string]$Control, $Valor, [string]$Estado, [string]$Severidad, [string]$Detalle) {
    [pscustomobject]@{
        Area = $Area; Control = $Control; Valor = "$Valor"; Estado = $Estado
        Severidad = if ($Estado -eq 'Revisar') { $Severidad } else { '' }
        Detalle = $Detalle
    }
}
function Invoke-Control([string]$Area, [string]$Nombre, [scriptblock]$Codigo) {
    # Un fallo de lectura se informa como NoEvaluado: nunca debe parecer un control correcto
    try { & $Codigo } catch { New-Control $Area $Nombre '' 'NoEvaluado' '' $_.Exception.Message }
}

Invoke-Control 'Bosque' 'dSHeuristics' {
    $valor = [string](Get-ADObject "CN=Directory Service,CN=Windows NT,CN=Services,$cfg" -Server $dc -Properties dSHeuristics).dSHeuristics
    # Posicion (desde 1), nombre, severidad, valores que hay que revisar, efecto. La coma evita aplanar las filas
    $reglas = @(
        ,@(7,  'fLDAPBlockAnonOps', 'Alta', '^2$', 'Permite operaciones LDAP anonimas')
        ,@(8,  'fAllowAnonNSPI', 'Alta', '^[^0]$', 'Permite NSPI anonimo')
        ,@(16, 'dwAdminSDExMask', 'Alta', '^[^0]$', 'Excluye grupos de operadores de la proteccion de AdminSDHolder')
        ,@(21, 'DoNotVerifyUPNAndOrSPNUniqueness', 'Alta', '^[^0]$', 'No comprueba la unicidad de UPN o SPN')
        ,@(28, 'AttributeAuthorizationOnLDAPAdd', 'Media', '^2$', 'Desactiva la mitigacion de CVE-2021-42291')
        ,@(29, 'BlockOwnerImplicitRights', 'Media', '^2$', 'Desactiva la mitigacion de CVE-2021-42291')
        ,@(31, 'DisableConfidentialAttributeEncryptionRequirements', 'Alta', '^[^0]$', 'Permite atributos confidenciales sin cifrar (Server 2025)')
    )
    foreach ($r in $reglas) {
        $c = if ($valor.Length -ge $r[0]) { $valor.Substring($r[0] - 1, 1) } else { '' }
        if ($c -match $r[3]) { New-Control 'Bosque' "dSHeuristics[$($r[0])] $($r[1])" $c 'Revisar' $r[2] $r[4] }
    }
    New-Control 'Bosque' 'dSHeuristics (cadena completa)' $valor 'Informativo' '' 'Vacio es el valor predeterminado. Posiciones 28 y 29: 1 exige la mitigacion de CVE-2021-42291'
}

Invoke-Control 'Dominio' 'Acceso compatible con versiones anteriores a Windows 2000' {
    $g = Get-ADGroup -Identity 'S-1-5-32-554' -Server $dc -Properties member
    $m = @($g.member | Where-Object { $_ } | ForEach-Object { (Get-ADObject -Identity $_ -Server $dc -Properties objectSid).objectSid.Value })
    $anon = @($m | Where-Object { $_ -in 'S-1-1-0', 'S-1-5-7' })
    if ($anon) { New-Control 'Dominio' 'Pre-Windows 2000' ($m -join ';') 'Revisar' 'Alta' 'Contiene Everyone o Anonymous: lectura sin cuenta' }
    elseif ($m -contains 'S-1-5-11') { New-Control 'Dominio' 'Pre-Windows 2000' ($m -join ';') 'Revisar' 'Media' 'Contiene Authenticated Users. Probar aplicaciones antes de retirarlo' }
    else { New-Control 'Dominio' 'Pre-Windows 2000' ($m -join ';') 'Correcto' '' '' }
}

Invoke-Control 'Dominio' 'Cuota de equipos por usuario' {
    $q = (Get-ADObject $dom.DistinguishedName -Server $dc -Properties 'ms-DS-MachineAccountQuota').'ms-DS-MachineAccountQuota'
    $e = if ($q -eq 0) { 'Correcto' } else { 'Revisar' }
    New-Control 'Dominio' 'ms-DS-MachineAccountQuota' $q $e 'Media' 'Con un valor mayor que 0, un usuario normal puede crear equipos si el derecho de GPO no lo impide'
}

Invoke-Control 'Dominio' 'Directiva de contrasenas predeterminada' {
    $p = Get-ADDefaultDomainPasswordPolicy -Identity $Dominio -Server $dc
    New-Control 'Dominio' 'Longitud minima' $p.MinPasswordLength $(if ($p.MinPasswordLength -ge $LongitudMinima) { 'Correcto' } else { 'Revisar' }) 'Media' 'Revisar tambien las PSO'
    New-Control 'Dominio' 'Cifrado reversible' $p.ReversibleEncryptionEnabled $(if ($p.ReversibleEncryptionEnabled) { 'Revisar' } else { 'Correcto' }) 'Alta' ''
    New-Control 'Dominio' 'Umbral de bloqueo' $p.LockoutThreshold $(if ($p.LockoutThreshold -eq 0) { 'Revisar' } else { 'Correcto' }) 'Media' '0 significa sin bloqueo'
}

Invoke-Control 'Bosque' 'Papelera de reciclaje' {
    $b = Get-ADOptionalFeature -Filter 'Name -eq "Recycle Bin Feature"' -Server $dc
    $on = [bool]@($b.EnabledScopes | Where-Object { $_ }).Count
    New-Control 'Bosque' 'Papelera de reciclaje' $on $(if ($on) { 'Correcto' } else { 'Revisar' }) 'Media' 'Habilitarla es irreversible: requiere control de cambios'
}

Invoke-Control 'Kerberos' 'krbtgt' {
    foreach ($k in Get-ADUser -LDAPFilter '(sAMAccountName=krbtgt*)' -Server $dc -Properties PasswordLastSet, 'msDS-KrbTgtLinkBl') {
        $esDominio = $k.SID.Value -eq "$sid-502"
        if (-not $esDominio -and -not $k.'msDS-KrbTgtLinkBl') {
            New-Control 'Kerberos' "$($k.SamAccountName) sin RODC asociado" '' 'Revisar' 'Baja' 'Confirmar que el RODC se retiro antes de tocar la cuenta'
        }
        $dias = if ($k.PasswordLastSet) { [int]((Get-Date) - $k.PasswordLastSet).TotalDays } else { -1 }
        New-Control 'Kerberos' "$($k.SamAccountName): dias desde el cambio" $dias $(if ($dias -ge 0 -and $dias -le $DiasKrbtgt) { 'Correcto' } else { 'Revisar' }) 'Alta' 'Ver el procedimiento de dos restablecimientos'
    }
}

Invoke-Control 'Recuperacion' 'Copia de seguridad' {
    # Mismo dato que repadmin /showbackup: metadatos de dSASignature en cada particion
    foreach ($nc in $dom.DistinguishedName, $cfg) {
        $meta = Get-ADReplicationAttributeMetadata -Object $nc -Server $dc -Properties dSASignature | Where-Object AttributeName -eq 'dSASignature'
        $f = $meta.LastOriginatingChangeTime
        $ok = $f -and ((Get-Date) - $f).TotalDays -le $DiasCopia
        New-Control 'Recuperacion' "Ultima copia: $nc" $f $(if ($ok) { 'Correcto' } else { 'Revisar' }) 'Alta' 'Solo cuenta copias compatibles con AD DS; no prueba que se puedan restaurar'
    }
}

Invoke-Control 'Confianzas' 'Confianzas' {
    foreach ($t in Get-ADObject -SearchBase $dom.SystemsContainer -LDAPFilter '(objectClass=trustedDomain)' -Server $dc -Properties trustPartner, trustAttributes, trustDirection, 'msDS-SupportedEncryptionTypes') {
        $a = [int]$t.trustAttributes; $sale = [int]$t.trustDirection -band 2; $enc = $t.'msDS-SupportedEncryptionTypes'
        $avisos = @(
            if ($sale -and -not ($a -band 0x20) -and -not ($a -band 0x8) -and -not ($a -band 0x4)) { 'externa sin cuarentena de SID' }
            if ($a -band 0x40) { 'de bosque tratada como externa (admite sIDHistory)' }
            if ($a -band 0x800) { 'delegacion de TGT habilitada' }
            if ($enc -and -not ($enc -band 0x18)) { 'sin AES' }
        )
        New-Control 'Confianzas' $t.trustPartner ('atributos=0x{0:X} direccion={1} cifrado={2}' -f $a, $t.trustDirection, $enc) $(if ($avisos) { 'Revisar' } else { 'Correcto' }) 'Alta' ($avisos -join '; ')
    }
}

Invoke-Control 'Controladores' 'DC' {
    $dcs = @(Get-ADComputer -LDAPFilter '(|(primaryGroupID=516)(primaryGroupID=521))' -Server $dc -Properties PasswordLastSet, nTSecurityDescriptor, primaryGroupID)
    $conEscritura = @($dcs | Where-Object primaryGroupID -eq 516).Count
    New-Control 'Controladores' 'DC con escritura' $conEscritura $(if ($conEscritura -ge 2) { 'Correcto' } else { 'Revisar' }) 'Alta' 'Minimo dos por dominio'
    # Domain Admins, BUILTIN\Administrators, Enterprise Admins (RID 519, dominio raiz)
    $raiz = (Get-ADDomain -Identity (Get-ADForest -Server $dc).RootDomain -Server (Get-ADForest -Server $dc).RootDomain).DomainSID.Value
    $validos = "$sid-512", 'S-1-5-32-544', "$raiz-519"
    foreach ($c in $dcs) {
        $prop = $c.nTSecurityDescriptor.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        if ($prop -notin $validos) { New-Control 'Controladores' "$($c.Name): propietario" $prop 'Revisar' 'Alta' 'El propietario puede cambiar los permisos del objeto' }
        $dias = if ($c.PasswordLastSet) { [int]((Get-Date) - $c.PasswordLastSet).TotalDays } else { -1 }
        if ($dias -lt 0 -or $dias -gt $DiasContrasenaDC) { New-Control 'Controladores' "$($c.Name): dias desde el cambio de contrasena" $dias 'Revisar' 'Media' 'DC apagado, rotacion deshabilitada o instantanea restaurada' }
    }
}

Invoke-Control 'Privilegios' 'DnsAdmins' {
    $g = Get-ADGroup -LDAPFilter '(sAMAccountName=DnsAdmins)' -Server $dc -Properties member
    $n = @($g.member | Where-Object { $_ }).Count
    New-Control 'Privilegios' 'Miembros de DnsAdmins' $n $(if ($n) { 'Revisar' } else { 'Correcto' }) 'Media' 'Equivale a administrar el servicio DNS de los DC. Se busca por nombre: no tiene RID fijo'
}

Invoke-Control 'Hibrido' 'Seamless SSO' {
    $s = Get-ADComputer -LDAPFilter '(sAMAccountName=AZUREADSSOACC$)' -Server $dc -Properties PasswordLastSet, 'msDS-SupportedEncryptionTypes', userAccountControl, 'msDS-AllowedToDelegateTo', 'msDS-AllowedToActOnBehalfOfOtherIdentity'
    if ($s) {
        $dias = if ($s.PasswordLastSet) { [int]((Get-Date) - $s.PasswordLastSet).TotalDays } else { -1 }
        New-Control 'Hibrido' 'AZUREADSSOACC: dias desde el cambio' $dias $(if ($dias -ge 0 -and $dias -le $DiasSeamlessSSO) { 'Correcto' } else { 'Revisar' }) 'Alta' 'Microsoft recomienda rotar cada 30 dias. Cuenta de Tier 0. Retirar Seamless SSO si no se usa'

        # 0x4 RC4, 0x18 AES128 y AES256. Vacio: rige el valor por defecto del KDC
        $enc = [int]$s.'msDS-SupportedEncryptionTypes'
        $est = if ($enc -eq 0) { 'Informativo' } elseif (($enc -band 0x18) -and -not ($enc -band 0x4)) { 'Correcto' } else { 'Revisar' }
        New-Control 'Hibrido' 'AZUREADSSOACC: tipos de cifrado' ('0x{0:X}' -f $enc) $est 'Media' 'Objetivo AES. Rotar la clave antes de cambiar el tipo'

        # 0x80000 delegacion sin restricciones, 0x1000000 transicion de protocolo
        $del = @()
        if ($s.userAccountControl -band 0x1080000) { $del += 'delegacion en userAccountControl' }
        if ($s.'msDS-AllowedToDelegateTo') { $del += 'delegacion restringida' }
        if ($s.'msDS-AllowedToActOnBehalfOfOtherIdentity') { $del += 'delegacion basada en recursos' }
        New-Control 'Hibrido' 'AZUREADSSOACC: delegacion' ($del -join '; ') $(if ($del) { 'Revisar' } else { 'Correcto' }) 'Alta' 'No debe tener ninguna'
    }
}

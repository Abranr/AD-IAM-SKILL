<#
.SYNOPSIS
  Exporta la configuracion de seguridad de identidad y la compara con una linea base anterior.
.DESCRIPTION
  Solo lectura en AD y Entra; escribe un archivo JSON local. El archivo describe la seguridad del entorno:
  guardarlo con acceso restringido.
.EXAMPLE
  .\Export-IAMLineaBase.ps1 -Salida .\hoy.json -IncluirEntra -Comparar .\base.json | Format-Table -Wrap
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Salida,
    [string]$Comparar,
    [switch]$IncluirEntra,
    [string]$Dominio = (Get-ADDomain).DNSRoot
)

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
if ($Comparar -and -not (Test-Path -LiteralPath $Comparar)) { throw "No existe $Comparar." }
$base = [ordered]@{}
$errores = New-Object System.Collections.Generic.List[string]
function Add-Dato([string]$Clave, [scriptblock]$Consulta) {
    try { $v = & $Consulta; $base[$Clave] = if ($null -eq $v) { '' } else { "$v" } }
    catch { $errores.Add($Clave); Write-Warning "${Clave}: $($_.Exception.Message)" }
}

$dom  = Get-ADDomain -Identity $Dominio -Server $Dominio
$bos  = Get-ADForest -Identity $dom.Forest
$dn   = $dom.DistinguishedName
$sidD = $dom.DomainSID.Value
$sidR = (Get-ADDomain -Identity $bos.RootDomain -Server $bos.RootDomain).DomainSID.Value

Add-Dato 'AD/NivelBosque'  { $bos.ForestMode }
Add-Dato 'AD/NivelDominio' { $dom.DomainMode }
Add-Dato 'AD/Controladores' { (Get-ADDomainController -Filter * -Server $Dominio | Sort-Object HostName | ForEach-Object { "$($_.HostName) [$($_.OperatingSystem)]" }) -join '; ' }
Add-Dato 'AD/CuotaEquipos' { (Get-ADObject $dn -Server $Dominio -Properties 'ms-DS-MachineAccountQuota').'ms-DS-MachineAccountQuota' }
Add-Dato 'AD/PoliticaContrasena' {
    $p = Get-ADDefaultDomainPasswordPolicy -Identity $Dominio -Server $Dominio
    "Longitud=$($p.MinPasswordLength); Historial=$($p.PasswordHistoryCount); Complejidad=$($p.ComplexityEnabled); Reversible=$($p.ReversibleEncryptionEnabled); Bloqueo=$($p.LockoutThreshold)/$($p.LockoutDuration)/$($p.LockoutObservationWindow); Max=$($p.MaxPasswordAge); Min=$($p.MinPasswordAge)"
}
Add-Dato 'AD/ACL/Raiz'          { (Get-ADObject $dn -Server $Dominio -Properties nTSecurityDescriptor).nTSecurityDescriptor.GetSecurityDescriptorSddlForm('Access') }
Add-Dato 'AD/ACL/AdminSDHolder' { (Get-ADObject "CN=AdminSDHolder,CN=System,$dn" -Server $Dominio -Properties nTSecurityDescriptor).nTSecurityDescriptor.GetSecurityDescriptorSddlForm('Access') }
Add-Dato 'AD/VinculosGPO/Raiz'  { (Get-ADObject $dn -Server $Dominio -Properties gPLink).gPLink }
Add-Dato 'AD/VinculosGPO/DC'    { (Get-ADObject $dom.DomainControllersContainer -Server $Dominio -Properties gPLink).gPLink }

try {
    foreach ($p in Get-ADFineGrainedPasswordPolicy -Filter * -Server $Dominio) {
        $base["AD/PSO/$($p.Name)"] = "Precedencia=$($p.Precedence); Longitud=$($p.MinPasswordLength); Bloqueo=$($p.LockoutThreshold); AplicaA=$(($p.AppliesTo | Sort-Object) -join ' | ')"
    }
    foreach ($o in Get-ADOptionalFeature -Filter * -Server $Dominio) { $base["AD/Caracteristica/$($o.Name)"] = "Habilitada=$([bool]$o.EnabledScopes.Count)" }
    foreach ($t in Get-ADTrust -Filter * -Server $Dominio) {
        $base["AD/Confianza/$($t.Name)"] = "Direccion=$($t.Direction); Selectiva=$($t.SelectiveAuthentication); Cuarentena=$($t.SIDFilteringQuarantined); FiltroBosque=$($t.SIDFilteringForestAware); TGT=$($t.TGTDelegation)"
    }
} catch { $errores.Add('AD/Listas'); Write-Warning "Listas de AD: $($_.Exception.Message)" }

$grupos = @()
foreach ($r in 512, 517, 520, 526) { $grupos += @{ Sid = "$sidD-$r"; Srv = $Dominio } }
foreach ($r in 518, 519, 527)      { $grupos += @{ Sid = "$sidR-$r"; Srv = $bos.RootDomain } }
foreach ($r in 544, 548, 549, 550, 551) { $grupos += @{ Sid = "S-1-5-32-$r"; Srv = $Dominio } }
foreach ($g in $grupos) {
    Add-Dato "AD/Grupo/$($g.Sid)" {
        # Con filtro, un grupo inexistente (526 y 527 en dominios antiguos) no se confunde con un fallo de lectura
        $x = Get-ADGroup -LDAPFilter "(objectSid=$($g.Sid))" -Server $g.Srv -Properties member
        if ($x) { "$($x.SamAccountName): $(($x.member | Sort-Object) -join ' | ')" } else { '(no existe)' }
    }
}

if ($IncluirEntra) {
    Import-Module Microsoft.Graph.Authentication
    if (-not (Get-MgContext)) { Connect-MgGraph -NoWelcome -Scopes 'Policy.Read.All', 'RoleManagement.Read.Directory' }
    function Get-Paginas([string]$Uri) {
        while ($Uri) {
            $r = Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject
            $r.value
            $Uri = $r.'@odata.nextLink'
        }
    }
    try {
        foreach ($p in Get-Paginas 'https://graph.microsoft.com/v1.0/identity/conditionalAccess/policies') {
            $base["Entra/AccesoCondicional/$($p.id)"] = $p | Select-Object * -ExcludeProperty modifiedDateTime, createdDateTime | ConvertTo-Json -Depth 20 -Compress
        }
        foreach ($n in Get-Paginas 'https://graph.microsoft.com/v1.0/identity/conditionalAccess/namedLocations') {
            $base["Entra/Ubicacion/$($n.id)"] = $n | Select-Object * -ExcludeProperty modifiedDateTime, createdDateTime | ConvertTo-Json -Depth 20 -Compress
        }
        foreach ($a in Get-Paginas 'https://graph.microsoft.com/v1.0/roleManagement/directory/roleAssignments') {
            $base["Entra/Rol/$($a.id)"] = "Rol=$($a.roleDefinitionId); Identidad=$($a.principalId); Ambito=$($a.directoryScopeId)"
        }
    } catch { $errores.Add('Entra'); Write-Warning "Entra: $($_.Exception.Message)" }
    foreach ($x in 'authorizationPolicy', 'authenticationMethodsPolicy') {
        Add-Dato "Entra/$x" {
            Invoke-MgGraphRequest -Method GET -Uri "https://graph.microsoft.com/v1.0/policies/$x" -OutputType PSObject |
                Select-Object * -ExcludeProperty '@odata.context', lastModifiedDateTime | ConvertTo-Json -Depth 20 -Compress
        }
    }
}

[ordered]@{ Fecha = Get-Date -Format s; Dominio = $Dominio; ConEntra = [bool]$IncluirEntra; Errores = @($errores); Datos = $base } |
    ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $Salida -Encoding UTF8
Write-Verbose "$($base.Count) elementos guardados en $Salida."
if ($errores.Count) { Write-Warning "Exportacion incompleta en: $($errores -join ', '). No usar como linea base." }

if ($Comparar) {
    $ref = Get-Content -LiteralPath $Comparar -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($ref.Dominio -ne $Dominio) { throw "La linea base es de $($ref.Dominio)." }
    if ($ref.ConEntra -ne [bool]$IncluirEntra) { Write-Warning 'Una exportacion incluye Entra y la otra no: habra diferencias aparentes.' }
    $antes = @{}; foreach ($p in $ref.Datos.PSObject.Properties) { $antes[$p.Name] = $p.Value }
    $claves = @($antes.Keys) + @($base.Keys) | Sort-Object -Unique
    foreach ($k in $claves) {
        $a = $antes.ContainsKey($k); $b = $base.Contains($k)
        $tipo = if (-not $a) { 'Nuevo' } elseif (-not $b) { 'Ausente' } elseif ("$($antes[$k])" -cne "$($base[$k])") { 'Modificado' }
        if ($tipo) { [pscustomobject]@{ Cambio = $tipo; Elemento = $k; Antes = $antes[$k]; Ahora = $base[$k] } }
    }
}

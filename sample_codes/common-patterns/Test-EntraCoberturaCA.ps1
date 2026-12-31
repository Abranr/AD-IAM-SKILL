<#
.SYNOPSIS
  Compara las directivas de acceso condicional con un catalogo de controles esperados. Solo lectura.
.DESCRIPTION
  Por control indica Cubierto (directiva habilitada), SoloInforme, Parcial (habilitada pero no para todos)
  o SinCubrir, con las directivas que lo aportan y sus exclusiones. Es una comprobacion estatica: no
  sustituye a What If ni detecta huecos por combinacion de condiciones. Necesita Policy.Read.All.
.EXAMPLE
  .\Test-EntraCoberturaCA.ps1 | Format-Table Control, Prioridad, Estado, Directivas -AutoSize -Wrap
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
if (-not (Get-MgContext)) { Connect-MgGraph -Scopes 'Policy.Read.All' -NoWelcome }

$dirs = @()
$uri  = 'https://graph.microsoft.com/v1.0/identity/conditionalAccess/policies'
while ($uri) {
    $r = Invoke-MgGraphRequest -Method GET -Uri $uri -OutputType PSObject
    $dirs += @($r.value)
    $uri = $r.'@odata.nextLink'
}

$adminGlobal = '62e90394-69f5-4237-9190-012177145e10'
$resistente  = '00000000-0000-0000-0000-000000000004'   # intensidad integrada resistente a suplantacion

function Test-Bloquea($d)   { @($d.grantControls.builtInControls) -contains 'block' }
function Test-Mfa($d)       { @($d.grantControls.builtInControls) -contains 'mfa' -or [bool]$d.grantControls.authenticationStrength.id }
function Test-Todas($d)     { @($d.conditions.applications.includeApplications) -contains 'All' }
function Test-Accion($d, $a) { @($d.conditions.applications.includeUserActions) -contains $a }
function Test-Flujo($d, $f) { "$($d.conditions.authenticationFlows.transferMethods)" -split ',' -contains $f }
function Test-Remedia($d)   { @($d.grantControls.builtInControls) -match '^(block|passwordChange|riskRemediation)$' }
function Test-SinRiesgo($d) { -not (@($d.conditions.userRiskLevels) + @($d.conditions.signInRiskLevels) | Where-Object { $_ }) }

# Nombre, prioridad, exige que incluya a todos los usuarios, prueba.
# La coma inicial evita que PowerShell aplane las filas en una sola lista
$catalogo = @(
    ,@('Bloquear autenticacion heredada', 1, $true, { param($d) (Test-Bloquea $d) -and @($d.conditions.clientAppTypes) -contains 'other' })
    ,@('MFA para todos los usuarios y recursos', 1, $true, { param($d) (Test-Mfa $d) -and (Test-Todas $d) -and (Test-SinRiesgo $d) })
    ,@('MFA resistente a suplantacion para administradores', 1, $false, { param($d) $d.grantControls.authenticationStrength.id -eq $resistente -and (@($d.conditions.users.includeRoles) -contains $adminGlobal -or @($d.conditions.users.includeUsers) -contains 'All') })
    ,@('Bloquear flujo de codigo de dispositivo', 1, $true, { param($d) (Test-Bloquea $d) -and (Test-Flujo $d 'deviceCodeFlow') })
    ,@('Bloquear transferencia de autenticacion', 2, $true, { param($d) (Test-Bloquea $d) -and (Test-Flujo $d 'authenticationTransfer') })
    ,@('Proteger el registro de informacion de seguridad', 1, $true, { param($d) Test-Accion $d 'urn:user:registersecurityinfo' })
    ,@('MFA para registrar o unir dispositivos', 2, $true, { param($d) (Test-Accion $d 'urn:user:registerdevice') -and (Test-Mfa $d) })
    ,@('Riesgo de inicio de sesion alto', 1, $true, { param($d) @($d.conditions.signInRiskLevels) -contains 'high' -and ((Test-Mfa $d) -or (Test-Remedia $d)) })
    ,@('Riesgo de usuario alto', 1, $true, { param($d) @($d.conditions.userRiskLevels) -contains 'high' -and (Test-Remedia $d) })
    ,@('Sesion corta para administradores', 2, $false, { param($d) [bool]$d.sessionControls.signInFrequency.isEnabled -and @($d.conditions.users.includeRoles) -contains $adminGlobal })
    ,@('MFA para invitados', 2, $false, { param($d) (Test-Mfa $d) -and ([bool]$d.conditions.users.includeGuestsOrExternalUsers -or @($d.conditions.users.includeUsers) -match '^(All|GuestsOrExternalUsers)$') })
    ,@('Dispositivo administrado', 2, $true, { param($d) @($d.grantControls.builtInControls) -match '^(compliantDevice|domainJoinedDevice)$' })
    ,@('Identidades de carga de trabajo', 3, $false, { param($d) [bool]@($d.conditions.clientApplications.includeServicePrincipals | Where-Object { $_ }).Count })
)

foreach ($c in $catalogo) {
    $prueba  = $c[3]
    $cumplen = @($dirs | Where-Object { $_.state -ne 'disabled' -and [bool](& $prueba $_) })
    $activas = @($cumplen | Where-Object state -eq 'enabled')
    $plenas  = @($activas | Where-Object { -not $c[2] -or @($_.conditions.users.includeUsers) -contains 'All' })
    $estado  = if ($plenas) { 'Cubierto' } elseif ($activas) { 'Parcial' } elseif ($cumplen) { 'SoloInforme' } else { 'SinCubrir' }
    $exc = foreach ($d in $activas) {
        $u = $d.conditions.users
        $n = @(@($u.excludeUsers) + @($u.excludeGroups) + @($u.excludeRoles) | Where-Object { $_ }).Count
        if ($n) { "$($d.displayName): $n" }
    }
    [pscustomobject]@{
        Control     = $c[0]
        Prioridad   = $c[1]
        Estado      = $estado
        Directivas  = ($cumplen | ForEach-Object { "$($_.displayName) [$($_.state)]" }) -join '; '
        Exclusiones = $exc -join '; '
    }
}
Write-Warning 'Cubierto significa que existe la directiva, no que sus exclusiones sean correctas: revise la columna Exclusiones.'

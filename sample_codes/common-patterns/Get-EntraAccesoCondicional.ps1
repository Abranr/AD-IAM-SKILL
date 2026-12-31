<#
.SYNOPSIS
  Inventario de directivas de acceso condicional y comprobaciones basicas.
.DESCRIPTION
  Solo lectura. Devuelve una fila por directiva y avisa si no hay bloqueo de autenticacion heredada
  o si una cuenta de emergencia no esta excluida. Los identificadores se muestran sin resolver.
.PARAMETER CuentaEmergencia
  Id. de objeto de las cuentas de emergencia. Se buscan en los usuarios y grupos excluidos.
.EXAMPLE
  .\Get-EntraAccesoCondicional.ps1 -CuentaEmergencia '<id1>','<id2>' | Export-Csv .\ca.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Identity.SignIns, Microsoft.Graph.Groups
[CmdletBinding()]
param([string[]]$CuentaEmergencia = @())

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
if (-not (Get-MgContext)) {
    Connect-MgGraph -Scopes 'Policy.Read.All', 'GroupMember.Read.All' -NoWelcome
}

$directivas = @(Get-MgIdentityConditionalAccessPolicy -All)
$miembros   = @{}
function Get-MiembroGrupo([string]$Id) {
    if (-not $miembros.ContainsKey($Id)) {
        try { $miembros[$Id] = @(Get-MgGroupTransitiveMember -GroupId $Id -All | ForEach-Object Id) }
        catch { Write-Warning "No se pudo leer el grupo ${Id}: $($_.Exception.Message)"; $miembros[$Id] = @() }
    }
    $miembros[$Id]
}

$bloqueoHeredada = $false
foreach ($d in $directivas) {
    $u        = $d.Conditions.Users
    $clientes = @($d.Conditions.ClientAppTypes)
    $control  = @($d.GrantControls.BuiltInControls)

    if ($d.State -eq 'enabled' -and $control -contains 'block' -and $u.IncludeUsers -contains 'All' -and
        $clientes -contains 'other' -and $clientes -contains 'exchangeActiveSync') { $bloqueoHeredada = $true }

    $sinExcluir = @()
    $aplicaAUsuarios = $u.IncludeUsers -or $u.IncludeGroups -or $u.IncludeRoles
    if ($CuentaEmergencia -and $aplicaAUsuarios) {
        $excluidos = @($u.ExcludeUsers) + @($u.ExcludeGroups | Where-Object { $_ } | ForEach-Object { Get-MiembroGrupo $_ })
        $sinExcluir = @($CuentaEmergencia | Where-Object { $_ -notin $excluidos })
    }

    [pscustomobject]@{
        Directiva           = $d.DisplayName
        Estado              = $d.State
        UsuariosIncluidos   = $u.IncludeUsers -join ';'
        GruposIncluidos     = $u.IncludeGroups -join ';'
        RolesIncluidos      = $u.IncludeRoles -join ';'
        UsuariosExcluidos   = $u.ExcludeUsers -join ';'
        GruposExcluidos     = $u.ExcludeGroups -join ';'
        Recursos            = $d.Conditions.Applications.IncludeApplications -join ';'
        Clientes            = $clientes -join ';'
        RiesgoUsuario       = $d.Conditions.UserRiskLevels -join ';'
        RiesgoInicio        = $d.Conditions.SignInRiskLevels -join ';'
        Controles           = $control -join ';'
        Intensidad          = $d.GrantControls.AuthenticationStrength.DisplayName
        EmergenciaSinExcluir = $sinExcluir -join ';'
        Modificada          = $d.ModifiedDateTime
    }
}

if (-not $bloqueoHeredada) {
    Write-Warning 'No hay una directiva habilitada que bloquee la autenticacion heredada para todos los usuarios.'
}
if (-not $CuentaEmergencia) {
    Write-Warning 'Sin -CuentaEmergencia no se comprueban las exclusiones de las cuentas de emergencia.'
}

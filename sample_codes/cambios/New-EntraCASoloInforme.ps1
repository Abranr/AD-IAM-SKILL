<#
.SYNOPSIS
  Crea directivas base de acceso condicional en modo SOLO INFORME. HACE CAMBIOS EN ENTRA ID.
.DESCRIPTION
  No bloquea a nadie: las directivas quedan en enabledForReportingButNotEnforced. Pasarlas a activas es una
  decision posterior, tras revisar el impacto y con un grupo piloto. No modifica directivas existentes.
  Exige un grupo de exclusion que contenga las cuentas de emergencia.
.EXAMPLE
  .\New-EntraCASoloInforme.ps1 -GrupoExclusion '<Id del grupo>' -WhatIf
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Identity.SignIns, Microsoft.Graph.Groups
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][guid]$GrupoExclusion,
    [string]$Prefijo = 'IAM-BASE',
    [switch]$IncluirRiesgo   # requiere P2
)

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
if (-not (Get-MgContext)) {
    Connect-MgGraph -NoWelcome -Scopes 'Policy.Read.All', 'Policy.ReadWrite.ConditionalAccess', 'Application.Read.All', 'GroupMember.Read.All'
}
$grupo = Get-MgGroup -GroupId $GrupoExclusion -Property Id, DisplayName
$n = @(Get-MgGroupMember -GroupId $GrupoExclusion -All).Count
if ($n -lt 2) { throw "El grupo '$($grupo.DisplayName)' tiene $n miembros. Microsoft recomienda al menos dos cuentas de emergencia." }
Write-Verbose "Grupo de exclusion: $($grupo.DisplayName), $n miembros."

# Intensidades integradas; se comprueba que existan en el inquilino
$mfa = '00000000-0000-0000-0000-000000000002'; $resistente = '00000000-0000-0000-0000-000000000004'
foreach ($id in $mfa, $resistente) { $null = Get-MgPolicyAuthenticationStrengthPolicy -AuthenticationStrengthPolicyId $id }

# Roles para los que Microsoft pide MFA resistente a suplantacion como minimo
$roles = @(
    '62e90394-69f5-4237-9190-012177145e10', '9b895d92-2cd3-44c7-9d02-a6ac2d5ea5c3', 'c4e39bd9-1100-46d3-8c65-fb160da0071f'
    'b0f54661-2d74-4c50-afa3-1ec803f12efe', '158c047a-c907-4556-b7ef-446551a6b5f7', 'b1be1c3e-b65d-4f19-8427-f6fa0d97feb9'
    '29232cdf-9323-42fd-ade2-1d097af3e4de', '729827e3-9c14-49f7-bb1b-9608f156bbb8', '966707d0-3269-4727-9be2-8c3a10f19b9d'
    '7be44c8a-adaf-4e2a-84d6-ab2649e08a13', 'e8611ab8-c189-46e8-94e1-60213ab1f814', '194ae4cb-b126-40b2-bd5b-6091b380977d'
    'f28a1f50-f6e7-4571-818b-6a12f2af6b6c', 'fe930be7-5e62-47db-91af-98c3a49a38b1'
)
$excluir = @("$GrupoExclusion")
$todas   = @{ includeApplications = @('All') }
$todos   = @{ includeUsers = @('All'); excludeGroups = $excluir }

$directivas = @(
    @{ displayName = "$Prefijo-01 Bloquear autenticacion heredada"
       conditions = @{ users = $todos; applications = $todas; clientAppTypes = @('exchangeActiveSync', 'other') }
       grantControls = @{ operator = 'OR'; builtInControls = @('block') } }
    @{ displayName = "$Prefijo-02 MFA resistente para administradores"
       conditions = @{ users = @{ includeRoles = $roles; excludeGroups = $excluir }; applications = $todas; clientAppTypes = @('all') }
       grantControls = @{ operator = 'OR'; authenticationStrength = @{ id = $resistente } } }
    @{ displayName = "$Prefijo-03 MFA para todos los usuarios"
       conditions = @{ users = $todos; applications = $todas; clientAppTypes = @('all') }
       grantControls = @{ operator = 'OR'; authenticationStrength = @{ id = $mfa } } }
)
if ($IncluirRiesgo) {
    $cadaVez = @{ signInFrequency = @{ isEnabled = $true; frequencyInterval = 'everyTime'; authenticationType = 'primaryAndSecondaryAuthentication' } }
    $directivas += @{ displayName = "$Prefijo-04 Riesgo de inicio de sesion medio o alto"
       conditions = @{ users = $todos; applications = $todas; clientAppTypes = @('all'); signInRiskLevels = @('high', 'medium') }
       grantControls = @{ operator = 'OR'; authenticationStrength = @{ id = $mfa } }; sessionControls = $cadaVez }
    $directivas += @{ displayName = "$Prefijo-05 Riesgo de usuario alto"
       conditions = @{ users = $todos; applications = $todas; clientAppTypes = @('all'); userRiskLevels = @('high') }
       grantControls = @{ operator = 'AND'; builtInControls = @('mfa', 'passwordChange') }; sessionControls = $cadaVez }
}

$existentes = @(Get-MgIdentityConditionalAccessPolicy -All | ForEach-Object DisplayName)
foreach ($d in $directivas) {
    if ($d.displayName -in $existentes) { Write-Warning "Ya existe: $($d.displayName). No se modifica."; continue }
    $d.state = 'enabledForReportingButNotEnforced'
    if ($PSCmdlet.ShouldProcess($d.displayName, 'Crear en modo solo informe')) {
        New-MgIdentityConditionalAccessPolicy -BodyParameter $d | Select-Object Id, DisplayName, State
    }
}
Write-Warning 'Siguiente paso: revisar el impacto en los registros de inicio de sesion antes de activar ninguna. Comprobar que los administradores tengan un metodo resistente registrado.'

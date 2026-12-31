<#
.SYNOPSIS
  Aplicaciones con permisos de Graph elevados, credenciales por vencer o sin propietario. Solo lectura.
.DESCRIPTION
  Revisa permisos de aplicacion (app-only) de Microsoft Graph. No evalua permisos delegados ni roles de Entra
  asignados a la aplicacion: para eso, Get-EntraRolesPrivilegiados.ps1.
  Critica: permite obtener Global Administrator, tomar cuentas o dejar inaccesible el tenant.
  Alta: acceso amplio a datos o escalada que depende de otra condicion.
  Criterio propio a partir de dos clasificaciones publicas que coinciden (azure-tiering y
  AzurePrivilegedIAM), consultadas el 2026-12-22. Microsoft agrega permisos: revise la lista.
  -IncluirUso agrega la ultima actividad: usa Graph beta y pide AuditLog.Read.All con Reports Reader o
  Security Reader. Microsoft avisa de que esa fecha puede incluir intentos que no terminaron.
  PedidosSinConceder: permisos de aplicacion de Graph que el registro pide y nadie concedio. No son un
  riesgo activo, pero un consentimiento de administrador los otorgaria todos de golpe.
.EXAMPLE
  .\Get-EntraAplicacionesRiesgo.ps1 -DiasAviso 60 | Export-Csv .\apps.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Applications
[CmdletBinding()]
param(
    [ValidateRange(1, 730)][int]$DiasAviso = 60,
    [switch]$IncluirUso,
    [ValidateRange(30, 730)][int]$DiasSinUso = 90
)

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
$ambitos = @('Application.Read.All')
if ($IncluirUso) { $ambitos += 'AuditLog.Read.All' }
if (-not (Get-MgContext)) { Connect-MgGraph -NoWelcome -Scopes $ambitos }

$criticos = @'
RoleManagement.ReadWrite.Directory RoleManagement-Authorization.ReadWrite.All RoleManagementPolicy.ReadWrite.Directory
RoleManagementPolicy.ReadWrite.AzureADGroup RoleManagementPolicy.ReadWrite.EntraAppRole
RoleAssignmentSchedule.ReadWrite.Directory RoleEligibilitySchedule.ReadWrite.Directory
PrivilegedAccess.ReadWrite.AzureAD PrivilegedAccess.ReadWrite.AzureADGroup PrivilegedAccess.ReadWrite.AzureResources
PrivilegedAssignmentSchedule.ReadWrite.AzureADGroup PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup
PrivilegedAssignmentSchedule.ReadWrite.EntraAppRole PrivilegedEligibilitySchedule.ReadWrite.EntraAppRole
AppRoleAssignment.ReadWrite.All Application.ReadWrite.All Application.ReadUpdate.All
AgentIdentityBlueprint.AddRemoveCreds.All AgentIdentityBlueprint.ReadWrite.All
Policy.ReadWrite.ConditionalAccess Policy.ReadWrite.AuthenticationMethod Policy.ReadWrite.PermissionGrant Policy.ReadWrite.Recovery
UserAuthenticationMethod.ReadWrite.All UserAuthMethod-TAP.ReadWrite.All UserAuthMethod-Phone.ReadWrite.All
UserAuthMethod-HardwareOATH.ReadWrite.All UserAuthMethod-Passkey.ReadWrite.All UserCertificateIds.ReadWrite.All
Domain.ReadWrite.All Organization.ReadWrite.All EntitlementManagement.ReadWrite.All DelegatedAdminRelationship.ReadWrite.All
SignInIdentifier.ReadWrite.All User.DeleteRestore.All User.EnableDisableAccount.All
'@ -split '\s+' | Where-Object { $_ }

$altos = @'
Directory.ReadWrite.All User.ReadWrite.All User.ReadUpdate.All User.Create Group.ReadWrite.All GroupMember.ReadWrite.All
Group-OnPremisesSyncBehavior.ReadWrite.All AdministrativeUnit.ReadWrite.All AdministrativeUnitMember.ReadWrite.All
Application.ReadWrite.OwnedBy AgentIdUser.ReadWrite.All Synchronization.ReadWrite.All PrivilegedAccess-CustomExt.ReadWrite.All
UserAuthenticationMethod.Delete.All UserAuthMethod-Passkey.Delete.All User-PasswordProfile.ReadWrite.All
SecurityIdentitiesActions.ReadWrite.All AutomationPlaybooks.ReadWriteExecutions.All
DeviceManagementConfiguration.ReadWrite.All DeviceManagementScripts.ReadWrite.All DeviceManagementRBAC.ReadWrite.All
Policy.ReadWrite.Authorization Policy.ReadWrite.ApplicationConfiguration Policy.ReadWrite.CrossTenantAccess
Domain-InternalFederation.ReadWrite.All OnPremDirectorySynchronization.ReadWrite.All DelegatedPermissionGrant.ReadWrite.All
DeviceLocalCredential.Read.All BitlockerKey.Read.All
Mail.ReadWrite Mail.Send Mail.Read Files.ReadWrite.All Files.Read.All Sites.FullControl.All Sites.ReadWrite.All
'@ -split '\s+' | Where-Object { $_ }

$graph = Get-MgServicePrincipal -Filter "appId eq '00000003-0000-0000-c000-000000000000'" -Property Id, AppRoles
$rol = @{}; foreach ($r in $graph.AppRoles) { $rol["$($r.Id)"] = $r.Value }
$permisos = @{}
foreach ($a in Get-MgServicePrincipalAppRoleAssignedTo -ServicePrincipalId $graph.Id -All) {
    if (-not $permisos.ContainsKey($a.PrincipalId)) { $permisos[$a.PrincipalId] = @() }
    $permisos[$a.PrincipalId] += $rol["$($a.AppRoleId)"]
}

$apps = @{}
foreach ($x in Get-MgApplication -All -Property Id, AppId, DisplayName, PasswordCredentials, KeyCredentials, RequiredResourceAccess) { $apps[$x.AppId] = $x }
$hoy = (Get-Date).ToUniversalTime()

$uso = @{}
if ($IncluirUso) {
    $url = 'https://graph.microsoft.com/beta/reports/servicePrincipalSignInActivities'
    while ($url) {
        $pag = Invoke-MgGraphRequest -Method GET -Uri $url -OutputType PSObject
        foreach ($f in $pag.value) { if ($f.lastSignInActivity.lastSignInDateTime) { $uso[$f.appId] = [datetime]$f.lastSignInActivity.lastSignInDateTime } }
        $url = $pag.'@odata.nextLink'
    }
}

foreach ($sp in Get-MgServicePrincipal -All -Property Id, AppId, DisplayName, AccountEnabled, ServicePrincipalType) {
    $app = $apps[$sp.AppId]
    $p   = @($permisos[$sp.Id] | Where-Object { $_ })
    $graves = @($p | Where-Object { $_ -in $criticos }); $elevados = @($p | Where-Object { $_ -in $altos })
    if (-not $app -and -not $graves -and -not $elevados) { continue }

    $motivos = @(); $duenos = $null; $sev = 'Informativa'; $proximo = $null; $sinConceder = @()
    if ($app) {
        $secretos = @($app.PasswordCredentials | Where-Object { $_ })
        $creds    = @($secretos) + @($app.KeyCredentials | Where-Object { $_ })
        $vencidas = @($creds | Where-Object { $_.EndDateTime -lt $hoy })
        $vigentes = @($creds | Where-Object { $_.EndDateTime -ge $hoy } | Sort-Object EndDateTime)
        if ($vigentes) { $proximo = $vigentes[0].EndDateTime }
        $pedidos = @($app.RequiredResourceAccess | Where-Object ResourceAppId -eq '00000003-0000-0000-c000-000000000000' |
            ForEach-Object { $_.ResourceAccess } | Where-Object Type -eq 'Role' | ForEach-Object { $rol["$($_.Id)"] })
        $sinConceder = @($pedidos | Where-Object { $_ -and $_ -notin $p })
        $duenos = @(Get-MgApplicationOwner -ApplicationId $app.Id -All).Count

        if (-not $duenos)  { $motivos += 'Sin propietario'; $sev = 'Media' }
        if ($vencidas)     { $motivos += "$($vencidas.Count) credenciales vencidas sin retirar"; if ($sev -eq 'Informativa') { $sev = 'Baja' } }
        if ($proximo -and $proximo -lt $hoy.AddDays($DiasAviso)) { $motivos += "Credencial vence en menos de $DiasAviso dias"; $sev = 'Media' }
        if (@($secretos | Where-Object { $_.EndDateTime -gt $hoy.AddYears(2) })) { $motivos += 'Secreto con mas de 2 anios de vigencia'; $sev = 'Media' }
    }
    if ($elevados) { $motivos += "Permisos altos: $($elevados -join ', ')"; $sev = 'Alta' }
    if ($graves)   { $motivos += "Permisos criticos: $($graves -join ', ')"; $sev = 'Critica' }
    $ultimo = $uso[$sp.AppId]
    if ($IncluirUso -and (-not $ultimo -or $ultimo -lt $hoy.AddDays(-$DiasSinUso))) {
        $motivos += if ($ultimo) { "Sin uso desde $($ultimo.ToString('yyyy-MM-dd'))" } else { 'Sin actividad registrada' }
        if ($sev -eq 'Informativa') { $sev = 'Baja' }
    }
    if (-not $motivos) { continue }

    [pscustomobject]@{
        Severidad = $sev; Aplicacion = $sp.DisplayName; AppId = $sp.AppId; Habilitada = $sp.AccountEnabled
        Tipo = $sp.ServicePrincipalType; RegistradaAqui = [bool]$app; Propietarios = $duenos
        ProximoVencimiento = $proximo; UltimoUso = $ultimo; PedidosSinConceder = $sinConceder -join ', '; Motivos = $motivos -join '. '
    }
}

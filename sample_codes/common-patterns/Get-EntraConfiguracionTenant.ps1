<#
.SYNOPSIS
  Ajustes de seguridad de todo el tenant de Entra ID. Solo lectura.
.DESCRIPTION
  Una fila por control con Estado: Correcto, Revisar, Informativo o NoEvaluado. Los criterios resumen
  recomendaciones de Microsoft y de la linea base SCuBA de CISA: son un punto de partida, la politica
  de la organizacion manda. Necesita Policy.Read.All, Domain.Read.All y Organization.Read.All con el rol Global Reader.
  -IncluirBeta agrega el channel binding de Seamless SSO: usa Graph beta y pide ademas
  Policy.Read.AuthFeatureToggle, que requiere consentimiento de administrador.
.EXAMPLE
  .\Get-EntraConfiguracionTenant.ps1 | Where-Object Estado -ne 'Correcto' | Format-Table -AutoSize -Wrap
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication
[CmdletBinding()]
param([switch]$IncluirBeta)

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
$permisos = @('Policy.Read.All', 'Domain.Read.All', 'Organization.Read.All')
if ($IncluirBeta) { $permisos += 'Policy.Read.AuthFeatureToggle' }
if (-not (Get-MgContext)) { Connect-MgGraph -Scopes $permisos -NoWelcome }

function Get-Graph([string]$Ruta) { Invoke-MgGraphRequest -Method GET -Uri "https://graph.microsoft.com/v1.0/$Ruta" -OutputType PSObject }
function New-Control([string]$Area, [string]$Control, $Valor, [string]$Estado, [string]$Detalle) {
    [pscustomobject]@{ Area = $Area; Control = $Control; Valor = "$Valor"; Estado = $Estado; Detalle = $Detalle }
}
function Get-Estado([bool]$Correcto) { if ($Correcto) { 'Correcto' } else { 'Revisar' } }
function Invoke-Control([string]$Area, [string]$Nombre, [scriptblock]$Codigo) {
    try { & $Codigo } catch { New-Control $Area $Nombre '' 'NoEvaluado' $_.Exception.Message }
}

Invoke-Control 'Usuarios e invitados' 'Directiva de autorizacion' {
    $a = Get-Graph 'policies/authorizationPolicy'
    $r = $a.defaultUserRolePermissions
    New-Control 'Aplicaciones' 'Los usuarios registran aplicaciones' $r.allowedToCreateApps (Get-Estado ($r.allowedToCreateApps -eq $false)) 'Reservarlo a administradores o Application Developer'
    New-Control 'Usuarios' 'Los usuarios crean tenants' $r.allowedToCreateTenants (Get-Estado ($r.allowedToCreateTenants -eq $false)) 'Reservarlo al rol Tenant Creator'
    New-Control 'Usuarios' 'Los usuarios crean grupos de seguridad' $r.allowedToCreateSecurityGroups 'Informativo' 'Riesgo si los grupos otorgan acceso sin revision'

    # Sin entradas ManagePermissionGrantsForSelf el usuario no puede consentir
    $propio  = @($r.permissionGrantPoliciesAssigned | Where-Object { $_ -like 'ManagePermissionGrantsForSelf.*' })
    $abierto = @($propio | Where-Object { $_ -match 'legacy' })
    New-Control 'Aplicaciones' 'Consentimiento de usuarios' $(if ($propio) { $propio -join ';' } else { 'deshabilitado' }) (Get-Estado (-not $abierto)) 'legacy permite consentir a cualquier aplicacion. Lo restringido depende de la directiva asignada'
    New-Control 'Aplicaciones' 'Consentimiento a aplicaciones de riesgo' $a.allowUserConsentForRiskyApps (Get-Estado ($a.allowUserConsentForRiskyApps -ne $true)) 'Debe ser false'

    New-Control 'Invitados' 'Quien puede invitar' $a.allowInvitesFrom (Get-Estado ($a.allowInvitesFrom -in 'none', 'adminsAndGuestInviters')) 'everyone incluye a los propios invitados'
    $roles = @{ 'a0b1b346-4d3e-4e8b-98f8-753987be4970' = 'Igual que un miembro'; '10dae51f-b6af-4016-8d66-8c2a99b929b3' = 'Invitado (limitado)'; '2af84b1e-32c8-42b7-82bc-daa82404023b' = 'Invitado restringido' }
    $id = "$($a.guestUserRoleId)"
    New-Control 'Invitados' 'Visibilidad del directorio' $roles[$id] (Get-Estado ($id -ne 'a0b1b346-4d3e-4e8b-98f8-753987be4970')) 'El mas estricto es invitado restringido'
    New-Control 'Usuarios' 'MSOL PowerShell bloqueado' $a.blockMsolPowerShell (Get-Estado ([bool]$a.blockMsolPowerShell)) 'Modulo heredado'
    New-Control 'Usuarios' 'SSPR para administradores' $a.allowedToUseSSPR 'Informativo' 'Los administradores deberian recuperar la cuenta por un proceso asistido'
}

Invoke-Control 'Aplicaciones' 'Solicitud de consentimiento de administrador' {
    $c = Get-Graph 'policies/adminConsentRequestPolicy'
    New-Control 'Aplicaciones' 'Flujo de consentimiento de administrador' $c.isEnabled (Get-Estado ([bool]$c.isEnabled)) 'Con revisores asignados'
}

Invoke-Control 'Aplicaciones' 'Directiva de credenciales de aplicaciones' {
    $m = Get-Graph 'policies/defaultAppManagementPolicy'
    New-Control 'Aplicaciones' 'Directiva de administracion de aplicaciones' $m.isEnabled (Get-Estado ([bool]$m.isEnabled)) 'Deshabilitada no restringe secretos ni certificados'
    if ($m.isEnabled) {
        $s = @($m.applicationRestrictions.passwordCredentials | Where-Object { $_.state -ne 'disabled' } | ForEach-Object restrictionType)
        $k = @($m.applicationRestrictions.keyCredentials | Where-Object { $_.state -ne 'disabled' } | ForEach-Object restrictionType)
        New-Control 'Aplicaciones' 'Restricciones de secretos' ($s -join ';') (Get-Estado ($s -contains 'passwordAddition' -or $s -contains 'passwordLifetime')) 'Bloquear secretos nuevos o limitar su vigencia'
        New-Control 'Aplicaciones' 'Restricciones de certificados' ($k -join ';') (Get-Estado ($k -contains 'asymmetricKeyLifetime')) 'Limitar la vigencia'
    }
}

Invoke-Control 'Tenant' 'Contactos de aviso' {
    $o = @((Get-Graph 'organization').value)[0]
    $tec = @($o.technicalNotificationMails | Where-Object { $_ }); $seg = @($o.securityComplianceNotificationMails | Where-Object { $_ })
    New-Control 'Tenant' 'Contacto tecnico' ($tec -join ';') $(if ($tec) { 'Informativo' } else { 'Revisar' }) 'Buzon compartido y vigilado, no la direccion de un administrador ni de alguien que ya no esta'
    New-Control 'Tenant' 'Contacto de seguridad' ($seg -join ';') $(if ($seg) { 'Informativo' } else { 'Revisar' }) 'Aqui llegan avisos de incidentes: comprobar que alguien los lee'
}

Invoke-Control 'Autenticacion' 'Directiva de metodos de autenticacion' {
    $p = Get-Graph 'policies/authenticationMethodsPolicy'
    # Sin valor: el tenant no necesita la migracion
    New-Control 'Autenticacion' 'Migracion de directivas MFA y SSPR heredadas' $p.policyMigrationState (Get-Estado ($p.policyMigrationState -in $null, '', 'migrationComplete')) 'Debe terminar en migrationComplete'
    New-Control 'Autenticacion' 'Informar de actividad sospechosa' $p.reportSuspiciousActivitySettings.state (Get-Estado ($p.reportSuspiciousActivitySettings.state -eq 'enabled')) 'Permite al usuario denunciar un aviso de MFA que no pidio'
    $met = @{}; foreach ($x in $p.authenticationMethodConfigurations) { $met[$x.id] = $x }
    foreach ($d in 'Sms', 'Voice', 'Email') { New-Control 'Autenticacion' "Metodo debil: $d" $met[$d].state (Get-Estado ($met[$d].state -eq 'disabled')) 'Email no afecta al codigo para invitados, que se configura aparte' }
    New-Control 'Autenticacion' 'Passkeys (FIDO2)' $met['Fido2'].state (Get-Estado ($met['Fido2'].state -eq 'enabled')) "Atestacion exigida: $($met['Fido2'].isAttestationEnforced)"
    $f = $met['MicrosoftAuthenticator'].featureSettings
    New-Control 'Autenticacion' 'Authenticator muestra la aplicacion' $f.displayAppInformationRequiredState.state $(if ($f) { Get-Estado ($f.displayAppInformationRequiredState.state -ne 'disabled') } else { 'NoEvaluado' }) 'default deja la decision a Microsoft'
    New-Control 'Autenticacion' 'Authenticator muestra la ubicacion' $f.displayLocationInformationRequiredState.state $(if ($f) { Get-Estado ($f.displayLocationInformationRequiredState.state -ne 'disabled') } else { 'NoEvaluado' }) 'default deja la decision a Microsoft'
    $t = $met['TemporaryAccessPass']
    if ($t.state -eq 'enabled') { New-Control 'Autenticacion' 'Pase de acceso temporal de un solo uso' $t.isUsableOnce (Get-Estado ([bool]$t.isUsableOnce)) "Vigencia maxima: $($t.maximumLifetimeInMinutes) min" }
}

Invoke-Control 'Autenticacion' 'Valores predeterminados de seguridad' {
    $s = Get-Graph 'policies/identitySecurityDefaultsEnforcementPolicy'
    New-Control 'Autenticacion' 'Valores predeterminados de seguridad' $s.isEnabled 'Informativo' 'Incompatibles con acceso condicional: debe existir uno de los dos'
}

if ($IncluirBeta) {
    Invoke-Control 'Hibrido' 'Channel binding de Seamless SSO' {
        $b = Invoke-MgGraphRequest -Method GET -Uri 'https://graph.microsoft.com/beta/policies/authenticationFeatureTogglePolicy' -OutputType PSObject
        $k = $b.kerberosChannelBinding
        $est = if ($k -eq 'enabled') { 'Correcto' } elseif ($k -eq 'disabled') { 'Revisar' } else { 'Informativo' }
        New-Control 'Hibrido' 'Channel binding de Seamless SSO' $k $est 'notConfigured usa el valor del servicio. Solo importa si Seamless SSO esta en uso'
    }
}

Invoke-Control 'Dominios' 'Dominios' {
    foreach ($d in (Get-Graph 'domains').value) {
        New-Control 'Dominios' "$($d.id): autenticacion" $d.authenticationType $(if ($d.authenticationType -eq 'Federated') { 'Revisar' } else { 'Correcto' }) 'Un dominio federado inesperado es un indicio de compromiso'
        $v = $d.passwordValidityPeriodInDays
        if ($d.authenticationType -eq 'Managed') { New-Control 'Dominios' "$($d.id): caducidad de contrasena" $v (Get-Estado ($null -eq $v -or $v -eq 2147483647)) 'Microsoft y CISA recomiendan sin caducidad, con MFA y deteccion de contrasenas filtradas' }
    }
}

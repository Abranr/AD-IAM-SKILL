<#
.SYNOPSIS
  Invitados de Entra ID sin uso o sin aceptar y ajustes de acceso entre organizaciones.
.DESCRIPTION
  Solo lectura con Microsoft Graph. La fecha del ultimo inicio de sesion exige Entra ID P1; sin ella se
  indica como no disponible, no como inactividad. Retirar un invitado requiere confirmar con su patrocinador.
.EXAMPLE
  .\Get-EntraInvitados.ps1 -DiasInactivo 90 | Where-Object Severidad -ne 'Informativa' | Export-Csv invitados.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication
[CmdletBinding()]
param([ValidateRange(30, 730)][int]$DiasInactivo = 90, [ValidateRange(1, 365)][int]$DiasSinAceptar = 30)

$ErrorActionPreference = 'Stop'
if (-not (Get-MgContext)) { Connect-MgGraph -NoWelcome -Scopes 'User.Read.All', 'AuditLog.Read.All', 'Policy.Read.All' }
$raiz = 'https://graph.microsoft.com/v1.0'

function Get-Pagina([string]$Uri) {
    while ($Uri) {
        $r = Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject -ErrorAction Stop
        $r.value
        $Uri = $r.'@odata.nextLink'
    }
}
function Get-Fila([string]$Tipo, [string]$Severidad, [string]$Objeto, [string]$Origen, $Fecha, [string]$Detalle) {
    [pscustomobject]@{ Tipo = $Tipo; Severidad = $Severidad; Objeto = $Objeto; Origen = $Origen; Fecha = $Fecha; Detalle = $Detalle }
}

# 1) Ajustes entre organizaciones
try {
    $d = Invoke-MgGraphRequest -Method GET -Uri "$raiz/policies/crossTenantAccessPolicy/default" -OutputType PSObject -ErrorAction Stop
    $entrada = $d.b2bCollaborationInbound.applications.accessType
    $abierta = $entrada -eq 'allowed' -and $d.b2bCollaborationInbound.applications.targets.target -contains 'AllApplications'
    Get-Fila 'Acceso entre organizaciones' $(if ($abierta) { 'Media' } else { 'Informativa' }) 'Entrada B2B predeterminada' '' $null "$entrada. Abierta a cualquier organizacion es el valor de fabrica"
    Get-Fila 'Acceso entre organizaciones' 'Informativa' 'Confianza en MFA y dispositivos ajenos' '' $null "MFA=$([bool]$d.inboundTrust.isMfaAccepted) Compatible=$([bool]$d.inboundTrust.isCompliantDeviceAccepted) Hibrido=$([bool]$d.inboundTrust.isHybridAzureADJoinedDeviceAccepted)"
    foreach ($p in Get-Pagina "$raiz/policies/crossTenantAccessPolicy/partners") {
        $confia = [bool]$p.inboundTrust.isMfaAccepted
        Get-Fila 'Organizacion configurada' 'Informativa' $p.tenantId '' $null "Confia en su MFA=$confia. Confirmar que la relacion sigue vigente"
    }
} catch { Write-Warning "Acceso entre organizaciones: $($_.Exception.Message)" }

# 2) Invitados. Sin P1, signInActivity devuelve error: se repite sin ese campo
$campos = 'id,userPrincipalName,mail,accountEnabled,createdDateTime,externalUserState'
$conUso = $true
try { $inv = @(Get-Pagina "$raiz/users?`$filter=userType eq 'Guest'&`$select=$campos,signInActivity&`$top=500") }
catch {
    Write-Warning "Sin ultimo inicio de sesion (P1 o permisos): $($_.Exception.Message)"
    $conUso = $false
    $inv = @(Get-Pagina "$raiz/users?`$filter=userType eq 'Guest'&`$select=$campos&`$top=999")
}
$ahora = (Get-Date).ToUniversalTime()
function Get-Dias($Fecha) { if ($Fecha) { [int]($ahora - ([datetime]$Fecha).ToUniversalTime()).TotalDays } }

foreach ($u in $inv) {
    $correo  = if ($u.mail) { $u.mail } else { $u.userPrincipalName }
    $dominio = ("$correo" -split '@')[-1]
    $creado  = Get-Dias $u.createdDateTime
    if ($u.externalUserState -eq 'PendingAcceptance') {
        if ($creado -gt $DiasSinAceptar) { Get-Fila 'Invitacion sin aceptar' 'Baja' $correo $dominio $u.createdDateTime "$creado dias. Revocar y volver a invitar si hace falta" }
        continue
    }
    if (-not $conUso) { continue }
    $a = $u.signInActivity
    $ultimo = @($a.lastSuccessfulSignInDateTime, $a.lastSignInDateTime, $a.lastNonInteractiveSignInDateTime | Where-Object { $_ } | Sort-Object { [datetime]$_ } -Descending)[0]
    $dias = Get-Dias $ultimo
    if ($null -eq $dias) {
        if ($creado -gt $DiasInactivo) { Get-Fila 'Invitado sin uso registrado' 'Media' $correo $dominio $u.createdDateTime "Creado hace $creado dias. Habilitado=$($u.accountEnabled)" }
    } elseif ($dias -gt $DiasInactivo) {
        Get-Fila 'Invitado inactivo' $(if ($u.accountEnabled) { 'Media' } else { 'Baja' }) $correo $dominio $ultimo "$dias dias. Habilitado=$($u.accountEnabled)"
    }
}

# 3) Peso de cada organizacion
$inv | Group-Object { (("$(if ($_.mail) { $_.mail } else { $_.userPrincipalName })") -split '@')[-1] } | Sort-Object Count -Descending | Select-Object -First 15 | ForEach-Object {
    Get-Fila 'Invitados por dominio' 'Informativa' $_.Name $_.Name $null "$($_.Count) invitados"
}

<#
.SYNOPSIS
  Baja urgente de una persona en AD y, opcionalmente, en Entra ID. HACE CAMBIOS.
.DESCRIPTION
  Sigue el orden de Microsoft para entornos hibridos: deshabilitar en AD, cambiar la contrasena dos veces,
  deshabilitar en Entra, revocar sesiones y deshabilitar dispositivos. No borra nada.
  No corta las sesiones propias de cada aplicacion ni los tokens de acceso ya emitidos (1 hora por defecto).
  La contrasena anterior no se puede recuperar.
.EXAMPLE
  .\Invoke-IAMBaja.ps1 -Cuenta ana.lopez -Motivo 'CHG-1234' -IncluirEntra -WhatIf
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][string]$Cuenta,
    [Parameter(Mandatory)][string]$Motivo,
    [switch]$IncluirEntra,
    [switch]$DeshabilitarDispositivos,
    [switch]$RetirarGrupos,
    [string]$Registro = ".\baja-$(Get-Date -Format yyyyMMdd-HHmmss).csv"
)

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
$srv = (Get-ADDomain).PDCEmulator
$u   = Get-ADUser -Identity $Cuenta -Server $srv -Properties memberOf, adminCount, description, UserPrincipalName
if ($u.SID.Value.Split('-')[-1] -in '500', '501', '502' -or $u.SamAccountName -like 'krbtgt*') { throw 'Cuenta integrada: no se procesa con este script.' }
if ($u.adminCount -eq 1) { Write-Warning 'La cuenta es o fue privilegiada: revisar tambien boveda PAM, cuentas administrativas asociadas y roles de Entra.' }

function New-ClaveAleatoria {
    $b = New-Object byte[] 48
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($b) } finally { $rng.Dispose() }
    $s = New-Object System.Security.SecureString
    foreach ($c in ([Convert]::ToBase64String($b) + 'aA1!').ToCharArray()) { $s.AppendChar($c) }
    $s.MakeReadOnly()
    $s
}
# Cada paso es independiente: si uno falla, los demas se intentan igual
function Invoke-Paso([string]$Nombre, [string]$Objeto, [scriptblock]$Accion) {
    $r = 'Simulado u omitido'
    if ($PSCmdlet.ShouldProcess($Objeto, $Nombre)) {
        try { $null = & $Accion; $r = 'Correcto' } catch { $r = "Error: $($_.Exception.Message)" }
    }
    [pscustomobject]@{ Fecha = Get-Date -Format s; Cuenta = $Objeto; Paso = $Nombre; Resultado = $r; Motivo = $Motivo }
}

if ($IncluirEntra) {
    Import-Module Microsoft.Graph.Users, Microsoft.Graph.Users.Actions, Microsoft.Graph.Identity.DirectoryManagement
    if (-not (Get-MgContext)) { Connect-MgGraph -NoWelcome -Scopes 'User.ReadWrite.All', 'Directory.AccessAsUser.All' }
}

$pasos = @(
    [pscustomobject]@{ Fecha = Get-Date -Format s; Cuenta = $u.SamAccountName; Paso = 'Estado previo'
        Resultado = "Habilitada=$($u.Enabled); DN=$($u.DistinguishedName); Grupos=$($u.memberOf -join ' | ')"; Motivo = $Motivo }
    Invoke-Paso 'Deshabilitar en AD' $u.SamAccountName { Disable-ADAccount -Identity $u.ObjectGUID -Server $srv -Confirm:$false }
    Invoke-Paso 'Cambiar la contrasena dos veces' $u.SamAccountName {
        1..2 | ForEach-Object { Set-ADAccountPassword -Identity $u.ObjectGUID -Server $srv -Reset -NewPassword (New-ClaveAleatoria) -Confirm:$false }
    }
    if ($IncluirEntra) {
        $m = $null
        try { $m = Get-MgUser -UserId $u.UserPrincipalName -Property Id, UserPrincipalName } catch { Write-Warning "No se encontro en Entra: $($u.UserPrincipalName)" }
        if ($m) {
            Invoke-Paso 'Deshabilitar en Entra ID' $m.UserPrincipalName { Update-MgUser -UserId $m.Id -AccountEnabled:$false -Confirm:$false }
            Invoke-Paso 'Revocar sesiones de Entra ID' $m.UserPrincipalName { Revoke-MgUserSignInSession -UserId $m.Id -Confirm:$false }
            if ($DeshabilitarDispositivos) {
                Invoke-Paso 'Deshabilitar dispositivos registrados' $m.UserPrincipalName {
                    Get-MgUserRegisteredDevice -UserId $m.Id -All | ForEach-Object { Update-MgDevice -DeviceId $_.Id -AccountEnabled:$false -Confirm:$false }
                }
            }
        }
    }
    if ($RetirarGrupos) {
        foreach ($g in $u.memberOf) {
            Invoke-Paso "Retirar del grupo $g" $u.SamAccountName { Remove-ADGroupMember -Identity $g -Members $u.ObjectGUID -Server $srv -Confirm:$false }
        }
    }
)
if (-not $WhatIfPreference) { $pasos | Export-Csv -LiteralPath $Registro -NoTypeInformation -Encoding UTF8 }
$pasos | Where-Object { $_.Paso -ne 'Estado previo' }
if ($pasos | Where-Object { $_.Resultado -like 'Error*' }) { Write-Warning 'Hubo pasos con error: la baja NO esta completa.' }
Write-Warning 'Pendiente fuera de este script: sesiones propias de aplicaciones, cuentas locales, boveda PAM, secretos compartidos y transferencia de datos.'

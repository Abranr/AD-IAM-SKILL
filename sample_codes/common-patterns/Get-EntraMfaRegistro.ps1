<#
.SYNOPSIS
  Registro de MFA por usuario, con enfasis en administradores. Solo lectura.
.DESCRIPTION
  Usa el informe de metodos de autenticacion. No incluye cuentas deshabilitadas.
  Tener un metodo registrado no significa que se exija: eso lo decide acceso condicional.
  SoloTelefono: su unico MFA es SMS o voz. Microsoft los retira desde el 2027-02-01 (administradores
  globales activos y usuarios externos, 2027-07-01) y esa persona tendra que registrar una passkey para entrar.
  Necesita AuditLog.Read.All y el rol Reports Reader, Security Reader o Global Reader.
.EXAMPLE
  .\Get-EntraMfaRegistro.ps1 | Where-Object SoloTelefono | Export-Csv .\retiro-sms.csv -NoTypeInformation -Encoding UTF8
.EXAMPLE
  .\Get-EntraMfaRegistro.ps1 | Where-Object { $_.Administrador -and -not $_.ResistenteSuplantacion }
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Reports
[CmdletBinding()]
param([switch]$SoloAdministradores)

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
if (-not (Get-MgContext)) { Connect-MgGraph -NoWelcome -Scopes 'AuditLog.Read.All' }

# Patrones de metodos resistentes a suplantacion en methodsRegistered (los nombres pueden ampliarse)
$fuertes = 'passKey|fido2|windowsHello|x509Certificate|certificate|platformCredential|macOsSecureEnclave'
$debiles = 'mobilePhone|alternateMobilePhone|officePhone|email|securityQuestion|temporaryAccessPass'
$telefono = 'mobilePhone|alternateMobilePhone|officePhone'

$filas = foreach ($r in Get-MgReportAuthenticationMethodUserRegistrationDetail -All) {
    if ($SoloAdministradores -and -not $r.IsAdmin) { continue }
    $m = @($r.MethodsRegistered)
    $noDebiles = @($m | Where-Object { $_ -and $_ -notmatch $debiles })
    [pscustomobject]@{
        Usuario                = $r.UserPrincipalName
        Tipo                   = $r.UserType
        Administrador          = $r.IsAdmin
        MfaRegistrado          = $r.IsMfaRegistered
        MfaUtilizable          = $r.IsMfaCapable
        ResistenteSuplantacion = [bool]($m -match $fuertes)
        SoloTelefono           = [bool](($m -match $telefono) -and -not $noDebiles)
        SoloTelefonoOCorreo    = [bool]($m.Count -and -not $noDebiles)
        Metodos                = $m -join ';'
        Actualizado            = $r.LastUpdatedDateTime
    }
}
$filas

$tel = @($filas | Where-Object SoloTelefono)
if ($tel) { Write-Warning "$($tel.Count) usuarios solo tienen SMS o voz como MFA: retirada desde el 2027-02-01." }

$adm = @($filas | Where-Object Administrador)
if ($adm) {
    $sin = @($adm | Where-Object { -not $_.ResistenteSuplantacion }).Count
    Write-Warning "$sin de $($adm.Count) administradores sin metodo resistente a suplantacion registrado."
}

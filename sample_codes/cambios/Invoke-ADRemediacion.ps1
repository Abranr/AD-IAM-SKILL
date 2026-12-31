<#
.SYNOPSIS
  Corrige hallazgos aprobados de Get-ADCuentasRiesgo.ps1. HACE CAMBIOS EN AD.
.DESCRIPTION
  Solo procesa filas con la columna Aprobado = SI. Corrige marcas de cuenta y deshabilita cuentas
  inactivas o Invitado. Los demas riesgos se informan como manuales. Guarda un registro que permite
  revertir. Quitar una marca no invalida una contrasena ya expuesta: cambiarla es un paso aparte.
  Quitar 'Contrasena no caduca' puede hacerla caducar de inmediato si es antigua: avisar antes.
.EXAMPLE
  .\Invoke-ADRemediacion.ps1 -Hallazgos .\hallazgos.csv -Registro .\cambios.csv -WhatIf
.EXAMPLE
  .\Invoke-ADRemediacion.ps1 -Revertir .\cambios.csv
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High', DefaultParameterSetName = 'Aplicar')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Aplicar')][string]$Hallazgos,
    [Parameter(ParameterSetName = 'Aplicar')][string]$Registro = ".\cambios-ad-$(Get-Date -Format yyyyMMdd-HHmmss).csv",
    [Parameter(ParameterSetName = 'Aplicar')][ValidateRange(1, 1000)][int]$Maximo = 50,
    [Parameter(ParameterSetName = 'Aplicar')][switch]$IncluirPrivilegiadas,
    [Parameter(Mandatory, ParameterSetName = 'Revertir')][string]$Revertir,
    [string]$Dominio = (Get-ADDomain).DNSRoot
)

$ErrorActionPreference = 'Stop'
$srv = (Get-ADDomain -Identity $Dominio -Server $Dominio).PDCEmulator

# Todas las correcciones ponen el parametro en $false; revertir lo devuelve a $true
$acciones = @(
    @{ Patron = 'Contrasena no requerida';        Parametro = 'PasswordNotRequired' }
    @{ Patron = 'Cifrado reversible';             Parametro = 'AllowReversiblePasswordEncryption' }
    @{ Patron = 'Sin preautenticacion Kerberos';  Parametro = 'DoesNotRequirePreAuth' }
    @{ Patron = 'Solo DES';                       Parametro = 'UseDESKeyOnly' }
    @{ Patron = 'Contrasena no caduca';           Parametro = 'PasswordNeverExpires' }
    @{ Patron = 'Usuario inactivo mas de *';      Parametro = 'Enabled' }
    @{ Patron = 'Equipo inactivo mas de *';       Parametro = 'Enabled' }
    @{ Patron = 'Cuenta Invitado habilitada';     Parametro = 'Enabled' }
)
$bits = @{
    PasswordNotRequired = 32; AllowReversiblePasswordEncryption = 128; DoesNotRequirePreAuth = 4194304
    UseDESKeyOnly = 2097152; PasswordNeverExpires = 65536; Enabled = 2
}

function New-Resultado($Cuenta, $Riesgo, $Resultado) {
    [pscustomobject]@{ Cuenta = $Cuenta; Riesgo = $Riesgo; Resultado = $Resultado }
}
function Test-Condicion($Objeto, [string]$Parametro) {
    # Enabled funciona al reves: el bit 2 significa deshabilitada
    $activo = [bool]([int]$Objeto.userAccountControl -band $bits[$Parametro])
    if ($Parametro -eq 'Enabled') { -not $activo } else { $activo }
}

$props = 'userAccountControl', 'adminCount', 'objectSid', 'objectGUID', 'sAMAccountName', 'primaryGroupID', 'lastLogonTimestamp'

if ($PSCmdlet.ParameterSetName -eq 'Revertir') {
    foreach ($f in Import-Csv -LiteralPath $Revertir) {
        if (-not $bits.ContainsKey($f.Parametro)) { New-Resultado $f.Cuenta $f.Riesgo 'Omitida: parametro no reconocido'; continue }
        try {
            $o = Get-ADObject -Identity $f.ObjectGUID -Server $srv -Properties $props
            if (Test-Condicion $o $f.Parametro) { New-Resultado $f.Cuenta $f.Riesgo 'Sin cambios: ya tiene el valor anterior'; continue }
            if ($PSCmdlet.ShouldProcess($o.sAMAccountName, "Revertir $($f.Parametro) a True")) {
                $p = @{ Identity = $o.DistinguishedName; Server = $srv }
                $p[$f.Parametro] = $true
                Set-ADAccountControl @p
                New-Resultado $f.Cuenta $f.Riesgo 'Revertida'
            }
        } catch { New-Resultado $f.Cuenta $f.Riesgo "Error: $($_.Exception.Message)" }
    }
    return
}

$filas = @(Import-Csv -LiteralPath $Hallazgos)
if (-not $filas) { throw 'El archivo de hallazgos esta vacio.' }
foreach ($c in 'Riesgo', 'Cuenta', 'DN', 'Aprobado') {
    if ($c -notin $filas[0].PSObject.Properties.Name) { throw "Falta la columna $c en $Hallazgos." }
}
$aprobadas = @($filas | Where-Object { "$($_.Aprobado)".Trim() -eq 'SI' })
if (-not $aprobadas) { Write-Warning 'No hay filas con Aprobado = SI. No se hace nada.'; return }
if ($aprobadas.Count -gt $Maximo) { throw "Hay $($aprobadas.Count) filas aprobadas y el maximo es $Maximo. Dividir en lotes o ajustar -Maximo." }

foreach ($f in $aprobadas) {
    $a = $acciones | Where-Object { $f.Riesgo -like $_.Patron } | Select-Object -First 1
    if (-not $a) { New-Resultado $f.Cuenta $f.Riesgo 'Manual: requiere analisis'; continue }
    try {
        $o   = Get-ADObject -Identity $f.DN -Server $srv -Properties $props
        $rid = $o.objectSid.Value.Split('-')[-1]

        $motivo = $null
        if ($rid -in '500', '502' -or $o.sAMAccountName -like 'krbtgt*') { $motivo = 'cuenta integrada critica' }
        elseif ($o.primaryGroupID -in 516, 521)                          { $motivo = 'controlador de dominio' }
        elseif ($o.ObjectClass -notin 'user', 'inetOrgPerson', 'computer') { $motivo = "clase $($o.ObjectClass)" }
        elseif ($o.adminCount -eq 1 -and -not $IncluirPrivilegiadas)     { $motivo = 'privilegiada (usar -IncluirPrivilegiadas)' }
        elseif ($f.Riesgo -like '*inactivo*' -and $o.lastLogonTimestamp -gt (Get-Date).AddDays(-30).ToFileTimeUtc()) { $motivo = 'tuvo actividad reciente' }
        if ($motivo) { New-Resultado $f.Cuenta $f.Riesgo "Omitida: $motivo"; continue }

        if (-not (Test-Condicion $o $a.Parametro)) { New-Resultado $f.Cuenta $f.Riesgo 'Sin cambios: ya estaba corregida'; continue }

        if ($PSCmdlet.ShouldProcess("$($o.sAMAccountName) [$($f.Riesgo)]", "Establecer $($a.Parametro) = False")) {
            $p = @{ Identity = $o.DistinguishedName; Server = $srv }
            $p[$a.Parametro] = $false
            Set-ADAccountControl @p
            [pscustomobject]@{
                Fecha = Get-Date -Format s; Ejecutor = "$env:USERDOMAIN\$env:USERNAME"; Cuenta = $o.sAMAccountName
                ObjectGUID = $o.ObjectGUID; Riesgo = $f.Riesgo; Parametro = $a.Parametro; ValorAnterior = $true; ValorNuevo = $false
            } | Export-Csv -LiteralPath $Registro -Append -NoTypeInformation -Encoding UTF8
            New-Resultado $f.Cuenta $f.Riesgo 'Corregida'
        }
    } catch { New-Resultado $f.Cuenta $f.Riesgo "Error: $($_.Exception.Message)" }
}

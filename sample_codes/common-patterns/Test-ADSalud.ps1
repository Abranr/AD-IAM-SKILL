<#
.SYNOPSIS
  Comprobacion de solo lectura por DC: puertos, recursos compartidos, servicios y replicacion.
.DESCRIPTION
  Complementa a dcdiag y repadmin, no los sustituye. Los servicios se leen por CIM (WinRM).
.EXAMPLE
  .\Test-ADSalud.ps1 | Format-Table -AutoSize
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param([int]$HorasMaximasReplicacion = 24)

$servicios = 'NTDS', 'KDC', 'Netlogon', 'DFSR', 'W32Time', 'ADWS'
$puertos   = 53, 88, 135, 389, 445, 3268, 9389

foreach ($dc in Get-ADDomainController -Filter *) {
    $h = $dc.HostName

    $cerrados = foreach ($p in $puertos) {
        if ($p -eq 3268 -and -not $dc.IsGlobalCatalog) { continue }
        $ok = Test-NetConnection -ComputerName $h -Port $p -InformationLevel Quiet -WarningAction SilentlyContinue
        if (-not $ok) { $p }
    }

    $recursos = foreach ($s in 'SYSVOL', 'NETLOGON') {
        if (-not (Test-Path -Path "\\$h\$s" -ErrorAction SilentlyContinue)) { $s }
    }

    try {
        $filtro   = ($servicios | ForEach-Object { "Name='$_'" }) -join ' OR '
        $svc      = Get-CimInstance -ClassName Win32_Service -Filter $filtro -ComputerName $h -ErrorAction Stop
        $detenido = ($svc | Where-Object State -ne 'Running').Name -join ', '
        $spooler  = (Get-CimInstance -ClassName Win32_Service -Filter "Name='Spooler'" -ComputerName $h -ErrorAction Stop).State
    } catch {
        $detenido = "No consultado: $($_.Exception.Message)"
        $spooler  = 'No consultado'
    }

    try {
        $rep      = @(Get-ADReplicationPartnerMetadata -Target $h -Partition * -ErrorAction Stop)
        $limite   = (Get-Date).AddHours(-$HorasMaximasReplicacion)
        $conError = @($rep | Where-Object { $_.LastReplicationResult -ne 0 -or $_.LastReplicationSuccess -lt $limite })
        $detalle  = ($conError | ForEach-Object { '{0}: {1}' -f $_.Partition, $_.LastReplicationResult }) -join '; '
        $total    = $conError.Count
    } catch {
        $detalle = "No consultado: $($_.Exception.Message)"
        $total   = $null
    }

    [pscustomobject]@{
        DC                  = $h
        Sitio               = $dc.Site
        PuertosCerrados     = $cerrados -join ', '
        RecursosFaltantes   = $recursos -join ', '
        ServiciosDetenidos  = $detenido
        PrintSpooler        = $spooler
        ReplicacionConError = $total
        DetalleReplicacion  = $detalle
    }
}

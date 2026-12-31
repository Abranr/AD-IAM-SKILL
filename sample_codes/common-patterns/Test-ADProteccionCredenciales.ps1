<#
.SYNOPSIS
  Comprueba en equipos Windows las protecciones contra el robo y la retransmision de credenciales.
.DESCRIPTION
  Solo lectura. LSA protegida, Credential Guard, WDigest, credenciales en cache, nivel de LM y NTLM,
  firma SMB, RDP sin exponer credenciales y servicios que facilitan forzar autenticaciones.
  Usa PowerShell Remoting. Sin -Equipo, revisa el equipo local. Requiere administrador local.
.EXAMPLE
  Get-ADDomainController -Filter * | ForEach-Object HostName | .\Test-ADProteccionCredenciales.ps1 | Where-Object Estado -eq 'Revisar'
#>
#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(ValueFromPipeline)][string[]]$Equipo)

begin {
    $lectura = {
        function Get-Valor([string]$Ruta, [string]$Nombre) {
            (Get-ItemProperty -LiteralPath $Ruta -Name $Nombre -ErrorAction SilentlyContinue).$Nombre
        }
        $lsa = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'
        $dg  = Get-CimInstance -ClassName Win32_DeviceGuard -Namespace 'root\Microsoft\Windows\DeviceGuard' -ErrorAction SilentlyContinue
        $svc = @{}
        foreach ($s in Get-CimInstance -ClassName Win32_Service -Filter "Name='Spooler' OR Name='WebClient'" -ErrorAction SilentlyContinue) { $svc[$s.Name] = "$($s.State)/$($s.StartMode)" }
        # Wininit 12: LSASS arranco protegido. Es la prueba; el registro solo dice lo configurado
        $ppl = Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Wininit'; Id = 12 } -MaxEvents 1 -ErrorAction SilentlyContinue
        @{
            EsDC        = (Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue).DomainRole -ge 4
            RunAsPPL    = Get-Valor $lsa 'RunAsPPL'
            PplEvento   = $ppl.TimeCreated
            CGServicios = @($dg.SecurityServicesRunning)
            CGLeido     = [bool]$dg
            WDigest     = Get-Valor 'HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest' 'UseLogonCredential'
            Cache       = Get-Valor 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' 'CachedLogonsCount'
            LmNivel     = Get-Valor $lsa 'LmCompatibilityLevel'
            RdpAdmin    = Get-Valor $lsa 'DisableRestrictedAdmin'
            TokenLocal  = Get-Valor 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' 'LocalAccountTokenFilterPolicy'
            SmbServidor = (Get-SmbServerConfiguration -ErrorAction SilentlyContinue).RequireSecuritySignature
            SmbCliente  = (Get-SmbClientConfiguration -ErrorAction SilentlyContinue).RequireSecuritySignature
            Spooler     = $svc['Spooler']
            WebClient   = $svc['WebClient']
        }
    }
    function Get-Fila([string]$Nombre, [string]$Control, $Valor, [string]$Estado, [string]$Detalle) {
        [pscustomobject]@{ Equipo = $Nombre; Control = $Control; Valor = "$Valor"; Estado = $Estado; Detalle = $Detalle }
    }
    function Get-Estado([bool]$Bien) { if ($Bien) { 'Correcto' } else { 'Revisar' } }
}
process {
    foreach ($e in $(if ($Equipo) { $Equipo } else { '' })) {
        $nombre = if ($e) { $e } else { [Environment]::MachineName }
        try { $r = if ($e) { Invoke-Command -ComputerName $e -ScriptBlock $lectura -ErrorAction Stop } else { & $lectura } }
        catch { Get-Fila $nombre 'Conexion' '' 'NoEvaluado' $_.Exception.Message; continue }

        $protegida = [bool]$r.PplEvento
        $estadoPpl = Get-Estado ($protegida -and $r.RunAsPPL -ne 0)
        $notaPpl   = if ($r.RunAsPPL -in 1, 2 -and -not $protegida) { 'Configurada pero sin evento Wininit 12: falta reiniciar, no la admite o el registro ya roto' } else { 'La confirma el evento Wininit 12. Auditar complementos antes de activarla' }
        Get-Fila $nombre 'LSA protegida (RunAsPPL)' "registro=$($r.RunAsPPL) evento=$($r.PplEvento)" $estadoPpl $notaPpl

        if ($r.EsDC) { Get-Fila $nombre 'Credential Guard' ($r.CGServicios -join ',') 'NoAplica' 'Microsoft no lo recomienda en controladores de dominio' }
        elseif (-not $r.CGLeido) { Get-Fila $nombre 'Credential Guard' '' 'NoEvaluado' 'No se pudo leer Win32_DeviceGuard' }
        else { Get-Fila $nombre 'Credential Guard' ($r.CGServicios -join ',') (Get-Estado ($r.CGServicios -contains 1)) 'El valor 1 indica que se ejecuta. Requiere Enterprise o Education en clientes' }

        Get-Fila $nombre 'WDigest en texto claro' $r.WDigest (Get-Estado ($r.WDigest -ne 1)) 'Con 1, la contrasena queda en memoria. Un cambio reciente a 1 es indicio de ataque'
        if ($r.EsDC) { Get-Fila $nombre 'Inicios de sesion en cache' $r.Cache 'NoAplica' 'Un DC valida contra su propia base' }
        else { Get-Fila $nombre 'Inicios de sesion en cache' $r.Cache $(if ($null -eq $r.Cache) { 'NoEvaluado' } else { Get-Estado ([int]$r.Cache -le 4) }) 'Valor de Windows: 10. Servidores: 0 o 1. Portatiles: dejar alguno o no entran sin red' }
        Get-Fila $nombre 'Nivel LM y NTLM' $r.LmNivel $(if ($null -eq $r.LmNivel) { 'Informativo' } else { Get-Estado ([int]$r.LmNivel -ge 5) }) '5: solo NTLMv2 y rechaza LM y NTLMv1. Vacio: valor del sistema'
        Get-Fila $nombre 'Firma SMB exigida (servidor)' $r.SmbServidor $(if ($null -eq $r.SmbServidor) { 'NoEvaluado' } else { Get-Estado $r.SmbServidor }) 'Impide retransmitir NTLM hacia este equipo por SMB'
        Get-Fila $nombre 'Firma SMB exigida (cliente)' $r.SmbCliente $(if ($null -eq $r.SmbCliente) { 'NoEvaluado' } else { Get-Estado $r.SmbCliente }) 'Rompe el acceso de invitado y dispositivos antiguos'
        Get-Fila $nombre 'RDP sin exponer credenciales' $r.RdpAdmin $(if ($r.RdpAdmin -eq 0 -and $null -ne $r.RdpAdmin) { 'Correcto' } else { 'Informativo' }) '0 admite Restricted Admin y Remote Credential Guard. Restricted Admin acepta el hash: limitar quien es administrador'
        Get-Fila $nombre 'Administradores locales por red' $r.TokenLocal (Get-Estado ($r.TokenLocal -ne 1)) 'Con 1, una cuenta local comun sirve para moverse entre equipos'
        Get-Fila $nombre 'Cola de impresion' $r.Spooler $(if ($r.EsDC) { Get-Estado ($r.Spooler -notmatch 'Running|Auto') } else { 'Informativo' }) 'En un DC permite forzar su autenticacion: deshabilitar'
        Get-Fila $nombre 'WebClient' $r.WebClient (Get-Estado ($r.WebClient -notmatch 'Running')) 'Facilita la retransmision de NTLM por HTTP'
    }
}

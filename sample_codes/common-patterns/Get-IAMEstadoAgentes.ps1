<#
.SYNOPSIS
  Estado y version de los agentes y servicios de identidad en los servidores indicados. Solo lectura.
.DESCRIPTION
  Consulta por CIM (WinRM). Requiere administracion local en cada servidor.
  La version es la del ejecutable del servicio: compararla con el historial de versiones de Learn.
.EXAMPLE
  .\Get-IAMEstadoAgentes.ps1 -Servidor SYNC01, SYNC02, DC01 | Format-Table -AutoSize
#>
#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory, ValueFromPipeline)][string[]]$Servidor)

begin {
    # Se busca por nombre de servicio y, si cambia, por texto en el nombre para mostrar
    $servicios = [ordered]@{
        'Connect Sync'                         = @('ADSync', '*Azure AD Sync*')
        'Agente de aprovisionamiento'          = @('AADConnectProvisioningAgent', '*Connect Provisioning Agent')
        'Agente PTA'                           = @('AzureADConnectAuthenticationAgent', '*Connect Authentication Agent')
        'Actualizador de agentes'              = @('*AgentUpdater*', '*Agent Updater*')
        'ECMA Connector Host'                  = @('*ECMA2Host*', '*ECMA2Host*')
        'Conector de red privada'              = @('WAPCSvc', '*private network connector*')
        'Proxy de proteccion de contrasenas'   = @('AzureADPasswordProtectionProxy', '*Password Protection Proxy*')
        'Agente DC de proteccion de contrasenas' = @('AzureADPasswordProtectionDCAgent', '*Password Protection DC Agent*')
        'Sensor de Defender for Identity'      = @('AATPSensor', '*Threat Protection Sensor')
        'AD FS'                                = @('adfssrv', 'Active Directory Federation Services')
        'Entidad de certificacion'             = @('CertSvc', 'Active Directory Certificate Services')
        'AD DS'                                = @('NTDS', 'Active Directory Domain Services')
    }
}
process {
    foreach ($s in $Servidor) {
        try {
            $cim = New-CimSession -ComputerName $s -ErrorAction Stop
            $todos = Get-CimInstance -CimSession $cim -ClassName Win32_Service -ErrorAction Stop
        } catch {
            [pscustomobject]@{ Servidor = $s; Componente = '(sin conexion)'; Servicio = $null; Estado = $_.Exception.Message; Inicio = $null; Cuenta = $null; Version = $null; Alerta = $true }
            if ($cim) { Remove-CimSession $cim; $cim = $null }
            continue
        }
        $hallados = 0
        foreach ($k in $servicios.Keys) {
            foreach ($svc in $todos | Where-Object { $_.Name -like $servicios[$k][0] -or $_.DisplayName -like $servicios[$k][1] }) {
                $hallados++
                $version = $null
                if ($svc.PathName -match '^\s*"?([^"]+?\.exe)') {
                    $ruta = $Matches[1].Replace('\', '\\').Replace("'", "\'")
                    $version = (Get-CimInstance -CimSession $cim -ClassName CIM_DataFile -Filter "Name='$ruta'" -ErrorAction SilentlyContinue).Version
                }
                [pscustomobject]@{
                    Servidor = $s; Componente = $k; Servicio = $svc.Name; Estado = $svc.State; Inicio = $svc.StartMode
                    Cuenta = $svc.StartName; Version = $version; Alerta = ($svc.StartMode -eq 'Auto' -and $svc.State -ne 'Running')
                }
            }
        }
        if (-not $hallados) { Write-Warning "$s no tiene componentes de identidad reconocidos." }
        Remove-CimSession $cim; $cim = $null
    }
}

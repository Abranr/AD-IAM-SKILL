<#
.SYNOPSIS
  Eventos de seguridad relevantes de todos los DC. Solo lectura.
.DESCRIPTION
  Requiere lectura del registro Security (Event Log Readers o equivalente). La ausencia de
  resultados no prueba que no ocurriera nada: depende de la auditoria activa y de la retencion.
  4662 es muy ruidoso: con MaxEventosPorConsulta bajo solo se revisan los mas recientes.
.EXAMPLE
  .\Get-ADEventosCriticos.ps1 -Horas 24 | Export-Csv .\eventos.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [ValidateRange(1, 720)][int]$Horas = 24,
    [int]$MaxEventosPorConsulta = 2000
)

$eventos = @{
    1102 = 'Registro de seguridad borrado';        4719 = 'Politica de auditoria modificada'
    4765 = 'sIDHistory agregado';                  4766 = 'Intento fallido de sIDHistory'
    4794 = 'Intento de cambio de contrasena DSRM'; 4706 = 'Confianza creada'
    4716 = 'Confianza modificada';                 4713 = 'Politica Kerberos modificada'
    4739 = 'Politica de dominio modificada';       4728 = 'Alta en grupo global'
    4732 = 'Alta en grupo local';                  4756 = 'Alta en grupo universal'
    4720 = 'Usuario creado';                       4724 = 'Restablecimiento de contrasena'
}
$inicio = (Get-Date).AddHours(-$Horas)
$ids    = @($eventos.Keys)
$dcs    = @(Get-ADDomainController -Filter *)
$cuentasDC = $dcs | ForEach-Object { "$($_.Name)$" }
$replica   = '1131f6aa-9c07-11d1-f79f-00c04fc2dcd2|1131f6ad-9c07-11d1-f79f-00c04fc2dcd2'

function Read-Evento($DC, $Id) {
    try {
        Get-WinEvent -ComputerName $DC -FilterHashtable @{ LogName = 'Security'; Id = $Id; StartTime = $inicio } -MaxEvents $MaxEventosPorConsulta -ErrorAction Stop
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { Write-Warning "$DC : $($_.Exception.Message)" }
    }
}
function Get-Datos($Evento) {
    $h = @{}
    $x = ([xml]$Evento.ToXml()).Event
    if ($x.EventData) { $x.EventData.Data | Where-Object { $_.Name } | ForEach-Object { $h[$_.Name] = $_.'#text' } }
    $h
}

foreach ($dc in $dcs) {
    # Get-WinEvent admite un maximo de 23 Id por consulta
    foreach ($e in Read-Evento $dc.HostName $ids) {
        $d = Get-Datos $e
        [pscustomobject]@{
            Fecha = $e.TimeCreated; DC = $dc.HostName; Evento = $e.Id; Descripcion = $eventos[[int]$e.Id]
            Autor = $d.SubjectUserName; Objeto = $d.TargetUserName; Detalle = $d.MemberName
        }
    }
    # Replicacion solicitada por una cuenta que no es DC (posible DCSync)
    foreach ($e in Read-Evento $dc.HostName 4662) {
        $d = Get-Datos $e
        if ($d.Properties -match $replica -and $d.SubjectUserName -notin $cuentasDC) {
            [pscustomobject]@{
                Fecha = $e.TimeCreated; DC = $dc.HostName; Evento = 4662; Descripcion = 'Replicacion desde cuenta que no es DC'
                Autor = $d.SubjectUserName; Objeto = $d.ObjectName; Detalle = 'Legitimo si es la cuenta conectora de Entra Connect'
            }
        }
    }
}

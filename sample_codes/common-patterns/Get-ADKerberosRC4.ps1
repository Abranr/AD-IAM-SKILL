<#
.SYNOPSIS
  Dependencias de RC4 en Kerberos: configuracion de cuentas y eventos de los DC. Solo lectura.
.DESCRIPTION
  Requiere permiso para leer los registros System y Security de los DC. El evento 4769 necesita
  la subcategoria Kerberos Service Ticket Operations. No lee claves: una cuenta con SPN cuya
  contrasena es muy antigua es candidata a no tener claves AES.
.EXAMPLE
  .\Get-ADKerberosRC4.ps1 -Dias 7 | Export-Csv .\rc4.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [ValidateRange(1, 90)][int]$Dias = 7,
    [int]$MaxEventosPorDC = 5000,
    [switch]$SoloConfiguracion
)

# 1) Cuentas con SPN y su configuracion de cifrado
Get-ADObject -LDAPFilter '(&(|(objectCategory=person)(objectCategory=computer)(objectClass=msDS-GroupManagedServiceAccount))(servicePrincipalName=*)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))' `
    -Properties sAMAccountName, 'msDS-SupportedEncryptionTypes', pwdLastSet | ForEach-Object {
    $v = [int]($_.'msDS-SupportedEncryptionTypes' | Select-Object -First 1)
    $estado = if ($v -eq 0) { 'Predeterminado del KDC' }
              elseif (($v -band 0x4) -and -not ($v -band 0x18)) { 'RC4 sin AES en el ticket' }
              elseif ($v -band 0x4) { 'AES con RC4 permitido' }
              elseif ($v -band 0x18) { 'Solo AES' }
              else { 'Solo DES u otro' }
    if ($estado -eq 'Solo AES') { return }
    if ($estado -eq 'Predeterminado del KDC' -and $_.ObjectClass -eq 'computer') { return }
    [pscustomobject]@{
        Origen  = 'Configuracion'
        DC      = ''
        Fecha   = if ($_.pwdLastSet -gt 0) { [datetime]::FromFileTime($_.pwdLastSet) }
        Evento  = ''
        Cuenta  = $_.sAMAccountName
        Cliente = ''
        Detalle = '{0} (0x{1:X}); Fecha = ultimo cambio de contrasena' -f $estado, $v
    }
}
if ($SoloConfiguracion) { return }

# 2) Eventos por DC
$ms    = [int64]$Dias * 86400000
$xpath = "*[System[(EventID=4769) and TimeCreated[timediff(@SystemTime) <= $ms]] and EventData[Data[@Name='TicketEncryptionType']='0x17']]"

foreach ($dc in (Get-ADDomainController -Filter *).HostName) {
    try {
        Get-WinEvent -ComputerName $dc -FilterHashtable @{ LogName = 'System'; Id = 201..209; StartTime = (Get-Date).AddDays(-$Dias) } -MaxEvents $MaxEventosPorDC -ErrorAction Stop |
            Where-Object ProviderName -Match 'kdc|Key-Distribution' | ForEach-Object {
                [pscustomobject]@{
                    Origen = 'KDCSVC'; DC = $dc; Fecha = $_.TimeCreated; Evento = $_.Id
                    Cuenta = ''; Cliente = ''; Detalle = ($_.Message -replace '\s+', ' ')
                }
            }
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { Write-Warning "$dc System: $($_.Exception.Message)" }
    }
    try {
        Get-WinEvent -ComputerName $dc -LogName Security -FilterXPath $xpath -MaxEvents $MaxEventosPorDC -ErrorAction Stop | ForEach-Object {
            $d = @{}
            ([xml]$_.ToXml()).Event.EventData.Data | ForEach-Object { $d[$_.Name] = $_.'#text' }
            [pscustomobject]@{
                Origen = 'Ticket RC4'; DC = $dc; Fecha = $_.TimeCreated; Evento = 4769
                Cuenta = $d.ServiceName; Cliente = $d.IpAddress; Detalle = "Solicitado por $($d.TargetUserName)"
            }
        }
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { Write-Warning "$dc Security: $($_.Exception.Message)" }
    }
}

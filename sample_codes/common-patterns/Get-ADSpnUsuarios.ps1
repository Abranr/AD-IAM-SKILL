<#
.SYNOPSIS
  Cuentas de usuario con SPN: que servidor atienden, si sigue existiendo y que riesgo suman. Solo lectura.
.DESCRIPTION
  Cualquier usuario del dominio puede pedir un ticket para un SPN e intentar averiguar la contrasena sin
  conexion. Una cuenta cuyo SPN apunta a un servidor que ya no existe es candidata a retirarse.
  Un servidor "NoEncontrado" no prueba que la cuenta sobre: puede ser un alias, un cluster o un equipo de
  otro bosque. Antes de quitar nada, revise los eventos 4769 de la cuenta en todos los DC.
  Solo consulta AD y DNS: no se conecta a los servidores.
.PARAMETER DiasContrasena
  Antiguedad de contrasena que se considera excesiva.
.EXAMPLE
  .\Get-ADSpnUsuarios.ps1 | Where-Object Severidad -in 'Critica','Alta' | Export-Csv .\spn.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [string]$Dominio = (Get-ADDomain).DNSRoot,
    [ValidateRange(30, 3650)][int]$DiasContrasena = 365
)

$ErrorActionPreference = 'Stop'
$srv = (Get-ADDomain -Identity $Dominio -Server $Dominio).PDCEmulator
$hoy = Get-Date

# Equipos del dominio, por nombre corto y por FQDN
$equipos = @{}
foreach ($e in Get-ADComputer -LDAPFilter '(objectClass=computer)' -Server $srv -Properties dNSHostName, Enabled) {
    $equipos[$e.Name] = $e
    if ($e.dNSHostName) { $equipos[$e.dNSHostName] = $e }
}

$cacheDns = @{}
function Get-EstadoServidor([string]$Nombre) {
    if ($equipos.ContainsKey($Nombre)) {
        if ($equipos[$Nombre].Enabled) { return 'EnAD' } else { return 'Deshabilitado' }
    }
    if (-not $cacheDns.ContainsKey($Nombre)) {
        try { $cacheDns[$Nombre] = [bool][System.Net.Dns]::GetHostAddresses($Nombre) } catch { $cacheDns[$Nombre] = $false }
    }
    if ($cacheDns[$Nombre]) { 'SoloDNS' } else { 'NoEncontrado' }
}

# krbtgt tiene SPN por diseno. gMSA y dMSA son de otra clase y no entran en este filtro
$filtro = '(&(objectCategory=person)(objectClass=user)(servicePrincipalName=*)(!(sAMAccountName=krbtgt*)))'
$props = 'servicePrincipalName', 'PasswordLastSet', 'lastLogonTimestamp', 'adminCount', 'msDS-SupportedEncryptionTypes', 'Enabled'
foreach ($u in Get-ADUser -LDAPFilter $filtro -Server $srv -Properties $props) {
    # Forma del SPN: servicio/servidor[:puerto o instancia][/nombre]
    $servidores = @($u.servicePrincipalName | ForEach-Object { (($_ -split '/')[1] -split ':')[0] } | Where-Object { $_ } | Sort-Object -Unique)
    $estado = @($servidores | ForEach-Object { [pscustomobject]@{ Nombre = $_; Estado = (Get-EstadoServidor $_) } })
    $muertos = @($estado | Where-Object { $_.Estado -in 'NoEncontrado', 'Deshabilitado' })

    $dias = if ($u.PasswordLastSet) { [int]($hoy - $u.PasswordLastSet).TotalDays } else { $null }
    $cif  = $u.'msDS-SupportedEncryptionTypes'
    $motivos = @()
    if ($u.adminCount -eq 1)                               { $motivos += 'Cuenta privilegiada con SPN' }
    if ($null -eq $dias -or $dias -gt $DiasContrasena)     { $motivos += "Contrasena con $dias dias" }
    if ($estado.Count -and $muertos.Count -eq $estado.Count) { $motivos += 'Ningun servidor de sus SPN esta localizable' }
    if ($cif -and -not ($cif -band 24))                    { $motivos += 'Cifrado sin AES' }

    $sev = if (-not $u.Enabled) { 'Informativa' }
           elseif ($u.adminCount -eq 1) { 'Critica' }
           elseif ($motivos.Count -ge 2) { 'Alta' }
           elseif ($motivos.Count) { 'Media' } else { 'Baja' }

    [pscustomobject]@{
        Severidad      = $sev
        Cuenta         = $u.SamAccountName
        Habilitada     = $u.Enabled
        DiasContrasena = $dias
        UltimoInicio   = if ($u.lastLogonTimestamp) { [datetime]::FromFileTime($u.lastLogonTimestamp) }
        Servidores     = ($estado | ForEach-Object { "$($_.Nombre)=$($_.Estado)" }) -join '; '
        SPN            = @($u.servicePrincipalName) -join '; '
        Motivos        = $motivos -join '. '
    }
}

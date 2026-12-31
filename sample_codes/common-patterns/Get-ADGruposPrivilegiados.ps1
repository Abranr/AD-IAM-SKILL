<#
.SYNOPSIS
  Miembros recursivos de los grupos privilegiados, localizados por SID (independiente del idioma).
.DESCRIPTION
  Solo lectura. Expande grupos anidados de cualquier dominio del bosque e incluye a quienes
  pertenecen por grupo primario, que no figuran en el atributo member.
.EXAMPLE
  .\Get-ADGruposPrivilegiados.ps1 | Export-Csv .\privilegiados.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param([string]$Dominio = (Get-ADDomain).DNSRoot)

$ErrorActionPreference = 'Stop'
$dom  = Get-ADDomain -Identity $Dominio -Server $Dominio
$raiz = (Get-ADForest -Identity $dom.Forest).RootDomain
$sidD = $dom.DomainSID.Value
$sidR = (Get-ADDomain -Identity $raiz -Server $raiz).DomainSID.Value

$grupos = @(
    @{ Sid = "$sidD-512"; Srv = $Dominio }, @{ Sid = "$sidD-520"; Srv = $Dominio },
    @{ Sid = "$sidD-526"; Srv = $Dominio }, @{ Sid = "$sidD-517"; Srv = $Dominio },
    @{ Sid = "$sidR-518"; Srv = $raiz },    @{ Sid = "$sidR-519"; Srv = $raiz },
    @{ Sid = "$sidR-527"; Srv = $raiz }
)
foreach ($rid in 544, 548, 549, 550, 551, 552) { $grupos += @{ Sid = "S-1-5-32-$rid"; Srv = $Dominio } }
$dns = Get-ADGroup -LDAPFilter '(sAMAccountName=DnsAdmins)' -Server $Dominio
if ($dns) { $grupos += @{ Sid = $dns.SID.Value; Srv = $Dominio } }

$props = 'objectSid', 'sAMAccountName', 'userAccountControl', 'pwdLastSet', 'lastLogonTimestamp', 'servicePrincipalName', 'member'

function Get-DominioDeDN([string]$DN) {
    ($DN -split '(?<!\\),' | Where-Object { $_ -like 'DC=*' } | ForEach-Object { $_.Substring(3) }) -join '.'
}
function ConvertFrom-FileTimeAD($Valor) {
    if ($Valor -and $Valor -gt 0) { [datetime]::FromFileTime($Valor) }
}
function Expand-Grupo([string]$DN, [string]$Ruta, [hashtable]$Vistos) {
    if ($Vistos.ContainsKey($DN)) { return }
    $Vistos[$DN] = $true
    $srv = Get-DominioDeDN $DN
    $g   = Get-ADObject -Identity $DN -Server $srv -Properties $props

    $miembros = @($g.member)
    if ($g.objectSid.Value -notlike 'S-1-5-32-*') {
        $rid = $g.objectSid.Value.Split('-')[-1]
        $miembros += @(Get-ADObject -LDAPFilter "(primaryGroupID=$rid)" -Server $srv | ForEach-Object DistinguishedName)
    }
    foreach ($m in $miembros | Where-Object { $_ } | Select-Object -Unique) {
        try { $o = Get-ADObject -Identity $m -Server (Get-DominioDeDN $m) -Properties $props }
        catch { Write-Warning "No se pudo leer $m : $($_.Exception.Message)"; continue }
        if ($o.ObjectClass -eq 'group') {
            Expand-Grupo -DN $m -Ruta "$Ruta > $($o.sAMAccountName)" -Vistos $Vistos
        } else {
            [pscustomobject]@{ Objeto = $o; Ruta = $Ruta }
        }
    }
}

foreach ($e in $grupos) {
    try { $grupo = Get-ADGroup -Identity $e.Sid -Server $e.Srv }
    catch { Write-Warning "Grupo $($e.Sid) no encontrado en $($e.Srv)"; continue }

    foreach ($r in Expand-Grupo -DN $grupo.DistinguishedName -Ruta $grupo.SamAccountName -Vistos @{}) {
        $o = $r.Objeto
        [pscustomobject]@{
            Grupo             = $grupo.SamAccountName
            GrupoSID          = $e.Sid
            Cuenta            = if ($o.sAMAccountName) { $o.sAMAccountName } else { $o.Name }
            Clase             = $o.ObjectClass
            Habilitada        = if ($o.sAMAccountName) { -not ($o.userAccountControl -band 2) } else { $null }
            TieneSPN          = [bool]$o.servicePrincipalName
            NoDelegable       = [bool]([int]($o.userAccountControl | Select-Object -First 1) -band 1048576)
            ContrasenaCambio  = ConvertFrom-FileTimeAD $o.pwdLastSet
            UltimoInicioAprox = ConvertFrom-FileTimeAD $o.lastLogonTimestamp
            Ruta              = $r.Ruta
            DN                = $o.DistinguishedName
        }
    }
}

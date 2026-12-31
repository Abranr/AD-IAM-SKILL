<#
.SYNOPSIS
  Compara la version de cada GPO en AD (GPC) y en SYSVOL (GPT) en todos los DC.
.DESCRIPTION
  Solo lectura. Lee versionNumber de AD y GPT.ini de cada DC por su nombre, sin pasar por la referencia DFS.
  Una coincidencia de versiones no demuestra que el contenido o los permisos sean correctos.
.EXAMPLE
  .\Compare-GPOVersiones.ps1 -SoloDiferencias | Format-Table -AutoSize
.EXAMPLE
  .\Compare-GPOVersiones.ps1 -GpoId 31B2F340-016D-11D2-945F-00C04FB984F9
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [string]$Dominio = (Get-ADDomain).DNSRoot,
    [string[]]$Controlador,
    [guid]$GpoId,
    [switch]$SoloDiferencias
)

$ErrorActionPreference = 'Stop'
$dom = Get-ADDomain -Identity $Dominio -Server $Dominio
if (-not $Controlador) {
    $Controlador = @(Get-ADDomainController -Filter * -Server $Dominio | ForEach-Object HostName)
}
$base   = "CN=Policies,CN=System,$($dom.DistinguishedName)"
$filtro = '(objectClass=groupPolicyContainer)'
if ($PSBoundParameters.ContainsKey('GpoId')) {
    $filtro = "(&(objectClass=groupPolicyContainer)(cn=$($GpoId.ToString('B'))))"
}

$nombres   = @{}
$consultados = @()
$filas = foreach ($dc in $Controlador) {
    try {
        $gpcs = @(Get-ADObject -LDAPFilter $filtro -SearchBase $base -Server $dc -Properties displayName, versionNumber)
    } catch {
        Write-Warning "Sin respuesta LDAP de ${dc}: $($_.Exception.Message)"
        continue
    }
    $consultados += $dc
    foreach ($gpc in $gpcs) {
        $nombres[$gpc.Name] = $gpc.displayName
        $ruta   = "\\$dc\SYSVOL\$($dom.DNSRoot)\Policies\$($gpc.Name)\GPT.ini"
        $verGpt = $null
        $lectura = 'OK'
        try {
            $linea = Get-Content -LiteralPath $ruta | Where-Object { $_ -match '^\s*Version\s*=\s*\d+' } | Select-Object -First 1
            if ($linea) { $verGpt = [long]($linea -replace '\D', '') } else { $lectura = 'GPT.ini sin version' }
        } catch [System.Management.Automation.ItemNotFoundException] {
            $lectura = 'GPT ausente o SYSVOL inaccesible'
        } catch {
            $lectura = "GPT ilegible: $($_.Exception.Message)"
        }
        [pscustomobject]@{ Id = $gpc.Name; DC = $dc; Ad = [long]$gpc.versionNumber; Gpt = $verGpt; Lectura = $lectura }
    }
}

foreach ($grupo in $filas | Group-Object Id) {
    $versiones = @($grupo.Group | ForEach-Object { $_.Ad; if ($null -ne $_.Gpt) { $_.Gpt } } | Sort-Object -Unique)
    $presentes = @($grupo.Group | ForEach-Object DC)

    foreach ($f in $grupo.Group) {
        $estado = if ($f.Lectura -ne 'OK')      { $f.Lectura }
                  elseif ($f.Ad -ne $f.Gpt)     { 'AD y SYSVOL distintos' }
                  elseif ($versiones.Count -gt 1) { 'Difiere de otro DC' }
                  else                          { 'OK' }
        if ($SoloDiferencias -and $estado -eq 'OK') { continue }
        [pscustomobject]@{
            GPO           = $nombres[$f.Id]
            Id            = $f.Id
            DC            = $f.DC
            Estado        = $estado
            UsuarioAD     = $f.Ad -shr 16
            UsuarioSysvol = if ($null -ne $f.Gpt) { $f.Gpt -shr 16 }
            EquipoAD      = $f.Ad -band 0xFFFF
            EquipoSysvol  = if ($null -ne $f.Gpt) { $f.Gpt -band 0xFFFF }
        }
    }
    foreach ($dc in $consultados | Where-Object { $_ -notin $presentes }) {
        [pscustomobject]@{
            GPO = $nombres[$grupo.Name]; Id = $grupo.Name; DC = $dc; Estado = 'GPC ausente en este DC'
            UsuarioAD = $null; UsuarioSysvol = $null; EquipoAD = $null; EquipoSysvol = $null
        }
    }
}

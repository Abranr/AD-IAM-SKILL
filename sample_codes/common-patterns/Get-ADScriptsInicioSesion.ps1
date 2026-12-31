<#
.SYNOPSIS
  Revisa los scripts de inicio de sesion en NETLOGON y SYSVOL. Solo lectura.
.DESCRIPTION
  Busca archivos modificables por grupos amplios, posibles credenciales en texto claro, rutas UNC a
  servidores que no pertenecen al dominio y usuarios cuyo scriptPath apunta a un archivo inexistente.
  Nunca muestra la credencial: solo archivo y numero de linea. No abre las rutas UNC que encuentra,
  para no enviar autenticacion a servidores desconocidos.
.EXAMPLE
  .\Get-ADScriptsInicioSesion.ps1 | Sort-Object Severidad | Format-Table -AutoSize -Wrap
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param([string]$Dominio = (Get-ADDomain).DNSRoot)

$ErrorActionPreference = 'Stop'
$dom      = Get-ADDomain -Identity $Dominio -Server $Dominio
$sid      = $dom.DomainSID.Value
$netlogon = "\\$($dom.DNSRoot)\NETLOGON"
$sysvol   = "\\$($dom.DNSRoot)\SYSVOL\$($dom.DNSRoot)"
$amplios  = 'S-1-1-0', 'S-1-5-7', 'S-1-5-11', 'S-1-5-32-545', "$sid-513", "$sid-514", "$sid-515"
# WriteData, AppendData, DeleteSubdirectoriesAndFiles, Delete, ChangePermissions, TakeOwnership, GENERIC_ALL, GENERIC_WRITE
$escritura = 0x2 -bor 0x4 -bor 0x40 -bor 0x10000 -bor 0x40000 -bor 0x80000 -bor 0x10000000 -bor 0x40000000
$soloHerencia = [int][System.Security.AccessControl.PropagationFlags]::InheritOnly
$patron = '(?i)(/user:\S+\s+\S+|\bnet\s+use\b.*\s/u(ser)?:|(password|passwd|pwd|contrase\S*|clave)\s*[:=]\s*\S+|ConvertTo-SecureString\s+.*-AsPlainText|\bpsexec\b.*\s-p\s+\S+)'

function New-Hallazgo([string]$Tipo, [string]$Severidad, [string]$Ruta, [string]$Detalle) {
    [pscustomobject]@{ Tipo = $Tipo; Severidad = $Severidad; Ruta = $Ruta; Detalle = $Detalle }
}
function Test-Escritura([string]$Ruta) {
    $reglas = (Get-Acl -LiteralPath $Ruta).GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])
    foreach ($r in $reglas) {
        if ($r.AccessControlType -ne 'Allow' -or $r.IdentityReference.Value -notin $amplios) { continue }
        if ([int]$r.PropagationFlags -band $soloHerencia) { continue }
        if ([int]$r.FileSystemRights -band $escritura) { New-Hallazgo 'Modificable por un grupo amplio' 'Alta' $Ruta "$($r.IdentityReference.Value): $($r.FileSystemRights)" }
    }
}

function Test-RutaScript([string]$Ruta) {
    # Windows completa la extension si falta
    foreach ($x in '', '.bat', '.cmd', '.exe') { if (Test-Path -LiteralPath "$Ruta$x") { return $true } }
    $false
}

$fallos = $null
$elementos = @(Get-ChildItem -LiteralPath $netlogon, "$sysvol\Policies" -Recurse -Force -ErrorAction SilentlyContinue -ErrorVariable fallos)
foreach ($f in $fallos) { New-Hallazgo 'No se pudo leer' 'Informativa' "$($f.TargetObject)" $f.Exception.Message }

Test-Escritura $netlogon
foreach ($d in $elementos | Where-Object PSIsContainer) { Test-Escritura $d.FullName }

$externos = @{}
foreach ($a in $elementos | Where-Object { -not $_.PSIsContainer -and $_.Extension -match '^\.(bat|cmd|vbs|vbe|js|ps1|psm1|kix|wsf|ini|exe|msi)$' }) {
    Test-Escritura $a.FullName
    if ($a.Extension -match '^\.(exe|msi)$' -or $a.Length -gt 5MB) { continue }
    $n = 0
    foreach ($linea in Get-Content -LiteralPath $a.FullName) {
        $n++
        if ($linea -match $patron) { New-Hallazgo 'Posible credencial en texto claro' 'Alta' $a.FullName "Linea $n. Validar, retirar y rotar la credencial" }
        foreach ($m in [regex]::Matches($linea, '\\\\([A-Za-z0-9._-]+)\\')) {
            $servidor = $m.Groups[1].Value
            if (-not $externos.ContainsKey($servidor)) { $externos[$servidor] = $a.FullName }
        }
    }
}

# Servidores citados que no corresponden a una cuenta de equipo del dominio (puede ser un alias o DFS)
foreach ($s in $externos.Keys) {
    if ($s -in $dom.DNSRoot, $dom.NetBIOSName, '.') { continue }
    $corto = if ($s -match '^\d+(\.\d+){3}$') { $null } else { ($s -split '\.')[0] }
    $equipo = if ($corto) { Get-ADComputer -LDAPFilter "(|(sAMAccountName=$corto`$)(dNSHostName=$s))" -Server $dom.PDCEmulator }
    if (-not $equipo) { New-Hallazgo 'Servidor citado sin cuenta en el dominio' 'Media' $externos[$s] "$s. Confirmar si es alias, DFS u otro dominio; un nombre libre se puede suplantar" }
}

# scriptPath que apunta a un archivo inexistente
Get-ADUser -LDAPFilter '(scriptPath=*)' -Server $dom.PDCEmulator -Properties scriptPath | Group-Object scriptPath | ForEach-Object {
    if ($_.Name -like '\\*') { New-Hallazgo 'scriptPath con ruta UNC' 'Media' $_.Name "$($_.Count) usuarios" }
    elseif (-not (Test-RutaScript "$netlogon\$($_.Name)")) { New-Hallazgo 'scriptPath inexistente' 'Baja' $_.Name "$($_.Count) usuarios" }
}

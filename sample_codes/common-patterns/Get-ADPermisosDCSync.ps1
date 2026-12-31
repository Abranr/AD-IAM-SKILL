<#
.SYNOPSIS
  Identidades que pueden replicar secretos (DCSync) o tomar control de la raiz del dominio.
.DESCRIPTION
  Solo lectura del DACL. Esperado=False exige revision. La cuenta conectora de Entra Connect
  con sincronizacion de hash de contrasenas aparece aqui de forma legitima.
.EXAMPLE
  .\Get-ADPermisosDCSync.ps1 | Where-Object { -not $_.Esperado } | Format-Table -AutoSize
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

$derechos = @{
    '1131f6aa-9c07-11d1-f79f-00c04fc2dcd2' = 'Get-Changes'
    '1131f6ad-9c07-11d1-f79f-00c04fc2dcd2' = 'Get-Changes-All'
    '89e95b76-444d-4c62-991a-0facbeda640c' = 'Get-Changes-In-Filtered-Set'
    '00000000-0000-0000-0000-000000000000' = 'Todos los derechos extendidos'
}
# ActiveDirectoryRights como enteros: evita conversiones ambiguas de texto a enumeracion
$GenericAll = 0xF01FF; $ExtendedRight = 0x100; $WriteDacl = 0x40000; $WriteOwner = 0x80000
$InheritOnly = 2

$esperados = 'S-1-5-18', 'S-1-5-9', 'S-1-5-32-544', "$sidD-512", "$sidD-516", "$sidR-498", "$sidR-519"

$sd     = (Get-ADObject -Identity $dom.DistinguishedName -Server $Dominio -Properties nTSecurityDescriptor).nTSecurityDescriptor
$reglas = $sd.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])

$hallazgos = foreach ($a in $reglas) {
    if ($a.AccessControlType -ne 'Allow') { continue }
    # Solo entradas que se aplican a la propia raiz
    if ([int]$a.PropagationFlags -band $InheritOnly) { continue }

    $r = [int]$a.ActiveDirectoryRights
    $permiso = @(
        if (($r -band $GenericAll) -eq $GenericAll) { 'GenericAll' }
        else {
            if (($r -band $ExtendedRight) -and $derechos.ContainsKey("$($a.ObjectType)")) { $derechos["$($a.ObjectType)"] }
            if ($r -band $WriteDacl)  { 'WriteDacl' }
            if ($r -band $WriteOwner) { 'WriteOwner' }
        }
    )
    foreach ($p in $permiso) { [pscustomobject]@{ Sid = $a.IdentityReference.Value; Permiso = $p } }
}

$hallazgos | Group-Object Sid | ForEach-Object {
    $s = $_.Name
    $p = $_.Group.Permiso | Sort-Object -Unique
    $nombre = try { ([System.Security.Principal.SecurityIdentifier]$s).Translate([System.Security.Principal.NTAccount]).Value } catch { '(no resuelto)' }
    $control = [bool]($p | Where-Object { $_ -in 'GenericAll', 'Todos los derechos extendidos', 'WriteDacl', 'WriteOwner' })
    [pscustomobject]@{
        Identidad     = $nombre
        SID           = $s
        Permisos      = $p -join ', '
        PermiteDCSync = $control -or (($p -contains 'Get-Changes') -and ($p -contains 'Get-Changes-All'))
        Esperado      = $s -in $esperados
    }
} | Sort-Object Esperado, Identidad

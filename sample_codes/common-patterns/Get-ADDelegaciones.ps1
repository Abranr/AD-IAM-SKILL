<#
.SYNOPSIS
  Permisos de escritura delegados de forma explicita en la raiz, AdminSDHolder y las OU.
.DESCRIPTION
  Solo lectura. Omite entradas heredadas e identidades administrativas predeterminadas.
  Una delegacion no es un error por si misma: hay que contrastarla con la tarea que justifica.
  La cuenta conectora de Entra Connect con hash de contrasenas necesita los derechos de replicacion.
.PARAMETER Todos
  Incluye tambien Account Operators, Print Operators y otras entradas predeterminadas.
.EXAMPLE
  .\Get-ADDelegaciones.ps1 | Where-Object Severidad -eq 'Alta' | Format-Table -AutoSize
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param([string]$Dominio = (Get-ADDomain).DNSRoot, [switch]$Todos)

$ErrorActionPreference = 'Stop'
$dom  = Get-ADDomain -Identity $Dominio -Server $Dominio
$dse  = Get-ADRootDSE -Server $Dominio
$raiz = (Get-ADForest -Identity $dom.Forest).RootDomain
$sidD = $dom.DomainSID.Value
$sidR = (Get-ADDomain -Identity $raiz -Server $raiz).DomainSID.Value

$ignorar = @('S-1-5-18', 'S-1-5-9', 'S-1-5-10', 'S-1-3-0', 'S-1-5-32-544', "$sidD-512", "$sidD-516", "$sidR-498", "$sidR-519", "$sidR-518")
if (-not $Todos) { $ignorar += 'S-1-5-32-548', 'S-1-5-32-550', "$sidD-517", "$sidD-526", "$sidR-527", 'S-1-5-32-557', 'S-1-5-32-560', 'S-1-5-32-561' }
$amplios = @('S-1-1-0', 'S-1-5-7', 'S-1-5-11', 'S-1-5-32-545', 'S-1-5-32-546', 'S-1-5-32-554', "$sidD-513", "$sidD-514", "$sidD-515")

# Derechos extendidos que Windows concede por defecto a usuarios autenticados en la raiz
$porDefecto = @('280f369c-67c7-438e-ae98-1d46f3c6f541', 'ccc2dc7d-a6ad-4a7a-8846-c04e3cc53501', '05c74c5e-4deb-43b4-bd9f-86664c2a7fd5')
$vacio = [guid]::Empty.ToString()

# Derechos y atributos que bastan para tomar una cuenta o el dominio
$replicaTodo = '1131f6ad-9c07-11d1-f79f-00c04fc2dcd2', '89e95b76-444d-4c62-991a-0facbeda640c'
$sensibles   = '1131f6aa-9c07-11d1-f79f-00c04fc2dcd2', '00299570-246d-11d0-a768-00aa006e0529', 'bc0ac240-79a9-11d0-9020-00c04fc2d4cf'
$atributos   = 'member', 'servicePrincipalName', 'msDS-KeyCredentialLink', 'msDS-AllowedToActOnBehalfOfOtherIdentity', 'gPLink', 'scriptPath'

$nombre = @{ $vacio = '(todos)' }
Get-ADObject -SearchBase $dse.schemaNamingContext -LDAPFilter '(schemaIDGUID=*)' -Server $Dominio -Properties lDAPDisplayName, schemaIDGUID |
    ForEach-Object { $nombre[([guid]$_.schemaIDGUID).ToString()] = $_.lDAPDisplayName }
Get-ADObject -SearchBase "CN=Extended-Rights,$($dse.configurationNamingContext)" -LDAPFilter '(rightsGuid=*)' -Server $Dominio -Properties displayName, rightsGuid |
    ForEach-Object { $nombre["$($_.rightsGuid)".ToLower()] = $_.displayName }

$GenericAll = 0xF01FF; $WriteDacl = 0x40000; $WriteOwner = 0x80000; $WriteProp = 0x20; $Extended = 0x100
$CreateChild = 0x1; $DeleteChild = 0x2; $Delete = 0x10000; $DeleteTree = 0x40; $Self = 0x8

$cache = @{}
function Resolve-Sid([System.Security.Principal.SecurityIdentifier]$Sid) {
    $v = $Sid.Value
    if (-not $cache.ContainsKey($v)) {
        $cache[$v] = try { $Sid.Translate([System.Security.Principal.NTAccount]).Value } catch { '(no resuelto)' }
    }
    $cache[$v]
}

$destinos = @($dom.DistinguishedName, "CN=AdminSDHolder,CN=System,$($dom.DistinguishedName)")
$destinos += @(Get-ADOrganizationalUnit -Filter * -Server $Dominio | ForEach-Object DistinguishedName)

foreach ($dn in $destinos) {
    try { $sd = (Get-ADObject -Identity $dn -Server $Dominio -Properties nTSecurityDescriptor).nTSecurityDescriptor }
    catch { Write-Warning "No se pudo leer ${dn}: $($_.Exception.Message)"; continue }

    foreach ($a in $sd.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier])) {
        $sid = $a.IdentityReference.Value
        if ($a.AccessControlType -ne 'Allow' -or $sid -in $ignorar) { continue }
        $r  = [int]$a.ActiveDirectoryRights
        $ot = $a.ObjectType.ToString()
        if ($sid -eq 'S-1-5-11' -and $ot -in $porDefecto -and -not $Todos) { continue }

        $permisos = @(
            if (($r -band $GenericAll) -eq $GenericAll) { 'Control total' }
            else {
                if ($r -band $WriteDacl)   { 'Cambiar permisos' }
                if ($r -band $WriteOwner)  { 'Tomar posesion' }
                if ($r -band $WriteProp)   { 'Escribir propiedad' }
                if ($r -band $Extended)    { 'Derecho extendido' }
                if ($r -band $Self)        { 'Escritura validada' }
                if ($r -band $CreateChild) { 'Crear objetos' }
                if ($r -band $DeleteChild) { 'Eliminar objetos secundarios' }
                if ($r -band ($Delete -bor $DeleteTree)) { 'Eliminar' }
            }
        )
        if (-not $permisos) { continue }

        $total  = ($r -band $WriteDacl) -or ($r -band $WriteOwner) -or (($r -band $GenericAll) -eq $GenericAll)
        $abierto = ($r -band ($WriteProp -bor $Extended)) -and $ot -eq $vacio
        $replica = ($r -band $Extended) -and $ot -in $replicaTodo
        $clave   = ($r -band ($WriteProp -bor $Extended -bor $Self)) -and ($ot -in $sensibles -or $nombre[$ot] -in $atributos)
        $sev = if ($sid -in $amplios -or $total -or $replica -or $dn -like 'CN=AdminSDHolder,*') { 'Alta' } elseif ($abierto -or $clave) { 'Media' } else { 'Baja' }

        [pscustomobject]@{
            Severidad  = $sev
            Destino    = $dn
            Identidad  = Resolve-Sid $a.IdentityReference
            SID        = $sid
            Permisos   = $permisos -join ', '
            Sobre      = if ($nombre.ContainsKey($ot)) { $nombre[$ot] } else { $ot }
            SeAplicaA  = if ($nombre.ContainsKey($a.InheritedObjectType.ToString())) { $nombre[$a.InheritedObjectType.ToString()] } else { $a.InheritedObjectType }
            Herencia   = $a.InheritanceType
        }
    }
}

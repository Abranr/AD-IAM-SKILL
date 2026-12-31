<#
.SYNOPSIS
  Objetos incoherentes o sospechosos: conflictos, SID huerfanos y colisiones de nombres.
.DESCRIPTION
  Solo lectura. Una fila por hallazgo. Las colisiones de UPN y los SPN con caracteres invisibles se
  relacionan con CVE-2026-27912 y CVE-2026-25177 (corregidas en 2026): confirme el parche de los DC y
  trate un hallazgo como posible indicio, no como simple desorden. Para SPN duplicados en todo el
  bosque use ademas: setspn -X -F
.PARAMETER RevisarCambioFalso
  Compara pwdLastSet con los metadatos de unicodePwd en cuentas con adminCount=1.
.EXAMPLE
  .\Get-ADObjetosAnomalos.ps1 -RevisarCambioFalso | Export-Csv .\anomalos.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [string]$Dominio = (Get-ADDomain).DNSRoot,
    [switch]$RevisarCambioFalso
)

$ErrorActionPreference = 'Stop'
$dom = Get-ADDomain -Identity $Dominio -Server $Dominio
$dc  = $dom.PDCEmulator
$cfg = (Get-ADRootDSE -Server $dc).configurationNamingContext

function New-Hallazgo([string]$Tipo, [string]$Severidad, [string]$Objeto, [string]$Detalle, [string]$DN) {
    [pscustomobject]@{ Tipo = $Tipo; Severidad = $Severidad; Objeto = $Objeto; Detalle = $Detalle; DN = $DN }
}

# 1. Objetos en conflicto de replicacion (CNF) y contenido de LostAndFound
foreach ($nc in $dom.DistinguishedName, $cfg) {
    Get-ADObject -SearchBase $nc -LDAPFilter '(|(cn=*\0ACNF:*)(ou=*\0ACNF:*))' -Server $dc -Properties whenCreated |
        ForEach-Object { New-Hallazgo 'Conflicto de replicacion' 'Media' ($_.Name -replace '\n', ' ') "Creado $($_.whenCreated). Comparar con el objeto original antes de borrar" $_.DistinguishedName }
}
Get-ADObject -SearchBase $dom.LostAndFoundContainer -SearchScope OneLevel -LDAPFilter '(objectClass=*)' -Server $dc |
    ForEach-Object { New-Hallazgo 'En LostAndFound' 'Baja' $_.Name "Clase $($_.ObjectClass)" $_.DistinguishedName }

# 2. Entidades externas cuyo SID ya no se resuelve
Get-ADObject -SearchBase $dom.ForeignSecurityPrincipalsContainer -LDAPFilter '(objectClass=foreignSecurityPrincipal)' -Server $dc -Properties objectSid, memberOf |
    Where-Object { $_.objectSid.Value -like 'S-1-5-21-*' } | ForEach-Object {
        $fsp = $_   # dentro de catch, $_ es el error
        try { [void]$fsp.objectSid.Translate([System.Security.Principal.NTAccount]) }
        catch {
            $n = @($fsp.memberOf | Where-Object { $_ }).Count
            New-Hallazgo 'SID externo sin resolver' $(if ($n) { 'Media' } else { 'Baja' }) $fsp.objectSid.Value "Miembro de $n grupos. Descartar antes un fallo de la confianza" $fsp.DistinguishedName
        }
    }

# 3. Colisiones de identidad. Se cargan una vez los atributos necesarios
$cuentas = @(Get-ADObject -LDAPFilter '(sAMAccountName=*)' -Server $dc -ResultPageSize 1000 `
    -Properties sAMAccountName, userPrincipalName, servicePrincipalName, dNSHostName, objectClass)
$porSam = @{}; foreach ($c in $cuentas) { $porSam[$c.sAMAccountName] = $c }   # sin distinguir mayusculas

$spn = @{}; $hosts = @{}
foreach ($c in $cuentas) {
    if ($c.userPrincipalName) {
        $partes = @($c.userPrincipalName -split '@', 2)
        $otro = $porSam[$partes[0]]
        if ($otro -and $otro.ObjectGUID -ne $c.ObjectGUID) {
            if ($partes.Count -eq 1) { New-Hallazgo 'UPN sin sufijo igual al nombre de otra cuenta' 'Critica' $c.sAMAccountName "Coincide con $($otro.sAMAccountName). Posible uso de CVE-2026-27912: investigar" $c.DistinguishedName }
            elseif ($partes[1] -eq $dom.DNSRoot) { New-Hallazgo 'UPN ambiguo con el nombre de otra cuenta' 'Media' $c.sAMAccountName "Coincide con $($otro.sAMAccountName)" $c.DistinguishedName }
        }
    }
    foreach ($s in $c.servicePrincipalName) {
        if ($s -match '[^\x20-\x7E]') { New-Hallazgo 'SPN con caracteres no ASCII' 'Alta' $c.sAMAccountName 'Posible caracter invisible (CVE-2026-25177). Revisar el valor byte a byte' $c.DistinguishedName }
        if ($spn.ContainsKey($s)) { New-Hallazgo 'SPN duplicado' 'Media' $c.sAMAccountName "$s tambien en $($spn[$s])" $c.DistinguishedName } else { $spn[$s] = $c.sAMAccountName }
    }
    if ($c.ObjectClass -eq 'computer' -and $c.dNSHostName) {
        $corto = ($c.dNSHostName -split '\.')[0]
        if ($corto.Length -gt 15) { $corto = $corto.Substring(0, 15) }
        if ("$corto`$" -ne $c.sAMAccountName) { New-Hallazgo 'dNSHostName distinto del nombre de cuenta' 'Media' $c.sAMAccountName $c.dNSHostName $c.DistinguishedName }
        if ($hosts.ContainsKey($c.dNSHostName)) { New-Hallazgo 'dNSHostName duplicado' 'Alta' $c.sAMAccountName "$($c.dNSHostName) tambien en $($hosts[$c.dNSHostName])" $c.DistinguishedName } else { $hosts[$c.dNSHostName] = $c.sAMAccountName }
    }
}

# 4. pwdLastSet reciente sin cambio real de contrasena
if ($RevisarCambioFalso) {
    foreach ($u in Get-ADUser -LDAPFilter '(&(adminCount=1)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))' -Server $dc -Properties PasswordLastSet) {
        if (-not $u.PasswordLastSet) { continue }
        $m = Get-ADReplicationAttributeMetadata -Object $u.DistinguishedName -Server $dc -Properties unicodePwd | Where-Object AttributeName -eq 'unicodePwd'
        if ($m -and ($u.PasswordLastSet - $m.LastOriginatingChangeTime).TotalHours -gt 24) {
            New-Hallazgo 'Fecha de contrasena sin cambio real' 'Alta' $u.SamAccountName "pwdLastSet $($u.PasswordLastSet); ultimo cambio real $($m.LastOriginatingChangeTime)" $u.DistinguishedName
        }
    }
}

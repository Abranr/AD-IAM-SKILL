<#
.SYNOPSIS
  Cuentas con atributos de riesgo. Solo lectura; una fila por cuenta y riesgo.
.DESCRIPTION
  No muestra el contenido de description o info cuando parece contener una contrasena: solo avisa.
.EXAMPLE
  .\Get-ADCuentasRiesgo.ps1 -DiasInactividad 90 | Export-Csv .\riesgos.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [string]$Dominio = (Get-ADDomain).DNSRoot,
    [ValidateRange(15, 3650)][int]$DiasInactividad = 90
)

$ErrorActionPreference = 'Stop'
$bit    = '1.2.840.113556.1.4.803'
$user   = '(objectCategory=person)(objectClass=user)'
$activa = "(!(userAccountControl:$($bit):=2))"
$corte  = (Get-Date).AddDays(-$DiasInactividad).ToFileTimeUtc()

$reglas = [ordered]@{
    'Contrasena no requerida'                   = @('Alta',  "(&$user$activa(userAccountControl:$($bit):=32))")
    'Cifrado reversible'                        = @('Alta',  "(&$user$activa(userAccountControl:$($bit):=128))")
    'Sin preautenticacion Kerberos'             = @('Alta',  "(&$user$activa(userAccountControl:$($bit):=4194304))")
    'Solo DES'                                  = @('Alta',  "(&$user$activa(userAccountControl:$($bit):=2097152))")
    'Delegacion sin restricciones (no DC)'      = @('Alta',  "(&(|(objectCategory=person)(objectCategory=computer))$activa(userAccountControl:$($bit):=524288)(!(primaryGroupID=516))(!(primaryGroupID=521)))")
    'Transicion de protocolo'                   = @('Media', "(&(|(objectCategory=person)(objectCategory=computer))$activa(userAccountControl:$($bit):=16777216))")
    'RBCD configurado'                          = @('Media', "(&$activa(msDS-AllowedToActOnBehalfOfOtherIdentity=*))")
    'Usuario con SPN'                           = @('Media', "(&$user$activa(servicePrincipalName=*)(!(sAMAccountName=krbtgt)))")
    'Privilegiada con SPN'                      = @('Alta',  "(&$user$activa(adminCount=1)(servicePrincipalName=*)(!(sAMAccountName=krbtgt)))")
    'sIDHistory presente'                       = @('Media', '(sIDHistory=*)')
    'Contrasena no caduca'                      = @('Baja',  "(&$user$activa(userAccountControl:$($bit):=65536))")
    'Grupo primario no predeterminado'          = @('Media', "(&$user$activa(!(primaryGroupID=513))(!(primaryGroupID=514)))")
    "Usuario inactivo mas de $DiasInactividad dias" = @('Media', "(&$user$activa(|(lastLogonTimestamp<=$corte)(!(lastLogonTimestamp=*))))")
    "Equipo inactivo mas de $DiasInactividad dias"  = @('Baja',  "(&(objectCategory=computer)$activa(lastLogonTimestamp<=$corte))")
}

$props = 'sAMAccountName', 'pwdLastSet', 'lastLogonTimestamp', 'adminCount', 'whenCreated', 'description', 'info'

function New-Fila($Riesgo, $Severidad, $Objeto) {
    [pscustomobject]@{
        Riesgo            = $Riesgo
        Severidad         = $Severidad
        Cuenta            = $Objeto.sAMAccountName
        Clase             = $Objeto.ObjectClass
        AdminCount        = $Objeto.adminCount
        Creada            = $Objeto.whenCreated
        ContrasenaCambio  = if ($Objeto.pwdLastSet -gt 0) { [datetime]::FromFileTime($Objeto.pwdLastSet) }
        UltimoInicioAprox = if ($Objeto.lastLogonTimestamp -gt 0) { [datetime]::FromFileTime($Objeto.lastLogonTimestamp) }
        DN                = $Objeto.DistinguishedName
    }
}

foreach ($r in $reglas.GetEnumerator()) {
    Get-ADObject -LDAPFilter $r.Value[1] -Server $Dominio -Properties $props |
        ForEach-Object { New-Fila $r.Key $r.Value[0] $_ }
}

# Invitado (RID 501) habilitado
$sid = (Get-ADDomain -Identity $Dominio -Server $Dominio).DomainSID.Value
$inv = Get-ADUser -Identity "$sid-501" -Server $Dominio -Properties $props
if ($inv.Enabled) { New-Fila 'Cuenta Invitado habilitada' 'Alta' $inv }

# Posibles contrasenas en texto libre: se informa la cuenta, nunca el valor
$patron = '(?i)(pass(word)?|contrase|clave|pwd)\s*[:=]?\s*\S+'
Get-ADObject -LDAPFilter "(&$user(|(description=*)(info=*)))" -Server $Dominio -Properties $props |
    Where-Object { "$($_.description) $($_.info)" -match $patron } |
    ForEach-Object { New-Fila 'Posible contrasena en description o info (validar)' 'Alta' $_ }

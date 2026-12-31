<#
.SYNOPSIS
  Crea una gMSA y el grupo de servidores autorizados a usarla. HACE CAMBIOS EN AD.
.DESCRIPTION
  Ejecutar primero con -WhatIf. No crea la clave raiz KDS: si falta, se detiene y lo indica,
  porque es un cambio de todo el bosque que se decide aparte.
.EXAMPLE
  .\New-GmsaServicio.ps1 -Nombre gmsa-app01 -Servidores SRV01, SRV02 -OUGrupo 'OU=Grupos,DC=contoso,DC=com' -WhatIf
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][ValidateLength(1, 15)][ValidatePattern('^[A-Za-z0-9-]+$')][string]$Nombre,
    [Parameter(Mandatory)][string[]]$Servidores,
    [Parameter(Mandatory)][string]$OUGrupo,
    [string[]]$SPN
)

$ErrorActionPreference = 'Stop'
$dom = Get-ADDomain
$srv = $dom.PDCEmulator   # un solo DC evita fallos por latencia de replicacion

$claves = @(Get-KdsRootKey | Where-Object { $_.EffectiveTime -le (Get-Date).AddHours(-10) })
if (-not $claves) {
    throw 'No hay una clave raiz KDS utilizable. Crear con Add-KdsRootKey -EffectiveImmediately (cambio de bosque) y esperar 10 horas.'
}
if (Get-ADServiceAccount -Filter "Name -eq '$Nombre'" -Server $srv) { throw "Ya existe la cuenta $Nombre." }

$equipos = foreach ($s in $Servidores) { Get-ADComputer -Identity $s -Server $srv }
$grupo   = "GG-Hosts-$Nombre"

if ($PSCmdlet.ShouldProcess($grupo, "Crear grupo con $($equipos.Name -join ', ')")) {
    New-ADGroup -Name $grupo -SamAccountName $grupo -GroupScope Global -GroupCategory Security -Path $OUGrupo -Description "Servidores autorizados a usar $Nombre" -Server $srv
    Add-ADGroupMember -Identity $grupo -Members $equipos -Server $srv
}
if ($PSCmdlet.ShouldProcess($Nombre, 'Crear gMSA con cifrado AES')) {
    $p = @{
        Name                                       = $Nombre
        DNSHostName                                = "$Nombre.$($dom.DNSRoot)"
        PrincipalsAllowedToRetrieveManagedPassword = $grupo
        KerberosEncryptionType                     = 'AES128', 'AES256'
        Server                                     = $srv
    }
    if ($SPN) { $p.ServicePrincipalNames = $SPN }
    New-ADServiceAccount @p
    Get-ADServiceAccount -Identity $Nombre -Server $srv -Properties PrincipalsAllowedToRetrieveManagedPassword, KerberosEncryptionType
}

if ($WhatIfPreference) { return }
Write-Warning "Siguiente paso en cada servidor (tras reiniciarlo): Install-ADServiceAccount $Nombre; Test-ADServiceAccount $Nombre"
Write-Warning "Configurar el servicio como $($dom.NetBIOSName)\$Nombre`$ con contrasena vacia."

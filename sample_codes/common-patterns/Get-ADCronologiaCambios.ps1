<#
.SYNOPSIS
  Cronologia de cambios en objetos de Tier 0 a partir de los metadatos de replicacion. Solo lectura.
.DESCRIPTION
  Sirve cuando faltan registros de seguridad: dice que atributo cambio, cuando y en que DC, y que
  miembros entraron o salieron de un grupo. No dice QUIEN lo hizo.
  Limites: solo guarda el ultimo cambio de cada atributo (Version indica cuantos hubo), las bajas de
  miembros se conservan solo durante la vigencia de desecho, y quien controla un DC puede falsearlos.
.PARAMETER ObjetoAdicional
  DN de otros objetos que incluir, por ejemplo una cuenta sospechosa.
.EXAMPLE
  .\Get-ADCronologiaCambios.ps1 -Dias 60 | Sort-Object Fecha -Descending | Export-Csv .\cronologia.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [string]$Dominio = (Get-ADDomain).DNSRoot,
    [ValidateRange(1, 3650)][int]$Dias = 30,
    [string[]]$ObjetoAdicional
)

$ErrorActionPreference = 'Stop'
$dom   = Get-ADDomain -Identity $Dominio -Server $Dominio
$dc    = $dom.PDCEmulator
$cfg   = (Get-ADRootDSE -Server $dc).configurationNamingContext
$raiz  = $dom.DistinguishedName
$desde = (Get-Date).AddDays(-$Dias)

# Cambian solos y ocultarian lo importante
$ruido = 'lastLogonTimestamp', 'lockoutTime', 'dSCorePropagationData', 'msDS-LastSuccessfulInteractiveLogonTime',
    'msDS-LastFailedInteractiveLogonTime', 'msDS-FailedInteractiveLogonCount', 'msDS-FailedInteractiveLogonCountAtLastSuccessfulLogon'

$lista = New-Object System.Collections.Generic.List[string]
$lista.Add($raiz); $lista.Add("CN=AdminSDHolder,CN=System,$raiz"); $lista.Add($dom.DomainControllersContainer)
$consultas = @(
    @{ Base = $raiz; Filtro = '(adminCount=1)' }                                       # cuentas y grupos protegidos
    @{ Base = $raiz; Filtro = '(|(primaryGroupID=516)(primaryGroupID=521))' }          # DC y RODC
    @{ Base = "CN=System,$raiz"; Filtro = '(|(objectClass=trustedDomain)(objectClass=groupPolicyContainer))' }
    @{ Base = "CN=Services,$cfg"; Filtro = '(|(objectClass=pKICertificateTemplate)(objectClass=pKIEnrollmentService)(objectClass=msKds-ProvRootKey))' }
)
foreach ($c in $consultas) {
    try { Get-ADObject -SearchBase $c.Base -LDAPFilter $c.Filtro -Server $dc | ForEach-Object { $lista.Add($_.DistinguishedName) } }
    catch { Write-Warning "No se pudo leer $($c.Base): $($_.Exception.Message)" }
}
foreach ($o in $ObjetoAdicional) { $lista.Add($o) }

$objetos = @($lista | Sort-Object -Unique)
$i = 0
foreach ($dn in $objetos) {
    $i++
    Write-Progress -Activity 'Leyendo metadatos de replicacion' -Status $dn -PercentComplete (100 * $i / $objetos.Count)
    try { $meta = @(Get-ADReplicationAttributeMetadata -Object $dn -Server $dc -ShowAllLinkedValues -IncludeDeletedObjects) }
    catch { Write-Warning "Sin metadatos de ${dn}: $($_.Exception.Message)"; continue }

    foreach ($m in $meta) {
        if ($m.LastOriginatingChangeTime -lt $desde -or $m.AttributeName -in $ruido) { continue }
        # Sin borrado, la fecha de borrado es nula o de 1601
        $baja = $m.IsLinkValue -and $m.LastOriginatingDeleteTime -and $m.LastOriginatingDeleteTime.Year -gt 1601
        [pscustomobject]@{
            Fecha    = $m.LastOriginatingChangeTime
            Objeto   = $dn
            Atributo = $m.AttributeName
            Cambio   = if (-not $m.IsLinkValue) { 'Modificado' } elseif ($baja) { 'Valor retirado' } else { 'Valor agregado' }
            Valor    = if ($m.IsLinkValue) { "$($m.AttributeValue)" } else { '' }
            Version  = $m.Version
            DCOrigen = "$($m.LastOriginatingChangeDirectoryServerIdentity)" -replace '^CN=NTDS Settings,CN=([^,]+),.*$', '$1'
        }
    }
}
Write-Progress -Activity 'Leyendo metadatos de replicacion' -Completed

<#
.SYNOPSIS
  Resumen de solo lectura del bosque y de sus dominios.
.EXAMPLE
  .\Get-ADResumenDominio.ps1 | Format-List
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param([string]$Bosque)

$ErrorActionPreference = 'Stop'
$forest = if ($Bosque) { Get-ADForest -Identity $Bosque } else { Get-ADForest }
$root   = $forest.RootDomain
$cfg    = (Get-ADRootDSE -Server $root).configurationNamingContext
$schema = (Get-ADRootDSE -Server $root).schemaNamingContext
$ds     = Get-ADObject "CN=Directory Service,CN=Windows NT,CN=Services,$cfg" -Server $root -Properties tombstoneLifetime
$bin    = Get-ADOptionalFeature -Filter 'Name -eq "Recycle Bin Feature"' -Server $root

[pscustomobject]@{
    Tipo               = 'Bosque'
    Nombre             = $forest.Name
    NivelFuncional     = $forest.ForestMode
    VersionEsquema     = (Get-ADObject $schema -Server $root -Properties objectVersion).objectVersion
    MaestroEsquema     = $forest.SchemaMaster
    MaestroNombres     = $forest.DomainNamingMaster
    PapeleraHabilitada = [bool]($bin.EnabledScopes | Measure-Object).Count
    VigenciaDesecho    = if ($ds.tombstoneLifetime) { $ds.tombstoneLifetime } else { 60 }
    Dominios           = $forest.Domains -join '; '
}

foreach ($d in $forest.Domains) {
    $dom    = Get-ADDomain -Identity $d -Server $d
    $dcs    = @(Get-ADDomainController -Filter * -Server $d)
    $krb    = Get-ADUser -Identity "$($dom.DomainSID)-502" -Server $d -Properties PasswordLastSet
    $quota  = (Get-ADObject $dom.DistinguishedName -Server $d -Properties 'ms-DS-MachineAccountQuota').'ms-DS-MachineAccountQuota'
    $trusts = @(Get-ADTrust -Filter * -Server $d)

    [pscustomobject]@{
        Tipo               = 'Dominio'
        Nombre             = $dom.DNSRoot
        NivelFuncional     = $dom.DomainMode
        PDC                = $dom.PDCEmulator
        RID                = $dom.RIDMaster
        Infraestructura    = $dom.InfrastructureMaster
        TotalDC            = $dcs.Count
        DC                 = ($dcs | ForEach-Object { '{0} [{1}] GC={2} RODC={3}' -f $_.HostName, $_.OperatingSystem, $_.IsGlobalCatalog, $_.IsReadOnly }) -join '; '
        KrbtgtUltimoCambio = $krb.PasswordLastSet
        KrbtgtDias         = if ($krb.PasswordLastSet) { [int]((Get-Date) - $krb.PasswordLastSet).TotalDays } else { $null }
        CuotaEquipos       = $quota
        Confianzas         = ($trusts | ForEach-Object { '{0} ({1}, selectiva={2})' -f $_.Name, $_.Direction, $_.SelectiveAuthentication }) -join '; '
    }
}

<#
.SYNOPSIS
  Informe de todas las GPO: vinculos, estado, editores y cpassword en SYSVOL. No modifica GPO.
.DESCRIPTION
  Escribe archivos solo en -Ruta. De cpassword informa el archivo, nunca el valor.
.EXAMPLE
  .\Export-GPOAuditoria.ps1 -Ruta C:\Auditoria\GPO
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory, GroupPolicy
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Ruta,
    [string]$Dominio = (Get-ADDomain).DNSRoot
)

$ErrorActionPreference = 'Stop'
$null = New-Item -Path $Ruta -ItemType Directory -Force
Get-GPOReport -All -Domain $Dominio -ReportType Html -Path (Join-Path $Ruta 'GPO-completo.html')

$sid       = (Get-ADDomain -Identity $Dominio -Server $Dominio).DomainSID.Value
$editorOk  = '^(S-1-5-18|S-1-5-9|S-1-3-0|S-1-5-32-544|S-1-5-21-[\d-]+-(512|519))$'

$resumen = foreach ($g in Get-GPO -All -Domain $Dominio) {
    [xml]$x = Get-GPOReport -Guid $g.Id -Domain $Dominio -ReportType Xml
    $links  = @($x.GPO.LinksTo | Where-Object { $_ })
    $edit   = @(Get-GPPermission -Guid $g.Id -DomainName $Dominio -All |
        Where-Object { "$($_.Permission)" -in 'GpoEdit', 'GpoEditDeleteModifySecurity' -and $_.Trustee.Sid.Value -notmatch $editorOk })

    [pscustomobject]@{
        GPO              = $g.DisplayName
        Id               = $g.Id
        Estado           = $g.GpoStatus
        Creada           = $g.CreationTime
        Modificada       = $g.ModificationTime
        Propietario      = $g.Owner
        SinVincular      = $links.Count -eq 0
        Vacia            = ($g.User.DSVersion -eq 0 -and $g.Computer.DSVersion -eq 0)
        VersionDistinta  = ($g.User.DSVersion -ne $g.User.SysvolVersion -or $g.Computer.DSVersion -ne $g.Computer.SysvolVersion)
        Vinculos         = ($links | ForEach-Object { '{0} (activo={1}, forzado={2})' -f $_.SOMPath, $_.Enabled, $_.NoOverride }) -join '; '
        EditoresRevisar  = ($edit | ForEach-Object { if ($_.Trustee.Name) { $_.Trustee.Name } else { $_.Trustee.Sid.Value } }) -join '; '
        FiltroWMI        = $g.WmiFilter.Name
    }
}
$resumen | Export-Csv (Join-Path $Ruta 'GPO-resumen.csv') -NoTypeInformation -Encoding UTF8

$cp = @(Get-ChildItem -Path "\\$Dominio\SYSVOL\$Dominio\Policies" -Recurse -Filter *.xml -ErrorAction SilentlyContinue |
    Where-Object { Select-String -LiteralPath $_.FullName -Pattern 'cpassword="[^"]+"' -Quiet } |
    Select-Object FullName, LastWriteTime)
$cp | Export-Csv (Join-Path $Ruta 'GPO-cpassword.csv') -NoTypeInformation -Encoding UTF8

[pscustomobject]@{
    Dominio           = $Dominio
    DominioSID        = $sid
    TotalGPO          = @($resumen).Count
    SinVincular       = @($resumen | Where-Object SinVincular).Count
    Vacias            = @($resumen | Where-Object Vacia).Count
    VersionDistinta   = @($resumen | Where-Object VersionDistinta).Count
    ConEditoresRevisar = @($resumen | Where-Object EditoresRevisar).Count
    ArchivosCpassword = $cp.Count
    Carpeta           = (Resolve-Path $Ruta).Path
}

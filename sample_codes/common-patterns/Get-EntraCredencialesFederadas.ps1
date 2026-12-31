<#
.SYNOPSIS
  Credenciales federadas de los registros de aplicacion: en que repositorio o emisor externo confia el tenant.
.DESCRIPTION
  Solo lectura. Senala los sujetos construidos con nombres que se pueden reciclar (repositorio borrado,
  renombrado o transferido) y los que confian en pull requests.
  No incluye las identidades administradas: consultelas con az identity federated-credential list.
  Cruce la columna AppId con Get-EntraAplicacionesRiesgo.ps1: lo urgente es un sujeto debil en una
  aplicacion con permisos criticos.
.EXAMPLE
  .\Get-EntraCredencialesFederadas.ps1 | Sort-Object Severidad | Export-Csv .\federadas.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Applications
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
if (-not (Get-MgContext)) { Connect-MgGraph -NoWelcome -Scopes 'Application.Read.All' }

$apps = Get-MgApplication -All -Property 'id', 'appId', 'displayName' -ExpandProperty 'federatedIdentityCredentials'
foreach ($app in $apps) {
    foreach ($c in $app.FederatedIdentityCredentials) {
        if (-not $c) { continue }
        $s = "$($c.Subject)"
        $sev = 'Informativa'; $nota = 'Confirmar que el origen sigue existiendo y tiene responsable'

        if (-not $s) {
            $sev = 'Media'; $nota = 'Sin sujeto en Graph v1.0: suele ser una credencial flexible. Ver claimsMatchingExpression en beta'
        }
        elseif ($c.Issuer -match '^https://token\.actions\.githubusercontent\.com') {
            if ($s -match ':pull_request$') { $sev = 'Alta'; $nota = 'Confia en cualquier pull request del repositorio. No usar para nada que escriba' }
            elseif ($s -notmatch '^repo:[^/@]+@\d+/[^:@]+@\d+:') { $sev = 'Media'; $nota = 'Sujeto por nombre: reciclable, y deja de coincidir si se renombra o transfiere el repositorio' }
        }
        elseif ($s -match '^project_path:') { $sev = 'Media'; $nota = 'GitLab por ruta: usar project_id' }
        elseif ($c.Issuer -match '^https://api\.bitbucket\.org/') { $sev = 'Media'; $nota = 'El sujeto de Bitbucket cambia en cada ejecucion: comprobar si funciona o esta abandonada' }

        [pscustomobject]@{
            Severidad  = $sev
            Aplicacion = $app.DisplayName
            AppId      = $app.AppId
            Credencial = $c.Name
            Emisor     = $c.Issuer
            Sujeto     = $s
            Audiencia  = $c.Audiences -join '; '
            Nota       = $nota
        }
    }
}

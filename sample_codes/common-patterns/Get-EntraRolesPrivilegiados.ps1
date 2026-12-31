<#
.SYNOPSIS
  Asignaciones de roles de Microsoft Entra: activas, elegibles y a traves de grupos.
.DESCRIPTION
  Solo lectura. Con P2 lee PIM (activas y elegibles); sin P2 lee solo las asignaciones activas.
  Senala cuentas sincronizadas desde AD con roles privilegiados, que Microsoft recomienda evitar.
  Incluye ademas roles sin la etiqueta Privileged de Microsoft que dos clasificaciones publicas
  (azure-tiering y AzurePrivilegedIAM) situan en el nivel mas alto: ver la columna Motivo.
  No detecta pertenencia elegible a un grupo (PIM para grupos).
  Quien lo ejecuta necesita Global Reader o Security Reader.
.PARAMETER Todos
  Incluye tambien los roles que no se consideran privilegiados.
.EXAMPLE
  .\Get-EntraRolesPrivilegiados.ps1 | Export-Csv .\roles-entra.csv -NoTypeInformation -Encoding UTF8
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Identity.Governance, Microsoft.Graph.Groups, Microsoft.Graph.Users
[CmdletBinding()]
param([switch]$Todos)

$ErrorActionPreference = 'Stop'
# Los cmdlets de Graph no heredan la preferencia anterior: sin esto un fallo pasaria inadvertido
$PSDefaultParameterValues = @{ '*-Mg*:ErrorAction' = 'Stop' }
if (-not (Get-MgContext)) {
    Connect-MgGraph -NoWelcome -Scopes 'RoleManagement.Read.Directory', 'RoleAssignmentSchedule.Read.Directory',
        'RoleEligibilitySchedule.Read.Directory', 'User.Read.All', 'GroupMember.Read.All'
}

# Roles con etiqueta Privileged en Learn (permissions-reference), consultado el 2026-12-22
$privilegiados = @'
db506228-d27e-4b7d-95e5-295956d6615f d2562ede-74db-457e-a7b6-544e236ebb61 1fe13547-53f6-408d-ac04-7f8eed167b38
9b895d92-2cd3-44c7-9d02-a6ac2d5ea5c3 cf1c38e5-3621-4004-a7cb-879624dced7c ecb2c6bf-0ab6-418e-bd87-7986f8d63bbe
422218e4-db15-4ef9-bbe0-8afb41546d79 c4e39bd9-1100-46d3-8c65-fb160da0071f 25a516ed-2fa0-40ea-a2d0-12923a21473a
0b00bede-4072-4d22-b441-e7df02a1ef63 aaf43236-0c0d-4d5f-883a-6955382ac081 158c047a-c907-4556-b7ef-446551a6b5f7
7698a772-787b-4ac8-901f-60d6b08affd2 b1be1c3e-b65d-4f19-8427-f6fa0d97feb9 9360feb5-f418-4baa-8175-e2a00bac4301
8329153b-31d0-4727-b945-745eb3bc5f31 58f930cc-fcf4-4152-852c-1d7dbf502139 be2f45a1-457d-42af-a067-6ec1fa63bc45
62e90394-69f5-4237-9190-012177145e10 f2ef992c-3afb-46b9-b7cf-a126ee74c451 729827e3-9c14-49f7-bb1b-9608f156bbb8
8ac3fc64-6eca-42ea-9e69-59f4c7b60eb2 45d8d3c5-c802-45c6-b32a-1d70b5e1e86e 3a2c62db-5318-420d-8d74-23affee5d9d5
59d46f88-662b-457b-bceb-5c3809e5908f 4ba39ca4-527c-499a-b93d-d9b492c50246 e00e864a-17c5-4a4b-9c06-f5b95a8d5bd8
966707d0-3269-4727-9be2-8c3a10f19b9d 7be44c8a-adaf-4e2a-84d6-ab2649e08a13 e8611ab8-c189-46e8-94e1-60213ab1f814
194ae4cb-b126-40b2-bd5b-6091b380977d 5f2222b1-57c3-48ba-8ad5-d4759f1fde6f 5d6b6bb7-de71-4623-b4af-96380a352509
1981f584-96e9-4a6f-95b0-f522373f8fae fe930be7-5e62-47db-91af-98c3a49a38b1
'@ -split '\s+' | Where-Object { $_ }

# Groups, Knowledge, Knowledge Manager, Windows 365, Entra Backup y Customer Delegated Admin Relationship
# Administrator: sin etiqueta Privileged, pero con vias de escalada. Consultado el 2026-12-22
$escalada = 'fdd7a751-b60b-444a-984c-02652fe8fa1c', 'b5a8dcf3-09d5-43a9-a639-8e29ef291470',
    '744ec460-397e-42ad-a462-8b3f9747a02c', '11451d60-acb2-45eb-a7d6-43d0f0125c13',
    'b6a27b2b-f905-4b2e-81b5-0d90e0ef1fdb', 'fc8ad4e2-40e4-4724-8317-bcda7503ecbf'

$roles = @{}
Get-MgRoleManagementDirectoryRoleDefinition -All | ForEach-Object { $roles[$_.Id] = $_.DisplayName }

$asignaciones = New-Object System.Collections.Generic.List[object]
function Add-Asignacion($Origen, [string]$Tipo) {
    $asignaciones.Add([pscustomobject]@{
        Tipo = $Tipo; RolId = $Origen.RoleDefinitionId; PrincipalId = $Origen.PrincipalId
        Ambito = $Origen.DirectoryScopeId; Fin = $Origen.EndDateTime
    })
}

$pim = $true
try {
    $activas   = @(Get-MgRoleManagementDirectoryRoleAssignmentScheduleInstance -All)
    $elegibles = @(Get-MgRoleManagementDirectoryRoleEligibilityScheduleInstance -All)
} catch {
    Write-Warning "PIM no disponible (licencia P2 o permisos): $($_.Exception.Message). Solo se leen asignaciones activas."
    $pim = $false
}
if ($pim) {
    foreach ($a in $activas) {
        Add-Asignacion $a $(if ($a.AssignmentType -eq 'Activated') { 'Activada por PIM' } else { 'Activa' })
    }
    foreach ($e in $elegibles) { Add-Asignacion $e 'Elegible' }
} else {
    foreach ($a in Get-MgRoleManagementDirectoryRoleAssignment -All) { Add-Asignacion $a 'Activa' }
}

$cache = @{}
function Get-Identidad([string]$Id) {
    if ($cache.ContainsKey($Id)) { return $cache[$Id] }
    $r = $null
    $u = Get-MgUser -UserId $Id -Property Id, DisplayName, UserPrincipalName, AccountEnabled, OnPremisesSyncEnabled -ErrorAction SilentlyContinue
    if ($u) {
        $r = [pscustomobject]@{ Clase = 'Usuario'; Nombre = $u.UserPrincipalName; Habilitada = $u.AccountEnabled; Sincronizada = [bool]$u.OnPremisesSyncEnabled }
    } else {
        $g = Get-MgGroup -GroupId $Id -Property Id, DisplayName, OnPremisesSyncEnabled -ErrorAction SilentlyContinue
        if ($g) { $r = [pscustomobject]@{ Clase = 'Grupo'; Nombre = $g.DisplayName; Habilitada = $null; Sincronizada = [bool]$g.OnPremisesSyncEnabled } }
    }
    if (-not $r) { $r = [pscustomobject]@{ Clase = 'Aplicacion u otro'; Nombre = $Id; Habilitada = $null; Sincronizada = $null } }
    $cache[$Id] = $r
    $r
}

$resultado = foreach ($a in $asignaciones) {
    $esPriv = $a.RolId -in $privilegiados
    $esEsc  = $a.RolId -in $escalada
    if (-not $esPriv -and -not $esEsc -and -not $Todos) { continue }
    $motivo = if ($esPriv) { 'Etiqueta Privileged' } elseif ($esEsc) { 'Escalada indirecta' } else { '' }

    $p = Get-Identidad $a.PrincipalId
    $destinos = @([pscustomobject]@{ Identidad = $p; Via = 'Directa' })
    if ($p.Clase -eq 'Grupo') {
        $destinos += @(Get-MgGroupTransitiveMember -GroupId $a.PrincipalId -All | ForEach-Object {
            [pscustomobject]@{ Identidad = Get-Identidad $_.Id; Via = "Grupo: $($p.Nombre)" }
        })
    }
    foreach ($d in $destinos) {
        [pscustomobject]@{
            Rol          = $roles[$a.RolId]
            Privilegiado = $esPriv
            Motivo       = $motivo
            Tipo         = $a.Tipo
            Identidad    = $d.Identidad.Nombre
            Clase        = $d.Identidad.Clase
            Habilitada   = $d.Identidad.Habilitada
            SincronizadaDesdeAD = $d.Identidad.Sincronizada
            Via          = $d.Via
            Ambito       = $a.Ambito
            Fin          = $a.Fin
            Permanente   = -not $a.Fin -and $pim
        }
    }
}
$resultado

$ga = @($resultado | Where-Object { $_.Rol -eq $roles['62e90394-69f5-4237-9190-012177145e10'] -and $_.Clase -eq 'Usuario' } |
    Select-Object -ExpandProperty Identidad -Unique)
if ($ga.Count -ge 5) { Write-Warning "Global Administrator tiene $($ga.Count) usuarios (activos y elegibles). Microsoft recomienda menos de cinco." }

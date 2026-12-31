<#
.SYNOPSIS
  Asignaciones con privilegios en Azure RBAC: quien puede tomar o repartir el control de las suscripciones.
.DESCRIPTION
  Solo lectura. Revisa las suscripciones visibles para la sesion actual (Connect-AzAccount) y senala
  acceso elevado en la raiz, propietarios de mas, asignaciones directas a personas, invitados, aplicaciones
  con control y asignaciones huerfanas. No muestra las elegibles de PIM ni lo que la cuenta no puede leer.
.EXAMPLE
  .\Get-AzureRbacPrivilegios.ps1 | Sort-Object Severidad, Ambito | Format-Table -AutoSize
#>
#Requires -Version 5.1
#Requires -Modules Az.Accounts, Az.Resources
[CmdletBinding()]
param([string[]]$Suscripcion, [ValidateRange(1, 20)][int]$MaximoPropietarios = 3)

$ErrorActionPreference = 'Stop'
if (-not (Get-AzContext)) { throw 'Sin sesion de Azure. Ejecutar Connect-AzAccount.' }

# Por identificador: los nombres pueden cambiar
$control = @{
    '8e3af657-a8ff-443c-a75c-2fe8c4bcb635' = 'Owner'
    '18d7d88d-d35e-4fb5-a5c3-7773c20a72d9' = 'User Access Administrator'
    'f58310d9-a9f6-439a-9e8d-f62e7b41a168' = 'Role Based Access Control Administrator'
}
$colaborador = 'b24988ac-6180-42a0-ab88-20f7382dd24c'

$subs = @(Get-AzSubscription | Where-Object { $_.State -eq 'Enabled' -and (-not $Suscripcion -or $_.Id -in $Suscripcion -or $_.Name -in $Suscripcion) })
if (-not $subs) { throw 'No hay suscripciones visibles que coincidan.' }

$vistas = @{}
foreach ($s in $subs) {
    try {
        $null  = Set-AzContext -SubscriptionId $s.Id -Scope Process
        $todas = @(Get-AzRoleAssignment -Scope "/subscriptions/$($s.Id)")
        $todas += @(Get-AzRoleAssignment)
    } catch { Write-Warning "$($s.Name): $($_.Exception.Message)"; continue }

    $propietarios = @{}
    foreach ($a in $todas) {
        $rol = ("$($a.RoleDefinitionId)" -split '/')[-1]
        if ($a.Scope -eq "/subscriptions/$($s.Id)" -and $control[$rol] -eq 'Owner') { $propietarios[$a.ObjectId] = $true }
        if ($vistas.ContainsKey($a.RoleAssignmentId)) { continue }
        $vistas[$a.RoleAssignmentId] = $true

        $huerfana = $a.ObjectType -eq 'Unknown'
        $esControl = $control.ContainsKey($rol)
        if (-not $esControl -and $rol -ne $colaborador -and -not $huerfana) { continue }

        $amplio  = $a.Scope -match '^/$|^/providers/Microsoft\.Management/|^/subscriptions/[^/]+$'
        $motivos = @(
            if ($huerfana) { 'Identidad eliminada: retirar la asignacion' }
            if ($a.Scope -eq '/' -and $esControl) { 'Acceso elevado en la raiz: retirar al terminar la tarea' }
            if ($esControl -and $a.ObjectType -eq 'User' -and $a.SignInName -match '#EXT#') { 'Invitado con capacidad de repartir acceso' }
            elseif ($a.ObjectType -eq 'User') { 'Asignacion directa a una persona: usar un grupo y PIM' }
            if ($a.ObjectType -eq 'ServicePrincipal' -and $esControl) { 'Aplicacion o identidad administrada con capacidad de repartir acceso' }
            if ($esControl -and $rol -ne '8e3af657-a8ff-443c-a75c-2fe8c4bcb635' -and -not $a.Condition) { 'Reparte roles sin condicion que limite cuales' }
        )
        $sev = if ($a.Scope -eq '/' -and $esControl) { 'Critica' }
               elseif ($huerfana) { 'Baja' }
               elseif ($esControl -and $amplio -and $a.ObjectType -ne 'Group') { 'Alta' }
               elseif ($esControl) { 'Media' }
               elseif ($amplio) { 'Media' } else { 'Baja' }
        [pscustomobject]@{
            Severidad = $sev
            Ambito    = $a.Scope
            Rol       = $a.RoleDefinitionName
            Identidad = if ($a.SignInName) { $a.SignInName } elseif ($a.DisplayName) { $a.DisplayName } else { $a.ObjectId }
            Tipo      = $a.ObjectType
            Condicion = [bool]$a.Condition
            Motivo    = $motivos -join '. '
        }
    }
    if ($propietarios.Count -gt $MaximoPropietarios) {
        [pscustomobject]@{
            Severidad = 'Alta'; Ambito = "/subscriptions/$($s.Id)"; Rol = 'Owner'; Identidad = "$($propietarios.Count) propietarios en $($s.Name)"
            Tipo = 'Recuento'; Condicion = $false; Motivo = "Microsoft recomienda un maximo de $MaximoPropietarios. Un grupo cuenta como uno: revisar sus miembros"
        }
    }
}

<#
.SYNOPSIS
  Compara un archivo de RR. HH. con AD y calcula altas, cambios y bajas. Con -Aplicar HACE CAMBIOS.
.DESCRIPTION
  Sin -Aplicar solo muestra el plan. La clave de union es employeeID.
  Columnas: EmployeeID, Nombre, Apellido, Usuario, Departamento, Puesto, JefeID, Estado (Activo o Baja).
  Las altas se crean deshabilitadas y con contrasena aleatoria que no se muestra: la entrega de la
  credencial y la habilitacion siguen el procedimiento de la organizacion.
  Se detiene si las bajas o las huerfanas superan el porcentaje maximo (posible archivo incompleto).
  Excluye cuentas con adminCount = 1. Las huerfanas se informan, nunca se modifican.
.EXAMPLE
  .\Sync-IAMCicloVida.ps1 -ArchivoRRHH .\rrhh.csv -OUUsuarios 'OU=Usuarios,DC=contoso,DC=com' -OUBajas 'OU=Bajas,DC=contoso,DC=com' -SufijoUPN contoso.com
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][string]$ArchivoRRHH,
    [Parameter(Mandatory)][string]$OUUsuarios,
    [Parameter(Mandatory)][string]$OUBajas,
    [Parameter(Mandatory)][string]$SufijoUPN,
    [ValidateRange(1, 100)][int]$MaxPorcentaje = 5,
    [ValidateRange(1, 1000)][int]$MaxAltas = 50,
    [string]$Registro = ".\ciclo-vida-$(Get-Date -Format yyyyMMdd-HHmmss).csv",
    [switch]$Aplicar
)

$ErrorActionPreference = 'Stop'
$srv = (Get-ADDomain).PDCEmulator
$null = Get-ADOrganizationalUnit -Identity $OUUsuarios -Server $srv
$null = Get-ADOrganizationalUnit -Identity $OUBajas -Server $srv

# --- Validar el archivo antes de comparar
$rrhh = @(Import-Csv -LiteralPath $ArchivoRRHH -Encoding UTF8)
if (-not $rrhh) { throw 'El archivo de RR. HH. esta vacio.' }
foreach ($c in 'EmployeeID', 'Nombre', 'Apellido', 'Usuario', 'Departamento', 'Puesto', 'JefeID', 'Estado') {
    if ($c -notin $rrhh[0].PSObject.Properties.Name) { throw "Falta la columna $c." }
}
$malas = @($rrhh | Where-Object { -not $_.EmployeeID -or $_.Estado -notin 'Activo', 'Baja' -or $_.Usuario -notmatch '^[A-Za-z0-9._-]{1,20}$' })
if ($malas) { throw "Hay $($malas.Count) filas sin EmployeeID, con Estado no valido o con Usuario no valido." }
$repetidos = @($rrhh | Group-Object EmployeeID | Where-Object Count -gt 1)
if ($repetidos) { throw "EmployeeID repetido: $($repetidos.Name -join ', ')" }

# --- Cargar AD
$props = 'employeeID', 'department', 'title', 'manager', 'adminCount', 'memberOf', 'description'
$conId = @(Get-ADUser -LDAPFilter '(employeeID=*)' -Server $srv -Properties $props)
$dup   = @($conId | Group-Object employeeID | Where-Object Count -gt 1)
if ($dup) { throw "employeeID repetido en AD: $($dup.Name -join ', ')" }
$ad = @{}; foreach ($x in $conId) { $ad[$x.employeeID] = $x }
$activos = @(Get-ADUser -LDAPFilter '(!(userAccountControl:1.2.840.113556.1.4.803:=2))' -SearchBase $OUUsuarios -Server $srv -Properties $props)
$enRRHH  = @{}; foreach ($x in $rrhh) { $enRRHH[$x.EmployeeID] = $x }

function New-Accion($Accion, $Id, $Usuario, $Detalle, $Datos) {
    [pscustomobject]@{ Accion = $Accion; EmployeeID = $Id; Usuario = $Usuario; Detalle = $Detalle; Datos = $Datos }
}

# --- Calcular el plan
$plan = @(
    foreach ($p in $rrhh) {
        $x = $ad[$p.EmployeeID]
        if ($x -and $x.adminCount -eq 1) { New-Accion 'Excluida' $p.EmployeeID $x.SamAccountName 'Cuenta privilegiada: tratar a mano' $null; continue }

        if ($p.Estado -eq 'Baja') {
            if ($x -and $x.Enabled) { New-Accion 'Baja' $p.EmployeeID $x.SamAccountName "$(@($x.memberOf | Where-Object { $_ }).Count) grupos" $x }
            continue
        }
        if (-not $x) {
            if (Get-ADObject -LDAPFilter "(sAMAccountName=$($p.Usuario))" -Server $srv) {
                New-Accion 'Conflicto' $p.EmployeeID $p.Usuario 'El usuario ya existe sin ese employeeID' $null
            } else { New-Accion 'Alta' $p.EmployeeID $p.Usuario "$($p.Nombre) $($p.Apellido), $($p.Puesto)" $p }
            continue
        }
        if (-not $x.Enabled) { New-Accion 'Revisar' $p.EmployeeID $x.SamAccountName 'Activo en RR. HH. y deshabilitado en AD (posible reingreso)' $null; continue }

        # Un dato vacio en RR. HH. no borra el de AD
        $cambios = @{}
        if ($p.Departamento -and $p.Departamento -ne $x.department) { $cambios.Department = $p.Departamento }
        if ($p.Puesto -and $p.Puesto -ne $x.title)                  { $cambios.Title = $p.Puesto }
        $jefe = if ($p.JefeID) { $ad[$p.JefeID] }
        if ($jefe -and $jefe.DistinguishedName -ne $x.manager)      { $cambios.Manager = $jefe.DistinguishedName }
        if ($cambios.Count) {
            $txt = ($cambios.GetEnumerator() | ForEach-Object { "$($_.Key) -> $($_.Value)" }) -join '; '
            if ($cambios.Title -or $cambios.Department) { $txt += ' [revisar accesos del puesto anterior]' }
            New-Accion 'Cambio' $p.EmployeeID $x.SamAccountName $txt @{ Objeto = $x; Valores = $cambios }
        }
    }
    foreach ($x in $activos) {
        if (-not $x.employeeID) { New-Accion 'SinIdentificador' '' $x.SamAccountName 'Cuenta activa sin employeeID' $null }
        elseif (-not $enRRHH.ContainsKey($x.employeeID)) { New-Accion 'Huerfana' $x.employeeID $x.SamAccountName 'Activa en AD y ausente en RR. HH.' $null }
    }
)
$plan | Select-Object Accion, EmployeeID, Usuario, Detalle

$nBajas = @($plan | Where-Object Accion -eq 'Baja').Count
$nHuerf = @($plan | Where-Object Accion -eq 'Huerfana').Count
$nAltas = @($plan | Where-Object Accion -eq 'Alta').Count
$limite = [math]::Max(1, [math]::Floor($activos.Count * $MaxPorcentaje / 100))
Write-Verbose "Activos en AD: $($activos.Count). Altas: $nAltas. Bajas: $nBajas. Huerfanas: $nHuerf. Limite: $limite."

if (-not $Aplicar) { Write-Warning 'Solo plan: no se cambio nada. Revisar y repetir con -Aplicar.'; return }
if ($nBajas -gt $limite) { throw "Bajas ($nBajas) por encima del limite ($limite). Confirmar el archivo antes de subir -MaxPorcentaje." }
if ($nHuerf -gt $limite) { throw "Huerfanas ($nHuerf) por encima del limite ($limite): el archivo parece incompleto." }
if ($nAltas -gt $MaxAltas) { throw "Altas ($nAltas) por encima de -MaxAltas ($MaxAltas)." }

function New-ClaveAleatoria {
    $b = New-Object byte[] 48
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($b) } finally { $rng.Dispose() }
    $s = New-Object System.Security.SecureString
    foreach ($c in ([Convert]::ToBase64String($b) + 'aA1!').ToCharArray()) { $s.AppendChar($c) }
    $s.MakeReadOnly()
    $s
}
function Write-Registro($Item, $Previo, $Resultado) {
    [pscustomobject]@{
        Fecha = Get-Date -Format s; Ejecutor = "$env:USERDOMAIN\$env:USERNAME"; Accion = $Item.Accion; EmployeeID = $Item.EmployeeID
        Usuario = $Item.Usuario; Detalle = $Item.Detalle; EstadoPrevio = $Previo; Resultado = $Resultado
    } | Export-Csv -LiteralPath $Registro -Append -NoTypeInformation -Encoding UTF8
}

foreach ($i in $plan | Where-Object { $_.Accion -in 'Alta', 'Cambio', 'Baja' }) {
    if (-not $PSCmdlet.ShouldProcess("$($i.Usuario): $($i.Detalle)", $i.Accion)) { continue }
    $previo = ''
    try {
        switch ($i.Accion) {
            'Alta' {
                $p = $i.Datos
                $n = @{
                    Name = "$($p.Nombre) $($p.Apellido) ($($p.EmployeeID))"; DisplayName = "$($p.Nombre) $($p.Apellido)"
                    GivenName = $p.Nombre; Surname = $p.Apellido; SamAccountName = $p.Usuario; UserPrincipalName = "$($p.Usuario)@$SufijoUPN"
                    EmployeeID = $p.EmployeeID; Path = $OUUsuarios; Enabled = $false; ChangePasswordAtLogon = $true
                    AccountPassword = New-ClaveAleatoria; Server = $srv; Confirm = $false
                }
                if ($p.Departamento) { $n.Department = $p.Departamento }
                if ($p.Puesto)       { $n.Title = $p.Puesto }
                if ($p.JefeID -and $ad[$p.JefeID]) { $n.Manager = $ad[$p.JefeID].DistinguishedName }
                New-ADUser @n
            }
            'Cambio' {
                $x = $i.Datos.Objeto; $v = $i.Datos.Valores
                $previo = "department=$($x.department); title=$($x.title); manager=$($x.manager)"
                Set-ADUser -Identity $x.ObjectGUID -Server $srv -Confirm:$false @v
            }
            'Baja' {
                $x = $i.Datos
                $previo = "DN=$($x.DistinguishedName); descripcion=$($x.description); grupos=$($x.memberOf -join ' | ')"
                Disable-ADAccount -Identity $x.ObjectGUID -Server $srv -Confirm:$false
                Set-ADUser -Identity $x.ObjectGUID -Server $srv -Description "Baja $(Get-Date -Format yyyy-MM-dd). $($x.description)" -Confirm:$false
                foreach ($g in $x.memberOf) { Remove-ADGroupMember -Identity $g -Members $x.ObjectGUID -Server $srv -Confirm:$false }
                Move-ADObject -Identity $x.ObjectGUID -TargetPath $OUBajas -Server $srv -Confirm:$false
            }
        }
        Write-Registro $i $previo 'Correcto'
    } catch {
        Write-Registro $i $previo "Error: $($_.Exception.Message)"
        Write-Warning "$($i.Accion) de $($i.Usuario): $($_.Exception.Message)"
    }
}
Write-Warning 'Pendiente: grupos por rol de las altas, accesos del puesto anterior en los cambios y revocacion de sesiones en Entra de las bajas.'

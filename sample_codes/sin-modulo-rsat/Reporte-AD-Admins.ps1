<#
Reporte-AD-Admins.ps1
SOLO LECTURA. No crea, modifica, mueve ni elimina nada en Active Directory.
Genera un HTML con todos los datos de los 10 grupos privilegiados.
Requisito: modulo ActiveDirectory (RSAT) y ejecutar con una cuenta que pueda leer AD.
Version equivalente sin RSAT: Reporte-AD-Admins-CMD.bat (usa solo net/dsquery/dsget, sin modulo de PowerShell).
#>
param(
    [string]$Carpeta    = "$env:USERPROFILE\Downloads\AD_Admins",
    [int]$DiasSinUso    = 45,
    [int]$DiasHistorial = 30
)

$ErrorActionPreference = 'Stop'

try {
    Import-Module ActiveDirectory -ErrorAction Stop
} catch {
    Write-Host 'ERROR: no se encuentra el modulo ActiveDirectory (instala RSAT: Herramientas de administracion de AD).'
    exit 1
}

# Los 10 grupos se buscan por SID (no por nombre), para que funcione aunque el dominio
# tenga los grupos integrados con nombres en espanol (por ejemplo "Admins. del dominio").
# Ningun grupo se omite: si uno no se encuentra, aparece en la seccion A con el error.
$domSid = (Get-ADDomain).DomainSID.Value
$definicion = @(
    @{ Nombre = 'Enterprise Admins';           Id = "$domSid-519" },
    @{ Nombre = 'Schema Admins';               Id = "$domSid-518" },
    @{ Nombre = 'Domain Admins';               Id = "$domSid-512" },
    @{ Nombre = 'Administrators';              Id = 'S-1-5-32-544' },
    @{ Nombre = 'Account Operators';           Id = 'S-1-5-32-548' },
    @{ Nombre = 'Server Operators';            Id = 'S-1-5-32-549' },
    @{ Nombre = 'Backup Operators';            Id = 'S-1-5-32-551' },
    @{ Nombre = 'Print Operators';              Id = 'S-1-5-32-550' },
    @{ Nombre = 'DnsAdmins';                   Id = 'DnsAdmins' },
    @{ Nombre = 'Group Policy Creator Owners'; Id = "$domSid-520" }
)
$grupos = @()
$errResolver = @{}
foreach ($def in $definicion) {
    try {
        $grupos += (Get-ADGroup -Identity $def.Id -ErrorAction Stop).Name
    } catch {
        $grupos += $def.Nombre
        $errResolver[$def.Nombre] = "No se encontro el grupo (ID $($def.Id)): $($_.Exception.Message)"
    }
}

New-Item -ItemType Directory -Force -Path $Carpeta | Out-Null

$ahora    = Get-Date
$fecha    = $ahora.ToString('dd/MM/yyyy HH:mm:ss')
$sello    = $ahora.ToString('yyyyMMdd_HHmmss')
$desde    = $ahora.AddDays(-$DiasHistorial)
$txt      = Join-Path $Carpeta "Reporte_AD_Admins_$sello.html"
$snap     = Join-Path $Carpeta 'snapshot_actual.csv'
$snapPrev = Join-Path $Carpeta 'snapshot_previo.csv'

$L = New-Object System.Collections.Generic.List[string]

function Linea([string]$t = '') { $e = [System.Net.WebUtility]::HtmlEncode($t); if ($t -match '^[A-I]\) ') { $script:L.Add("<h2>$e</h2>") } elseif ($t -match '^---') { $script:L.Add("<h3>$e</h3>") } elseif ($t -match '^=+$') { $script:L.Add('<hr>') } elseif ($t -eq '') { $script:L.Add('') } else { $script:L.Add("<div class='l'>$e</div>") } }

# Fecha y hora en hora de Guatemala (UTC-6, sin horario de verano): dd/MM/aaaa HH:mm:ss
function ADF($d) {
    if ($d) { [System.TimeZoneInfo]::ConvertTimeFromUtc(([datetime]$d).ToUniversalTime(), [System.TimeZoneInfo]::FindSystemTimeZoneById('Central America Standard Time')).ToString('dd/MM/yyyy HH:mm:ss') }
    else { 'Sin dato' }
}

function Tabla($datos) {
    $arr = @($datos)
    if ($arr.Count -eq 0) { $script:L.Add("<div class='vacio'>(sin registros)</div>"); return }
    $script:L.Add((($arr | ConvertTo-Html -Fragment) -join "`r`n"))
}

function SiNo($valor) { if ($valor) { 'Si' } else { 'No' } }

Linea '=============================================================================='
Linea ' REPORTE DE CUENTAS EN GRUPOS PRIVILEGIADOS DE ACTIVE DIRECTORY (SOLO LECTURA)'
Linea " Generado:          $fecha"
Linea " Ejecutado por:     $env:USERDOMAIN\$env:USERNAME en $env:COMPUTERNAME"
Linea " Inactividad:       mas de $DiasSinUso dias sin iniciar sesion"
Linea " Historial eventos: ultimos $DiasHistorial dias"
Linea " Grupos validados:  $($grupos.Count - $errResolver.Count) de $($grupos.Count)"
Linea " Formato de fechas: dd/mm/aaaa hh:mm:ss, hora de Guatemala (UTC-6)"
Linea " Archivo:           $txt"
Linea '=============================================================================='

Write-Host "Generando reporte... ($fecha)"

# ---------- Protected Users ----------
$protDN = @()
try {
    $protDN = @((Get-ADGroupMember -Identity "$domSid-525").distinguishedName)
} catch {
    Linea "AVISO: no se pudo leer Protected Users: $($_.Exception.Message)"
}

# ---------- 1) Miembros de los 10 grupos (incluye anidados) ----------
$miembros      = New-Object System.Collections.Generic.List[object]
$errGrupo      = $errResolver
$conteoDirecto = @{}

foreach ($g in $grupos) {
    Write-Host "  Leyendo grupo: $g"
    try {
        $directos = @(Get-ADGroupMember -Identity $g)
        $todos    = @(Get-ADGroupMember -Identity $g -Recursive)
        $conteoDirecto[$g] = $directos.Count
    } catch {
        $errGrupo[$g]      = $_.Exception.Message
        $conteoDirecto[$g] = 0
        $todos             = @()
    }
    foreach ($m in $todos) {
        $miembros.Add([pscustomobject]@{
            Grupo   = $g
            Usuario = $m.SamAccountName
            Nombre  = $m.Name
            Tipo    = $m.objectClass
            DN      = $m.distinguishedName
        })
    }
}

# Un registro por objeto, con la lista de sus grupos
$unicos  = @{}
$grupoDN = @{}
foreach ($m in $miembros) {
    if (-not $unicos.ContainsKey($m.DN)) {
        $unicos[$m.DN]  = $m
        $grupoDN[$m.DN] = New-Object System.Collections.Generic.List[string]
    }
    if (-not $grupoDN[$m.DN].Contains($m.Grupo)) { $grupoDN[$m.DN].Add($m.Grupo) }
}

# ---------- 2) Detalle de cada cuenta ----------
Write-Host '  Consultando detalle de cada cuenta...'
$filas = New-Object System.Collections.Generic.List[object]

foreach ($dn in ($unicos.Keys | Sort-Object)) {
    $m = $unicos[$dn]
    $o = $null
    try {
        if ($m.Tipo -eq 'user') { $o = Get-ADUser -Identity $dn -Properties * }
        else                    { $o = Get-ADObject -Identity $dn -Properties * }
    } catch { $o = $null }

    $ult    = $null
    if ($o) { $ult = $o.LastLogonDate }
    $ultTxt = 'Nunca'
    if ($ult) { $ultTxt = ADF $ult }
    $dias   = 'Nunca'
    if ($ult) { $dias = [int]($ahora - $ult).TotalDays }

    $habil = 'N/A'
    if (-not $o) { $habil = 'Sin datos' }
    elseif ($null -ne $o.Enabled) {
        if ($o.Enabled) { $habil = 'Si' } else { $habil = 'No' }
    }

    $estado = 'Activa'
    if (-not $o) { $estado = 'Sin datos' }
    elseif ($o.Enabled -eq $false) { $estado = 'Dada de baja' }
    elseif ($dias -eq 'Nunca' -or $dias -gt $DiasSinUso) { $estado = 'Inactiva' }

    $alta = ''
    if ($o -and $o.whenCreated) { $alta = ADF $o.whenCreated }

    $gerencia = 'Sin dato'
    if ($o -and $o.Department) { $gerencia = $o.Department }

    $filas.Add([pscustomobject]@{
        Usuario               = $m.Usuario
        Nombre                = $m.Nombre
        Gerencia              = $gerencia
        Tipo                  = $m.Tipo
        Estado                = $estado
        Habilitada            = $habil
        'Ultimo inicio'       = $ultTxt
        'Dias sin conectarse' = $dias
        'Fecha de alta'       = $alta
        'Num grupos'          = $grupoDN[$dn].Count
        Grupos                = (@($grupoDN[$dn]) | Sort-Object) -join '; '
        'Requiere smartcard'  = SiNo ($o.SmartcardLogonRequired)
        'Protected Users'     = SiNo ($protDN -contains $dn)
        'Logon restringido'   = SiNo ($o.LogonWorkstations)
        'Sin SPN'             = SiNo (-not $o.ServicePrincipalName)
        'Sin pwd no expira'   = SiNo (-not $o.PasswordNeverExpires)
        Descripcion           = $o.Description
        DN                    = $dn
    })
}

$todosFilas = @($filas)

function Miembros-De($g) {
    @($todosFilas | Where-Object { (@($_.Grupos -split '; ')) -contains $g })
}

# ---------- A) Resumen por grupo ----------
Linea ''
Linea 'A) RESUMEN POR GRUPO (los 10 grupos)'
$resumen = foreach ($g in $grupos) {
    $mi  = @(Miembros-De $g)
    $err = ''
    if ($errGrupo.ContainsKey($g)) { $err = $errGrupo[$g] }
    [pscustomobject]@{
        Grupo                       = $g
        'Miembros directos'         = $conteoDirecto[$g]
        'Miembros (incl. anidados)' = $mi.Count
        Activas                     = @($mi | Where-Object { $_.Estado -eq 'Activa' }).Count
        Inactivas                   = @($mi | Where-Object { $_.Estado -eq 'Inactiva' }).Count
        'Dadas de baja'             = @($mi | Where-Object { $_.Estado -eq 'Dada de baja' }).Count
        Error                       = $err
    }
}
Tabla $resumen

# ---------- B) Miembros por grupo ----------
Linea ''
Linea 'B) MIEMBROS POR GRUPO (cada grupo, aunque no tenga miembros)'
foreach ($g in $grupos) {
    $mi = @(Miembros-De $g | Sort-Object Usuario)
    Linea ''
    Linea "--- $g ($($mi.Count) miembros) ---"
    if ($errGrupo.ContainsKey($g)) { Linea "   ERROR: $($errGrupo[$g])" }
    Tabla ($mi | Select-Object Usuario, Nombre, Gerencia, Tipo, Estado, Habilitada, 'Ultimo inicio', 'Dias sin conectarse', 'Num grupos')
}

# ---------- C) Cuentas en un solo grupo ----------
Linea ''
Linea 'C) CUENTAS QUE ESTAN EN UN SOLO GRUPO'
Tabla ($todosFilas | Where-Object { $_.'Num grupos' -eq 1 } |
       Select-Object Usuario, Nombre, Grupos, Estado, 'Ultimo inicio', 'Dias sin conectarse')

# ---------- D) Cuentas en varios grupos ----------
Linea ''
Linea 'D) CUENTAS QUE ESTAN EN VARIOS GRUPOS'
Tabla ($todosFilas | Where-Object { $_.'Num grupos' -gt 1 } |
       Select-Object Usuario, Nombre, 'Num grupos', Grupos, Estado, 'Ultimo inicio')

# ---------- E) Por estado ----------
Linea ''
Linea 'E) CUENTAS POR ESTADO'
foreach ($est in 'Dada de baja', 'Inactiva', 'Activa', 'Sin datos') {
    $sub = @($todosFilas | Where-Object { $_.Estado -eq $est })
    Linea ''
    Linea "--- $est ($($sub.Count)) ---"
    Tabla ($sub | Select-Object Usuario, Nombre, Grupos, 'Ultimo inicio', 'Dias sin conectarse', Habilitada)
}

# ---------- F) Detalle completo ----------
Linea ''
Linea 'F) DETALLE COMPLETO DE TODAS LAS CUENTAS (todas las columnas)'
Tabla ($todosFilas | Sort-Object Usuario)

# ---------- G) Salidas desde la foto anterior ----------
Linea ''
Linea 'G) CUENTAS QUE SALIERON DE LOS GRUPOS DESDE LA EJECUCION ANTERIOR'
$anterior = $null
if (Test-Path $snap) { $anterior = @(Import-Csv -Path $snap -Delimiter ';') }

if (-not $anterior) {
    Linea '   Primera ejecucion: no hay foto anterior. Esta ejecucion guarda la foto base.'
} else {
    $ca  = @($miembros | ForEach-Object { "$($_.DN)|$($_.Grupo)" })
    $cp  = @($anterior | ForEach-Object { "$($_.DN)|$($_.Grupo)" })
    $sal = @($anterior | Where-Object { ("$($_.DN)|$($_.Grupo)") -notin $ca })
    $ent = @($miembros | Where-Object { ("$($_.DN)|$($_.Grupo)") -notin $cp })

    $salDet = @($sal | ForEach-Object {
        $existe = 'Existe'
        try { $null = Get-ADObject -Identity $_.DN } catch { $existe = 'No existe (eliminada o movida)' }
        [pscustomobject]@{
            Grupo                    = $_.Grupo
            Usuario                  = $_.Usuario
            Nombre                   = $_.Nombre
            'Estado en AD'           = $existe
            'En grupo hasta (foto)'  = $_.FotoFecha
            'Salida detectada'       = $fecha
        }
    })
    Linea "   Salidas desde la ejecucion anterior: $($salDet.Count)"
    Tabla $salDet
    Linea ''
    Linea "   Entradas nuevas desde la ejecucion anterior: $($ent.Count)"
    Tabla ($ent | Select-Object Grupo, Usuario, Nombre)
}

# Guardar la foto actual (la anterior queda como snapshot_previo.csv)
if (Test-Path $snap) { Move-Item -Force -Path $snap -Destination $snapPrev }
$miembros | Select-Object Grupo, Usuario, Nombre, Tipo, DN, @{ n = 'FotoFecha'; e = { $fecha } } |
    Export-Csv -Path $snap -NoTypeInformation -Encoding UTF8 -Delimiter ';'

# ---------- H) Cuentas eliminadas que eran miembros de los grupos ----------
Linea ''
Linea "H) CUENTAS ELIMINADAS DE AD QUE ERAN MIEMBROS DE LOS GRUPOS (ultimos $DiasHistorial dias)"

# Mapa: usuario -> grupos (con la foto actual y la anterior)
$gp = @{}
foreach ($r in (@($miembros) + @($anterior))) {
    if ($r -and $r.Usuario) {
        if (-not $gp.ContainsKey($r.Usuario)) { $gp[$r.Usuario] = New-Object System.Collections.Generic.List[string] }
        if (-not $gp[$r.Usuario].Contains($r.Grupo)) { $gp[$r.Usuario].Add($r.Grupo) }
    }
}

$elim = @()
try {
    $base = 'CN=Deleted Objects,' + (Get-ADDomain).DistinguishedName
    $eliminados = @(Get-ADObject -SearchBase $base -IncludeDeletedObjects `
        -LDAPFilter '(&(objectClass=user)(isDeleted=TRUE))' `
        -Properties sAMAccountName, displayName, lastKnownParent, whenChanged)

    $elim = @($eliminados |
        Where-Object { $_.whenChanged -ge $desde -and $_.sAMAccountName -and $gp.ContainsKey($_.sAMAccountName) } |
        ForEach-Object {
            [pscustomobject]@{
                Usuario              = $_.sAMAccountName
                Nombre               = $_.displayName
                'Eliminada (aprox.)' = ADF $_.whenChanged
                'Grupos (foto)'      = (@($gp[$_.sAMAccountName]) -join '; ')
                'Estaba en OU'       = $_.lastKnownParent
            }
        })
} catch {
    Linea "AVISO: no se pudieron leer los objetos eliminados: $($_.Exception.Message)"
}
Tabla $elim

# ---------- I) Eventos de seguridad de los controladores de dominio ----------
Linea ''
Linea "I) EVENTOS DE SEGURIDAD DE LOS GRUPOS Y SUS CUENTAS (ultimos $DiasHistorial dias)"

$eventos = New-Object System.Collections.Generic.List[object]
$dcs = @()
try {
    $dcs = @((Get-ADDomainController -Filter *).HostName)
} catch {
    Linea "AVISO: no se listaron los controladores de dominio: $($_.Exception.Message)"
}

foreach ($dc in $dcs) {
    Write-Host "  Leyendo eventos de $dc..."
    $ev = @()
    try {
        $ev = @(Get-WinEvent -ComputerName $dc -ErrorAction Stop -FilterHashtable @{
            LogName   = 'Security'
            Id        = 4726, 4725, 4729, 4733, 4757
            StartTime = $desde
        })
    } catch {
        if ($_.Exception.Message -notmatch 'No events|No se encontraron') {
            Linea "AVISO: sin acceso al log de seguridad de ${dc}: $($_.Exception.Message)"
        }
        continue
    }

    foreach ($e in $ev) {
        $x = [xml]$e.ToXml()
        $d = @{}
        foreach ($it in $x.Event.EventData.Data) {
            if ($it.Name) { $d[$it.Name] = $it.'#text' }
        }

        $tipo   = ''
        $cuenta = ''
        $grupo  = ''
        switch ($e.Id) {
            4726 { $tipo = 'Cuenta eliminada';           $cuenta = $d['TargetUserName'] }
            4725 { $tipo = 'Cuenta deshabilitada';       $cuenta = $d['TargetUserName'] }
            4729 { $tipo = 'Quitado de grupo global';    $grupo = $d['TargetUserName']; $cuenta = ($d['MemberName'] -replace '^CN=([^,]+).*', '$1') }
            4733 { $tipo = 'Quitado de grupo local';     $grupo = $d['TargetUserName']; $cuenta = ($d['MemberName'] -replace '^CN=([^,]+).*', '$1') }
            4757 { $tipo = 'Quitado de grupo universal'; $grupo = $d['TargetUserName']; $cuenta = ($d['MemberName'] -replace '^CN=([^,]+).*', '$1') }
        }

        # Eventos de grupo: solo los 10 grupos. Eventos de cuenta: solo cuentas de la foto.
        if ($e.Id -in 4729, 4733, 4757) {
            if ($grupos -notcontains $grupo) { continue }
        } else {
            if (-not ($cuenta -and $gp.ContainsKey($cuenta))) { continue }
        }

        $eventos.Add([pscustomobject]@{
            FechaOrden     = $e.TimeCreated
            'Fecha y hora' = ADF $e.TimeCreated
            Evento         = $tipo
            Grupo          = $grupo
            Cuenta         = $cuenta
            'Hecho por'    = $d['SubjectUserName']
            Controlador    = $dc
        })
    }
}

Tabla ($eventos | Sort-Object FechaOrden |
       Select-Object 'Fecha y hora', Evento, Grupo, Cuenta, 'Hecho por', Controlador)

Linea ''
Linea '=============================================================================='
Linea " FIN DEL REPORTE - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')"
Linea '=============================================================================='

$cuerpo = $L -join "`r`n"
$scriptOrden = '<script>(function(){function clave(td){return td?td.textContent.trim():"";}document.querySelectorAll("table").forEach(function(t){var ths=t.querySelectorAll("th");ths.forEach(function(th,idx){th.addEventListener("click",function(){var tbody=t.tBodies[0];if(!tbody)return;var asc=th.getAttribute("data-asc")!=="1";ths.forEach(function(h){h.removeAttribute("data-asc")});th.setAttribute("data-asc",asc?"1":"0");var filas=Array.prototype.slice.call(tbody.rows);filas.sort(function(a,b){var x=clave(a.cells[idx]).toLowerCase();var y=clave(b.cells[idx]).toLowerCase();var nx=parseFloat(x.replace(",","."));var ny=parseFloat(y.replace(",","."));if(!isNaN(nx)&&!isNaN(ny)&&x!==""&&y!=="")return asc?nx-ny:ny-nx;return asc?x.localeCompare(y,"es"):y.localeCompare(x,"es");});filas.forEach(function(f){tbody.appendChild(f)});});});});})();</script>'
$html = "<!DOCTYPE html>`r`n<html><head><meta charset=`"utf-8`"><meta name=`"viewport`" content=`"width=device-width, initial-scale=1`"><title>Reporte AD - Administradores</title><style>body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433}.top{background:#1f3a5f;color:#ffffff;padding:18px 28px}.top h1{margin:0 0 6px 0;font-size:22px}.top p{margin:0;font-size:13px;opacity:0.9}main{padding:20px 28px}h2{font-size:16px;color:#1f3a5f;border-bottom:2px solid #1f3a5f;padding-bottom:4px;margin-top:26px}h3{font-size:14px;color:#1f3a5f;margin:14px 0 6px 0}.l{font-family:Consolas,monospace;font-size:13px;white-space:pre-wrap;margin:0;padding:1px 8px;background:#ffffff}hr{border:0;border-top:1px dashed #aab4c0;margin:10px 0}.vacio{color:#777;font-style:italic;padding:4px 8px}table{border-collapse:collapse;width:100%;background:#ffffff;margin:8px 0 16px;font-size:12px}th{background:#dfe6f1;text-align:left;padding:6px 8px;border:1px solid #c5cfdf;cursor:pointer;user-select:none}th:hover{background:#cfdcee}td{padding:5px 8px;border:1px solid #dde3ec;vertical-align:top}@media (max-width:820px){table{font-size:11px}th,td{padding:4px 5px}main{padding:14px}}</style></head><body><div class=`"top`"><h1>Reporte de administradores de Active Directory (solo lectura)</h1><p>Generado: $fecha | Solo lectura</p></div><main>`r`n$cuerpo`r`n</main>$scriptOrden</body></html>"
[System.IO.File]::WriteAllText($txt, $html, (New-Object System.Text.UTF8Encoding($true)))

$ultimo = Join-Path $Carpeta 'Reporte_AD_Admins_ULTIMO.html'
Copy-Item -Path $txt -Destination $ultimo -Force
Write-Host ''
Write-Host 'Reporte HTML guardado en:'
Write-Host "  $txt"
Write-Host "Copia fija (siempre la ultima): $ultimo"
Start-Process $txt

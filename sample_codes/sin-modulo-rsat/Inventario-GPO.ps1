#Requires -Modules ActiveDirectory, GroupPolicy
<#
.SYNOPSIS
    Inventario de GPO de SOLO LECTURA: estado, fechas, vinculos a dominio y OU, filtro WMI, y reporte HTML.
.DESCRIPTION
    No crea, modifica ni elimina GPO ni objetos de AD.
    Genera en la carpeta de salida:
      reporte_GPO.html     reporte visual interactivo (abrir en navegador)
      GPO_inventario.csv   una fila por GPO
      GPO_vinculos.csv     una fila por cada vinculo (dominio u OU)
      resumen.txt          conteos y GPO sin vincular
.EXAMPLE
    .\Inventario-GPO.ps1
#>
[CmdletBinding()]
param(
    [string]$Servidor = $env:USERDNSDOMAIN,
    [string]$CarpetaSalida = (Join-Path $env:USERPROFILE ('Downloads\Inventario_GPO_{0:yyyyMMdd_HHmm}' -f (Get-Date)))
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Import-Module GroupPolicy

New-Item -ItemType Directory -Path $CarpetaSalida -Force | Out-Null

$dominio  = Get-ADDomain -Server $Servidor
$domainDN = $dominio.DistinguishedName
$dnsRoot  = $dominio.DNSRoot
$ahora    = Get-Date

# ---------------------------------------------------------------
# 1. Vinculos: dominio y OU que tienen gPLink
#    Formato de gPLink: [LDAP://cn={GUID},...;opciones]
#    Opciones: bit 1 = enlace deshabilitado, bit 2 = forzado
# ---------------------------------------------------------------
$objetosLink = Get-ADObject -LDAPFilter '(gPLink=*)' -SearchBase $domainDN -SearchScope Subtree `
    -Server $Servidor -Properties gPLink

$vinculos     = @{}
$filasVinculo = [System.Collections.Generic.List[object]]::new()

foreach ($obj in $objetosLink) {
    $texto = [string]$obj.gPLink
    foreach ($m in [regex]::Matches($texto, '\[LDAP://[^;\]]*?\{([0-9A-Fa-f\-]{36})\};(\d+)\]')) {
        $guid       = $m.Groups[1].Value.ToUpper()
        $opciones   = [int]$m.Groups[2].Value
        $habilitado = -not [bool]($opciones -band 1)
        $forzado    = [bool]($opciones -band 2)
        $ubicacion  = $obj.DistinguishedName

        $textoEnlace = if ($habilitado) { 'habilitado' } else { 'deshabilitado' }
        $textoForz   = if ($forzado) { 'Si' } else { 'No' }
        $descripcion = "$ubicacion [enlace $textoEnlace; forzado $textoForz]"

        if (-not $vinculos.ContainsKey($guid)) {
            $vinculos[$guid] = [System.Collections.Generic.List[string]]::new()
        }
        $vinculos[$guid].Add($descripcion)

        $filasVinculo.Add([pscustomobject]@{
            GUID       = $guid
            Ubicacion  = $ubicacion
            Habilitado = $habilitado
            Forzado    = $forzado
        })
    }
}

# ---------------------------------------------------------------
# 2. Inventario de GPO
# ---------------------------------------------------------------
$gpos = Get-GPO -All -Domain $dnsRoot -Server $Servidor

# ---------------------------------------------------------------
# 2b. A quien aplica cada GPO: grupos y usuarios con permiso Aplicar directiva (solo lectura)
# ---------------------------------------------------------------
$errApl = [System.Collections.Generic.List[string]]::new()
$miembroCache = @{}
$aplicaFilas = [System.Collections.Generic.List[object]]::new()
foreach ($g in $gpos) {
    $idApl = $g.Id.ToString().ToUpper()
    try {
        $perms = @(Get-GPPermissions -Guid $g.Id -All -Domain $dnsRoot -Server $Servidor |
            Where-Object { $_.Permission -eq 'GpoApply' -and -not $_.Denied })
    } catch {
        $errApl.Add("$($g.DisplayName): $($_.Exception.Message)")
        $perms = @()
    }
    foreach ($t in $perms) {
        $tipo = [string]$t.Trustee.SidType
        $usuarios = @()
        if ($tipo -eq 'User') {
            $usuarios = @($t.Trustee.Name)
        } elseif ($tipo -eq 'Group') {
            $clave = [string]$t.Trustee.Sid.Value
            if (-not $miembroCache.ContainsKey($clave)) {
                try {
                    $miembroCache[$clave] = @(Get-ADGroupMember -Identity $clave -Recursive -Server $Servidor |
                        Where-Object { $_.objectClass -eq 'user' } | ForEach-Object { $_.SamAccountName })
                } catch {
                    $miembroCache[$clave] = @('(no se pudo leer el grupo)')
                    $errApl.Add("$($t.Trustee.Name): $($_.Exception.Message)")
                }
            }
            $usuarios = $miembroCache[$clave]
        }
        $aplicaFilas.Add([pscustomobject]@{
            GPO          = $g.DisplayName
            GUID         = $idApl
            Tipo         = $tipo
            Trustee      = $t.Trustee.Name
            CantUsuarios = @($usuarios).Count
            Usuarios     = (@($usuarios) -join ' | ')
        })
    }
}

$inventario = foreach ($g in $gpos) {
    $id       = $g.Id.ToString().ToUpper()
    $lista    = if ($vinculos.ContainsKey($id)) { $vinculos[$id] } else { @() }
    $cantidad = @($lista).Count

    [pscustomobject]@{
        Nombre      = $g.DisplayName
        GUID        = $id
        Estado      = $g.GpoStatus
        Creada      = $g.CreationTime
        Modificada  = $g.ModificationTime
        Propietario = $g.Owner
        FiltroWMI   = if ($g.WmiFilter) { $g.WmiFilter.Name } else { '' }
        Vinculos    = $cantidad
        Ubicaciones    = ($lista -join ' | ')
        SinVincular    = ($cantidad -eq 0)
        Descripcion    = $g.Description
        Dominio        = $g.DomainName
        VersionUsuario = $g.UserVersion
        VersionEquipo  = $g.ComputerVersion
        RutaAD         = "CN={$($g.Id)},CN=Policies,CN=System,$domainDN"
        Activa         = ($g.GpoStatus -eq 'AllSettingsEnabled' -and @($filasVinculo | Where-Object { $_.GUID -eq $id -and $_.Habilitado }).Count -gt 0)
        AplicaA        = (@($aplicaFilas | Where-Object { $_.GUID -eq $id } | ForEach-Object { $_.Trustee }) -join ' | ')
    }
}
$inventario = @($inventario | Sort-Object Nombre)

# Reporte detallado por GPO: todas sus configuraciones y parametros (solo lectura)
$carpetaDetalle = Join-Path $CarpetaSalida 'Detalle'
New-Item -ItemType Directory -Path $carpetaDetalle -Force | Out-Null
$errDetalle = [System.Collections.Generic.List[string]]::new()
foreach ($g in $gpos) {
    $idDet = $g.Id.ToString().ToUpper()
    try {
        Get-GPOReport -Guid $g.Id -Domain $dnsRoot -Server $Servidor -ReportType Html -Path (Join-Path $carpetaDetalle "$idDet.html")
    } catch {
        $errDetalle.Add("$($g.DisplayName) [$idDet]: $($_.Exception.Message)")
    }
}

# Excel (.xlsx) mediante Excel instalado. Si Excel no esta, se conservan los CSV.
function Escribir-Hoja {
    param($Hoja, [string[]]$Cabeceras, $Datos)
    $datos = @($Datos)
    $filas = $datos.Count + 1
    $cols  = $Cabeceras.Count
    $arr = New-Object 'object[,]' $filas, $cols
    for ($c = 0; $c -lt $cols; $c++) { $arr[0, $c] = $Cabeceras[$c] }
    for ($r = 0; $r -lt $datos.Count; $r++) {
        for ($c = 0; $c -lt $cols; $c++) {
            $arr[($r + 1), $c] = [string]$datos[$r].($Cabeceras[$c])
        }
    }
    $Hoja.Range($Hoja.Cells(1, 1), $Hoja.Cells($filas, $cols)).Value2 = $arr
    $Hoja.Rows(1).Font.Bold = $true
    $Hoja.Columns.AutoFit() | Out-Null
}

function Exportar-Excel {
    param($Gpos, $Vinc, $Ruta)
    try {
        $xl = New-Object -ComObject Excel.Application
    } catch {
        Write-Warning 'Excel no esta instalado o no se puede abrir. Se conservan los CSV.'
        return $false
    }
    $wb = $null
    try {
        $xl.Visible = $false
        $xl.DisplayAlerts = $false
        $wb = $xl.Workbooks.Add()
        $h1 = $wb.Worksheets.Item(1)
        $h1.Name = 'GPO'
        Escribir-Hoja $h1 @('Nombre','GUID','Estado','Creada','Modificada','Propietario','FiltroWMI','Vinculos','Ubicaciones','Descripcion','Dominio','VersionUsuario','VersionEquipo','RutaAD','Activa','AplicaA') $Gpos
        $h2 = $wb.Worksheets.Add([System.Reflection.Missing]::Value, $h1)
        $h2.Name = 'Vinculos'
        Escribir-Hoja $h2 @('Ubicacion','GPO','GUID','Habilitado','Forzado') $Vinc
        $wb.SaveAs($Ruta, 51)
        return $true
    } catch {
        Write-Warning "No se pudo crear el Excel: $($_.Exception.Message)"
        return $false
    } finally {
        if ($wb) { $wb.Close($false) }
        $xl.Quit()
        [System.Runtime.InteropServices.Marshal]::ReleaseComObject($xl) | Out-Null
    }
}

# ---------------------------------------------------------------
# 3. Exportacion CSV (separador ';' para Excel en espanol)
# ---------------------------------------------------------------
$inventario |
    Export-Csv -Path (Join-Path $CarpetaSalida 'GPO_inventario.csv') -NoTypeInformation -Delimiter ';' -Encoding UTF8
$filasVinculo |
    Export-Csv -Path (Join-Path $CarpetaSalida 'GPO_vinculos.csv') -NoTypeInformation -Delimiter ';' -Encoding UTF8

# Excel: mismas columnas que los CSV, con fechas y si/no legibles
$nombresGpo = @{}
$inventario | ForEach-Object { $nombresGpo[$_.GUID] = $_.Nombre }
$gposExcel = $inventario | ForEach-Object {
    [pscustomobject]@{
        Nombre = $_.Nombre; GUID = $_.GUID; Estado = $_.Estado
        Creada = if ($_.Creada) { ([datetime]$_.Creada).ToString('yyyy-MM-dd HH:mm') } else { '-' }; Modificada = if ($_.Modificada) { ([datetime]$_.Modificada).ToString('yyyy-MM-dd HH:mm') } else { '-' }
        Propietario = $_.Propietario; FiltroWMI = $_.FiltroWMI
        Vinculos = $_.Vinculos; Ubicaciones = $_.Ubicaciones
        Descripcion = $_.Descripcion; Dominio = $_.Dominio
        VersionUsuario = $_.VersionUsuario; VersionEquipo = $_.VersionEquipo
        RutaAD = $_.RutaAD; Activa = if ($_.Activa) { 'Si' } else { 'No' }; AplicaA = $_.AplicaA
    }
}
$vincExcel = $filasVinculo | ForEach-Object {
    [pscustomobject]@{
        Ubicacion = $_.Ubicacion; GPO = $nombresGpo[$_.GUID]; GUID = $_.GUID
        Habilitado = if ($_.Habilitado) { 'Si' } else { 'No' }
        Forzado = if ($_.Forzado) { 'Si' } else { 'No' }
    }
}
$excelOk = Exportar-Excel -Gpos $gposExcel -Vinc $vincExcel -Ruta (Join-Path $CarpetaSalida 'Inventario_GPO.xlsx')

# ---------------------------------------------------------------
# 3b. Todos los atributos de AD de cada GPO y sus permisos (solo lectura)
# ---------------------------------------------------------------
$atributosAD = @(Get-ADObject -SearchBase "CN=Policies,CN=System,$domainDN" -SearchScope OneLevel `
    -LDAPFilter '(objectClass=groupPolicyContainer)' -Server $Servidor -Properties *)
$nombresAtr = @($atributosAD | ForEach-Object { $_.PropertyNames } |
    Where-Object { $_ -ne 'nTSecurityDescriptor' } | Sort-Object -Unique)
$filasAtr = foreach ($o in $atributosAD) {
    $h = [ordered]@{ Nombre = $o.Name; DN = $o.DistinguishedName }
    foreach ($n in $nombresAtr) {
        $v = $o.$n
        $h[$n] = if ($v -is [System.Collections.IEnumerable] -and $v -isnot [string]) {
            (@($v) | ForEach-Object { "$_" }) -join ' | '
        } else { "$v" }
    }
    [pscustomobject]$h
}
$filasAtr | Export-Csv -Path (Join-Path $CarpetaSalida 'GPO_atributos_AD.csv') -NoTypeInformation -Delimiter ';' -Encoding UTF8

$errPerm = [System.Collections.Generic.List[string]]::new()
$permisos = foreach ($g in $gpos) {
    try {
        Get-GPPermissions -Guid $g.Id -All -Domain $dnsRoot -Server $Servidor | ForEach-Object {
            [pscustomobject]@{
                GPO      = $g.DisplayName
                GUID     = $g.Id.ToString().ToUpper()
                Trustee  = $_.Trustee.Name
                Permiso  = $_.Permission
                Denegado = $_.Denied
            }
        }
    } catch {
        $errPerm.Add("$($g.DisplayName): $($_.Exception.Message)")
    }
}
$permisos | Export-Csv -Path (Join-Path $CarpetaSalida 'GPO_permisos.csv') -NoTypeInformation -Delimiter ';' -Encoding UTF8
$aplicaFilas | Export-Csv -Path (Join-Path $CarpetaSalida 'GPO_aplicacion.csv') -NoTypeInformation -Delimiter ';' -Encoding UTF8

$total       = @($inventario).Count
$sinVincular = @($inventario | Where-Object { $_.SinVincular }).Count
$conDeshab   = @($inventario | Where-Object { $_.Estado -ne 'AllSettingsEnabled' }).Count
$conWMI      = @($inventario | Where-Object { $_.FiltroWMI }).Count

$resumen = [System.Collections.Generic.List[string]]::new()
$resumen.Add("Inventario de GPO - $($ahora.ToString('yyyy-MM-dd HH:mm'))")
$resumen.Add("Dominio: $dnsRoot | Servidor: $Servidor")
$resumen.Add("GPO totales: $total")
$resumen.Add("Sin vincular a ningun dominio ni OU: $sinVincular")
$resumen.Add("Con alguna parte deshabilitada: $conDeshab")
$resumen.Add("Con filtro WMI: $conWMI")
$resumen.Add("Excel (Inventario_GPO.xlsx): $(if ($excelOk) { 'creado' } else { 'no creado; usar los CSV' })")
$resumen.Add('')
$resumen.Add('GPO sin vincular:')
$inventario | Where-Object { $_.SinVincular } |
    ForEach-Object { $resumen.Add("  $($_.Nombre) [$($_.GUID)]") }
$resumen.Add('')
$resumen.Add("Detalle por GPO (todas las configuraciones): carpeta Detalle, un HTML por GUID.")
$resumen.Add("Errores al generar detalle: $($errDetalle.Count)")
$errDetalle | ForEach-Object { $resumen.Add("  $_") }
$resumen.Add("Atributos AD de cada GPO: GPO_atributos_AD.csv ($(@($filasAtr).Count) GPO, $($nombresAtr.Count) atributos).")
$resumen.Add("Permisos y filtrado de seguridad: GPO_permisos.csv. Errores al leer permisos: $($errPerm.Count)")
$errPerm | ForEach-Object { $resumen.Add("  $_") }
$resumen.Add("GPO activas (estado habilitado y al menos un vinculo habilitado): $(@($inventario | Where-Object { $_.Activa }).Count)")
$resumen.Add("Quien aplica cada GPO (permiso Aplicar directiva): GPO_aplicacion.csv. Errores: $($errApl.Count)")
$errApl | ForEach-Object { $resumen.Add("  $_") }
$resumen | Set-Content -Path (Join-Path $CarpetaSalida 'resumen.txt') -Encoding UTF8

# ---------------------------------------------------------------
# 4. Reporte HTML interactivo (autocontenido, sin internet)
# ---------------------------------------------------------------
function Enc { param($t) [System.Net.WebUtility]::HtmlEncode([string]$t) }

function Fecha { param($f) if ($f) { ([datetime]$f).ToString('yyyy-MM-dd HH:mm') } else { '-' } }

function Enlace-Detalle {
    param([string]$Guid)
    # Enlace solo si el reporte existe; si Get-GPOReport fallo, no dejar un enlace roto
    if (Test-Path -LiteralPath (Join-Path $carpetaDetalle "$Guid.html")) {
        return "<a href=`"Detalle/$Guid.html`">ver</a>"
    }
    return '<span class="sin">sin detalle</span>'
}

function Grafico-Barras {
    param([string]$Titulo, $Items)
    $lista = @($Items)
    $max = ($lista | Measure-Object -Property Valor -Maximum).Maximum
    if (-not $max) { $max = 1 }
    $cultura = [System.Globalization.CultureInfo]::InvariantCulture
    $sbG = [System.Text.StringBuilder]::new()
    [void]$sbG.AppendLine("<div class=`"graf`"><h3>$(Enc $Titulo)</h3>")
    if ($lista.Count -eq 0) { [void]$sbG.AppendLine('<p class="sinGpo">Sin datos</p>') }
    foreach ($it in $lista) {
        $pct = (100 * [double]$it.Valor / [double]$max).ToString('0.0', $cultura)
        [void]$sbG.AppendLine("<div class=`"fila-g`"><span class=`"lbl`" title=`"$(Enc $it.Etiqueta)`">$(Enc $it.Etiqueta)</span><span class=`"barra`"><i style=`"width:$pct%`"></i></span><b>$($it.Valor)</b></div>")
    }
    [void]$sbG.AppendLine('</div>')
    return $sbG.ToString()
}

function Etiqueta-Estado {
    param([string]$Estado)
    switch ($Estado) {
        'AllSettingsEnabled'       { '<span class="tag t-ok">Habilitada</span>' }
        'UserSettingsDisabled'     { '<span class="tag t-med">Usuario deshab.</span>' }
        'ComputerSettingsDisabled' { '<span class="tag t-med">Equipo deshab.</span>' }
        'AllSettingsDisabled'      { '<span class="tag t-alto">Deshabilitada</span>' }
        default                    { Enc $Estado }
    }
}

function New-ReporteGPO {
    param([string]$Ruta)

    $estilo = @'
body{font-family:"Segoe UI",Arial,sans-serif;margin:0;background:#f4f6f9;color:#1f2937}
header{background:#1e3a5f;color:#fff;padding:20px 28px}
header h1{margin:0;font-size:22px} header p{margin:4px 0 0;opacity:.85;font-size:13px}
main{padding:20px 28px}
.cards{display:flex;gap:12px;flex-wrap:wrap;margin-bottom:20px}
.card{background:#fff;border-radius:8px;padding:14px 18px;min-width:140px;box-shadow:0 1px 3px rgba(0,0,0,.08)}
.card b{display:block;font-size:26px} .card span{font-size:12px;color:#6b7280;text-transform:uppercase}
.c-alto b{color:#b91c1c} .c-med b{color:#b45309} .c-ok b{color:#15803d}
section{background:#fff;border-radius:8px;padding:16px 18px;margin-bottom:20px;box-shadow:0 1px 3px rgba(0,0,0,.08)}
h2{font-size:17px;margin:0 0 12px}
table{width:100%;border-collapse:collapse;font-size:13px}
th,td{text-align:left;padding:7px 8px;border-bottom:1px solid #e5e7eb;vertical-align:top}
th{background:#f9fafb;position:sticky;top:0;z-index:1;cursor:pointer;user-select:none}
th:hover{background:#eef2f7}
.wrap{max-height:560px;overflow:auto}
.filtros{margin-bottom:10px;display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.filtros input{padding:6px 10px;width:280px;border:1px solid #d1d5db;border-radius:6px}
.filtros button{padding:6px 10px;border:1px solid #d1d5db;background:#fff;border-radius:6px;cursor:pointer}
.filtros button.activo{background:#1e3a5f;color:#fff;border-color:#1e3a5f}
.tag{display:inline-block;padding:1px 8px;border-radius:10px;font-size:11px;font-weight:600}
.t-ok{background:#dcfce7;color:#166534} .t-med{background:#fef3c7;color:#92400e} .t-alto{background:#fee2e2;color:#991b1b}
.sin{color:#b91c1c;font-weight:600} .mono{font-family:Consolas,monospace;font-size:12px;word-break:break-all}
.nodo{padding:4px 0 4px 8px;border-left:2px solid #d1d5db;margin:4px 0}
.gpo{font-size:13px;margin-left:18px;padding:2px 0;color:#374151}
.sinGpo{color:#9ca3af}
details{margin-left:14px;border-left:2px solid #d1d5db;padding-left:10px;margin-top:4px}
summary{cursor:pointer;padding:3px 0;font-size:14px}
.graficos{display:grid;grid-template-columns:repeat(auto-fit,minmax(440px,1fr));gap:16px}
.graf{background:#f9fafb;border-radius:8px;padding:12px 14px}
.graf h3{font-size:14px;margin:0 0 8px}
.fila-g{display:flex;align-items:center;gap:8px;margin:5px 0;font-size:12px}
.fila-g .lbl{width:210px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.fila-g .barra{flex:1;background:#e5e7eb;border-radius:4px;height:14px;overflow:hidden}
.fila-g .barra i{display:block;height:14px;background:#1e3a5f}
.fila-g b{width:60px;text-align:right}
@media (max-width:820px){.filtros input{width:100%}table{font-size:11px}th,td{padding:4px 5px}main{padding:14px}.fila-g .lbl{width:120px}}
'@

    $js = @'
let filtroActivo = 'todas';
function aplicar() {
  const q = document.getElementById('q').value.toLowerCase();
  document.querySelectorAll('#tblGPO tbody tr').forEach(tr => {
    let okF = true;
    if (filtroActivo === 'sinvincular') okF = tr.dataset.sin === '1';
    if (filtroActivo === 'deshab') okF = tr.dataset.estado !== 'AllSettingsEnabled';
    if (filtroActivo === 'wmi') okF = tr.dataset.wmi === '1';
    if (filtroActivo === 'activas') okF = tr.dataset.activa === '1';
    const okQ = tr.textContent.toLowerCase().includes(q);
    tr.style.display = (okF && okQ) ? '' : 'none';
  });
}
function filtrar(f, btn) {
  filtroActivo = f;
  document.querySelectorAll('.filtros button').forEach(b => b.classList.remove('activo'));
  btn.classList.add('activo');
  aplicar();
}
function ordenar(th) {
  const tabla = th.closest('table');
  const idx = Array.from(th.parentNode.children).indexOf(th);
  const asc = th.dataset.asc !== '1';
  th.dataset.asc = asc ? '1' : '0';
  const cuerpo = tabla.tBodies[0];
  const filas = Array.from(cuerpo.rows);
  filas.sort((a, b) => {
    const x = a.cells[idx].textContent.trim().toLowerCase();
    const y = b.cells[idx].textContent.trim().toLowerCase();
    return asc ? x.localeCompare(y, 'es', {numeric: true}) : y.localeCompare(x, 'es', {numeric: true});
  });
  filas.forEach(f => cuerpo.appendChild(f));
}
function arbolExpandir(abrir) {
  document.querySelectorAll('#arbol details').forEach(d => d.open = abrir);
}
function buscarArbol(texto) {
  const q = texto.toLowerCase();
  document.querySelectorAll('#arbol .gpo').forEach(g => {
    g.style.display = g.textContent.toLowerCase().includes(q) ? '' : 'none';
  });
  if (q) document.querySelectorAll('#arbol details').forEach(d => d.open = true);
}
function buscarTabla(idTabla, texto) {
  const q = texto.toLowerCase();
  document.querySelectorAll('#' + idTabla + ' tbody tr').forEach(tr => {
    tr.style.display = tr.textContent.toLowerCase().includes(q) ? '' : 'none';
  });
}
document.querySelectorAll('table th').forEach(th => th.addEventListener('click', () => ordenar(th)));
'@

    $total       = @($inventario).Count
    $sinVincular = @($inventario | Where-Object { $_.SinVincular }).Count
    $conDeshab   = @($inventario | Where-Object { $_.Estado -ne 'AllSettingsEnabled' }).Count
    $conWMI      = @($inventario | Where-Object { $_.FiltroWMI }).Count

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine('<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$sb.AppendLine("<title>Inventario de GPO - $(Enc $dnsRoot)</title>")
    [void]$sb.AppendLine("<style>$estilo</style></head><body>")
    [void]$sb.AppendLine("<header><h1>Inventario de GPO de Active Directory</h1>")
    [void]$sb.AppendLine("<p>Dominio: $(Enc $dnsRoot) &middot; Servidor: $(Enc $Servidor) &middot; Generado: $($ahora.ToString('yyyy-MM-dd HH:mm')) &middot; Solo lectura</p></header><main>")

    [void]$sb.AppendLine('<div class="cards">')
    [void]$sb.AppendLine("<div class=`"card`"><b>$total</b><span>GPO totales</span></div>")
    [void]$sb.AppendLine("<div class=`"card c-alto`"><b>$sinVincular</b><span>Sin vincular</span></div>")
    [void]$sb.AppendLine("<div class=`"card c-med`"><b>$conDeshab</b><span>Con parte deshabilitada</span></div>")
    [void]$sb.AppendLine("<div class=`"card c-ok`"><b>$conWMI</b><span>Con filtro WMI</span></div>")
    [void]$sb.AppendLine('</div>')

    # Arbol anidado por carpeta (OU), como la consola de GPO
    $nombrePorGuid = @{}
    foreach ($g in $gpos) { $nombrePorGuid[$g.Id.ToString().ToUpper()] = $g.DisplayName }

    $nodos = @{}
    foreach ($v in $filasVinculo) {
        $partes = @($v.Ubicacion.Split(',') | ForEach-Object { $_.Trim() })
        [array]::Reverse($partes)
        $nombreGpo = if ($nombrePorGuid.ContainsKey($v.GUID)) { $nombrePorGuid[$v.GUID] } else { $v.GUID }
        $txtEnlace = if ($v.Habilitado) { 'habilitado' } else { 'deshabilitado' }
        $txtForz   = if ($v.Forzado) { 'Si' } else { 'No' }
        $etiqueta  = "enlace $txtEnlace; forzado $txtForz"

        for ($i = 0; $i -lt $partes.Count; $i++) {
            $ruta = ($partes[0..$i] -join ' > ')
            if (-not $nodos.ContainsKey($ruta)) {
                $nodos[$ruta] = @{ Nivel = $i; Nombre = $partes[$i]; GPOs = [System.Collections.Generic.List[string]]::new() }
            }
            if ($i -eq $partes.Count - 1) { $nodos[$ruta].GPOs.Add("$nombreGpo [$etiqueta]") }
        }
    }

    # Relacion padre -> hijos para anidar el arbol
    $hijos = @{}
    foreach ($k in $nodos.Keys) {
        $padre = if ($k.Contains(' > ')) { $k.Substring(0, $k.LastIndexOf(' > ')) } else { '' }
        if (-not $hijos.ContainsKey($padre)) { $hijos[$padre] = [System.Collections.Generic.List[string]]::new() }
        $hijos[$padre].Add($k)
    }

    function Render-Arbol {
        param([string]$Ruta)
        $n = $nodos[$Ruta]
        $tipo      = if ($n.Nombre -like 'DC=*') { 'Dominio' } elseif ($n.Nombre -like 'OU=*') { 'OU' } else { 'Contenedor' }
        $nombreVis = $n.Nombre -replace '^(OU|DC|CN)=', ''
        $cant      = $n.GPOs.Count
        [void]$sb.AppendLine("<details open><summary><b>$(Enc $nombreVis)</b> <span class=`"mono`">($tipo)</span> <span class=`"mono`">[$cant GPO]</span></summary>")
        foreach ($x in $n.GPOs) { [void]$sb.AppendLine("<div class=`"gpo`">$(Enc $x)</div>") }
        if ($hijos.ContainsKey($Ruta)) {
            foreach ($h in ($hijos[$Ruta] | Sort-Object)) { Render-Arbol -Ruta $h }
        }
        [void]$sb.AppendLine('</details>')
    }

    # Datos para los graficos
    $porEstado = @($inventario | Group-Object Estado | ForEach-Object { [pscustomobject]@{ Etiqueta = $_.Name; Valor = $_.Count } } | Sort-Object Valor -Descending)
    $porAnio = @($inventario | Where-Object { $_.Modificada } | Group-Object { ([datetime]$_.Modificada).Year } |
        ForEach-Object { [pscustomobject]@{ Etiqueta = $_.Name; Valor = $_.Count } } | Sort-Object { [int]$_.Etiqueta })
    $porEnlace = @(
        [pscustomobject]@{ Etiqueta = 'Habilitados'; Valor = @($filasVinculo | Where-Object { $_.Habilitado }).Count }
        [pscustomobject]@{ Etiqueta = 'Deshabilitados'; Valor = @($filasVinculo | Where-Object { -not $_.Habilitado }).Count }
        [pscustomobject]@{ Etiqueta = 'Forzados'; Valor = @($filasVinculo | Where-Object { $_.Forzado }).Count }
    )
    $porOU = @($filasVinculo | Group-Object Ubicacion | ForEach-Object { [pscustomobject]@{ Etiqueta = $_.Name; Valor = $_.Count } } |
        Sort-Object Valor -Descending | Select-Object -First 10)
    $porUsuarios = @($aplicaFilas | Group-Object GUID | ForEach-Object {
        $suma = ($_.Group | Measure-Object -Property CantUsuarios -Sum).Sum
        [pscustomobject]@{ Etiqueta = $nombresGpo[$_.Name]; Valor = [int]$suma }
    } | Sort-Object Valor -Descending | Select-Object -First 10)

    [void]$sb.AppendLine('<section><h2>Graficos</h2><div class="graficos">')
    [void]$sb.AppendLine((Grafico-Barras -Titulo 'GPO por estado' -Items $porEstado))
    [void]$sb.AppendLine((Grafico-Barras -Titulo 'GPO por ano de modificacion' -Items $porAnio))
    [void]$sb.AppendLine((Grafico-Barras -Titulo 'Vinculos habilitados, deshabilitados y forzados' -Items $porEnlace))
    [void]$sb.AppendLine((Grafico-Barras -Titulo 'OU y dominios con mas GPO vinculadas (top 10)' -Items $porOU))
    [void]$sb.AppendLine((Grafico-Barras -Titulo 'GPO que mas usuarios reciben (top 10)' -Items $porUsuarios))
    [void]$sb.AppendLine('</div></section>')

    [void]$sb.AppendLine('<section><h2>Arbol por carpeta (OU), como en la consola de GPO</h2>')
    [void]$sb.AppendLine('<div class="filtros"><input placeholder="Buscar GPO en el arbol" oninput="buscarArbol(this.value)"><button onclick="arbolExpandir(true)">Expandir todo</button><button onclick="arbolExpandir(false)">Contraer todo</button></div>')
    [void]$sb.AppendLine('<div class="wrap" id="arbol">')
    if ($hijos.ContainsKey('')) {
        foreach ($r in ($hijos[''] | Sort-Object)) { Render-Arbol -Ruta $r }
    }
    $sinVinc = @($inventario | Where-Object { $_.SinVincular })
    [void]$sb.AppendLine("<details open><summary><b>Objetos de directiva de grupo sin vincular</b> <span class=`"mono`">[$($sinVinc.Count)]</span></summary>")
    foreach ($x in $sinVinc) { [void]$sb.AppendLine("<div class=`"gpo sinGpo`">$(Enc $x.Nombre)</div>") }
    [void]$sb.AppendLine('</details></div></section>')

    # Tabla de GPO
    [void]$sb.AppendLine('<section><h2>GPO</h2>')
    [void]$sb.AppendLine('<div class="filtros"><input id="q" placeholder="Buscar GPO, GUID, OU..." oninput="aplicar()">')
    [void]$sb.AppendLine("<button class=`"activo`" onclick=`"filtrar('todas',this)`">Todas</button>")
    [void]$sb.AppendLine("<button onclick=`"filtrar('activas',this)`">Activas</button>")
    [void]$sb.AppendLine("<button onclick=`"filtrar('sinvincular',this)`">Sin vincular</button>")
    [void]$sb.AppendLine("<button onclick=`"filtrar('deshab',this)`">Con deshabilitada</button>")
    [void]$sb.AppendLine("<button onclick=`"filtrar('wmi',this)`">Con filtro WMI</button>")
    [void]$sb.AppendLine('</div><div class="wrap"><table id="tblGPO"><thead><tr><th>Nombre</th><th>Estado</th><th>Creada</th><th>Modificada</th><th>Propietario</th><th>Filtro WMI</th><th>Vinculos</th><th>Ubicaciones</th><th>GUID</th><th>Descripcion</th><th>Version usuario</th><th>Version equipo</th><th>Activa</th><th>Aplica a</th><th>Detalle</th></tr></thead><tbody>')

    foreach ($g in $inventario) {
        $sinTxt  = if ($g.SinVincular) { '<span class="sin">Sin vincular</span>' } else { [string]$g.Vinculos }
        $sinData = if ($g.SinVincular) { '1' } else { '0' }
        $wmiData = if ($g.FiltroWMI) { '1' } else { '0' }
        $actData = if ($g.Activa) { '1' } else { '0' }
        $activaTxt = if ($g.Activa) { '<span class="tag t-ok">Si</span>' } else { 'No' }
        [void]$sb.AppendLine("<tr data-sin=`"$sinData`" data-wmi=`"$wmiData`" data-estado=`"$(Enc $g.Estado)`" data-activa=`"$actData`"><td>$(Enc $g.Nombre)</td><td>$(Etiqueta-Estado $g.Estado)</td><td>$(Fecha $g.Creada)</td><td>$(Fecha $g.Modificada)</td><td>$(Enc $g.Propietario)</td><td>$(Enc $g.FiltroWMI)</td><td>$sinTxt</td><td class=`"mono`">$(Enc $g.Ubicaciones)</td><td class=`"mono`">$(Enc $g.GUID)</td><td>$(Enc $g.Descripcion)</td><td>$($g.VersionUsuario)</td><td>$($g.VersionEquipo)</td><td>$activaTxt</td><td>$(Enc $g.AplicaA)</td><td>$(Enlace-Detalle $g.GUID)</td></tr>")
    }
    [void]$sb.AppendLine('</tbody></table></div></section>')

    # Tabla de vinculos
    [void]$sb.AppendLine('<section><h2>Vinculos (dominio y OU)</h2><div class="filtros"><input placeholder="Filtrar vinculos" oninput="buscarTabla(''tblVinc'',this.value)"></div><div class="wrap"><table id="tblVinc"><thead><tr><th>GUID</th><th>Ubicacion</th><th>Enlace habilitado</th><th>Forzado</th></tr></thead><tbody>')
    foreach ($v in $filasVinculo) {
        $hab = if ($v.Habilitado) { '<span class="tag t-ok">Si</span>' } else { '<span class="tag t-med">No</span>' }
        $for = if ($v.Forzado) { '<span class="tag t-alto">Si</span>' } else { 'No' }
        [void]$sb.AppendLine("<tr><td class=`"mono`">$(Enc $v.GUID)</td><td class=`"mono`">$(Enc $v.Ubicacion)</td><td>$hab</td><td>$for</td></tr>")
    }
    [void]$sb.AppendLine('</tbody></table></div></section>')

    [void]$sb.AppendLine('<section><h2>Usuarios y grupos que aplican cada GPO</h2><p style="font-size:12px;color:#6b7280">Permiso Aplicar directiva de grupo (filtrado de seguridad). Clic en una GPO para ver a quien aplica.</p>')
    foreach ($g in $inventario) {
        $filasAp = @($aplicaFilas | Where-Object { $_.GUID -eq $g.GUID })
        [void]$sb.AppendLine("<details><summary>$(Enc $g.Nombre) <span class=`"mono`">[$($filasAp.Count) trustees]</span></summary><div class=`"wrap`"><table><thead><tr><th>Tipo</th><th>Grupo o usuario</th><th>Cant. usuarios</th><th>Usuarios</th></tr></thead><tbody>")
        foreach ($a in $filasAp) {
            [void]$sb.AppendLine("<tr><td>$(Enc $a.Tipo)</td><td>$(Enc $a.Trustee)</td><td>$($a.CantUsuarios)</td><td class=`"mono`">$(Enc $a.Usuarios)</td></tr>")
        }
        [void]$sb.AppendLine('</tbody></table></div></details>')
    }
    [void]$sb.AppendLine('</section>')
    [void]$sb.AppendLine("<p style=`"font-size:12px;color:#6b7280`">Haz clic en un encabezado para ordenar. Los CSV con los mismos datos estan en la misma carpeta.</p>")
        [void]$sb.AppendLine('<section><h2>Atributos de AD por GPO</h2><p style="font-size:12px;color:#6b7280">Clic en una GPO para ver todos sus atributos.</p>')
    foreach ($fila in $filasAtr) {
        [void]$sb.AppendLine("<details><summary>$(Enc $fila.Nombre) <span class=`"mono`">$(Enc $fila.DN)</span></summary><div class=`"wrap`"><table><thead><tr><th>Atributo</th><th>Valor</th></tr></thead><tbody>")
        foreach ($prop in $fila.PSObject.Properties) {
            if ($prop.Name -notin @('Nombre','DN') -and [string]$prop.Value -ne '') {
                [void]$sb.AppendLine("<tr><td>$(Enc $prop.Name)</td><td class=`"mono`">$(Enc $prop.Value)</td></tr>")
            }
        }
        [void]$sb.AppendLine('</tbody></table></div></details>')
    }
    [void]$sb.AppendLine('</section>')
    [void]$sb.AppendLine("<script>$js</script></main></body></html>")

    Set-Content -Path $Ruta -Value $sb.ToString() -Encoding UTF8
}

$rutaHtml = Join-Path $CarpetaSalida 'reporte_GPO.html'
New-ReporteGPO -Ruta $rutaHtml

Write-Host ''
Write-Host "Inventario terminado. Archivos en: $CarpetaSalida" -ForegroundColor Green
Get-Content (Join-Path $CarpetaSalida 'resumen.txt')
try { Start-Process $rutaHtml } catch { }
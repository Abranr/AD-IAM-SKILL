# Clasificar-OUs.ps1
# SOLO LECTURA: usa unicamente Get-AD* y Export-Csv/WriteAllText sobre archivos locales.
# No crea, modifica, mueve ni borra nada en Active Directory.
# Requiere el modulo ActiveDirectory (RSAT) y autorizacion de TI para usar PowerShell.
# Uso:  .\Clasificar-OUs.ps1
#       .\Clasificar-OUs.ps1 -Base "OU=Algo,DC=empresa,DC=local"

param(
    [string]$Base = (Get-ADDomain).DistinguishedName
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

# ---- Hora de Guatemala (UTC-6, sin horario de verano) ----
$tz = [System.TimeZoneInfo]::FindSystemTimeZoneById('Central America Standard Time')
$ahora = [System.TimeZoneInfo]::ConvertTimeFromUtc((Get-Date).ToUniversalTime(), $tz)
$stamp = $ahora.ToString('yyyyMMdd_HHmmss')
$fecha = $ahora.ToString('dd/MM/yyyy HH:mm:ss')

$out = Join-Path $env:USERPROFILE 'Downloads\AD_OUs'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$csvPath  = Join-Path $out "OUs_clasificadas_$stamp.csv"
$htmlPath = Join-Path $out "Reporte_OUs_$stamp.html"

# ---- Categorias por palabra clave en el nombre (la primera que coincida gana) ----
$cats = [ordered]@{
    'Controladores de dominio'      = 'Controller'
    'Administracion / privilegiada' = 'Admins|Administradores|Administrators|Privileg|Tier'
    'Cuentas de servicio'           = 'Servicio|Service|Svc'
    'Servidores'                    = 'Servidor|Server'
    'Equipos'                       = 'Equipo|Computer|Workstation|Estacion|Laptop'
    'Usuarios'                      = 'Usuario|User|Personal|Empleado|Staff'
    'Grupos'                        = 'Grupo|Group'
    'Deshabilitadas / baja'         = 'Deshab|Disab|Baja|Inactiv|Retir|Archivo|Cuarentena'
}
$catDefault = 'Departamento u otra - revisar'

function Get-Categoria([string]$nombre) {
    foreach ($k in $cats.Keys) {
        if ($nombre -match $cats[$k]) { return $k }
    }
    return $catDefault
}

Write-Host "Consultando OUs bajo: $Base"
$ous = @(Get-ADOrganizationalUnit -Filter * -SearchBase $Base -SearchScope Subtree -Properties Name, DistinguishedName)
if ($ous.Count -eq 0) {
    throw "No se obtuvieron OUs. Revise la conexion al dominio y el DN base."
}

# ---- Una fila por OU ----
$filas = foreach ($ou in $ous) {
    $dn = $ou.DistinguishedName

    # Ruta relativa al dominio, de hoja a raiz (ej. Compras/Ventas)
    $rel = $dn
    if ($dn.EndsWith(",$Base")) {
        $rel = $dn.Substring(0, $dn.Length - $Base.Length - 1)
    }
    $partes = @($rel -split ',' | Where-Object { $_ -like 'OU=*' } | ForEach-Object { $_.Substring(3) })
    $ruta  = $partes -join '/'
    $nivel = $partes.Count

    # Objetos directos dentro de la OU (no anidados)
    $nu = @(Get-ADUser     -SearchBase $dn -SearchScope OneLevel -Filter *).Count
    $ne = @(Get-ADComputer -SearchBase $dn -SearchScope OneLevel -Filter *).Count
    $ng = @(Get-ADGroup    -SearchBase $dn -SearchScope OneLevel -Filter *).Count

    $estado = if (($nu + $ne + $ng) -eq 0) { 'Vacia' } else { 'Con objetos' }

    [pscustomobject]@{
        Nombre            = $ou.Name
        Ruta              = $ruta
        Nivel             = $nivel
        Categoria         = (Get-Categoria $ou.Name)
        UsuariosDirectos  = $nu
        EquiposDirectos   = $ne
        GruposDirectos    = $ng
        Estado            = $estado
        DN                = $dn
    }
}

# ---- CSV (punto y coma, UTF-8 con BOM para Excel) ----
$filas | Export-Csv -Path $csvPath -NoTypeInformation -Delimiter ';' -Encoding UTF8

# ---- HTML ----
function Enc([object]$v) { [System.Net.WebUtility]::HtmlEncode([string]$v) }

$resumenFilas = foreach ($k in (@($cats.Keys) + $catDefault)) {
    $n = @($filas | Where-Object { $_.Categoria -eq $k }).Count
    "<tr><td>$(Enc $k)</td><td>$n</td></tr>"
}

$detalleFilas = foreach ($f in ($filas | Sort-Object Ruta)) {
    "<tr><td>$(Enc $f.Nombre)</td><td>$(Enc $f.Ruta)</td><td>$($f.Nivel)</td><td>$(Enc $f.Categoria)</td><td>$($f.UsuariosDirectos)</td><td>$($f.EquiposDirectos)</td><td>$($f.GruposDirectos)</td><td>$(Enc $f.Estado)</td><td>$(Enc $f.DN)</td></tr>"
}

$html = @"
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Reporte de OUs</title>
<style>
body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433}
.top{background:#1f3a5f;color:#ffffff;padding:18px 28px}
.top h1{margin:0 0 6px 0;font-size:22px}
.top p{margin:0;font-size:13px;opacity:0.9}
.wrap{padding:20px 28px}
h2{font-size:16px;color:#1f3a5f;border-bottom:2px solid #1f3a5f;padding-bottom:4px;margin-top:26px}
table{border-collapse:collapse;width:100%;background:#ffffff;font-size:13px}
th{background:#dfe6f1;text-align:left;padding:7px 9px;border:1px solid #c5cfdf;cursor:pointer;user-select:none}
th:hover{background:#cfdcee}
td{padding:6px 9px;border:1px solid #dde3ec;vertical-align:top}
.nota{font-size:12px;color:#555;margin-top:14px}
@media (max-width:820px){table{font-size:11px}th,td{padding:4px 5px}.wrap{padding:14px}}
</style>
</head>
<body>
<div class="top">
<h1>Reporte de Unidades Organizativas (OU)</h1>
<p>Generado: $fecha | Dominio: $(Enc $Base) | Solo lectura | OUs analizadas: $($filas.Count)</p>
</div>
<div class="wrap">
<h2>Resumen por categoria</h2>
<table>
<tr><th>Categoria</th><th>OUs</th></tr>
$($resumenFilas -join "`n")
</table>
<h2>Detalle por OU</h2>
<table>
<tr><th>Nombre</th><th>Ruta (hoja a raiz)</th><th>Nivel</th><th>Categoria</th><th>Usuarios directos</th><th>Equipos directos</th><th>Grupos directos</th><th>Estado</th><th>DN</th></tr>
$($detalleFilas -join "`n")
</table>
<p class="nota">La categoria se asigna por el nombre de la OU y es orientativa. Revise las que aparecen como "revisar". Nivel 1 = directamente bajo el dominio.</p>
</div>
<script>
(function(){
function clave(td){return td?td.textContent.trim():"";}
document.querySelectorAll("table").forEach(function(t){
  var ths=t.querySelectorAll("th");
  ths.forEach(function(th,idx){
    th.addEventListener("click",function(){
      var tbody=t.tBodies[0]; if(!tbody) return;
      var asc=th.getAttribute("data-asc")!=="1";
      ths.forEach(function(h){h.removeAttribute("data-asc")});
      th.setAttribute("data-asc",asc?"1":"0");
      var filas=Array.prototype.slice.call(tbody.rows);
      filas.sort(function(a,b){
        var x=clave(a.cells[idx]).toLowerCase();
        var y=clave(b.cells[idx]).toLowerCase();
        var nx=parseFloat(x.replace(",","."));
        var ny=parseFloat(y.replace(",","."));
        if(!isNaN(nx)&&!isNaN(ny)&&x!==""&&y!=="") return asc?nx-ny:ny-nx;
        return asc?x.localeCompare(y,"es"):y.localeCompare(x,"es");
      });
      filas.forEach(function(f){tbody.appendChild(f)});
    });
  });
});
})();
</script>
</body>
</html>
"@

[System.IO.File]::WriteAllText($htmlPath, $html, (New-Object System.Text.UTF8Encoding $true))

Write-Host ""
Write-Host "Listo. OUs analizadas: $($filas.Count)"
Write-Host "CSV : $csvPath"
Write-Host "HTML: $htmlPath"
Start-Process $htmlPath
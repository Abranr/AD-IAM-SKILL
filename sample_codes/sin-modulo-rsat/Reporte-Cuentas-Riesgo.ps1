# Reporte-Cuentas-Riesgo.ps1
# SOLO LECTURA: usa unicamente Get-AD*. No crea, modifica, mueve ni borra nada en AD.
# Escribe el HTML solo en la carpeta local Descargas\AD_Cuentas_Riesgo.
# Requiere el modulo ActiveDirectory (RSAT) y autorizacion de TI para usar PowerShell.
# Uso:  .\Reporte-Cuentas-Riesgo.ps1
#       .\Reporte-Cuentas-Riesgo.ps1 -Base "DC=empresa,DC=local"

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

$out = Join-Path $env:USERPROFILE 'Downloads\AD_Cuentas_Riesgo'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$htmlPath = Join-Path $out "Reporte_Cuentas_Riesgo_$stamp.html"

$limiteUsuario = (Get-Date).AddDays(-42)   # 6 semanas
$limiteEquipo  = (Get-Date).AddDays(-84)   # 12 semanas

function Enc([object]$v) { [System.Net.WebUtility]::HtmlEncode([string]$v) }
function Ou([string]$dn) {
    $i = $dn.IndexOf(',')
    if ($i -gt 0) { $dn.Substring($i + 1) } else { '' }
}
function Nombre([string]$dn) {
    $p = $dn.Split(',')[0]
    if ($p -like 'CN=*') { $p.Substring(3) } else { $p }
}
function Ultimo($o) {
    if ($o.LastLogonDate) { $o.LastLogonDate.ToString('dd/MM/yyyy') } else { 'Nunca / sin dato' }
}

function Seccion([string]$titulo, $items, [string]$tipo, [bool]$conUltimo) {
    $lista = @($items)
    $h = New-Object System.Collections.Generic.List[string]
    $h.Add("<h2>$(Enc $titulo)</h2>")
    if ($lista.Count -eq 0) {
        $h.Add("<p class='vacio'>Sin resultados</p>")
        return ($h -join "`r`n")
    }
    if ($conUltimo) {
        $h.Add('<table><tr><th>Nombre</th><th>Tipo</th><th>OU / contenedor</th><th>Ultimo inicio de sesion</th></tr>')
    } else {
        $h.Add('<table><tr><th>Nombre</th><th>Tipo</th><th>OU / contenedor</th></tr>')
    }
    foreach ($o in ($lista | Sort-Object DistinguishedName)) {
        if ($conUltimo) {
            $h.Add("<tr><td>$(Enc (Nombre $o.DistinguishedName))</td><td>$tipo</td><td>$(Enc (Ou $o.DistinguishedName))</td><td>$(Ultimo $o)</td></tr>")
        } else {
            $h.Add("<tr><td>$(Enc (Nombre $o.DistinguishedName))</td><td>$tipo</td><td>$(Enc (Ou $o.DistinguishedName))</td></tr>")
        }
    }
    $h.Add('</table>')
    return ($h -join "`r`n")
}

Write-Host "Consultando AD bajo: $Base"

Write-Host "  [1/5] Cuentas deshabilitadas..."
$s1 = Get-ADUser -Filter 'Enabled -eq $false' -SearchBase $Base -SearchScope Subtree -Properties LastLogonDate

Write-Host "  [2/5] Contrasena que nunca expira..."
$s2 = Get-ADUser -Filter 'PasswordNeverExpires -eq $true -and Enabled -eq $true' -SearchBase $Base -SearchScope Subtree -Properties LastLogonDate

Write-Host "  [3/5] Usuarios sin inicio de sesion (6 semanas o mas)..."
$s3 = Get-ADUser -Filter * -SearchBase $Base -SearchScope Subtree -Properties LastLogonDate |
    Where-Object { -not $_.LastLogonDate -or $_.LastLogonDate -lt $limiteUsuario }

Write-Host "  [4/5] Equipos sin inicio de sesion (12 semanas o mas)..."
$s4 = Get-ADComputer -Filter * -SearchBase $Base -SearchScope Subtree -Properties LastLogonDate |
    Where-Object { -not $_.LastLogonDate -or $_.LastLogonDate -lt $limiteEquipo }

Write-Host "  [5/5] Cuentas de servicio (svc*)..."
$s5 = Get-ADUser -Filter "SamAccountName -like 'svc*'" -SearchBase $Base -SearchScope Subtree -Properties LastLogonDate

$cuerpo = @(
    (Seccion '1. Cuentas deshabilitadas'                          $s1 'Deshabilitada'      $true),
    (Seccion '2. Contrasena que nunca expira'                     $s2 'Nunca expira'       $true),
    (Seccion '3. Usuarios sin inicio de sesion (6 semanas o mas)' $s3 'Usuario inactivo'   $true),
    (Seccion '4. Equipos sin inicio de sesion (12 semanas o mas)' $s4 'Equipo inactivo'    $true),
    (Seccion '5. Cuentas de servicio (svc*)'                      $s5 'Cuenta de servicio' $true)
) -join "`r`n"

$css = @"
body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433}
.top{background:#1f3a5f;color:#ffffff;padding:18px 28px}
.top h1{margin:0 0 6px 0;font-size:22px}
.top p{margin:0;font-size:13px;opacity:0.9}
main{padding:20px 28px}
h2{font-size:16px;color:#1f3a5f;border-bottom:2px solid #1f3a5f;padding-bottom:4px;margin-top:26px}
table{border-collapse:collapse;width:100%;background:#ffffff;font-size:13px}
th{background:#dfe6f1;text-align:left;padding:7px 9px;border:1px solid #c5cfdf;cursor:pointer;user-select:none}
th:hover{background:#cfdcee}
td{padding:6px 9px;border:1px solid #dde3ec;vertical-align:top}
.vacio{color:#777;font-style:italic}
.nota{font-size:12px;color:#555;margin-top:14px}
@media (max-width:820px){table{font-size:11px}th,td{padding:4px 5px}main{padding:14px}}
"@

$html = @"
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Reporte de cuentas de riesgo</title>
<style>
$css
</style>
</head>
<body>
<div class="top">
<h1>Reporte de cuentas de riesgo (solo lectura)</h1>
<p>Generado: $fecha | Dominio: $(Enc $Base)</p>
</div>
<main>
$cuerpo
<p class="nota">Notas: la fecha de ultimo inicio de sesion en AD es aproximada (puede tener un margen de unas dos semanas). Las cuentas deshabilitadas que aun pertenezcan a grupos privilegiados se revisan en el reporte de administradores.</p>
</main>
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
Write-Host "Listo."
Write-Host "HTML: $htmlPath"
Start-Process $htmlPath
# Leer-Usuarios-Equipos.ps1
# SOLO LECTURA: solo usa Get-ADUser, Get-ADComputer, Get-ADGroup y Get-ADGroupMember.
# No modifica nada en Active Directory. Requiere el modulo ActiveDirectory (RSAT) y autorizacion de TI.
# Genera: usuarios CSV, equipos CSV y un HTML interactivo con todos los datos.

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$carpeta = Join-Path $env:USERPROFILE 'Downloads\AD_Objetos'
New-Item -ItemType Directory -Force -Path $carpeta | Out-Null
$sello  = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
$ahora  = Get-Date

# Grupos de alto privilegio (nombres en ingles y en espanol)
$privNombres = @(
    'Enterprise Admins', 'Admins. de empresas', 'Schema Admins', 'Admins. de esquema',
    'Domain Admins', 'Admins. del dominio', 'Administrators', 'Administradores',
    'Account Operators', 'Operadores de cuentas', 'Server Operators', 'Operadores de servidores',
    'Backup Operators', 'Operadores de copia de seguridad', 'Print Operators', 'Operadores de impresion',
    'DnsAdmins', 'Group Policy Creator Owners', 'Propietarios del creador de directivas de grupo'
)

function OU-De([string]$dn) {
    $partes = @($dn -split ',' | Where-Object { $_ -like 'OU=*' } | ForEach-Object { $_.Substring(3) })
    [array]::Reverse($partes)
    $partes -join ' > '
}

# Convierte un DN de grupo en "Nombre del grupo (OU donde esta)"
function GrupoConOU([string]$dn) {
    if ($dn -match '^CN=(.+?),(.*)$') { return "$($matches[1]) (" + (OU-De $matches[2]) + ")" }
    return $dn
}

# Miembros recursivos de los grupos de alto privilegio: DN usuario -> lista de grupos
Write-Host 'Calculando miembros de grupos de alto privilegio (solo lectura)...'
$altoPriv = @{}
foreach ($gn in $privNombres) {
    try { $grp = Get-ADGroup -Identity $gn -ErrorAction Stop } catch { continue }
    foreach ($m in @(Get-ADGroupMember -Identity $grp -Recursive | Where-Object { $_.objectClass -eq 'user' })) {
        if (-not $altoPriv.ContainsKey($m.distinguishedName)) {
            $altoPriv[$m.distinguishedName] = New-Object System.Collections.Generic.List[string]
        }
        $altoPriv[$m.distinguishedName].Add($gn)
    }
}

Write-Host 'Leyendo usuarios (solo lectura)...'
$usuarios = Get-ADUser -Filter * -Properties DisplayName, GivenName, Surname, Description, Office,
    OfficePhone, EmailAddress, HomePage, Department, UserPrincipalName, Enabled, LastLogonDate,
    whenCreated, MemberOf, DistinguishedName |
    Select-Object @{n='Usuario';e={$_.SamAccountName}},
                  @{n='Nombre';e={$_.DisplayName}},
                  @{n='NombrePila';e={$_.GivenName}},
                  @{n='Apellidos';e={$_.Surname}},
                  @{n='Descripcion';e={$_.Description}},
                  @{n='Oficina';e={$_.Office}},
                  @{n='Telefono';e={$_.OfficePhone}},
                  @{n='Correo';e={$_.EmailAddress}},
                  @{n='PaginaWeb';e={$_.HomePage}},
                  @{n='Gerencia';e={$_.Department}},
                  @{n='UPN';e={$_.UserPrincipalName}},
                  @{n='Habilitada';e={if ($_.Enabled) {'Si'} else {'No'}}},
                  @{n='UltimoInicio';e={if ($_.LastLogonDate) {$_.LastLogonDate.ToString('dd/MM/yyyy HH:mm')} else {'Nunca'}}},
                  @{n='DiasSinConectarse';e={if ($_.LastLogonDate) {[int]($ahora - $_.LastLogonDate).TotalDays} else {'Nunca'}}},
                  @{n='FechaCreacion';e={if ($_.whenCreated) {$_.whenCreated.ToString('dd/MM/yyyy HH:mm')} else {''}}},
                  @{n='NumGrupos';e={@($_.MemberOf).Count}},
                  @{n='GruposDirectos';e={(@($_.MemberOf) | ForEach-Object { GrupoConOU $_ }) -join ' | '}},
                  @{n='AltoPrivilegio';e={if ($altoPriv.ContainsKey($_.DistinguishedName)) {'Si'} else {'No'}}},
                  @{n='GruposAltoPrivilegio';e={if ($altoPriv.ContainsKey($_.DistinguishedName)) {($altoPriv[$_.DistinguishedName] | Sort-Object -Unique) -join ' | '} else {''}}},
                  @{n='OU';e={OU-De $_.DistinguishedName}},
                  DistinguishedName |
    Sort-Object Usuario

Write-Host 'Leyendo equipos (solo lectura)...'
$equipos = Get-ADComputer -Filter * -Properties Description, OperatingSystem, OperatingSystemVersion,
    Enabled, LastLogonDate, whenCreated, DistinguishedName |
    Select-Object @{n='Equipo';e={$_.Name}},
                  @{n='Descripcion';e={$_.Description}},
                  @{n='SistemaOperativo';e={$_.OperatingSystem}},
                  @{n='VersionSO';e={$_.OperatingSystemVersion}},
                  @{n='Habilitado';e={if ($_.Enabled) {'Si'} else {'No'}}},
                  @{n='UltimoInicio';e={if ($_.LastLogonDate) {$_.LastLogonDate.ToString('dd/MM/yyyy HH:mm')} else {'Nunca'}}},
                  @{n='DiasSinConectarse';e={if ($_.LastLogonDate) {[int]($ahora - $_.LastLogonDate).TotalDays} else {'Nunca'}}},
                  @{n='FechaCreacion';e={if ($_.whenCreated) {$_.whenCreated.ToString('dd/MM/yyyy HH:mm')} else {''}}},
                  @{n='OU';e={OU-De $_.DistinguishedName}},
                  DistinguishedName |
    Sort-Object Equipo

$fU = Join-Path $carpeta "usuarios_$sello.csv"
$fE = Join-Path $carpeta "equipos_$sello.csv"
$usuarios | Select-Object * -ExcludeProperty DistinguishedName | Export-Csv -Path $fU -NoTypeInformation -Encoding UTF8 -Delimiter ';'
$equipos  | Select-Object * -ExcludeProperty DistinguishedName | Export-Csv -Path $fE -NoTypeInformation -Encoding UTF8 -Delimiter ';'

# ---------- HTML interactivo con todos los datos ----------
$usrJson = ConvertTo-Json -InputObject @($usuarios) -Depth 3 -Compress
$eqJson  = ConvertTo-Json -InputObject @($equipos)  -Depth 3 -Compress
$usrJson = $usrJson -replace '</', '<\/'
$eqJson  = $eqJson  -replace '</', '<\/'

$plantilla = @'
<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Usuarios y equipos de AD</title>
<style>
body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433;font-size:14px}
.top{background:#1f3a5f;color:#fff;padding:18px 28px}
.top h1{margin:0 0 6px 0;font-size:22px}
.top p{margin:0;font-size:13px;opacity:.9}
main{padding:20px 28px}
h2{font-size:16px;color:#1f3a5f;border-bottom:2px solid #1f3a5f;padding-bottom:4px;margin-top:26px}
.ctl{display:flex;gap:12px;align-items:center;margin:10px 0 6px}
.ctl input{padding:6px 8px;border:1px solid #c5cfdf;border-radius:6px;min-width:300px;font-size:13px}
.res{font-size:13px;color:#44506a;margin:4px 0 8px}
.tabla{overflow:auto;background:#fff;border:1px solid #dde3ec;margin-bottom:16px;max-height:70vh}
table{border-collapse:collapse;width:100%;font-size:12px}
th{background:#dfe6f1;text-align:left;padding:7px 8px;border:1px solid #c5cfdf;cursor:pointer;white-space:nowrap;position:sticky;top:0}
td{padding:5px 8px;border-bottom:1px solid #eef1f6;white-space:nowrap;max-width:420px;overflow:hidden;text-overflow:ellipsis}
td.alto{color:#8a1c1c;font-weight:bold}
tr:hover td{background:#f7f9fc}
.arbol details{margin-left:16px;border-left:1px dotted #c5cfdf;padding-left:6px}
.arbol summary{cursor:pointer;padding:4px 0;font-weight:bold;color:#1f3a5f}
.obj{font-size:12px;padding:3px 0 3px 22px;border-bottom:1px solid #eef1f6}
.obj.alto{color:#8a1c1c;font-weight:bold}
@media (max-width:820px){.ctl input{min-width:0;width:100%}table{font-size:11px}th,td{padding:4px 5px}main{padding:14px}}
</style></head><body>
<div class="top"><h1>Usuarios y equipos de Active Directory (solo lectura)</h1><p>Generado: __FECHA__</p></div>
<main>
<h2>Usuarios</h2>
<div class="ctl"><input id="tUQ" type="text" placeholder="Buscar usuario, nombre, descripcion, grupo, OU..."></div>
<div class="res" id="tUR"></div>
<div class="tabla"><table id="tU"><thead><tr></tr></thead><tbody></tbody></table></div>

<h2>Equipos</h2>
<div class="ctl"><input id="tEQ" type="text" placeholder="Buscar equipo, sistema operativo, OU..."></div>
<div class="res" id="tER"></div>
<div class="tabla"><table id="tE"><thead><tr></tr></thead><tbody></tbody></table></div>
<h2>Por carpeta (OU), como en Usuarios y equipos de AD</h2>
<div class="ctl"><input id="arQ" type="text" placeholder="Buscar dentro del arbol..."></div>
<div class="res" id="arR"></div>
<div class="arbol" id="arbol"></div>
</main>
<script>
var USUARIOS = __USR__;
var EQUIPOS = __EQ__;
function tabla(id, datos, cols) {
  var t = document.getElementById(id), tr = t.querySelector('thead tr'), tb = t.querySelector('tbody');
  var st = { c: 0, d: false };
  function txt(d, k) { return d[k] == null ? '' : String(d[k]); }
  cols.forEach(function (c, i) {
    var th = document.createElement('th');
    th.textContent = c[1];
    th.onclick = function () { st.d = (st.c === i) ? !st.d : false; st.c = i; pinta(); };
    tr.appendChild(th);
  });
  function pinta() {
    var q = document.getElementById(id + 'Q').value.toLowerCase();
    var L = datos.filter(function (d) {
      return cols.map(function (c) { return txt(d, c[0]); }).join(' ').toLowerCase().indexOf(q) >= 0;
    });
    var k = cols[st.c][0];
    L.sort(function (a, b) { return (st.d ? -1 : 1) * txt(a, k).localeCompare(txt(b, k), 'es', { numeric: true }); });
    tb.textContent = '';
    L.forEach(function (d) {
      var r = document.createElement('tr');
      cols.forEach(function (c) {
        var td = document.createElement('td');
        td.textContent = txt(d, c[0]);
        td.title = txt(d, c[0]);
        if (c[0] === 'AltoPrivilegio' && txt(d, c[0]) === 'Si') { td.className = 'alto'; }
        r.appendChild(td);
      });
      tb.appendChild(r);
    });
    document.getElementById(id + 'R').textContent = 'Mostrando ' + L.length + ' de ' + datos.length;
  }
  document.getElementById(id + 'Q').oninput = pinta;
  pinta();
}
tabla('tU', USUARIOS, [
  ['Usuario','Usuario'], ['Nombre','Nombre'], ['NombrePila','Nombre de pila'], ['Apellidos','Apellidos'],
  ['Descripcion','Descripcion'], ['Oficina','Oficina'], ['Telefono','Telefono'], ['Correo','Correo'],
  ['PaginaWeb','Pagina web'], ['Gerencia','Gerencia'], ['Habilitada','Habilitada'],
  ['AltoPrivilegio','Alto privilegio'], ['GruposAltoPrivilegio','Grupos de alto privilegio'],
  ['NumGrupos','Num. grupos'], ['GruposDirectos','Miembro de (grupo y OU)'],
  ['UltimoInicio','Ultimo inicio'], ['DiasSinConectarse','Dias sin conectar'],
  ['FechaCreacion','Fecha de alta'], ['OU','OU']
]);
tabla('tE', EQUIPOS, [
  ['Equipo','Equipo'], ['Descripcion','Descripcion'], ['SistemaOperativo','Sistema operativo'],
  ['VersionSO','Version'], ['Habilitado','Habilitado'], ['UltimoInicio','Ultimo inicio'],
  ['DiasSinConectarse','Dias sin conectar'], ['FechaCreacion','Fecha de alta'], ['OU','OU']
]);
function pintaArbol() {
  var q = document.getElementById('arQ').value.toLowerCase();
  var raiz = { h: {}, o: [] };
  function rutaDe(ou) { return (ou && ou !== '(raiz)') ? ou.split(' > ') : []; }
  function nodo(ruta) {
    var cur = raiz;
    ruta.forEach(function (p) { if (!cur.h[p]) { cur.h[p] = { h: {}, o: [] }; } cur = cur.h[p]; });
    return cur;
  }
  function ok(s) { return q === '' || s.toLowerCase().indexOf(q) >= 0; }
  var total = 0;
  USUARIOS.forEach(function (u) {
    var s = [u.Usuario, u.Nombre, u.Descripcion, u.GruposDirectos, u.GruposAltoPrivilegio].join(' ');
    if (ok(s)) { nodo(rutaDe(u.OU)).o.push({ tipo: 'U', d: u }); total++; }
  });
  EQUIPOS.forEach(function (e) {
    var s = [e.Equipo, e.Descripcion, e.SistemaOperativo].join(' ');
    if (ok(s)) { nodo(rutaDe(e.OU)).o.push({ tipo: 'E', d: e }); total++; }
  });
  function contar(n) {
    var c = n.o.length;
    Object.keys(n.h).forEach(function (k) { c += contar(n.h[k]); });
    return c;
  }
  function nombreDe(d) { return d.Usuario || d.Equipo || ''; }
  function linea(x) {
    var d = x.d, div = document.createElement('div');
    if (x.tipo === 'U') {
      div.className = 'obj' + (d.AltoPrivilegio === 'Si' ? ' alto' : '');
      div.textContent = d.Usuario + ' | ' + d.Nombre + ' | ' + d.Descripcion + ' | Habilitada: ' + d.Habilitada + ' | Alto privilegio: ' + d.AltoPrivilegio + ' | Miembro de: ' + (d.GruposDirectos || '-');
    } else {
      div.className = 'obj';
      div.textContent = 'Equipo: ' + d.Equipo + ' | ' + d.Descripcion + ' | ' + d.SistemaOperativo + ' | Habilitado: ' + d.Habilitado;
    }
    return div;
  }
  function ordenaObjetos(n) {
    n.o.sort(function (a, b) { return nombreDe(a.d).localeCompare(nombreDe(b.d), 'es', { numeric: true }); });
  }
  function dibuja(nombre, n, prof, padre) {
    var cnt = contar(n);
    if (cnt === 0) { return; }
    var det = document.createElement('details');
    det.open = (q !== '') || (prof < 1);
    var sum = document.createElement('summary');
    sum.textContent = nombre + ' (' + cnt + ')';
    det.appendChild(sum);
    ordenaObjetos(n);
    n.o.forEach(function (x) { det.appendChild(linea(x)); });
    Object.keys(n.h).sort(function (a, b) { return a.localeCompare(b, 'es', { numeric: true }); }).forEach(function (k) {
      dibuja(k, n.h[k], prof + 1, det);
    });
    padre.appendChild(det);
  }
  var cont = document.getElementById('arbol');
  cont.textContent = '';
  Object.keys(raiz.h).sort(function (a, b) { return a.localeCompare(b, 'es', { numeric: true }); }).forEach(function (k) {
    dibuja(k, raiz.h[k], 0, cont);
  });
  ordenaObjetos(raiz);
  raiz.o.forEach(function (x) { cont.appendChild(linea(x)); });
  document.getElementById('arR').textContent = 'Mostrando ' + total + ' objetos en el arbol.';
}
document.getElementById('arQ').oninput = pintaArbol;
pintaArbol();
</script>
</body></html>
'@

$fecha = Get-Date -Format 'dd/MM/yyyy HH:mm:ss'
$html  = $plantilla.Replace('__FECHA__', $fecha).Replace('__USR__', $usrJson).Replace('__EQ__', $eqJson)
$fH    = Join-Path $carpeta "Reporte_Usuarios_Equipos_$sello.html"
[System.IO.File]::WriteAllText($fH, $html, (New-Object System.Text.UTF8Encoding($true)))

Write-Host ''
Write-Host "Usuarios: $($usuarios.Count)  (deshabilitados: $(@($usuarios | Where-Object Habilitada -eq 'No').Count), alto privilegio: $(@($usuarios | Where-Object AltoPrivilegio -eq 'Si').Count))"
Write-Host "Equipos:  $($equipos.Count)  (deshabilitados: $(@($equipos | Where-Object Habilitado -eq 'No').Count))"
Write-Host ''
Write-Host 'Archivos guardados en:'
Write-Host "  $fU"
Write-Host "  $fE"
Write-Host "  $fH"
Start-Process $fH
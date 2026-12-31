@echo off
setlocal EnableDelayedExpansion
chcp 1252 >nul
title Inventario de GPO por OU (solo lectura)

rem ---------------------------------------------------------------
rem Solo lectura: ldifde en modo exportacion (-f, sin -i ni -m).
rem Genera en Descargas\Inventario_GPO_cmdplus_<fecha>_<hora>:
rem   reporte_GPO.html      una tabla por OU o dominio con sus GPO, y las GPO sin vincular
rem   GPO_inventario.csv    todas las GPO, separado por punto y coma
rem   GPO_vinculos.csv      cada vinculo: DN de OU o dominio, GUID y opcion de gPLink
rem   Detalle\<GUID>.ldf    todos los atributos de cada GPO
rem   GPO_export.ldf        exportacion completa de las GPO (intermedio, se conserva)
rem No importa, no crea, no modifica ni borra objetos de AD.
rem ---------------------------------------------------------------

where ldifde >nul 2>&1
if errorlevel 1 (
    echo No se encuentra ldifde. Instala RSAT, Herramientas de administracion de servidores remotos.
    pause
    exit /b 1
)

set "FECHA=%date:~-4%-%date:~-7,2%-%date:~-10,2%"
set "HORA=%time:~0,2%%time:~3,2%"
set "HORA=!HORA: =0!"
set "SALIDA=%USERPROFILE%\Downloads\Inventario_GPO_cmdplus_%FECHA%_%HORA%"
mkdir "%SALIDA%" 2>nul
mkdir "%SALIDA%\Detalle" 2>nul
if not exist "%SALIDA%\" (
    echo No se pudo crear la carpeta %SALIDA%
    pause
    exit /b 1
)

rem Base DN a partir del dominio DNS (ej. midominio.local -> DC=midominio,DC=local)
set "BASE="
for %%P in (%USERDNSDOMAIN:.= %) do call :AddDC %%P
set "BASE=!BASE:~1!"

rem Rutas de trabajo
set "PARES=%SALIDA%\_pares.txt"
set "ENLACES=%SALIDA%\_enlaces.txt"
set "ORD=%SALIDA%\_enlaces_ord.txt"
set "SINVINC=%SALIDA%\_sinvinc.txt"
set "BLOQUE=%SALIDA%\_bloque.txt"
set "HTML=%SALIDA%\reporte_GPO.html"
set "DNACTUAL="
set "HAYBLOQUE="

rem 1. Exportaciones de solo lectura
ldifde -f "%SALIDA%\GPO_export.ldf" -d "CN=Policies,CN=System,%BASE%" -p OneLevel -r "(objectClass=groupPolicyContainer)" > "%SALIDA%\ldifde_log.txt" 2>&1
ldifde -f "%SALIDA%\vinculos_raw.ldf" -d "%BASE%" -p Subtree -r "(gPLink=*)" -l distinguishedName,gPLink > "%SALIDA%\ldifde_log_vinculos.txt" 2>&1

rem 2. Pares DN;gPLink y luego una linea por cada vinculo: DN;GUID;opcion
type nul > "%PARES%"
type nul > "%ENLACES%"
type nul > "%SINVINC%"
for /f "usebackq delims=" %%L in ("%SALIDA%\vinculos_raw.ldf") do call :Par "%%L"
for /f "usebackq delims=" %%P in ("%PARES%") do call :Extrae "%%P"
sort "%ENLACES%" /o "%ORD%"
del "%SALIDA%\vinculos_raw.ldf" 2>nul

rem 3. Cabeceras de CSV y del HTML
> "%SALIDA%\GPO_inventario.csv" echo Nombre;Estado;Activa;Creada;Modificada;Version;RutaSYSVOL;Descripcion;GUID;CantidadVinculos;FiltroWMI;Funcionalidad;ExtensionesEquipo;ExtensionesUsuario
> "%SALIDA%\GPO_vinculos.csv" echo DN_ubicacion;GUID;opcion_gPLink
type "%ENLACES%" >> "%SALIDA%\GPO_vinculos.csv" 2>nul
rem 4. Recorrer el LDIF: cada objeto empieza con una linea dn:
for /f "usebackq delims=" %%L in ("%SALIDA%\GPO_export.ldf") do call :Procesa "%%L"
call :CierraBloque

rem 4b. Conteos y cabecera HTML con tarjetas y filtros
set "NGPO=0"
for /f %%N in ('type "%SALIDA%\GPO_inventario.csv" ^| find /c /v ""') do set /a "NGPO=%%N-1"
if !NGPO! LSS 0 set "NGPO=0"
set "NSIN=0"
for /f %%N in ('type "%SINVINC%" ^| find /c /v ""') do set "NSIN=%%N"
set "NDESH=0"
for /f %%N in ('findstr /i /c:"deshabilitad" "%SALIDA%\GPO_inventario.csv" ^| find /c /v ""') do set "NDESH=%%N"
call :CabHtml

rem 5. Una tabla por OU o dominio con las GPO vinculadas
set "DNPREV="
for /f "usebackq tokens=1-3 delims=;" %%A in ("%ORD%") do call :FilaOU "%%A" "%%B" "%%C"
if defined DNPREV >> "%HTML%" echo ^</table^>

rem 6. GPO sin vincular
call :Cabecera "GPO sin vincular"
for /f "usebackq delims=" %%G in ("%SINVINC%") do call :FilaGPO "%%G" ""
>> "%HTML%" echo ^</table^>

rem 7. Cierre del HTML con enlace a los vinculos crudos
>> "%HTML%" echo ^</section^>
call :Script
>> "%HTML%" echo ^</body^>^</html^>

del "%BLOQUE%" "%PARES%" "%ENLACES%" "%ORD%" "%SINVINC%" "%SALIDA%\_b64.txt" "%SALIDA%\_dec.txt" 2>nul

rem 8. Resumen
> "%SALIDA%\resumen.txt" echo Inventario de GPO por OU - %FECHA% %HORA%
>> "%SALIDA%\resumen.txt" echo Dominio: %USERDNSDOMAIN%
>> "%SALIDA%\resumen.txt" echo Tablas: reporte_GPO.html, una tabla por OU o dominio y al final las GPO sin vincular.
>> "%SALIDA%\resumen.txt" echo GPO_inventario.csv: todas las GPO con sus datos.
>> "%SALIDA%\resumen.txt" echo GPO_vinculos.csv: cada vinculo con su DN, GUID y opcion de gPLink. 0 habilitado, 1 deshabilitado, 2 forzado, 3 deshabilitado y forzado.
>> "%SALIDA%\resumen.txt" echo Detalle: carpeta Detalle, un archivo .ldf por GUID con todos sus atributos.
>> "%SALIDA%\resumen.txt" echo Nota: cmd no lee las configuraciones internas de cada GPO. Esa parte esta en el .ps1 (Get-GPOReport).
>> "%SALIDA%\resumen.txt" echo Nota: los nombres en base64 se decodifican con certutil. El CSV puede verse mal en Excel si tiene acentos.

echo.
echo Inventario terminado. Archivos en: %SALIDA%
echo.
start "" "%SALIDA%"
pause
goto :eof


rem ================= SUBRUTINAS =================

:AddDC
set "BASE=!BASE!,DC=%~1"
goto :eof

:Par
rem Guarda DN;gPLink crudo a partir de las lineas dn: y gPLink: de vinculos_raw.ldf
set "L=%~1"
if "!L:~0,3!"=="dn:" set "DNACTUAL=!L:~4!"
if "!L:~0,7!"=="gPLink:" >> "%PARES%" echo !DNACTUAL!;!L:~8!
goto :eof

:Extrae
rem Parte DN;[LDAP://...;opc][LDAP://...;opc] en lineas DN;GUID;opc
set "DNX="
set "RESTO="
for /f "tokens=1* delims=;" %%A in ("%~1") do (
    set "DNX=%%A"
    set "RESTO=%%B"
)
call :Toma
goto :eof

:Toma
rem Toma una entrada [LDAP://cn={GUID},...;opc] de RESTO y la escribe en _enlaces.txt
if not defined RESTO goto :eof
set "ENT="
for /f "tokens=1* delims=]" %%E in ("!RESTO!") do (
    set "ENT=%%E"
    set "RESTO=%%F"
)
if not defined ENT goto :eof
set "GUIDX="
set "OPCX="
for /f "tokens=2 delims={}" %%G in ("!ENT!") do set "GUIDX=%%G"
for /f "tokens=2 delims=;" %%O in ("!ENT!") do set "OPCX=%%O"
if defined GUIDX >> "%ENLACES%" echo !DNX!;!GUIDX!;!OPCX!
call :Toma
goto :eof

:Procesa
rem Cada linea dn: empieza un objeto nuevo. Las demas lineas se acumulan en el bloque.
set "L=%~1"
if "!L:~0,3!"=="dn:" call :CierraBloque
if defined L >> "%BLOQUE%" echo !L!
set "HAYBLOQUE=1"
goto :eof

:Campo
rem %~1 = clave sin dos puntos, %~2 = variable de salida, %~3 = archivo
set "%~2="
set "TMPV="
for /f "usebackq delims=" %%V in (`findstr /b /c:"%~1:" "%~3" 2^>nul`) do set "TMPV=%%V"
if defined TMPV (
    set "TMPV=!TMPV:*:=!"
    set "%~2=!TMPV:~1!"
)
goto :eof

:CampoB
rem Igual que Campo, pero decodifica el valor si el LDIF lo trae en base64 (clave::)
set "%~2="
set "TMPV="
findstr /b /c:"%~1::" "%~3" >nul 2>&1
if errorlevel 1 (
    call :Campo %~1 %~2 "%~3"
    goto :eof
)
for /f "usebackq delims=" %%V in (`findstr /b /c:"%~1::" "%~3"`) do set "TMPV=%%V"
set "TMPV=!TMPV:*::=!"
set "TMPV=!TMPV: =!"
> "%SALIDA%\_b64.txt" echo -----BEGIN CERTIFICATE-----
>> "%SALIDA%\_b64.txt" echo !TMPV!
>> "%SALIDA%\_b64.txt" echo -----END CERTIFICATE-----
del "%SALIDA%\_dec.txt" 2>nul
certutil -f -decode "%SALIDA%\_b64.txt" "%SALIDA%\_dec.txt" >nul 2>&1
if exist "%SALIDA%\_dec.txt" set /p "%~2="<"%SALIDA%\_dec.txt"
goto :eof

:Vinc
rem Cuenta cuantos vinculos tiene el GUID en GUIDB, buscando en _enlaces.txt
set "NVINC=0"
for /f %%N in ('findstr /i /c:";!GUIDB!;" "%ENLACES%" ^| find /c /v ""') do set "NVINC=%%N"
goto :eof

:CierraBloque
if not defined HAYBLOQUE goto :eof
call :Campo name GUIDB "%BLOQUE%"
if defined GUIDB (
    set "GUIDB=!GUIDB:{=!"
    set "GUIDB=!GUIDB:}=!"
    call :CampoB displayName NOMB "%BLOQUE%"
    call :CampoB description DESC "%BLOQUE%"
    call :Campo flags FLG "%BLOQUE%"
    call :Campo whenCreated CRE "%BLOQUE%"
    call :Campo whenChanged MOD "%BLOQUE%"
call :FechaLDAP CRE
call :FechaLDAP MOD
    call :Campo gPCFileSysPath RUTA "%BLOQUE%"
    call :Campo versionNumber VER "%BLOQUE%"
    set "ESTADO=Habilitada"
    if "!FLG!"=="1" set "ESTADO=Usuario deshabilitado"
    if "!FLG!"=="2" set "ESTADO=Equipo deshabilitado"
    if "!FLG!"=="3" set "ESTADO=Ambos deshabilitados"
    call :Vinc
    call :Activa "!GUIDB!" "!FLG!" ACT
    call :Campo gPCWQLFilter WMI "%BLOQUE%"
    call :Campo gPCFunctionalityVersion FUNC "%BLOQUE%"
    call :Campo gPCMachineExtensionNames EXTE "%BLOQUE%"
    call :Campo gPCUserExtensionNames EXTU "%BLOQUE%"
    >> "%SALIDA%\GPO_inventario.csv" echo !NOMB!;!ESTADO!;!ACT!;!CRE!;!MOD!;!VER!;!RUTA!;!DESC!;!GUIDB!;!NVINC!;!WMI!;!FUNC!;!EXTE!;!EXTU!
    if "!NVINC!"=="0" >> "%SINVINC%" echo !GUIDB!
    move /y "%BLOQUE%" "%SALIDA%\Detalle\!GUIDB!.ldf" >nul
) else (
    del "%BLOQUE%" 2>nul
)
set "HAYBLOQUE="
goto :eof

:Cabecera
rem %~1 = titulo de la tabla (DN de la OU o texto)
>> "%HTML%" echo ^<h2^>%~1^</h2^>^<table^>^<tr^>^<th^>Nombre^</th^>^<th^>Estado GPO^</th^>^<th^>Activa^</th^>^<th^>Vinculo^</th^>^<th^>Forzado^</th^>^<th^>Creada^</th^>^<th^>Modificada^</th^>^<th^>Version^</th^>^<th^>Descripcion^</th^>^<th^>Filtro WMI^</th^>^<th^>GUID^</th^>^<th^>Detalle^</th^>^</tr^>
goto :eof

:FilaOU
rem %~1 = DN de la OU, %~2 = GUID, %~3 = opcion de gPLink
if /i not "%~1"=="!DNPREV!" (
    if defined DNPREV >> "%HTML%" echo ^</table^>
    set "DNPREV=%~1"
    call :Cabecera "%~1"
)
call :FilaGPO "%~2" "%~3"
goto :eof

:FilaGPO
rem %~1 = GUID, %~2 = opcion de gPLink (vacia si no tiene vinculos)
set "GUIDF=%~1"
set "OPCF=%~2"
set "DET=%SALIDA%\Detalle\%~1.ldf"
set "NOMBF=sin detalle"
set "ESTF=-"
set "MODF=-"
set "VERF=-"
set "DESCF="
set "FLGF="
set "ACTF=-"
set "WMIF="
set "CREF=-"
if exist "%DET%" (
    call :CampoB displayName NOMBF "%DET%"
    call :CampoB description DESCF "%DET%"
    call :Campo flags FLGF "%DET%"
    call :Campo whenChanged MODF "%DET%"
call :FechaLDAP MODF
    call :Campo gPCWQLFilter WMIF "%DET%"
    call :Campo whenCreated CREF "%DET%"
    call :FechaLDAP CREF
    call :Campo versionNumber VERF "%DET%"
    set "ESTF=Habilitada"
    if "!FLGF!"=="1" set "ESTF=Usuario deshabilitado"
    if "!FLGF!"=="2" set "ESTF=Equipo deshabilitado"
    if "!FLGF!"=="3" set "ESTF=Ambos deshabilitados"
    call :Activa "!GUIDF!" "!FLGF!" ACTF
)
set "HABF=-"
set "FORZF=-"
if defined OPCF (
    set "HABF=Habilitado"
    set "FORZF=No"
    if "!OPCF!"=="1" set "HABF=Deshabilitado"
    if "!OPCF!"=="2" set "FORZF=Si"
    if "!OPCF!"=="3" set "HABF=Deshabilitado"
    if "!OPCF!"=="3" set "FORZF=Si"
)
set "DESHF=0"
if "!HABF!"=="Deshabilitado" set "DESHF=1"
if not "!ESTF!"=="Habilitada" if not "!ESTF!"=="-" set "DESHF=1"
set "FZF=0"
if "!FORZF!"=="Si" set "FZF=1"
set "SINF=0"
if not defined OPCF set "SINF=1"
set "ACT1=0"
if "!ACTF!"=="Si" set "ACT1=1"
>> "%HTML%" echo ^<tr class="fila" data-deshab="!DESHF!" data-forz="!FZF!" data-sin="!SINF!" data-activa="!ACT1!"^>^<td^>!NOMBF!^</td^>^<td^>!ESTF!^</td^>^<td^>!ACTF!^</td^>^<td^>!HABF!^</td^>^<td^>!FORZF!^</td^>^<td^>!CREF!^</td^>^<td^>!MODF!^</td^>^<td^>!VERF!^</td^>^<td^>!DESCF!^</td^>^<td^>!WMIF!^</td^>^<td^>!GUIDF!^</td^>^<td^>^<a href="Detalle/!GUIDF!.ldf"^>ver^</a^>^</td^>^</tr^>
goto :eof

:Estilo
>> "%HTML%" echo body{font-family:"Segoe UI",Arial,sans-serif;margin:0;background:#f4f6f9;color:#1f2937}
>> "%HTML%" echo header{background:#1e3a5f;color:#fff;padding:20px 28px}
>> "%HTML%" echo header h1{margin:0;font-size:22px} header p{margin:4px 0 0;opacity:.85;font-size:13px}
>> "%HTML%" echo main{padding:20px 28px}
>> "%HTML%" echo .cards{display:flex;gap:12px;flex-wrap:wrap;margin-bottom:20px}
>> "%HTML%" echo .card{background:#fff;border-radius:8px;padding:14px 18px;min-width:140px;box-shadow:0 1px 3px rgba(0,0,0,.08)}
>> "%HTML%" echo .card b{display:block;font-size:26px} .card span{font-size:12px;color:#6b7280;text-transform:uppercase}
>> "%HTML%" echo .c-alto b{color:#b91c1c} .c-med b{color:#b45309} .c-ok b{color:#15803d}
>> "%HTML%" echo section{background:#fff;border-radius:8px;padding:16px 18px;margin-bottom:20px;box-shadow:0 1px 3px rgba(0,0,0,.08)}
>> "%HTML%" echo h2{font-size:17px;margin:0 0 12px}
>> "%HTML%" echo table{width:100%%;border-collapse:collapse;font-size:13px}
>> "%HTML%" echo th,td{text-align:left;padding:7px 8px;border-bottom:1px solid #e5e7eb;vertical-align:top}
>> "%HTML%" echo th{background:#f9fafb;position:sticky;top:0;z-index:1;cursor:pointer;user-select:none}
>> "%HTML%" echo th:hover{background:#eef2f7}
>> "%HTML%" echo .wrap{max-height:560px;overflow:auto}
>> "%HTML%" echo .filtros{margin-bottom:10px;display:flex;gap:6px;flex-wrap:wrap;align-items:center}
>> "%HTML%" echo .filtros input{padding:6px 10px;width:280px;border:1px solid #d1d5db;border-radius:6px}
>> "%HTML%" echo .filtros button{padding:6px 10px;border:1px solid #d1d5db;background:#fff;border-radius:6px;cursor:pointer}
>> "%HTML%" echo .filtros button.activo{background:#1e3a5f;color:#fff;border-color:#1e3a5f}
>> "%HTML%" echo .tag{display:inline-block;padding:1px 8px;border-radius:10px;font-size:11px;font-weight:600}
>> "%HTML%" echo .t-ok{background:#dcfce7;color:#166534} .t-med{background:#fef3c7;color:#92400e} .t-alto{background:#fee2e2;color:#991b1b}
>> "%HTML%" echo .sin{color:#b91c1c;font-weight:600} .mono{font-family:Consolas,monospace;font-size:12px;word-break:break-all}
>> "%HTML%" echo .nodo{padding:4px 0 4px 8px;border-left:2px solid #d1d5db;margin:4px 0}
>> "%HTML%" echo .gpo{font-size:13px;margin-left:18px;padding:2px 0;color:#374151}
>> "%HTML%" echo .sinGpo{color:#9ca3af}
>> "%HTML%" echo details{margin-left:14px;border-left:2px solid #d1d5db;padding-left:10px;margin-top:4px}
>> "%HTML%" echo summary{cursor:pointer;padding:3px 0;font-size:14px}
>> "%HTML%" echo .cards{display:flex;gap:12px;flex-wrap:wrap;margin-bottom:16px}
>> "%HTML%" echo @media (max-width:820px){table{font-size:11px} th,td{padding:4px 5px} .filtros input{width:100%%} main{padding:14px}}
goto :eof

:Script
>> "%HTML%" echo ^<script^>
>> "%HTML%" echo let filtroActivo = 'todas';
>> "%HTML%" echo function aplicar() {
>> "%HTML%" echo   const q = document.getElementById('q').value.toLowerCase();
>> "%HTML%" echo   document.querySelectorAll('tr.fila').forEach(tr =^> {
>> "%HTML%" echo     let okF = true;
>> "%HTML%" echo     if (filtroActivo === 'deshab') okF = tr.dataset.deshab === '1';
>> "%HTML%" echo     if (filtroActivo === 'forz') okF = tr.dataset.forz === '1';
>> "%HTML%" echo     if (filtroActivo === 'sinvincular') okF = tr.dataset.sin === '1';
>> "%HTML%" echo     if (filtroActivo === 'activas') okF = tr.dataset.activa === '1';
>> "%HTML%" echo     const okQ = tr.textContent.toLowerCase().includes(q);
>> "%HTML%" echo     tr.style.display = (okF ^&^& okQ) ? '' : 'none';
>> "%HTML%" echo   });
>> "%HTML%" echo }
>> "%HTML%" echo function filtrar(f, btn) {
>> "%HTML%" echo   filtroActivo = f;
>> "%HTML%" echo   document.querySelectorAll('.filtros button').forEach(b =^> b.classList.remove('activo'));
>> "%HTML%" echo   btn.classList.add('activo');
>> "%HTML%" echo   aplicar();
>> "%HTML%" echo }
>> "%HTML%" echo function ordenar(th) {
>> "%HTML%" echo   const tabla = th.closest('table');
>> "%HTML%" echo   const idx = Array.from(th.parentNode.children).indexOf(th);
>> "%HTML%" echo   const asc = th.dataset.asc === '1' ? false : true;
>> "%HTML%" echo   th.dataset.asc = asc ? '1' : '0';
>> "%HTML%" echo   const cuerpo = tabla.tBodies[0];
>> "%HTML%" echo   const filas = Array.from(cuerpo.rows);
>> "%HTML%" echo   filas.sort((a, b) =^> {
>> "%HTML%" echo     const x = a.cells[idx].textContent.trim().toLowerCase();
>> "%HTML%" echo     const y = b.cells[idx].textContent.trim().toLowerCase();
>> "%HTML%" echo     return asc ? x.localeCompare(y, 'es', {numeric: true}) : y.localeCompare(x, 'es', {numeric: true});
>> "%HTML%" echo   });
>> "%HTML%" echo   filas.forEach(f =^> cuerpo.appendChild(f));
>> "%HTML%" echo }
>> "%HTML%" echo document.querySelectorAll('table th').forEach(th =^> th.addEventListener('click', () =^> ordenar(th)));
>> "%HTML%" echo ^</script^>
goto :eof

:CabHtml
> "%HTML%" echo ^<html lang="es"^>^<head^>^<meta charset="utf-8"^>^<meta name="viewport" content="width=device-width, initial-scale=1"^>^<title^>Inventario de GPO^</title^>^<style^>
call :Estilo
>> "%HTML%" echo ^</style^>^</head^>^<body^>^<header^>^<h1^>Inventario de GPO por OU^</h1^>^<p^>Dominio: %USERDNSDOMAIN%^</p^>^</header^>
>> "%HTML%" echo ^<div class="cards"^>^<div class="card"^>^<b^>%NGPO%^</b^>^<span^>GPO totales^</span^>^</div^>^<div class="card c-med"^>^<b^>%NSIN%^</b^>^<span^>Sin vincular^</span^>^</div^>^<div class="card c-alto"^>^<b^>%NDESH%^</b^>^<span^>Deshabilitadas^</span^>^</div^>^</div^>
>> "%HTML%" echo ^<section^>^<div class="filtros"^>^<input id="q" placeholder="Buscar GPO, GUID, OU..." oninput="aplicar()"^>^<button class="activo" onclick="filtrar('todas',this)"^>Todas^</button^>^<button onclick="filtrar('activas',this)"^>Activas^</button^>^<button onclick="filtrar('deshab',this)"^>Deshabilitadas^</button^>^<button onclick="filtrar('forz',this)"^>Forzadas^</button^>^<button onclick="filtrar('sinvincular',this)"^>Sin vincular^</button^>^</div^>
goto :eof


:FechaLDAP
rem %~1 = nombre de la variable con fecha LDAP (yyyymmddhhmmss.0Z). Queda: aaaa-mm-dd hh:mm UTC
set "F=!%~1!"
if "!F:~13,1!"=="" goto :eof
set "%~1=!F:~0,4!-!F:~4,2!-!F:~6,2! !F:~8,2!:!F:~10,2! UTC"
goto :eof

:Activa
rem %~1 = GUID, %~2 = flags, %~3 = variable de salida. Activa = flags 0 y al menos un vinculo habilitado
set "%~3=No"
if not "%~2"=="0" goto :eof
set "NACT=0"
for /f %%N in ('findstr /i /c:";%~1;0" "%ENLACES%" ^| find /c /v ""') do set "NACT=%%N"
for /f %%N in ('findstr /i /c:";%~1;2" "%ENLACES%" ^| find /c /v ""') do set /a "NACT=NACT+%%N"
if !NACT! GTR 0 set "%~3=Si"
goto :eof
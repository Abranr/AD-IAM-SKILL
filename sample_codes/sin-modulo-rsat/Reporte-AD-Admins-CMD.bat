@echo off
chcp 1252 >nul
setlocal EnableDelayedExpansion
title Reporte AD - Administradores (solo lectura)

rem ============================================================
rem Reporte-AD-Admins.bat  (cmd, sin PowerShell)
rem SOLO LECTURA: usa net group, net user, nltest y wevtutil.
rem No modifica nada en Active Directory.
rem Genera Descargas\AD_Admins\Reporte_AD_Admins_<fecha y hora>.txt
rem y una copia fija Reporte_AD_Admins_ULTIMO.txt
rem ============================================================

set "OUT=%USERPROFILE%\Downloads\AD_Admins"
if not exist "%OUT%" mkdir "%OUT%"
set "DIAS_INACTIVO=45"

rem ---------- Fecha y hora (formato dd/mm/aaaa) ----------
set "HOYF="
for %%T in (%date%) do echo %%T | findstr /c:"/" >nul && set "HOYF=%%T"
if not defined HOYF set "HOYF=sin-fecha"
set "HORA=%time: =0%"
set "HORA=!HORA:~0,8!"
set "SELLO=!HOYF:/=-!_!HORA::=-!"
rem El contenido se arma en un TXT temporal y al final se convierte a HTML.
set "TXT=%OUT%\_reporte_tmp.txt"
set "HTML=%OUT%\Reporte_AD_Admins_!SELLO!.html"
set "HTMLULT=%OUT%\Reporte_AD_Admins_ULTIMO.html"

rem ---------- Archivos de trabajo ----------
set "MIEM=%OUT%\miembros_tmp.txt"
set "BASE="
for %%P in ("%USERDNSDOMAIN:.=" "%") do set "BASE=!BASE!,DC=%%~P"
set "BASE=!BASE:~1!"
set "ORD=%OUT%\miembros_ord.txt"
set "PROT=%OUT%\protegidos_tmp.txt"
set "LISTA=%OUT%\usuarios_lista.txt"
set "GRUPOS=%OUT%\admins_grupos.csv"
set "USR=%OUT%\admins_usuarios.csv"
set "PREV_G=%OUT%\admins_grupos_previo.csv"
set "PREV_U=%OUT%\admins_usuarios_previo.csv"
set "ERR=%OUT%\errores_admins.txt"

rem ---------- Guardar la ejecucion anterior para comparar ----------
if exist "%GRUPOS%" copy /y "%GRUPOS%" "%PREV_G%" >nul
if exist "%USR%" copy /y "%USR%" "%PREV_U%" >nul

type nul > "%MIEM%"
type nul > "%PROT%"
type nul > "%ERR%"

rem ---------- Dias de hoy (para calcular dias sin conectarse) ----------
set "JHOY="
if defined HOYF (
  for /f "tokens=1-3 delims=/" %%a in ("!HOYF!") do (
    set "D=%%a" & set "M=%%b" & set "Y=%%c"
  )
  call :jdn
  set "JHOY=!_J!"
)
if not defined JHOY echo AVISO: no se pudo leer la fecha de hoy. La columna DiasSinConectarse quedara vacia.

echo Consultando Active Directory (solo lectura)...
echo   Protected Users...
call :miembros "Protected Users" "Usuarios protegidos" "%PROT%"

echo   Grupos privilegiados...
call :miembros "Enterprise Admins" "Admins. de empresas" "%MIEM%"
call :miembros "Schema Admins" "Admins. de esquema" "%MIEM%"
call :miembros "Domain Admins" "Admins. del dominio" "%MIEM%"
call :miembros "Administrators" "Administradores" "%MIEM%"
call :miembros "Account Operators" "Operadores de cuentas" "%MIEM%"
call :miembros "Server Operators" "Operadores de servidores" "%MIEM%"
call :miembros "Backup Operators" "Operadores de copia de seguridad" "%MIEM%"
call :miembros "Print Operators" "Operadores de impresion" "%MIEM%"
call :miembros "DnsAdmins" "DnsAdmins" "%MIEM%"
call :miembros "Group Policy Creator Owners" "Propietarios del creador de directivas de grupo" "%MIEM%"

sort "%MIEM%" /o "%ORD%"
echo Usuario;Grupo> "%GRUPOS%"
type "%ORD%" >> "%GRUPOS%"

rem ---------- Lista de usuarios unicos ----------
type nul > "%LISTA%"
set "PREV="
for /f "usebackq tokens=1 delims=;" %%U in ("%ORD%") do (
  if not "%%U"=="!PREV!" (
    set "PREV=%%U"
    >>"%LISTA%" echo(%%U
  )
)

rem ---------- Estado de cada usuario ----------
echo Consultando estado de cada usuario...
echo Usuario;Habilitada;UltimoLogon;DiasSinConectarse;Estado;NumGrupos;ProtectedUsers;Existe;FechaAlta;Nombre;Descripcion> "%USR%"
for /f "usebackq delims=" %%U in ("%LISTA%") do call :usuario "%%U"

rem ---------- Escribir el TXT ----------
echo Generando reporte TXT...
>"%TXT%" echo ====================================================================
>>"%TXT%" echo  REPORTE DE ADMINISTRADORES DE ACTIVE DIRECTORY (SOLO LECTURA)
>>"%TXT%" echo  Fecha y hora de ejecucion: %HOYF% %HORA%
>>"%TXT%" echo  Dominio: %USERDNSDOMAIN%
>>"%TXT%" echo  Ejecutado por: %USERDOMAIN%\%USERNAME% en %COMPUTERNAME%
>>"%TXT%" echo  Dias para considerar una cuenta inactiva: %DIAS_INACTIVO%
>>"%TXT%" echo  Formato de fechas: dd/mm/aaaa hh:mm:ss, hora de Guatemala (UTC-6).
>>"%TXT%" echo  Nota: las fechas de eliminacion de la seccion H son la fecha de deteccion, no la exacta.
>>"%TXT%" echo  Nota: los miembros de cada grupo incluyen los de grupos anidados (busqueda recursiva).
>>"%TXT%" echo ====================================================================

>>"%TXT%" echo.
>>"%TXT%" echo  A) RESUMEN POR GRUPO (los 10 grupos)
for %%G in ("Enterprise Admins" "Schema Admins" "Domain Admins" "Administrators" "Account Operators" "Server Operators" "Backup Operators" "Print Operators" "DnsAdmins" "Group Policy Creator Owners") do for /f %%C in ('findstr /e /l /c:";%%~G" "%GRUPOS%" ^| find /c /v ""') do >>"%TXT%" echo    %%~G: %%C miembros (incluye anidados)

>>"%TXT%" echo.
>>"%TXT%" echo  B) MIEMBROS POR GRUPO (cada grupo, aunque no tenga miembros)
for %%G in ("Enterprise Admins" "Schema Admins" "Domain Admins" "Administrators" "Account Operators" "Server Operators" "Backup Operators" "Print Operators" "DnsAdmins" "Group Policy Creator Owners") do call :bloqueG "%%~G"

>>"%TXT%" echo.
>>"%TXT%" echo  C) CUENTAS QUE ESTAN EN UN SOLO GRUPO
for /f "usebackq skip=1 tokens=1,6 delims=;" %%a in ("%USR%") do if "%%b"=="1" call :grupos_de "%%a"

>>"%TXT%" echo.
>>"%TXT%" echo  D) CUENTAS QUE ESTAN EN VARIOS GRUPOS
for /f "usebackq skip=1 tokens=1,6 delims=;" %%a in ("%USR%") do if %%b GTR 1 call :grupos_de "%%a"

>>"%TXT%" echo.
>>"%TXT%" echo  E) CUENTAS POR ESTADO
for %%S in ("Dada de baja" "Inactiva" "Activa" "Sin fecha de inicio" "No encontrada") do call :estado "%%~S"

>>"%TXT%" echo.
>>"%TXT%" echo  F) DETALLE COMPLETO DE CADA CUENTA (formato CSV)
type "%USR%" >>"%TXT%"

>>"%TXT%" echo.
>>"%TXT%" echo  G) CUENTAS QUE SALIERON DE LOS GRUPOS DESDE LA EJECUCION ANTERIOR
if not exist "%PREV_G%" (
  >>"%TXT%" echo    Primera ejecucion: no hay ejecucion anterior para comparar.
) else (
  set "NSAL=0"
  for /f %%C in ('findstr /v /x /l /g:"%GRUPOS%" "%PREV_G%" ^| find /c /v ""') do set "NSAL=%%C"
  >>"%TXT%" echo    Salidas: !NSAL!
  findstr /v /x /l /g:"%GRUPOS%" "%PREV_G%" >>"%TXT%"
  set "NENT=0"
  for /f %%C in ('findstr /v /x /l /g:"%PREV_G%" "%GRUPOS%" ^| find /c /v ""') do set "NENT=%%C"
  >>"%TXT%" echo    Entradas nuevas: !NENT!
  findstr /v /x /l /g:"%PREV_G%" "%GRUPOS%" >>"%TXT%"
)

>>"%TXT%" echo.
>>"%TXT%" echo  H) CUENTAS DE LA EJECUCION ANTERIOR QUE YA NO EXISTEN EN AD
set "NLIN=0"
for /f %%C in ('find /c /v "" "%GRUPOS%"') do set "NLIN=%%C"
if !NLIN! LEQ 1 (
  >>"%TXT%" echo    AVISO: no se pudo consultar AD desde este equipo. Esta seccion no es valida.
) else if exist "%PREV_U%" (
  for /f "usebackq skip=1 tokens=1 delims=;" %%u in ("%PREV_U%") do call :revisar "%%u"
) else (
  >>"%TXT%" echo    Primera ejecucion: no hay ejecucion anterior para comparar.
)

>>"%TXT%" echo.
>>"%TXT%" echo  I) EVENTOS DE SEGURIDAD DE LOS CONTROLADORES DE DOMINIO
>>"%TXT%" echo    Eventos: 4726 cuenta eliminada, 4725 cuenta deshabilitada,
>>"%TXT%" echo    4729/4733/4757 cuenta quitada de un grupo. Ultimos 300 por controlador.
for /f "tokens=1" %%D in ('nltest /dclist:%USERDNSDOMAIN% 2^>nul ^| findstr /c:"["') do call :eventos "%%D"

>>"%TXT%" echo.
>>"%TXT%" echo  J) ULTIMO INICIO DE SESION DE TODOS LOS USUARIOS (hora de Guatemala)
>>"%TXT%" echo    Usuario          Ultimo inicio de sesion         Dias sin conectarse
for /f "usebackq skip=1 tokens=1,3,4 delims=;" %%a in ("%USR%") do >>"%TXT%" echo        %%a   %%b   %%c

>>"%TXT%" echo.
>>"%TXT%" echo.
>>"%TXT%" echo  K) CLASIFICACION DE GRUPOS PRIVILEGIADOS (que permisos da cada grupo)
call :permgrupo "Enterprise Admins" "Control total del bosque en todos los dominios. Deberia estar vacio." "Critico"
call :permgrupo "Schema Admins" "Modificar el esquema del bosque. Deberia estar vacio." "Critico"
call :permgrupo "Domain Admins" "Control total del dominio y de sus controladores." "Critico"
call :permgrupo "Administrators" "Control total dentro de los controladores de dominio." "Critico"
call :permgrupo "Backup Operators" "Leer y restaurar archivos saltando permisos. Puede iniciar sesion en los controladores." "Alto"
call :permgrupo "DnsAdmins" "Cargar codigo en el servicio DNS, que corre en los controladores (escalada de privilegios)." "Alto"
call :permgrupo "Server Operators" "Administrar servicios de los controladores y apagarlos." "Alto"
call :permgrupo "Account Operators" "Crear y modificar usuarios y grupos no protegidos." "Medio"
call :permgrupo "Print Operators" "Administrar impresoras y cargar drivers en los controladores." "Medio"
call :permgrupo "Group Policy Creator Owners" "Crear GPO y editar las que crea." "Medio"

>>"%TXT%" echo.
>>"%TXT%" echo  L) NIVEL DE PRIVILEGIO POR USUARIO (el mas alto de sus grupos)
for /f "usebackq skip=1 tokens=1 delims=;" %%a in ("%USR%") do call :nivelusr "%%a"

>>"%TXT%" echo.
>>"%TXT%" echo  ERRORES Y GRUPOS NO ENCONTRADOS
set "NERR=0"
for /f %%C in ('find /c /v "" "%ERR%"') do set "NERR=%%C"
if !NERR! EQU 0 (
  >>"%TXT%" echo    Ninguno.
) else (
  type "%ERR%" >>"%TXT%"
)

>>"%TXT%" echo.
>>"%TXT%" echo ====================================================================
>>"%TXT%" echo  FIN DEL REPORTE - %HOYF% %HORA%
>>"%TXT%" echo ====================================================================

rem ---------- Convertir el contenido a HTML (se abre en el navegador) ----------
>"%HTML%" echo ^<!DOCTYPE html^>
>>"%HTML%" echo ^<html^>^<head^>^<meta charset="windows-1252"^>^<meta name="viewport" content="width=device-width, initial-scale=1"^>^<title^>Reporte AD - Administradores^</title^>
>>"%HTML%" echo ^<style^>body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433}.top{background:#1f3a5f;color:#ffffff;padding:18px 28px}.top h1{margin:0 0 6px 0;font-size:22px}.top p{margin:0;font-size:13px;opacity:0.9}main{padding:20px 28px}h2{font-size:16px;color:#1f3a5f;border-bottom:2px solid #1f3a5f;padding-bottom:4px;margin-top:26px}h3{font-size:14px;color:#1f3a5f;margin:14px 0 6px 0}.l{font-family:Consolas,monospace;font-size:13px;white-space:pre-wrap;margin:0;padding:1px 8px;background:#ffffff}hr{border:0;border-top:1px dashed #aab4c0;margin:10px 0}.vacio{color:#777;font-style:italic;padding:4px 8px}table{border-collapse:collapse;width:100%;max-width:100%;overflow-x:auto;display:block;background:#ffffff;margin:8px 0 16px;font-size:12px}th{background:#dfe6f1;text-align:left;padding:6px 8px;border:1px solid #c5cfdf}td{padding:5px 8px;border:1px solid #dde3ec;vertical-align:top}^</style^>^</head^>^<body^>
>>"%HTML%" echo ^<div class="top"^>^<h1^>Reporte de administradores de Active Directory (solo lectura)^</h1^>^<p^>Generado: %HOYF% %HORA% ^| Solo lectura^</p^>^</div^>^<main^>
for /f "usebackq delims=" %%L in ("%TXT%") do call :hl "%%L"
>>"%HTML%" echo ^</main^>^</body^>^</html^>
copy /y "%HTML%" "%HTMLULT%" >nul
del "%TXT%" "%MIEM%" "%ORD%" "%PROT%" "%LISTA%" 2>nul

echo.
echo Reporte HTML guardado en:
echo   %HTML%
echo Copia fija (siempre la ultima):
echo   %HTMLULT%
start "" "%HTML%"
pause
goto :eof

rem ============================================================
rem SUBRUTINAS
rem ============================================================

:miembros
rem %~1 = grupo (ingles)   %~2 = nombre alterno en espanol   %~3 = archivo destino
call :listar "%~1" "%~3" "%~1"
if errorlevel 1 call :listar "%~2" "%~3" "%~1"
if errorlevel 1 >>"%ERR%" echo No se encontro el grupo: %~1 ^(tambien se probo: %~2^)
goto :eof

:listar
rem %~1 = nombre a consultar   %~2 = archivo destino   %~3 = nombre a guardar
rem 1) Miembros RECURSIVOS (incluye grupos anidados). 2) Si no devuelve nada, usa net group (solo directos).
set "GDN="
for /f "usebackq delims=" %%D in (`dsquery group "%BASE%" -name "%~1" -limit 1 2^>nul`) do set "GDN=%%~D"
set "REC=%OUT%\_rec_tmp.txt"
type nul > "%REC%"
if defined GDN dsquery user "%BASE%" -limit 0 -filter "(memberOf:1.2.840.113556.1.4.1941:=%GDN%)" -o samid > "%REC%" 2>nul
set "NREC=0"
for /f %%C in ('find /c /v "" ^< "%REC%"') do set "NREC=%%C"
if not "%NREC%"=="0" (
  for /f "usebackq delims=" %%U in ("%REC%") do >>"%~2" echo(%%~U;%~3
  del "%REC%" 2>nul
  exit /b 0
)
del "%REC%" 2>nul
set "MODO=group"
net group "%~1" /domain >nul 2>&1
if errorlevel 1 (
  net localgroup "%~1" /domain >nul 2>&1
  if errorlevel 1 exit /b 1
  set "MODO=localgroup"
)
set "DENTRO="
for /f "usebackq delims=" %%L in (`net !MODO! "%~1" /domain 2^>nul`) do (
  set "LIN=%%L"
  if defined DENTRO (
    echo(!LIN! | findstr /i /c:"correctamente" /c:"successfully" >nul
    if errorlevel 1 (
      for %%N in (!LIN!) do >>"%~2" echo(%%N;%~3
    ) else (
      set "DENTRO="
    )
  )
  echo(!LIN! | findstr /b /c:"----" >nul && set "DENTRO=1"
)
exit /b 0

rem ---------- :usuario ----------
:usuario
set "U=%~1"
set "ACT=?"
set "ULT=?"
set "FT="
set "FECHA=Sin dato"
set "DIAS=Sin dato"
set "EXISTE=Si"
set "PF=No"
set "NOM="
set "CREA="
set "LLTRAW="
for /f "usebackq delims=" %%L in (`net user "%U%" /domain 2^>nul`) do (
  set "LIN=%%L"
  echo(!LIN! | findstr /i /c:"could not be found" /c:"no existe" /c:"no se encuentra" >nul && set "EXISTE=No"
  echo(!LIN! | findstr /i /c:"active" /c:"activa" >nul && (
    for %%T in (!LIN!) do set "ACT=%%T"
  )
  echo(!LIN! | findstr /i /c:"Last logon" /c:"ltimo inicio" >nul && set "ULT=!LIN!"
  echo(!LIN! | findstr /i /b /c:"Nombre completo" /c:"Full Name" >nul && set "NOM=!LIN!"
)
rem Quitar la etiqueta ("Nombre completo" / "Full Name") y los espacios sobrantes
if defined NOM set "NOM=!NOM:*completo=!"
if defined NOM set "NOM=!NOM:*Full Name=!"
if defined NOM for /f "tokens=*" %%N in ("!NOM!") do set "NOM=%%N"
if not defined NOM set "NOM=Sin dato"
for %%T in (!ULT!) do echo %%T | findstr /c:"/" >nul && set "FT=%%T"

rem Fechas exactas desde Active Directory (dsquery): whenCreated y lastLogonTimestamp
for /f "usebackq delims=" %%Q in (`dsquery * -filter "(&(objectCategory=person)(objectClass=user)(sAMAccountName=%U%))" -attr whenCreated lastLogonTimestamp 2^>nul`) do call :tokq "%%Q"

set "DESC="
set "UDN="
for /f "usebackq delims=" %%D in (`dsquery user -samid "%U%" 2^>nul`) do set "UDN=%%~D"
if defined UDN for /f "usebackq delims=" %%E in (`dsget user "!UDN!" -desc 2^>nul`) do echo(%%E| findstr /i /v /c:"dsget" >nul && set "DESC=%%~E"
if defined DESC set "DESC=!DESC:;=,!"
set "ALTA=Sin dato"
if defined CREA call :convcrea

if defined LLTRAW (
  set "H9=!LLTRAW:~0,9!"
  set "L9=!LLTRAW:~9,9!"
  set "L2=!L9:~0,2!"
  set /a DLL=H9/864
  set /a "RSEC=(H9%%864)*100+1!L2!-100"
  rem Hora de Guatemala: UTC-6, sin horario de verano. Si el resultado cae antes de medianoche, se pasa al dia anterior.
  set /a "RSEC=RSEC-21600"
  if !RSEC! LSS 0 (
    set /a "RSEC=RSEC+86400"
    set /a DLL=DLL-1
  )
  set /a HH=RSEC/3600
  set /a "MI=(RSEC%%3600)/60"
  set /a SS=RSEC%%60
  set /a _JJ=2305814+DLL
  call :gregor
  call :pad
  set "FECHA=!GD2!/!GM2!/!GY! !HH2!:!MI2!:!SS2!"
  if defined JHOY set /a DIAS=JHOY-_JJ
) else if defined FT (
  set "FECHA=!FT! sin hora"
  for /f "tokens=1-3 delims=/" %%a in ("!FT!") do (
    set "D=%%a" & set "M=%%b" & set "Y=%%c"
  )
  call :jdn
  if defined JHOY set /a DIAS=JHOY-_J
)

set "ESTADO=Activa"
if /i "!ACT!"=="No" set "ESTADO=Dada de baja"
if /i "!DIAS!" NEQ "Sin dato" if defined JHOY if !DIAS! GTR !DIAS_INACTIVO! set "ESTADO=Inactiva"
if "!DIAS!"=="Sin dato" if "!ESTADO!"=="Activa" set "ESTADO=Sin fecha de inicio"
if "!EXISTE!"=="No" set "ESTADO=No encontrada"

set "NG=0"
for /f %%C in ('findstr /b /i /l /c:"%U%;" "%GRUPOS%" ^| find /c /v ""') do set "NG=%%C"
findstr /b /i /l /c:"%U%;" "%PROT%" >nul && set "PF=Si"

>>"%USR%" echo(%U%;!ACT!;!FECHA!;!DIAS!;!ESTADO!;!NG!;!PF!;!EXISTE!;!ALTA!;!NOM!;!DESC!
goto :eof

rem ---------- :tokq / :tokc: leer la salida de dsquery ----------
:tokq
for %%T in (%~1) do call :tokc "%%~T"
goto :eof

:tokc
set "TK=%~1"
echo(!TK!| findstr /r /c:"\.0Z" >nul && set "CREA=!TK!"
echo(!TK!| findstr /r /b "[0-9][0-9]*" >nul && if not "!TK:~17,1!"=="" set "LLTRAW=!TK!"
goto :eof

rem ---------- :convcrea: whenCreated (UTC, AAAAMMDDHHMMSS.0Z) a hora de Guatemala ----------
:convcrea
set "D=!CREA:~6,2!" & set "M=!CREA:~4,2!" & set "Y=!CREA:~0,4!"
call :jdn
set "hh1=!CREA:~8,2!" & set "mi1=!CREA:~10,2!" & set "ss1=!CREA:~12,2!"
set /a "SEGD=(1!hh1!-100)*3600+(1!mi1!-100)*60+(1!ss1!-100)-21600"
if !SEGD! LSS 0 (
  set /a "SEGD=SEGD+86400"
  set /a _J=_J-1
)
set /a HH=SEGD/3600
set /a "MI=(SEGD%%3600)/60"
set /a SS=SEGD%%60
set /a _JJ=_J
call :gregor
call :pad
set "ALTA=!GD2!/!GM2!/!GY! !HH2!:!MI2!:!SS2!"
goto :eof

rem ---------- :pad / :gregor: dia juliano (_JJ) a fecha (GD, GM, GY) ----------
:pad
set "GD2=0!GD!"
set "GD2=!GD2:~-2!"
set "GM2=0!GM!"
set "GM2=!GM2:~-2!"
set "HH2=0!HH!"
set "HH2=!HH2:~-2!"
set "MI2=0!MI!"
set "MI2=!MI2:~-2!"
set "SS2=0!SS!"
set "SS2=!SS2:~-2!"
goto :eof

:gregor
set /a _ga=_JJ+32044
set /a "_gb=(4*_ga+3)/146097"
set /a _gc=_ga-146097*_gb/4
set /a "_gd=(4*_gc+3)/1461"
set /a _ge=_gc-1461*_gd/4
set /a "_gm=(5*_ge+2)/153"
set /a "GD=_ge-(153*_gm+2)/5+1"
set /a "GM=_gm+3-12*(_gm/10)"
set /a GY=100*_gb+_gd-4800+_gm/10
goto :eof

:bloqueG
>>"%TXT%" echo.
>>"%TXT%" echo    --- %~1 ---
for /f "tokens=1 delims=;" %%U in ('findstr /e /l /c:";%~1" "%GRUPOS%"') do call :linea "%%U"
goto :eof

rem ---------- :linea ----------
:linea
set "R="
for /f "usebackq delims=" %%X in (`findstr /b /i /l /c:"%~1;" "%USR%"`) do set "R=%%X"
if defined R for /f "tokens=1-10 delims=;" %%a in ("!R!") do >>"%TXT%" echo        %%a   Nombre: %%j   Estado: %%e   Ultimo inicio: %%c   Dias sin conectarse: %%d   Fecha de alta: %%i   Num grupos: %%f
goto :eof

:grupos_de
set "GL="
for /f "tokens=2 delims=;" %%g in ('findstr /b /i /l /c:"%~1;" "%GRUPOS%"') do set "GL=!GL!; %%g"
>>"%TXT%" echo    %~1   Grupos:!GL!
goto :eof

:estado
set "CNT=0"
for /f %%C in ('findstr /l /c:";%~1;" "%USR%" ^| find /c /v ""') do set "CNT=%%C"
>>"%TXT%" echo.
>>"%TXT%" echo    --- %~1: %CNT% cuentas ---
for /f "tokens=1 delims=;" %%U in ('findstr /l /c:";%~1;" "%USR%"') do >>"%TXT%" echo        %%U
goto :eof

:revisar
net user "%~1" /domain >nul 2>&1
if errorlevel 1 >>"%TXT%" echo    %~1   - NO ENCONTRADA en AD (eliminada o renombrada). Detectada el %HOYF% %HORA%
goto :eof

:eventos
>>"%TXT%" echo.
>>"%TXT%" echo    --- Controlador %~1 ---
wevtutil qe Security /r:%~1 /c:300 /rd:true /f:text /q:"*[System[(EventID=4726 or EventID=4725 or EventID=4729 or EventID=4733 or EventID=4757)]]" >>"%TXT%" 2>&1
if errorlevel 1 >>"%TXT%" echo    No se pudo leer el log de seguridad de %~1. Se requieren permisos de lectura del log.
goto :eof

:permgrupo
rem %~1 = grupo   %~2 = permisos   %~3 = nivel
>>"%TXT%" echo.
>>"%TXT%" echo    --- %~1  (nivel %~3) ---
>>"%TXT%" echo       Permisos: %~2
set "CNT=0"
for /f %%C in ('findstr /e /l /c:";%~1" "%GRUPOS%" ^| find /c /v ""') do set "CNT=%%C"
>>"%TXT%" echo       Miembros (incluye anidados): !CNT!
for /f "tokens=1 delims=;" %%U in ('findstr /e /l /c:";%~1" "%GRUPOS%"') do >>"%TXT%" echo          %%U
goto :eof

:nivelusr
rem %~1 = usuario. Escribe su nivel y sus grupos.
call :nivel "%~1"
>>"%TXT%" echo        %~1   Nivel: !NIVTXT!   Grupos:!GL!
goto :eof

:nivel
rem %~1 = usuario. Deja en MAXR el rango mas alto, en NIVTXT el nivel y en GL los grupos.
set "MAXR=0"
set "GL="
set "NIVTXT=Ninguno"
for /f "tokens=2 delims=;" %%g in ('findstr /b /i /l /c:"%~1;" "%GRUPOS%"') do call :nivelg "%%g"
if "!MAXR!"=="4" set "NIVTXT=Critico"
if "!MAXR!"=="3" set "NIVTXT=Alto"
if "!MAXR!"=="2" set "NIVTXT=Medio"
if "!MAXR!"=="1" set "NIVTXT=Bajo"
goto :eof

:nivelg
rem %~1 = grupo. Calcula su rango (4 critico, 3 alto, 2 medio, 1 otro) y lo suma a GL.
set "G=%~1"
set "R=1"
if "!G!"=="Enterprise Admins" set "R=4"
if "!G!"=="Schema Admins" set "R=4"
if "!G!"=="Domain Admins" set "R=4"
if "!G!"=="Administrators" set "R=4"
if "!G!"=="Backup Operators" set "R=3"
if "!G!"=="DnsAdmins" set "R=3"
if "!G!"=="Server Operators" set "R=3"
if "!G!"=="Account Operators" set "R=2"
if "!G!"=="Print Operators" set "R=2"
if "!G!"=="Group Policy Creator Owners" set "R=2"
if !R! GTR !MAXR! set "MAXR=!R!"
set "GL=!GL!; !G!"
goto :eof

:hl
rem Escribe una linea del TXT en el HTML: titulos para las secciones, texto para el resto.
set "LN=%~1"
if not defined LN (
  >>"%HTML%" echo ^<div class="l"^>^&nbsp;^</div^>
  goto :eof
)
echo(!LN!| findstr /r /c:"^ [A-J]) " >nul && goto :hl_h2
echo(!LN!| findstr /r /c:"^ *--- " >nul && goto :hl_h3
echo(!LN!| findstr /r /c:"^=====" >nul && goto :hl_hr
>>"%HTML%" echo ^<div class="l"^>!LN!^</div^>
goto :eof
:hl_h2
>>"%HTML%" echo ^<h2^>!LN!^</h2^>
goto :eof
:hl_h3
>>"%HTML%" echo ^<h3^>!LN!^</h3^>
goto :eof
:hl_hr
>>"%HTML%" echo ^<hr^>
goto :eof

:jdn
rem Entrada: D (dia), M (mes), Y (anio). Salida: _J (dia juliano).
rem El truco "0%D%" + x:~-2 evita que 08 y 09 se traten como octal.
set "x=0%D%" & set /a _d=1!x:~-2!-100
set "x=0%M%" & set /a _m=1!x:~-2!-100
set /a _y=%Y%
set /a "_a=(14-_m)/12"
set /a _yy=_y+4800-_a
set /a _mm=_m+12*_a-3
set /a "_J=_d+(153*_mm+2)/5+365*_yy+_yy/4-_yy/100+_yy/400-32045"
goto :eof
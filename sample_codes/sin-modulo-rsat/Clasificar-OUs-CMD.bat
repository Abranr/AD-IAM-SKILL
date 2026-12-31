@echo off
REM ============================================================
REM  Clasificar-OUs.bat
REM  SOLO LECTURA: usa dsquery (RSAT). No crea, modifica ni borra
REM  nada en Active Directory.
REM  Uso:  Clasificar-OUs.bat
REM        Clasificar-OUs.bat "OU=Algo,DC=empresa,DC=local"  (opcional)
REM ============================================================
chcp 1252 >nul
setlocal EnableDelayedExpansion
title Clasificar OUs (solo lectura)

echo ==============================================
echo  CLASIFICACION DE UNIDADES ORGANIZATIVAS (OU)
echo  SOLO LECTURA: no crea, modifica ni borra nada en AD
echo ==============================================
echo.

where dsquery >nul 2>&1
if errorlevel 1 (
  echo [ERROR] No se encontro dsquery. Instale RSAT ^(Herramientas de administracion de AD^).
  pause
  exit /b 1
)

set "BASE=%~1"
if not defined BASE (
  if "%USERDNSDOMAIN%"=="" (
    echo [ERROR] No se detecta el dominio. Ejecute asi:
    echo         Clasificar-OUs.bat "DC=empresa,DC=local"
    pause
    exit /b 1
  )
  for %%P in ("%USERDNSDOMAIN:.=" "%") do set "BASE=!BASE!,DC=%%~P"
  set "BASE=!BASE:~1!"
)

REM ---- Fecha y hora para los nombres de archivo ----
for %%T in (%date%) do echo %%T| findstr /c:"/" >nul && set "HOYF=%%T"
set "DD=00"
set "MM=00"
set "AA=0000"
if defined HOYF (
  set "DD=%HOYF:~0,2%"
  set "MM=%HOYF:~3,2%"
  set "AA=%HOYF:~6,4%"
)
set "TM=%time: =0%"
set "STAMP=%AA%%MM%%DD%_%TM:~0,2%%TM:~3,2%%TM:~6,2%"
set "FECHA=%DD%/%MM%/%AA% %TM:~0,2%:%TM:~3,2%:%TM:~6,2%"

set "OUT=%USERPROFILE%\Downloads\AD_OUs"
if not exist "%OUT%" mkdir "%OUT%"
set "CSV=%OUT%\OUs_clasificadas_%STAMP%.csv"
set "HTML=%OUT%\Reporte_OUs_%STAMP%.html"
set "RAW=%OUT%\_ous_raw.txt"
set "TMPF=%OUT%\_tmp.txt"
set "ERRF=%OUT%\_err_ou.txt"

echo Consultando OUs bajo: %BASE%
dsquery ou "%BASE%" -limit 0 -o dn > "%RAW%" 2> "%ERRF%"

set "TOTAL=0"
for /f %%N in ('find /c /v "" ^< "%RAW%"') do set "TOTAL=%%N"
if "%TOTAL%"=="0" (
  echo [ERROR] No se obtuvieron OUs. Revise la conexion al dominio y el DN base.
  type "%ERRF%"
  pause
  exit /b 1
)

REM ---- Encabezado del CSV (punto y coma, para Excel en espanol) ----
> "%CSV%" echo Nombre;Ruta (hoja a raiz);Nivel;Categoria;Usuarios directos;Equipos directos;Grupos directos;Estado;DN

echo.
echo Procesando OUs...
set "N_OU=0"
for /f "usebackq delims=" %%L in ("%RAW%") do (
  set /a N_OU+=1
  call :procesa "%%~L"
)

REM ---- Reporte HTML ----
> "%HTML%" echo ^<!DOCTYPE html^>
>> "%HTML%" echo ^<html lang="es"^>^<head^>^<meta charset="windows-1252"^>^<meta name="viewport" content="width=device-width, initial-scale=1"^>^<title^>Reporte de OUs^</title^>
>> "%HTML%" echo ^<style^>
>> "%HTML%" echo body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433}
>> "%HTML%" echo .top{background:#1f3a5f;color:#ffffff;padding:18px 28px}
>> "%HTML%" echo .top h1{margin:0 0 6px 0;font-size:22px}
>> "%HTML%" echo .top p{margin:0;font-size:13px;opacity:0.9}
>> "%HTML%" echo .wrap{padding:20px 28px}
>> "%HTML%" echo h2{font-size:16px;color:#1f3a5f;border-bottom:2px solid #1f3a5f;padding-bottom:4px;margin-top:26px}
>> "%HTML%" echo table{border-collapse:collapse;width:100%;max-width:100%;overflow-x:auto;display:block;background:#ffffff;font-size:13px}
>> "%HTML%" echo th{background:#dfe6f1;text-align:left;padding:7px 9px;border:1px solid #c5cfdf;cursor:default}
>> "%HTML%" echo td{padding:6px 9px;border:1px solid #dde3ec;vertical-align:top}
>> "%HTML%" echo .nota{font-size:12px;color:#555;margin-top:14px}
>> "%HTML%" echo @media (max-width:820px){table{font-size:11px} th,td{padding:4px 5px} .wrap{padding:14px}}
>> "%HTML%" echo ^</style^>^</head^>^<body^>
>> "%HTML%" echo ^<div class="top"^>^<h1^>Reporte de Unidades Organizativas (OU)^</h1^>^<p^>Generado: %FECHA% ^| Dominio: %BASE% ^| Solo lectura^</p^>^</div^>
>> "%HTML%" echo ^<div class="wrap"^>
>> "%HTML%" echo ^<h2^>Resumen por categoria^</h2^>^<table^>^<tr^>^<th^>Categoria^</th^>^<th^>OUs^</th^>^</tr^>

call :conteo "Controladores de dominio"
call :conteo "Administracion / privilegiada"
call :conteo "Cuentas de servicio"
call :conteo "Servidores"
call :conteo "Equipos"
call :conteo "Usuarios"
call :conteo "Grupos"
call :conteo "Deshabilitadas / baja"
call :conteo "Departamento u otra - revisar"

>> "%HTML%" echo ^</table^>
>> "%HTML%" echo ^<h2^>Detalle por OU^</h2^>^<table^>^<tr^>^<th^>Nombre^</th^>^<th^>Ruta (hoja a raiz)^</th^>^<th^>Nivel^</th^>^<th^>Categoria^</th^>^<th^>Usuarios directos^</th^>^<th^>Equipos directos^</th^>^<th^>Grupos directos^</th^>^<th^>Estado^</th^>^<th^>DN^</th^>^</tr^>
for /f "usebackq skip=1 tokens=1-9 delims=;" %%a in ("%CSV%") do (
  >> "%HTML%" echo ^<tr^>^<td^>%%a^</td^>^<td^>%%b^</td^>^<td^>%%c^</td^>^<td^>%%d^</td^>^<td^>%%e^</td^>^<td^>%%f^</td^>^<td^>%%g^</td^>^<td^>%%h^</td^>^<td^>%%i^</td^>^</tr^>
)
>> "%HTML%" echo ^</table^>
>> "%HTML%" echo ^<p class="nota"^>La categoria se asigna por el nombre de la OU y es orientativa. Revise las que aparecen como "revisar". Nivel 1 = directamente bajo el dominio.^</p^>
>> "%HTML%" echo ^</div^>^</body^>^</html^>

del "%RAW%" "%TMPF%" "%ERRF%" >nul 2>&1

echo.
echo ==============================================
echo  Listo. OUs analizadas: %N_OU%
echo  CSV : %CSV%
echo  HTML: %HTML%
echo ==============================================
start "" "%HTML%"
pause
exit /b 0


REM ============================================================
REM  Subrutinas
REM ============================================================

:procesa
REM  %~1 = DN de la OU
set "DN=%~1"
set "REL="
set "NIV=0"
set "RESTO=%DN%"

:rel
REM  Recorre el DN de hoja a raiz y arma la ruta con los OU=
set "PART="
for /f "tokens=1* delims=," %%a in ("!RESTO!") do (
  set "PART=%%a"
  set "RESTO=%%b"
)
if "!PART:~0,3!"=="OU=" (
  set /a NIV+=1
  set "REL=!REL!/!PART:~3!"
  goto :rel
)
if defined REL set "REL=!REL:~1!"

REM  Nombre = primer elemento de la ruta
set "NOM="
for /f "tokens=1 delims=/" %%n in ("!REL!") do set "NOM=%%n"

REM  Cuantos usuarios, equipos y grupos hay directamente dentro de la OU
set "NU=0"
set "NE=0"
set "NG=0"
dsquery user "%DN%" -scope onelevel -limit 0 > "%TMPF%" 2>nul
for /f %%C in ('find /c /v "" ^< "%TMPF%"') do set "NU=%%C"
dsquery computer "%DN%" -scope onelevel -limit 0 > "%TMPF%" 2>nul
for /f %%C in ('find /c /v "" ^< "%TMPF%"') do set "NE=%%C"
dsquery group "%DN%" -scope onelevel -limit 0 > "%TMPF%" 2>nul
for /f %%C in ('find /c /v "" ^< "%TMPF%"') do set "NG=%%C"

set /a SUMA=NU+NE+NG
set "EST=Con objetos"
if %SUMA%==0 set "EST=Vacia"

call :clasif "%NOM%"

>> "%CSV%" echo %NOM%;%REL%;%NIV%;%CAT%;%NU%;%NE%;%NG%;%EST%;"%DN%"
echo   - %REL%
goto :eof


:clasif
REM  Asigna CAT segun palabras clave del nombre de la OU (la primera que coincida gana)
set "CAT=Departamento u otra - revisar"
echo(%~1| findstr /i "Controller" >nul && set "CAT=Controladores de dominio" && goto :eof
echo(%~1| findstr /i "Admins Administradores Administrators Privileg Tier" >nul && set "CAT=Administracion / privilegiada" && goto :eof
echo(%~1| findstr /i "Servicio Service Svc" >nul && set "CAT=Cuentas de servicio" && goto :eof
echo(%~1| findstr /i "Servidor Server" >nul && set "CAT=Servidores" && goto :eof
echo(%~1| findstr /i "Equipo Computer Workstation Estacion Laptop" >nul && set "CAT=Equipos" && goto :eof
echo(%~1| findstr /i "Usuario User Personal Empleado Staff" >nul && set "CAT=Usuarios" && goto :eof
echo(%~1| findstr /i "Grupo Group" >nul && set "CAT=Grupos" && goto :eof
echo(%~1| findstr /i "Deshab Disab Baja Inactiv Retir Archivo Cuarentena" >nul && set "CAT=Deshabilitadas / baja" && goto :eof
goto :eof


:conteo
REM  %~1 = nombre de la categoria; escribe una fila del resumen en el HTML
set "CNT=0"
for /f %%n in ('findstr /c:";%~1;" "%CSV%" ^| find /c /v ""') do set "CNT=%%n"
>> "%HTML%" echo ^<tr^>^<td^>%~1^</td^>^<td^>%CNT%^</td^>^</tr^>
goto :eof
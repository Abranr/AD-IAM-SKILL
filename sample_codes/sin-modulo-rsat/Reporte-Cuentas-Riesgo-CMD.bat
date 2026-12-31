@echo off
REM ============================================================
REM  Reporte-Cuentas-Riesgo.bat
REM  SOLO LECTURA: usa dsquery (RSAT). No crea, modifica ni borra
REM  nada en Active Directory.
REM  Secciones:
REM    1) Cuentas deshabilitadas
REM    2) Cuentas con la contrasena que nunca expira
REM    3) Usuarios sin inicio de sesion (6 semanas o mas)
REM    4) Equipos sin inicio de sesion (12 semanas o mas)
REM    5) Cuentas de servicio (svc*)
REM  Uso:  Reporte-Cuentas-Riesgo.bat
REM        Reporte-Cuentas-Riesgo.bat "DC=empresa,DC=local"  (opcional)
REM ============================================================
chcp 1252 >nul
setlocal EnableDelayedExpansion
title Reporte de cuentas de riesgo (solo lectura)

echo ==============================================
echo  REPORTE DE CUENTAS DE RIESGO (SOLO LECTURA)
echo  No crea, modifica ni borra nada en AD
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
    echo         Reporte-Cuentas-Riesgo.bat "DC=empresa,DC=local"
    pause
    exit /b 1
  )
  for %%P in ("%USERDNSDOMAIN:.=" "%") do set "BASE=!BASE!,DC=%%~P"
  set "BASE=!BASE:~1!"
)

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

set "OUT=%USERPROFILE%\Downloads\AD_Cuentas_Riesgo"
if not exist "%OUT%" mkdir "%OUT%"
set "HTML=%OUT%\Reporte_Cuentas_Riesgo_%STAMP%.html"
set "T1=%OUT%\_t1.txt"
set "T2=%OUT%\_t2.txt"
set "T3=%OUT%\_t3.txt"
set "T4=%OUT%\_t4.txt"
set "T5=%OUT%\_t5.txt"

echo Consultando AD bajo: %BASE%
echo.

REM ---- Consultas (solo lectura) ----
echo  [1/5] Cuentas deshabilitadas...
dsquery user "%BASE%" -scope subtree -limit 0 -filter "(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=2))" > "%T1%" 2>nul
echo  [2/5] Contrasena que nunca expira...
dsquery user "%BASE%" -scope subtree -limit 0 -filter "(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=65536))" > "%T2%" 2>nul
echo  [3/5] Usuarios sin inicio de sesion (6 semanas o mas)...
dsquery user "%BASE%" -inactive 6 -limit 0 > "%T3%" 2>nul
echo  [4/5] Equipos sin inicio de sesion (12 semanas o mas)...
dsquery computer "%BASE%" -inactive 12 -limit 0 > "%T4%" 2>nul
echo  [5/5] Cuentas de servicio (svc*)...
dsquery user "%BASE%" -samid "svc*" -limit 0 > "%T5%" 2>nul

REM ---- HTML ----
> "%HTML%" echo ^<!DOCTYPE html^>
>> "%HTML%" echo ^<html lang="es"^>^<head^>^<meta charset="windows-1252"^>^<meta name="viewport" content="width=device-width, initial-scale=1"^>^<title^>Reporte de cuentas de riesgo^</title^>
>> "%HTML%" echo ^<style^>
>> "%HTML%" echo body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433}
>> "%HTML%" echo .top{background:#1f3a5f;color:#ffffff;padding:18px 28px}
>> "%HTML%" echo .top h1{margin:0 0 6px 0;font-size:22px}
>> "%HTML%" echo .top p{margin:0;font-size:13px;opacity:0.9}
>> "%HTML%" echo main{padding:20px 28px}
>> "%HTML%" echo h2{font-size:16px;color:#1f3a5f;border-bottom:2px solid #1f3a5f;padding-bottom:4px;margin-top:26px}
>> "%HTML%" echo table{border-collapse:collapse;width:100%;max-width:100%;overflow-x:auto;display:block;background:#ffffff;font-size:13px}
>> "%HTML%" echo th{background:#dfe6f1;text-align:left;padding:7px 9px;border:1px solid #c5cfdf}
>> "%HTML%" echo td{padding:6px 9px;border:1px solid #dde3ec;vertical-align:top}
>> "%HTML%" echo .nota{font-size:12px;color:#555;margin-top:14px}
>> "%HTML%" echo @media (max-width:820px){table{font-size:11px} th,td{padding:4px 5px} main{padding:14px}}
>> "%HTML%" echo ^</style^>^</head^>^<body^>
>> "%HTML%" echo ^<div class="top"^>^<h1^>Reporte de cuentas de riesgo (solo lectura)^</h1^>^<p^>Generado: %FECHA% ^| Dominio: %BASE%^</p^>^</div^>^<main^>

call :tabla "1. Cuentas deshabilitadas" "%T1%" "Deshabilitada"
call :tabla "2. Contrasena que nunca expira" "%T2%" "Nunca expira"
call :tabla "3. Usuarios sin inicio de sesion (6 semanas o mas)" "%T3%" "Usuario inactivo"
call :tabla "4. Equipos sin inicio de sesion (12 semanas o mas)" "%T4%" "Equipo inactivo"
call :tabla "5. Cuentas de servicio (svc*)" "%T5%" "Cuenta de servicio"

>> "%HTML%" echo ^<p class="nota"^>Notas: la fecha de ultimo inicio de sesion en AD es aproximada (puede tener un margen de unas dos semanas). Las cuentas deshabilitadas que aun pertenezcan a grupos privilegiados se revisan en el reporte de administradores.^</p^>
>> "%HTML%" echo ^</main^>^</body^>^</html^>

del "%T1%" "%T2%" "%T3%" "%T4%" "%T5%" 2>nul

echo.
echo ==============================================
echo  Listo.
echo  HTML: %HTML%
echo ==============================================
start "" "%HTML%"
pause
exit /b 0


REM ============================================================
REM  Subrutinas
REM ============================================================

:tabla
REM  %~1 = titulo, %~2 = archivo con DNs, %~3 = tipo
>> "%HTML%" echo ^<h2^>%~1^</h2^>^<table^>^<tr^>^<th^>Nombre^</th^>^<th^>Tipo^</th^>^<th^>OU / contenedor^</th^>^</tr^>
set "N=0"
for /f "usebackq delims=" %%L in ("%~2") do (
  set /a N+=1
  call :fila "%%~L" "%~3"
)
if "!N!"=="0" >> "%HTML%" echo ^<tr^>^<td colspan="3"^>Sin resultados^</td^>^</tr^>
>> "%HTML%" echo ^</table^>
goto :eof


:fila
REM  %~1 = DN, %~2 = tipo
set "DN=%~1"
set "NOMBRE="
for /f "tokens=1 delims=," %%a in ("%DN%") do set "NOMBRE=%%a"
set "NOMBRE=%NOMBRE:~3%"
set "CONT=%DN:*,=%"
>> "%HTML%" echo ^<tr^>^<td^>%NOMBRE%^</td^>^<td^>%~2^</td^>^<td^>%CONT%^</td^>^</tr^>
goto :eof
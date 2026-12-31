@echo off
chcp 1252 >nul
setlocal EnableDelayedExpansion
title Usuarios y equipos por OU (solo lectura)

rem ============================================================
rem Leer-Usuarios-Equipos-OU.bat  (cmd, sin PowerShell)
rem SOLO LECTURA: usa dsquery y dsget. No modifica nada en AD.
rem Genera un HTML con las OU en forma de arbol (como en la consola),
rem y dentro de cada OU sus usuarios y equipos con descripcion y grupos.
rem Nota: hace varias consultas por objeto; puede tardar mucho en dominios grandes.
rem ============================================================

set "OUT=%USERPROFILE%\Downloads\AD_Objetos"
if not exist "%OUT%" mkdir "%OUT%"
set "HOYF=%date%"
set "HORA=%time: =0%"
set "HORA=!HORA:~0,8!"
set "SELLO=%date:/=-%_%time:~0,2%-%time:~3,2%"
set "SELLO=%SELLO: =0%"
set "HTML=%OUT%\Reporte_OU_%SELLO%.html"
set "OUS=%OUT%\_ous.txt"
set "OBJ=%OUT%\_obj.txt"
set "LISTA=%OUT%\_grupos_alto.txt"

set "BASE="
for %%P in ("%USERDNSDOMAIN:.=" "%") do set "BASE=!BASE!,DC=%%~P"
set "BASE=!BASE:~1!"

rem ---------- Lista de grupos de alto privilegio (ingles y espanol) ----------
>"%LISTA%" echo Enterprise Admins
>>"%LISTA%" echo Admins. de empresas
>>"%LISTA%" echo Schema Admins
>>"%LISTA%" echo Admins. de esquema
>>"%LISTA%" echo Domain Admins
>>"%LISTA%" echo Admins. del dominio
>>"%LISTA%" echo Administrators
>>"%LISTA%" echo Administradores
>>"%LISTA%" echo Account Operators
>>"%LISTA%" echo Operadores de cuentas
>>"%LISTA%" echo Server Operators
>>"%LISTA%" echo Operadores de servidores
>>"%LISTA%" echo Backup Operators
>>"%LISTA%" echo Operadores de copia de seguridad
>>"%LISTA%" echo Print Operators
>>"%LISTA%" echo Operadores de impresion
>>"%LISTA%" echo DnsAdmins
>>"%LISTA%" echo Group Policy Creator Owners
>>"%LISTA%" echo Propietarios del creador de directivas de grupo

echo Listando OU (solo lectura)...
dsquery ou "%BASE%" -limit 0 -o dn > "%OUS%" 2>nul

echo Generando HTML...
>"%HTML%" echo ^<!DOCTYPE html^>
>>"%HTML%" echo ^<html lang="es"^>^<head^>^<meta charset="windows-1252"^>^<meta name="viewport" content="width=device-width, initial-scale=1"^>^<title^>Usuarios y equipos por OU^</title^>
>>"%HTML%" echo ^<style^>body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f3f5f9;color:#1d2433;font-size:14px}.top{background:#1f3a5f;color:#fff;padding:18px 28px}.top h1{margin:0 0 6px 0;font-size:22px}.top p{margin:0;font-size:13px;opacity:.9}main{padding:20px 28px}.ctl input{padding:6px 8px;border:1px solid #c5cfdf;border-radius:6px;min-width:300px;font-size:13px;margin:10px 0}details{margin-left:14px;border-left:1px dotted #c5cfdf;padding-left:8px;margin-top:4px}summary{cursor:pointer;padding:4px 0;font-weight:bold;color:#1f3a5f}.obj{font-size:12px;padding:3px 0 3px 18px;border-bottom:1px solid #eef1f6;word-break:break-word}.obj.alto{color:#8a1c1c;font-weight:bold}@media (max-width:820px){.ctl input{min-width:0;width:100%} main{padding:14px}}^</style^>^</head^>^<body^>
>>"%HTML%" echo ^<div class="top"^>^<h1^>Usuarios y equipos de Active Directory por OU (solo lectura)^</h1^>^<p^>Generado: %HOYF% %HORA%^</p^>^</div^>^<main^>
>>"%HTML%" echo ^<div class="ctl"^>^<input id="q" type="text" placeholder="Buscar usuario, equipo, descripcion, grupo..." oninput="filtra(this.value)"^>^</div^>
>>"%HTML%" echo ^<div id="arbol"^>

rem ---------- Objetos en la raiz del dominio ----------
call :ou "%BASE%"

rem ---------- Objetos en cada OU ----------
for /f "usebackq delims=" %%O in ("%OUS%") do call :ou "%%~O"

>>"%HTML%" echo ^</div^>
>>"%HTML%" echo ^<script^>
>>"%HTML%" echo function filtra(q){q=q.toLowerCase();var objs=document.querySelectorAll('.obj');for(var i=0;i!=objs.length;i++){var ok=objs[i].textContent.toLowerCase().indexOf(q)!=-1;objs[i].style.display=ok?'':'none'}}
>>"%HTML%" echo ^</script^>^</main^>^</body^>^</html^>

del "%OBJ%" "%OUS%" "%LISTA%" 2>nul

echo.
echo Reporte HTML guardado en:
echo   %HTML%
start "" "%HTML%"
pause
goto :eof

rem ============================================================
rem SUBRUTINAS
rem ============================================================

:ou
rem %~1 = DN de la OU (o del dominio). Escribe un bloque <details> con sus objetos.
set "OUDN=%~1"
set "RUTA="
for %%S in ("!OUDN:,=" "!") do (
  set "SEG=%%~S"
  if /i "!SEG:~0,3!"=="OU=" set "RUTA=!SEG:~3! > !RUTA!"
)
if defined RUTA set "RUTA=!RUTA:~0,-3!"
if not defined RUTA set "RUTA=(raiz)"

>>"%HTML%" echo ^<details open^>^<summary^>!RUTA!^</summary^>

dsquery user "!OUDN!" -scope onelevel -limit 0 -o dn > "%OBJ%" 2>nul
for /f "usebackq delims=" %%D in ("%OBJ%") do call :fila "%%~D" user

dsquery computer "!OUDN!" -scope onelevel -limit 0 -o dn > "%OBJ%" 2>nul
for /f "usebackq delims=" %%D in ("%OBJ%") do call :fila "%%~D" computer

>>"%HTML%" echo ^</details^>
goto :eof

:fila
rem %~1 = DN del objeto   %~2 = user o computer
set "FDN=%~1"
set "FTIPO=%~2"
set "CN="
for /f "tokens=1 delims=," %%N in ("!FDN!") do set "CN=%%N"
set "CN=!CN:~3!"

set "DESC="
for /f "usebackq delims=" %%E in (`dsget %FTIPO% "!FDN!" -desc 2^>nul`) do echo(%%E| findstr /i /v /c:"dsget" >nul && set "DESC=%%E"

set "GL="
set "ALTO=No"
if "%FTIPO%"=="user" (
  for /f "usebackq delims=" %%L in (`dsget user "!FDN!" -memberof 2^>nul`) do call :grupo "%%L"
)

set "CLS=obj"
if "!ALTO!"=="Si" set "CLS=obj alto"
set "ET=Usuario"
if "%FTIPO%"=="computer" set "ET=Equipo"
>>"%HTML%" echo ^<div class="!CLS!"^>!ET!: !CN! ^| Descripcion: !DESC! ^| Alto privilegio: !ALTO! ^| Miembro de: !GL!^</div^>
goto :eof

:grupo
rem %~1 = linea de dsget -memberof. Si es un grupo, lo agrega a GL y marca ALTO si es de alto privilegio.
set "LG=%~1"
echo(!LG!| findstr /i /c:"CN=" >nul || goto :eof
for /f "tokens=1 delims=," %%G in ("!LG!") do set "GN=%%G"
set "GN=!GN:*CN=!"
set "GL=!GL! ; !GN!"
echo(!GN!| findstr /i /x /g:"%LISTA%" >nul && set "ALTO=Si"
goto :eof
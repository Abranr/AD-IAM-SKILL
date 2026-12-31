@echo off
setlocal EnableDelayedExpansion
chcp 1252 >nul
title Inventario de Active Directory - solo lectura

rem ==================================================================
rem Inventario de Active Directory - SOLO LECTURA (cmd)
rem Herramientas: ldifde -f (solo exporta), dsquery (solo consulta),
rem               netdom query fsmo (solo consulta) y find (cuenta).
rem Genera: LDIF originales, listas TXT, resumen.txt e Inventario_AD.html
rem         con tablas ordenadas por nombre, lista para imprimir a PDF.
rem No crea, modifica, mueve, renombra ni elimina objetos de AD.
rem ==================================================================

rem --- Carpeta de salida: Descargas\Inventario_AD_AAAAMMDD_HHMM
for /f "tokens=2-4 delims=/ " %%a in ("%DATE%") do set "FDIA=%%c%%b%%a"
set "HORA=%TIME: =0%"
set "HORA=%HORA::=%"
set "HORA=%HORA:.=%"
set "SALIDA=%USERPROFILE%\Downloads\Inventario_AD_%FDIA%_%HORA:~0,4%"
mkdir "%SALIDA%" 2>nul

set "LOG=%SALIDA%\ldifde_log.txt"
set "RES=%SALIDA%\resumen.txt"
set "HTM=%SALIDA%\Inventario_AD.html"
set "CONT=%SALIDA%\_conteos.txt"

rem --- DN del dominio a partir del DNS del equipo (ej. corp.local -> DC=corp,DC=local)
set "DOMDN="
for %%p in (%USERDNSDOMAIN:.= %) do call set "DOMDN=%%DOMDN%%,DC=%%p"
set "DOMDN=%DOMDN:~1%"

rem --- Contexto de configuracion desde el RootDSE (solo lectura)
ldifde -f "%SALIDA%\00_rootdse.ldf" -d "" -p base -r "(objectClass=*)" -l configurationNamingContext >> "%LOG%" 2>&1
set "CFGDN="
for /f "tokens=1,* delims=:" %%a in ('findstr /b /c:"configurationNamingContext" "%SALIDA%\00_rootdse.ldf" 2^>nul') do set "CFGDN=%%b"
set "CFGDN=%CFGDN:~1%"
if "%CFGDN%"=="" set "CFGDN=CN=Configuration,%DOMDN%"

echo Inventario de Active Directory (solo lectura)> "%RES%"
echo Dominio: %USERDNSDOMAIN%>> "%RES%"
echo Fecha: %DATE% %TIME:~0,5%>> "%RES%"
echo DN del dominio: %DOMDN%>> "%RES%"
echo.>> "%RES%"
echo Registros por archivo LDIF (objetos encontrados):>> "%RES%"

echo Exportando con ldifde (solo lectura)...
call :Export "1_usuarios" "%DOMDN%" "(&(objectCategory=person)(objectClass=user))"
call :Export "2_grupos" "%DOMDN%" "(objectCategory=group)"
call :Export "3_equipos" "%DOMDN%" "(objectCategory=computer)"
call :Export "4_ous" "%DOMDN%" "(objectClass=organizationalUnit)"
call :Export "5_confianzas" "CN=System,%DOMDN%" "(objectClass=trustedDomain)"
call :Export "6_sitios_subredes" "CN=Sites,%CFGDN%" "(|(objectClass=site)(objectClass=subnet))"
call :Export "7_politica_dominio" "%DOMDN%" "(objectClass=domainDNS)" base
call :Export "8_politicas_fgpp" "CN=Password Settings Container,CN=System,%DOMDN%" "(objectClass=msDS-PasswordSettings)"
call :Export "9_gmsa" "%DOMDN%" "(objectClass=msDS-GroupManagedServiceAccount)"
call :Export "10_contactos" "%DOMDN%" "(objectClass=contact)"

call :MapaLLT "1_usuarios.ldf" "_map_usuarios.txt"
call :MapaLLT "3_equipos.ldf" "_map_equipos.txt"

echo Generando listas de inactivos y consultas rapidas...
dsquery user -inactive 13 2>> "%LOG%" | sort > "%SALIDA%\1a_usuarios_inactivos_90d.txt"
dsquery user -inactive 26 2>> "%LOG%" | sort > "%SALIDA%\1b_usuarios_inactivos_180d.txt"
dsquery computer -inactive 13 2>> "%LOG%" | sort > "%SALIDA%\3a_equipos_inactivos_90d.txt"
dsquery computer -inactive 26 2>> "%LOG%" | sort > "%SALIDA%\3b_equipos_inactivos_180d.txt"
dsquery server > "%SALIDA%\3c_controladores_dominio.txt" 2>> "%LOG%"
netdom query fsmo > "%SALIDA%\3d_fsmo.txt" 2>> "%LOG%"

call :Lineas "1a_usuarios_inactivos_90d.txt" "Usuarios sin logon 90 dias"
call :Lineas "1b_usuarios_inactivos_180d.txt" "Usuarios sin logon 180 dias"
call :Lineas "3a_equipos_inactivos_90d.txt" "Equipos sin logon 90 dias"
call :Lineas "3b_equipos_inactivos_180d.txt" "Equipos sin logon 180 dias"
call :Lineas "3c_controladores_dominio.txt" "Controladores de dominio"

echo.>> "%RES%"
echo Notas:>> "%RES%"
echo - Los .ldf son la salida original de ldifde y contienen todos los atributos.>> "%RES%"
echo - Inventario_AD.html ordena cada tabla por nombre. Para PDF: abrelo y usa Imprimir, Guardar como PDF.>> "%RES%"
echo - lastLogonTimestamp y pwdLastSet estan en formato FILETIME, sin convertir.>> "%RES%"
echo - Los inactivos usan dsquery -inactive en semanas: 13 aprox. 90 dias, 26 aprox. 180 dias.>> "%RES%"
echo - Sin reportes GPO XML, ACLs ni grupos recursivos (requieren PowerShell).>> "%RES%"
echo - Solo lectura: ningun objeto de Active Directory fue modificado.>> "%RES%"

rem ==================================================================
rem Reporte HTML
rem ==================================================================
echo Generando Inventario_AD.html...
> "%HTM%" echo ^<^!DOCTYPE html^>
echo ^<html lang="es"^>^<head^>^<meta charset="windows-1252"^>^<meta name="viewport" content="width=device-width, initial-scale=1"^>^<title^>Inventario de Active Directory^</title^>>>"%HTM%"
echo ^<style^>>>"%HTM%"
echo body{font-family:Segoe UI,Arial,sans-serif;margin:24px;background:#f5f6f8;color:#1d2330;font-size:13px}>>"%HTM%"
echo h1{font-size:24px;margin-bottom:4px}h2{font-size:17px;margin-top:28px;border-bottom:2px solid #1f4e8c;padding-bottom:4px;color:#1f4e8c}>>"%HTM%"
echo .meta{color:#5b6472;font-size:13px}.nota{color:#5b6472;font-size:12px;margin-top:24px}>>"%HTM%"
echo .cards{display:flex;flex-wrap:wrap;gap:12px;margin-top:16px}>>"%HTM%"
echo .card{background:#ffffff;border:1px solid #d5d9e0;border-radius:8px;padding:12px 16px;min-width:140px}>>"%HTM%"
echo .card b{display:block;font-size:22px;color:#1f4e8c}.card span{font-size:13px;color:#5b6472}>>"%HTM%"
echo table{border-collapse:collapse;background:#ffffff;margin-top:8px;width:100%;max-width:100%;overflow-x:auto;display:block}>>"%HTM%"
echo th,td{border:1px solid #d5d9e0;padding:5px 8px;text-align:left;vertical-align:top}th{background:#eef1f5;position:sticky;top:0}>>"%HTM%"
echo tr:nth-child(even) td{background:#fafbfc}a{color:#1f4e8c}>>"%HTM%"
echo @media (max-width:820px){table{font-size:11px}th,td{padding:4px 5px}}>>"%HTM%"
echo @media print{body{background:#ffffff;margin:8mm;font-size:10px}.card{break-inside:avoid}tr{break-inside:avoid}h2{break-after:avoid}a{color:#000}.nota{font-size:9px}}>>"%HTM%"
echo ^</style^>^</head^>^<body^>>>"%HTM%"

echo ^<h1^>Inventario de Active Directory^</h1^>>>"%HTM%"
echo ^<p class="meta"^>Dominio: %USERDNSDOMAIN% ^| Fecha: %DATE% %TIME:~0,5% ^| Solo lectura^</p^>>>"%HTM%"

echo ^<div class="cards"^>>>"%HTM%"
call :Card "%CNT_1_usuarios%" "Usuarios"
call :Card "%CNT_2_grupos%" "Grupos"
call :Card "%CNT_3_equipos%" "Equipos"
call :Card "%CNT_4_ous%" "OUs"
call :Card "%CNT_9_gmsa%" "gMSA"
call :Card "%CNT_10_contactos%" "Contactos"
echo ^</div^>>>"%HTM%"

echo ^<h2^>Resumen de objetos^</h2^>>>"%HTM%"
echo ^<table^>^<tr^>^<th^>Inventario^</th^>^<th^>Cantidad^</th^>^</tr^>>>"%HTM%"
for /f "usebackq tokens=1,2 delims=|" %%a in ("%CONT%") do echo ^<tr^>^<td^>%%a^</td^>^<td^>%%b^</td^>^</tr^>>>"%HTM%"
echo ^</table^>>>"%HTM%"

call :SeccionLDF "1_usuarios.ldf" "1. Usuarios"
call :SeccionLDF "2_grupos.ldf" "2. Grupos"
call :SeccionLDF "3_equipos.ldf" "3. Equipos"
call :SeccionLDF "4_ous.ldf" "4. Unidades organizativas (OU)"
call :SeccionLDF "9_gmsa.ldf" "5. Cuentas gMSA"
call :SeccionLDF "10_contactos.ldf" "6. Contactos"
call :SeccionLDF "6_sitios_subredes.ldf" "7. Sitios y subredes"
call :SeccionLDF "5_confianzas.ldf" "8. Confianzas"
call :SeccionLDF "7_politica_dominio.ldf" "9. Politica de contrasenas del dominio"
call :SeccionLDF "8_politicas_fgpp.ldf" "10. Politicas de contrasenas finas (FGPP)"

echo ^<h2^>Usuarios y equipos sin inicio de sesion reciente^</h2^>>>"%HTM%"
call :TablaFecha "1a_usuarios_inactivos_90d.txt" "Usuarios sin logon 90 dias" "Cuenta (DN)" "_map_usuarios.txt"
call :TablaFecha "1b_usuarios_inactivos_180d.txt" "Usuarios sin logon 180 dias" "Cuenta (DN)" "_map_usuarios.txt"
call :TablaFecha "3a_equipos_inactivos_90d.txt" "Equipos sin logon 90 dias" "Equipo (DN)" "_map_equipos.txt"
call :TablaFecha "3b_equipos_inactivos_180d.txt" "Equipos sin logon 180 dias" "Equipo (DN)" "_map_equipos.txt"

echo ^<h2^>Controladores de dominio y roles FSMO^</h2^>>>"%HTM%"
call :Tabla "3c_controladores_dominio.txt" "Controladores de dominio" "Servidor"
call :Tabla "3d_fsmo.txt" "Roles FSMO" "Salida de netdom"

echo ^<h2^>Archivos generados^</h2^>^<ul^>>>"%HTM%"
for %%F in ("%SALIDA%\*.ldf") do echo ^<li^>^<a href="%%~nxF"^>%%~nxF^</a^>^</li^>>>"%HTM%"
echo ^</ul^>>>"%HTM%"

echo ^<p class="nota"^>Solo lectura. Ningun objeto de Active Directory fue modificado. Este reporte contiene datos sensibles del dominio: no lo compartas sin revisar.^</p^>>>"%HTM%"
echo ^</body^>^</html^>>>"%HTM%"

del "%SALIDA%\_map_usuarios.txt" "%SALIDA%\_map_equipos.txt" 2>nul
echo.
echo Listo. Archivos en: %SALIDA%
start "" "%HTM%"
pause
endlocal
exit /b

rem ==================================================================
rem :Export nombre base filtro [alcance]
rem Exporta con ldifde -f (solo lectura) y cuenta los objetos.
rem ==================================================================
:Export
set "SCOPE=subtree"
if not "%~4"=="" set "SCOPE=%~4"
echo   Exportando %~1
ldifde -f "%SALIDA%\%~1.ldf" -d "%~2" -p %SCOPE% -r "%~3" >> "%LOG%" 2>&1
if errorlevel 1 echo   ERROR al exportar %~1, ver ldifde_log.txt
set "N=0"
for /f %%n in ('findstr /b /c:"dn: " "%SALIDA%\%~1.ldf" 2^>nul ^| find /c /v ""') do set "N=%%n"
set "CNT_%~1=%N%"
echo   %~1: %N% objetos>> "%RES%"
echo %~1^|%N%>> "%CONT%"
exit /b

rem ==================================================================
rem :Lineas archivo descripcion
rem Cuenta las lineas de una lista de consulta y guarda el conteo.
rem ==================================================================
:Lineas
set "N=0"
for /f %%n in ('type "%SALIDA%\%~1" 2^>nul ^| find /c /v ""') do set "N=%%n"
echo   %~2: %N%>> "%RES%"
echo %~2^|%N%>> "%CONT%"
exit /b

rem ==================================================================
rem :Card cantidad etiqueta
rem ==================================================================
:Card
echo ^<div class="card"^>^<b^>%~1^</b^>^<span^>%~2^</span^>^</div^>>>"%HTM%"
exit /b

rem ==================================================================
rem :SeccionLDF archivo.ldf titulo
rem Lee un LDIF, extrae nombre, cuenta, estado, descripcion, fechas y OU,
rem y escribe una tabla ordenada por nombre.
rem ==================================================================
:SeccionLDF
echo ^<h2^>%~2^</h2^>>>"%HTM%"
if not exist "%SALIDA%\%~1" goto :SeccionVacia
set "TMP=%SALIDA%\_tmp_%~1.txt"
set "TMP2=%SALIDA%\_ord_%~1.txt"
type nul > "%TMP%"
set "NOM=" & set "CTA=" & set "DESC=" & set "CRE=" & set "MOD=" & set "UAC=" & set "DN=" & set "BIT="
for /f "usebackq delims=" %%L in ("%SALIDA%\%~1") do (
  set "L=%%L"
  if "!L:~0,4!"=="dn: " call :Escribir
  if "!L:~0,4!"=="dn: " set "DN=!L:~4!"
  if "!L:~0,6!"=="name: " set "NOM=!L:~6!"
  if "!L:~0,16!"=="sAMAccountName: " set "CTA=!L:~16!"
  if "!L:~0,13!"=="description: " set "DESC=!L:~13!"
  if "!L:~0,13!"=="whenCreated: " set "CRE=!L:~13!"
  if "!L:~0,13!"=="whenChanged: " set "MOD=!L:~13!"
  if "!L:~0,20!"=="userAccountControl: " set "UAC=!L:~20!"
)
call :Escribir
sort "%TMP%" /o "%TMP2%"
echo ^<table^>^<tr^>^<th^>Nombre^</th^>^<th^>Cuenta^</th^>^<th^>Habilitado^</th^>^<th^>Descripcion^</th^>^<th^>Creado^</th^>^<th^>Modificado^</th^>^<th^>Ubicacion (OU)^</th^>^</tr^>>>"%HTM%"
type "%TMP2%">>"%HTM%"
echo ^</table^>>>"%HTM%"
echo ^<p^>^<a href="%~1"^>Ver LDIF original (%~1)^</a^>^</p^>>>"%HTM%"
del "%TMP%" "%TMP2%" 2>nul
goto :eof
:SeccionVacia
echo ^<p^>Sin datos.^</p^>>>"%HTM%"
goto :eof

rem ==================================================================
rem :Escribir  (escribe el objeto actual en el temporal y limpia variables)
rem ==================================================================
:Escribir
if not defined DN goto :EscribirLimpiar
if not defined NOM if not defined CTA goto :EscribirLimpiar
if not defined NOM set "NOM=!CTA!"
if not defined CTA set "CTA=-"
set "EST=-"
if defined UAC set /a "BIT=!UAC! & 2"
if defined UAC if "!BIT!"=="0" set "EST=Si"
if defined UAC if not "!BIT!"=="0" set "EST=No"
set "FC=-"
set "FM=-"
if defined CRE set "FC=!CRE:~0,4!-!CRE:~4,2!-!CRE:~6,2!"
if defined MOD set "FM=!MOD:~0,4!-!MOD:~4,2!-!MOD:~6,2!"
if not defined DESC set "DESC=-"
set "OU=!DN:*,=!"
set "NOM=!NOM:&=y!"
set "NOM=!NOM:<=-!"
set "NOM=!NOM:>=-!"
set "NOM=!NOM:|=/!"
set "CTA=!CTA:&=y!"
set "CTA=!CTA:<=-!"
set "CTA=!CTA:>=-!"
set "DESC=!DESC:&=y!"
set "DESC=!DESC:<=-!"
set "DESC=!DESC:>=-!"
set "OU=!OU:&=y!"
set "OU=!OU:<=-!"
set "OU=!OU:>=-!"
echo ^<tr data-k="!NOM!"^>^<td^>!NOM!^</td^>^<td^>!CTA!^</td^>^<td^>!EST!^</td^>^<td^>!DESC!^</td^>^<td^>!FC!^</td^>^<td^>!FM!^</td^>^<td^>!OU!^</td^>^</tr^>>>"%TMP%"
:EscribirLimpiar
set "NOM=" & set "CTA=" & set "DESC=" & set "CRE=" & set "MOD=" & set "UAC=" & set "BIT=" & set "EST=" & set "DN="
exit /b

rem ==================================================================
rem :Tabla archivo titulo columna
rem Escribe una seccion HTML con una tabla de una lista de consulta.
rem ==================================================================
:Tabla
echo ^<h3^>%~2^</h3^>>>"%HTM%"
if not exist "%SALIDA%\%~1" goto :TablaVacia
echo ^<table^>^<tr^>^<th^>%~3^</th^>^</tr^>>>"%HTM%"
for /f "usebackq delims=" %%L in ("%SALIDA%\%~1") do echo ^<tr^>^<td^>%%L^</td^>^</tr^>>>"%HTM%"
echo ^</table^>>>"%HTM%"
goto :eof
:TablaVacia
echo ^<p^>Sin datos.^</p^>>>"%HTM%"
goto :eof

rem ==================================================================
rem :MapaLLT archivo.ldf mapa.txt
rem Genera una linea DN|lastLogonTimestamp por objeto del LDIF (solo lectura).
rem ==================================================================
:MapaLLT
type nul > "%SALIDA%\%~2"
set "DN="
set "LLT="
for /f "usebackq delims=" %%L in ("%SALIDA%\%~1") do (
  set "L=%%L"
  if "!L:~0,4!"=="dn: " call :EscribirLLT "%SALIDA%\%~2"
  if "!L:~0,4!"=="dn: " set "DN=!L:~4!"
  if "!L:~0,20!"=="lastLogonTimestamp: " set "LLT=!L:~20!"
)
call :EscribirLLT "%SALIDA%\%~2"
goto :eof

:EscribirLLT
if defined DN >>"%~1" echo !DN!^|!LLT!
set "LLT="
exit /b

rem ==================================================================
rem :TablaFecha archivo titulo columna mapa
rem Lista de DN de inactivos con fecha de ultimo logon AAAA-MM-DD.
rem ==================================================================
:TablaFecha
>>"%HTM%" echo ^<h3^>%~2^</h3^>
if not exist "%SALIDA%\%~1" goto :TablaVacia
>>"%HTM%" echo ^<table^>^<tr^>^<th^>%~3^</th^>^<th^>Ultimo logon^</th^>^</tr^>
for /f "usebackq delims=" %%L in ("%SALIDA%\%~1") do (
  set "L=%%L"
  set "L=!L:"=!"
  set "V="
  for /f "tokens=1,* delims=|" %%p in ('findstr /L /b /c:"!L!|" "%SALIDA%\%~4" 2^>nul') do set "V=%%q"
  set "FECHA=Sin registro"
  if defined V if "!V!"=="0" set "FECHA=Nunca"
  if defined V if not "!V!"=="0" call :Fecha "!V!"
  if defined L >>"%HTM%" echo ^<tr^>^<td^>!L!^</td^>^<td^>!FECHA!^</td^>^</tr^>
)
>>"%HTM%" echo ^</table^>
goto :eof

rem ==================================================================
rem :Fecha FILETIME  -> FECHA = AAAA-MM-DD (UTC)
rem FILETIME = 100 ns desde 1601. Dias = primeros 9 digitos / 864.
rem Luego se convierte dias desde 1601 a calendario (algoritmo civil).
rem ==================================================================
:Fecha
set "FT=%~1"
set "FECHA=-"
if "%FT:~9,1%"=="" exit /b
set "FT_A=%FT:~0,9%"
set /a "FT_D=FT_A/864"
set /a "FT_Z=FT_D-134774+719468"
set /a "FT_ERA=FT_Z/146097"
set /a "FT_DOE=FT_Z-FT_ERA*146097"
set /a "FT_YOE=(FT_DOE-FT_DOE/1460+FT_DOE/36524-FT_DOE/146096)/365"
set /a "FT_Y=FT_YOE+FT_ERA*400"
set /a "FT_DOY=FT_DOE-(365*FT_YOE+FT_YOE/4-FT_YOE/100)"
set /a "FT_MP=(5*FT_DOY+2)/153"
set /a "FT_DD=FT_DOY-(153*FT_MP+2)/5+1"
set /a "FT_M=FT_MP+3"
if %FT_MP% GEQ 10 set /a "FT_M=FT_MP-9"
if %FT_M% LEQ 2 set /a "FT_Y+=1"
set "FT_MM=0%FT_M%"
set "FT_MM=%FT_MM:~-2%"
set "FT_DDS=0%FT_DD%"
set "FT_DDS=%FT_DDS:~-2%"
set "FECHA=%FT_Y%-%FT_MM%-%FT_DDS%"
exit /b
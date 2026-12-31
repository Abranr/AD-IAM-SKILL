@echo off
setlocal EnableDelayedExpansion
chcp 1252 >nul
title Auditoria AD complementaria - solo lectura

rem ==================================================================
rem Auditoria AD complementaria - SOLO LECTURA (cmd)
rem Completa lo que no cubren Inventario-AD.bat ni Diagnostico-Servidores.bat:
rem cuentas de riesgo, delegacion, SPN, sIDHistory, adminCount, grupos
rem privilegiados recursivos, cuentas foraneas, equipos con sistema sin
rem soporte o sin LAPS, GPO sin vinculo, Print Spooler en controladores,
rem permisos de replicacion en la raiz y plantillas de AD CS.
rem Herramientas: ldifde -f, dsquery, dsget, dsacls (sin /G /R /D),
rem sc query y certutil -catemplates. No crea, modifica ni elimina nada.
rem Uso: Auditoria-AD-Complementaria.bat [usuario_sam] [correo]
rem Ejemplo: Auditoria-AD-Complementaria.bat jperez jperez@empresa.edu
rem ==================================================================

rem --- Carpeta de salida: Descargas\Auditoria_AD_AAAAMMDD_HHMM
for /f "tokens=2-4 delims=/ " %%a in ("%DATE%") do set "FDIA=%%c%%b%%a"
set "HORA=%TIME: =0%"
set "HORA=%HORA::=%"
set "HORA=%HORA:.=%"
set "SALIDA=%USERPROFILE%\Downloads\Auditoria_AD_%FDIA%_%HORA:~0,4%"
mkdir "%SALIDA%" 2>nul

set "LOG=%SALIDA%\ejecucion_log.txt"
set "HTM=%SALIDA%\Auditoria_AD.html"
set "DOMDN=DC=%USERDNSDOMAIN:.=,DC=%"
set "FU=%~1"
set "FM=%~2"
if defined FU (
  echo %FU%| findstr /R /X "[A-Za-z0-9._-][A-Za-z0-9._-]*" >nul
  if errorlevel 1 (echo Usuario no valido. Solo letras, numeros, punto, guion y guion bajo. & pause & exit /b 1)
)
if defined FM (
  echo %FM%| findstr /R /X "[A-Za-z0-9._@+-][A-Za-z0-9._@+-]*" >nul
  if errorlevel 1 (echo Correo no valido. & pause & exit /b 1)
)

rem --- Encabezado del HTML
> "%HTM%" echo ^<^!DOCTYPE html^>
>>"%HTM%" echo ^<html lang="es"^>^<head^>^<meta charset="windows-1252"^>^<meta name="viewport" content="width=device-width, initial-scale=1"^>^<title^>Auditoria AD complementaria^</title^>
>>"%HTM%" echo ^<style^>
>>"%HTM%" echo body{font-family:Segoe UI,Arial,sans-serif;margin:24px;background:#f5f6f8;color:#1d2330;font-size:13px}
>>"%HTM%" echo h1{font-size:24px;margin-bottom:4px}h2{font-size:17px;margin-top:28px;border-bottom:2px solid #1f4e8c;padding-bottom:4px;color:#1f4e8c}
>>"%HTM%" echo h3{font-size:14px;margin-top:18px}
>>"%HTM%" echo .meta{color:#5b6472;font-size:13px}.nota{color:#5b6472;font-size:12px;margin-top:24px}
>>"%HTM%" echo table{border-collapse:collapse;background:#ffffff;margin-top:6px;width:100%%;max-width:100%%;overflow-x:auto;display:block}
>>"%HTM%" echo th,td{border:1px solid #d5d9e0;padding:5px 8px;text-align:left;vertical-align:top;word-break:break-word}th{background:#eef1f5}
>>"%HTM%" echo tr:nth-child(even) td{background:#fafbfc}
>>"%HTM%" echo @media (max-width:820px){table{font-size:11px}th,td{padding:4px 5px}}
>>"%HTM%" echo @media print{body{background:#ffffff;margin:8mm;font-size:10px}tr{break-inside:avoid}h2,h3{break-after:avoid}.nota{font-size:9px}}
>>"%HTM%" echo ^</style^>^</head^>^<body^>
>>"%HTM%" echo ^<h1^>Auditoria AD complementaria^</h1^>
>>"%HTM%" echo ^<p class="meta"^>Dominio: %USERDNSDOMAIN% ^| Fecha: %DATE% %TIME:~0,5% ^| Solo lectura^</p^>
>>"%HTM%" echo ^<p class="meta"^>Para guardar en PDF: Ctrl+P y elige Guardar como PDF.^</p^>

rem ==================================================================
rem 1. Cuentas de usuario de riesgo
rem ==================================================================
if defined FU (
  >>"%HTM%" echo ^<h2^>0. Ficha de la cuenta %FU%^</h2^>
  call :Consulta "f1" "Cuenta (sAMAccountName)" "(sAMAccountName=%FU%)" "%DOMDN%" "sAMAccountName"
  call :Consulta "f2" "Grupos directos (memberOf)" "(sAMAccountName=%FU%)" "%DOMDN%" "memberOf"
)
if defined FM (
  >>"%HTM%" echo ^<h2^>0b. Cuenta por correo %FM%^</h2^>
  call :Consulta "f3" "Cuenta con ese correo" "(mail=%FM%)" "%DOMDN%" "sAMAccountName"
  call :Consulta "f4" "Correo registrado" "(mail=%FM%)" "%DOMDN%" "mail"
)

>>"%HTM%" echo ^<h2^>1. Cuentas de usuario de riesgo^</h2^>
call :Consulta "u1" "Contrasena que nunca expira" "(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=65536))" "%DOMDN%" "sAMAccountName"
call :Consulta "u2" "Contrasena no requerida PASSWD_NOTREQD" "(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=32))" "%DOMDN%" "sAMAccountName"
call :Consulta "u3" "Cifrado reversible habilitado" "(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=128))" "%DOMDN%" "sAMAccountName"
call :Consulta "u4" "Sin preautenticacion Kerberos AS-REP roasting" "(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=4194304))" "%DOMDN%" "sAMAccountName"
call :Consulta "u5" "Usuarios con SPN posible Kerberoasting" "(&(objectCategory=person)(objectClass=user)(servicePrincipalName=*))" "%DOMDN%" "sAMAccountName"
call :Consulta "u6" "Cuentas con sIDHistory" "(&(objectClass=user)(sIDHistory=*))" "%DOMDN%" "sAMAccountName"
call :Consulta "u7" "Cuentas con adminCount 1" "(&(objectClass=user)(adminCount=1))" "%DOMDN%" "sAMAccountName"
call :Consulta "u8" "Cuenta Guest habilitada" "(&(sAMAccountName=Guest)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))" "%DOMDN%" "sAMAccountName"
call :Consulta "u9" "Posibles contrasenas en description o info" "(&(objectClass=user)(|(description=*pass*)(description=*pwd*)(info=*pass*)(info=*pwd*)))" "%DOMDN%" "sAMAccountName"

rem ==================================================================
rem 2. Delegacion y delegacion restringida
rem ==================================================================
>>"%HTM%" echo ^<h2^>2. Delegacion^</h2^>
call :Consulta "d1" "Delegacion sin restriccion excluye controladores" "(&(userAccountControl:1.2.840.113556.1.4.803:=524288)(!(primaryGroupID=516)))" "%DOMDN%" "sAMAccountName"
call :Consulta "d2" "Delegacion restringida con transicion de protocolo" "(userAccountControl:1.2.840.113556.1.4.803:=16777216)" "%DOMDN%" "sAMAccountName"
call :Consulta "d3" "Delegacion restringida configurada msDS-AllowedToDelegateTo" "(msDS-AllowedToDelegateTo=*)" "%DOMDN%" "sAMAccountName"
call :Consulta "d4" "RBCD configurado msDS-AllowedToActOnBehalfOfOtherIdentity" "(msDS-AllowedToActOnBehalfOfOtherIdentity=*)" "%DOMDN%" "sAMAccountName"

rem ==================================================================
rem 3. Equipos
rem ==================================================================
>>"%HTM%" echo ^<h2^>3. Equipos^</h2^>
call :Consulta "e1" "Equipos con sistema operativo sin soporte" "(&(objectCategory=computer)(|(operatingSystem=*Windows 7*)(operatingSystem=*Windows XP*)(operatingSystem=*Windows Vista*)(operatingSystem=*2003*)(operatingSystem=*2008*)))" "%DOMDN%" "sAMAccountName"
call :Consulta "e2" "Equipos sin LAPS legacy ni Windows LAPS" "(&(objectCategory=computer)(!(ms-Mcs-AdmPwdExpirationTime=*))(!(msLAPS-PasswordExpirationTime=*)))" "%DOMDN%" "sAMAccountName"

rem ==================================================================
rem 4. Grupos privilegiados recursivos (nombres ingles y espanol)
rem ==================================================================
>>"%HTM%" echo ^<h2^>4. Grupos privilegiados con miembros recursivos^</h2^>
call :GrupoRec "Domain Admins" "Domain Admins" "Admins. del dominio"
call :GrupoRec "Enterprise Admins" "Enterprise Admins" "Administradores de empresas"
call :GrupoRec "Schema Admins" "Schema Admins" "Administradores de esquema"
call :GrupoRec "Administrators" "Administrators" "Administradores"
call :GrupoRec "Backup Operators" "Backup Operators" "Operadores de copia de seguridad"
call :GrupoRec "Server Operators" "Server Operators" "Operadores de servidores"
call :GrupoRec "Account Operators" "Account Operators" "Operadores de cuentas"
call :GrupoRec "Print Operators" "Print Operators" "Print Operators"
call :GrupoRec "DnsAdmins" "DnsAdmins" "DnsAdmins"
call :GrupoRec "Group Policy Creator Owners" "Group Policy Creator Owners" "Group Policy Creator Owners"
call :GrupoRec "Protected Users (miembros)" "Protected Users" "Usuarios protegidos"

rem ==================================================================
rem 5. Cuentas foraneas (SID de otros dominios o confianzas)
rem ==================================================================
>>"%HTM%" echo ^<h2^>5. Cuentas foraneas (ForeignSecurityPrincipals)^</h2^>
call :Consulta "fsp" "Principales de seguridad foraneos" "(objectClass=foreignSecurityPrincipal)" "CN=ForeignSecurityPrincipals,%DOMDN%" "name"

rem ==================================================================
rem 6. GPO y vinculos
rem ==================================================================
>>"%HTM%" echo ^<h2^>6. Politicas de grupo (GPO) y vinculos^</h2^>
call :GPO

rem ==================================================================
rem 7. Print Spooler en controladores de dominio
rem ==================================================================
>>"%HTM%" echo ^<h2^>7. Controladores de dominio - Print Spooler^</h2^>
del "%SALIDA%\_spooler.txt" 2>nul
for /f %%s in ('dsquery server -o rdn 2^>nul') do call :Spooler %%s
call :TablaRaw "_spooler.txt" "Estado del servicio Spooler" "Salida de sc"

rem ==================================================================
rem 8. Permisos de replicacion en la raiz del dominio (DCSync)
rem ==================================================================
>>"%HTM%" echo ^<h2^>8. Permisos de replicacion en la raiz del dominio^</h2^>
dsacls "%DOMDN%" > "%SALIDA%\_acl.txt" 2>> "%LOG%"
findstr /i "Replicat" "%SALIDA%\_acl.txt" > "%SALIDA%\_acl_repl.txt" 2>nul
call :TablaRaw "_acl_repl.txt" "Entradas de replicacion" "Entrada de control"
>>"%HTM%" echo ^<p class="nota"^>Revisa cada cuenta o grupo que no sea Domain Controllers, Enterprise Domain Controllers ni Administrators. Es solo lectura: no cambia permisos.^</p^>

rem ==================================================================
rem 9. Plantillas de AD CS
rem ==================================================================
>>"%HTM%" echo ^<h2^>9. Plantillas de AD CS^</h2^>
certutil -catemplates > "%SALIDA%\_plantillas.txt" 2>&1
call :TablaRaw "_plantillas.txt" "Plantillas disponibles en la CA" "Salida de certutil"

rem ==================================================================
rem 10. Confianzas de dominio
rem ==================================================================
>>"%HTM%" echo ^<h2^>10. Confianzas de dominio^</h2^>
nltest /domain_trusts /v > "%SALIDA%\_trusts.txt" 2>&1
call :TablaRaw "_trusts.txt" "Confianzas (nltest /domain_trusts /v)" "Salida de nltest"

rem ==================================================================
rem 11. Firma LDAP, NTLM y SMB en controladores (solo lectura del registro)
rem ==================================================================
>>"%HTM%" echo ^<h2^>11. Firma LDAP, NTLM y SMB en controladores de dominio^</h2^>
>>"%HTM%" echo ^<p class="nota"^>LDAPServerIntegrity 2 = firma obligatoria. LdapEnforceChannelBinding 2 = obligatorio. LmCompatibilityLevel 5 = solo NTLMv2. RequireSecuritySignature 1 = firma SMB obligatoria. Si falta el valor, usa el predeterminado.^</p^>
del "%SALIDA%\_dcconf.txt" 2>nul
for /f %%s in ('dsquery server -o rdn 2^>nul') do call :DCConf %%s
call :TablaRaw "_dcconf.txt" "Valores de registro por controlador" "Salida de reg query"

rem ==================================================================
rem 12. Politica de contrasenas del dominio (solo lectura)
rem ==================================================================
>>"%HTM%" echo ^<h2^>12. Politica de contrasenas del dominio^</h2^>
net accounts /domain > "%SALIDA%\_politica.txt" 2>> "%LOG%"
call :TablaRaw "_politica.txt" "Politica de contrasenas, bloqueo y vigencia" "Linea"

rem ==================================================================
rem 13. AdminSDHolder (permisos que se propagan a cuentas privilegiadas)
rem ==================================================================
>>"%HTM%" echo ^<h2^>13. AdminSDHolder^</h2^>
dsacls "CN=AdminSDHolder,CN=System,%DOMDN%" > "%SALIDA%\_adminsdh.txt" 2>> "%LOG%"
call :TablaRaw "_adminsdh.txt" "ACL de AdminSDHolder" "Linea"
>>"%HTM%" echo ^<p class="nota"^>Revisa entradas de cuentas o grupos que no sean los habituales. Solo lectura.^</p^>

rem ==================================================================
rem 14. Replicacion entre controladores
rem ==================================================================
>>"%HTM%" echo ^<h2^>14. Replicacion entre controladores^</h2^>
repadmin /replsummary > "%SALIDA%\_repl.txt" 2>&1
call :TablaRaw "_repl.txt" "Resumen de replicacion (repadmin /replsummary)" "Linea"

rem ==================================================================
rem 15. Sitios y subredes
rem ==================================================================
>>"%HTM%" echo ^<h2^>15. Sitios y subredes^</h2^>
dsquery site > "%SALIDA%\_sitios.txt" 2>> "%LOG%"
call :TablaRaw "_sitios.txt" "Sitios" "Sitio"
dsquery subnet > "%SALIDA%\_subredes.txt" 2>> "%LOG%"
call :TablaRaw "_subredes.txt" "Subredes" "Subred"

rem ==================================================================
rem 16. Conteos de objetos
rem ==================================================================
>>"%HTM%" echo ^<h2^>16. Conteos de objetos^</h2^>
set "CU=0"
set "CE=0"
set "CG=0"
set "CO=0"
for /f %%n in ('dsquery user -limit 100000 2^>nul ^| find /c /v ""') do set "CU=%%n"
for /f %%n in ('dsquery computer -limit 100000 2^>nul ^| find /c /v ""') do set "CE=%%n"
for /f %%n in ('dsquery group -limit 100000 2^>nul ^| find /c /v ""') do set "CG=%%n"
for /f %%n in ('dsquery ou -limit 100000 2^>nul ^| find /c /v ""') do set "CO=%%n"
>"%SALIDA%\_conteos.txt" echo Usuarios: %CU%
>>"%SALIDA%\_conteos.txt" echo Equipos: %CE%
>>"%SALIDA%\_conteos.txt" echo Grupos: %CG%
>>"%SALIDA%\_conteos.txt" echo Unidades organizativas: %CO%
call :TablaRaw "_conteos.txt" "Conteos (dsquery)" "Objeto"

>>"%HTM%" echo ^<p class="nota"^>Solo lectura. Ningun objeto de Active Directory fue modificado. Contiene datos sensibles: no lo compartas sin revisar. Son indicios para revisar, no conclusiones: confirma cada caso con el dueno de la cuenta o del equipo.^</p^>
>>"%HTM%" echo ^</body^>^</html^>

echo.
echo Listo. Archivos en: %SALIDA%
start "" "%HTM%"
pause
endlocal
exit /b

rem ==================================================================
rem :Consulta nombre titulo filtro base atributo
rem Busca con ldifde -f (solo exporta) y muestra conteo y lista.
rem ==================================================================
:Consulta
ldifde -f "%SALIDA%\%~1.ldf" -d "%~4" -p subtree -r "%~3" -l %~5 >> "%LOG%" 2>&1
set "N=0"
for /f %%n in ('findstr /b /c:"%~5: " "%SALIDA%\%~1.ldf" 2^>nul ^| find /c /v ""') do set "N=%%n"
>>"%HTM%" echo ^<h3^>%~2 ^(%N%^)^</h3^>
if "%N%"=="0" (
  >>"%HTM%" echo ^<p^>Sin resultados.^</p^>
  goto :eof
)
>>"%HTM%" echo ^<table^>^<tr^>^<th^>%~5^</th^>^</tr^>
for /f "tokens=1* delims=:" %%a in ('findstr /b /c:"%~5: " "%SALIDA%\%~1.ldf" 2^>nul') do (
  set "V=%%b"
  set "V=!V:~1!"
  >>"%HTM%" echo ^<tr^>^<td^>!V!^</td^>^</tr^>
)
>>"%HTM%" echo ^</table^>
goto :eof

rem ==================================================================
rem :GrupoRec titulo nombre1 nombre2
rem Lista los miembros recursivos (-expand) del primer nombre que exista.
rem ==================================================================
:GrupoRec
set "GDN="
for /f "delims=" %%d in ('dsquery group -samid "%~2" 2^>nul') do set "GDN=%%d"
if not defined GDN for /f "delims=" %%d in ('dsquery group -samid "%~3" 2^>nul') do set "GDN=%%d"
if not defined GDN (
  >>"%HTM%" echo ^<h3^>%~1^</h3^>
  >>"%HTM%" echo ^<p^>Grupo no encontrado con esos nombres en este dominio.^</p^>
  goto :eof
)
dsget group !GDN! -members -expand > "%SALIDA%\_grp.txt" 2>> "%LOG%"
call :TablaCN "_grp.txt" "%~1" "Miembro recursivo"
goto :eof

rem ==================================================================
rem :GPO  lista GPO y marca si su GUID aparece en OU o en el dominio
rem ==================================================================
:GPO
ldifde -f "%SALIDA%\_gpo.ldf" -d "CN=Policies,CN=System,%DOMDN%" -p subtree -r "(objectClass=groupPolicyContainer)" -l displayName,cn >> "%LOG%" 2>&1
type nul > "%SALIDA%\_gpo_lista.txt"
set "GN="
set "GG="
for /f "usebackq delims=" %%L in ("%SALIDA%\_gpo.ldf") do (
  set "L=%%L"
  if "!L:~0,4!"=="dn: " call :EscribirGPO
  if "!L:~0,13!"=="displayName: " set "GN=!L:~13!"
  if "!L:~0,4!"=="cn: " set "GG=!L:~4!"
)
call :EscribirGPO
>>"%HTM%" echo ^<table^>^<tr^>^<th^>GPO^</th^>^<th^>Vinculada a OU o dominio^</th^>^</tr^>
for /f "usebackq tokens=1,* delims=|" %%a in ("%SALIDA%\_gpo_lista.txt") do call :FilaGPO "%%a" "%%b"
>>"%HTM%" echo ^</table^>
goto :eof

:EscribirGPO
if defined GG >>"%SALIDA%\_gpo_lista.txt" echo !GG!^|!GN!
set "GN="
set "GG="
exit /b

:FilaGPO
set "G=%~1"
set "NM=%~2"
set "C=0"
for /f %%c in ('findstr /L /c:"!G!" "%SALIDA%\4_ous.ldf" "%SALIDA%\7_politica_dominio.ldf" 2^>nul ^| find /c /v ""') do set "C=%%c"
set "VIN=No"
if not "!C!"=="0" set "VIN=Si"
>>"%HTM%" echo ^<tr^>^<td^>!NM!^</td^>^<td^>!VIN!^</td^>^</tr^>
exit /b

rem ==================================================================
rem :Spooler controlador  (solo consulta el servicio con sc query)
rem ==================================================================
:Spooler
>>"%SALIDA%\_spooler.txt" echo DC %~1
sc \\%~1 query spooler >> "%SALIDA%\_spooler.txt" 2>&1
exit /b

rem ==================================================================
rem :TablaCN archivo titulo columna
rem Lista de DN: muestra solo el CN, sin comillas.
rem ==================================================================
:TablaCN
>>"%HTM%" echo ^<h3^>%~2^</h3^>
if not exist "%SALIDA%\%~1" (
  >>"%HTM%" echo ^<p^>Sin datos.^</p^>
  goto :eof
)
>>"%HTM%" echo ^<table^>^<tr^>^<th^>%~3^</th^>^</tr^>
for /f "usebackq delims=" %%L in ("%SALIDA%\%~1") do (
  set "L=%%L"
  set "L=!L:"=!"
  set "A="
  for /f "tokens=1 delims=," %%a in ("!L!") do set "A=%%a"
  set "A=!A:~3!"
  if defined A >>"%HTM%" echo ^<tr^>^<td^>!A!^</td^>^</tr^>
)
>>"%HTM%" echo ^</table^>
goto :eof

rem ==================================================================
rem :TablaRaw archivo titulo columna
rem Muestra las lineas de un archivo tal cual, escapadas para HTML.
rem ==================================================================
:TablaRaw
>>"%HTM%" echo ^<h3^>%~2^</h3^>
if not exist "%SALIDA%\%~1" (
  >>"%HTM%" echo ^<p^>Sin datos.^</p^>
  goto :eof
)
>>"%HTM%" echo ^<table^>^<tr^>^<th^>%~3^</th^>^</tr^>
for /f "usebackq delims=" %%L in ("%SALIDA%\%~1") do (
  set "L=%%L"
  set "L=!L:&=&amp;!"
  set "L=!L:<=&lt;!"
  set "L=!L:>=&gt;!"
  if defined L >>"%HTM%" echo ^<tr^>^<td^>!L!^</td^>^</tr^>
)
>>"%HTM%" echo ^</table^>
goto :eof

rem ==================================================================
rem :DCConf controlador  (solo reg query, lectura)
rem ==================================================================
:DCConf
>>"%SALIDA%\_dcconf.txt" echo DC %~1
reg query \\%~1\HKLM\SYSTEM\CurrentControlSet\Services\NTDS\Parameters /v LDAPServerIntegrity >> "%SALIDA%\_dcconf.txt" 2>&1
reg query \\%~1\HKLM\SYSTEM\CurrentControlSet\Services\NTDS\Parameters /v LdapEnforceChannelBinding >> "%SALIDA%\_dcconf.txt" 2>&1
reg query \\%~1\HKLM\SYSTEM\CurrentControlSet\Control\Lsa /v LmCompatibilityLevel >> "%SALIDA%\_dcconf.txt" 2>&1
reg query \\%~1\HKLM\SYSTEM\CurrentControlSet\Services\LanManServer\Parameters /v RequireSecuritySignature >> "%SALIDA%\_dcconf.txt" 2>&1
exit /b
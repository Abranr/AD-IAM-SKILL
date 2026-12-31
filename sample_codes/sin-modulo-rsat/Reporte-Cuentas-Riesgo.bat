@echo off
setlocal
title Reporte-Cuentas-Riesgo
set "SCRIPT_DIR=%~dp0"
set "PS1=%SCRIPT_DIR%Reporte-Cuentas-Riesgo.ps1"

echo ============================================================
echo  Reporte-Cuentas-Riesgo (solo lectura, requiere el modulo ActiveDirectory de RSAT)
echo  Ejecutando: %PS1%
echo ============================================================
echo.
echo Si PowerShell pide valores, escribelos y presiona Enter.
echo Para pasar parametros desde una consola:
echo    Reporte-Cuentas-Riesgo.bat -Parametro Valor
echo.
echo Si no tienes el modulo ActiveDirectory instalado, usa en su lugar
echo Reporte-Cuentas-Riesgo-CMD.bat (mismo informe, sin RSAT, solo net/dsquery/dsget/ldifde).
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*

echo.
echo ============================================================
echo  Finalizado. Revisa la salida arriba antes de cerrar esta ventana.
echo ============================================================
pause
endlocal

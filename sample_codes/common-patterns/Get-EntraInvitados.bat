@echo off
setlocal
title Get-EntraInvitados
set "SCRIPT_DIR=%~dp0"
set "PS1=%SCRIPT_DIR%Get-EntraInvitados.ps1"

echo ============================================================
echo  Get-EntraInvitados (solo lectura)
echo  Ejecutando: %PS1%
echo ============================================================
echo.
echo Si PowerShell pide valores, escribelos y presiona Enter.
echo Para pasar parametros desde una consola:
echo    Get-EntraInvitados.bat -Parametro Valor
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*

echo.
echo ============================================================
echo  Finalizado. Revisa la salida arriba antes de cerrar esta ventana.
echo ============================================================
pause
endlocal

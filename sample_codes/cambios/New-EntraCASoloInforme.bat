@echo off
setlocal
title New-EntraCASoloInforme - CAMBIO EN AD O ENTRA
set "SCRIPT_DIR=%~dp0"
set "PS1=%SCRIPT_DIR%New-EntraCASoloInforme.ps1"

echo ============================================================
echo  ATENCION: New-EntraCASoloInforme hace cambios en Active Directory o Entra ID.
echo  Regla de esta skill: primero vista previa (-WhatIf), despues confirmar.
echo ============================================================
echo.
echo  Paso 1 de 2: vista previa con -WhatIf (todavia no cambia nada)
echo  Ejecutando: %PS1% %* -WhatIf
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %* -WhatIf

echo.
echo ============================================================
echo  Revisa la vista previa de arriba con atencion.
echo ============================================================
choice /c SN /n /m "Aplicar el cambio REAL ahora? [S] Si / [N] No: "
if errorlevel 2 goto :cancelado

echo.
echo  Paso 2 de 2: aplicando el cambio real
echo  (si el script vuelve a pedir valores, es normal: cada ejecucion es independiente)
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*

echo.
echo ============================================================
echo  Revisa la salida de arriba y el registro CSV que haya generado el script.
echo ============================================================
goto :fin

:cancelado
echo.
echo Cancelado. No se aplico ningun cambio.

:fin
echo.
pause
endlocal

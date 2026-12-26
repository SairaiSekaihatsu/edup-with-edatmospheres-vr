@echo off
setlocal
chcp 65001 >nul
echo Running ED Atmospheres + EDHM + ED-UP Patch Uninstall / Restore...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Uninstall-VR-EDUP-Patch.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" goto :fail
echo [DONE] Original mod state has been restored.
goto :done

:fail
echo [ERROR] Restoration exited with error code %EXITCODE%.

:done
pause
exit /b %EXITCODE%

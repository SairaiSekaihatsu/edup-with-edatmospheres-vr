@echo off
setlocal
chcp 65001 >nul
echo Removing ED Atmospheres VR + ED-UP Compatibility Patch and restoring original files...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Uninstall-VR-EDUP-Patch.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" goto :fail
echo [DONE] Original ED Atmospheres files have been restored.
goto :done

:fail
echo [ERROR] Restoration exited with error code %EXITCODE%.

:done
pause
exit /b %EXITCODE%

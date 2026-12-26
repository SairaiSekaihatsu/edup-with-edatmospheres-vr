@echo off
setlocal
chcp 65001 >nul
echo Starting ED Atmospheres VR + ED-UP Compatibility Patch installation...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Install-VR-EDUP-Patch.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" goto :fail
echo [DONE] ED Atmospheres VR + ED-UP Compatibility Patch is active and ready.
goto :done

:fail
echo [ERROR] Installation exited with error code %EXITCODE%.

:done
pause
exit /b %EXITCODE%

@echo off
setlocal
chcp 65001 >nul
echo Running ED Atmospheres + EDHM + ED-UP VR ^& Flat Compatibility Patch...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Install-VR-EDUP-Patch.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" goto :fail
echo [DONE] Operation completed successfully.
goto :done

:fail
echo [ERROR] Operation exited with error code %EXITCODE%.

:done
pause
exit /b %EXITCODE%

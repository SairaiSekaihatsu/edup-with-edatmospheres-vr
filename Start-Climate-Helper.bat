@echo off
setlocal
chcp 65001 >nul
echo Launching ED Atmospheres Climate Helper...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Start-Climate-Helper.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
if not "%EXITCODE%"=="0" (
    echo.
    echo [ERROR] Climate Helper launcher exited with error code %EXITCODE%.
    pause
)
exit /b %EXITCODE%

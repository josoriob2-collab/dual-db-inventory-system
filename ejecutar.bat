@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0ejecutar.ps1"
set "resultado=%ERRORLEVEL%"
echo.
pause
exit /b %resultado%

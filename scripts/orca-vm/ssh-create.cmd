@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ssh-create.ps1" %*
exit /b %ERRORLEVEL%

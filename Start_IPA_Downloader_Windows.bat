@echo off
set "PSHELL=powershell.exe"
where pwsh.exe >nul 2>&1 && set "PSHELL=pwsh.exe"
echo "%~dp0IPA_Downloader.ps1"
%PSHELL% -NoProfile -ExecutionPolicy Bypass -File "%~dp0IPA_Downloader.ps1"
pause

@echo off
setlocal
title SynergyOS Network Fix

:: fltmc is used instead of "net session" because the playbook disables LanmanServer.
fltmc >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator rights...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

if not exist "%SystemDrive%\SOS\netfix.bat" (
    echo netfix.bat is missing from %SystemDrive%\SOS.
    echo Re-apply the SynergyOS playbook to restore it, or copy netfix.bat there yourself.
    pause
    exit /b 1
)

call "%SystemDrive%\SOS\netfix.bat"
exit /b %errorlevel%

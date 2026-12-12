@echo off
:: fltmc is used instead of "net session" because the playbook disables LanmanServer.
fltmc >nul 2>&1
if errorlevel 1 (
    echo Run this as administrator.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply-IntelTweak.ps1" -Tweak DelayedDetection
pause
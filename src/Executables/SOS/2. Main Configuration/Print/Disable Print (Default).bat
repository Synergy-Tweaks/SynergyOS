@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Printing.ps1" -Mode Disable
echo Please Restart Your Computer to Apply
pause

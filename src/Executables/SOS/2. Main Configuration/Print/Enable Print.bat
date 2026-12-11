@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Printing.ps1" -Mode Enable
echo Please Restart Your Computer to Apply
pause

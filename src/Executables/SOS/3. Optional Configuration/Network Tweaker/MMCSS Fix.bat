@echo off
setlocal EnableExtensions
title Enable MMCSS - Wi-Fi drop workaround

:: Temporary workaround for Wi-Fi drops under heavy load.
:: Restores the Windows default MMCSS state; reboot is required.

fltmc >nul 2>&1
if errorlevel 1 (
    echo.
    echo This script needs administrator rights.
    echo Right-click the file and choose "Run as administrator".
    echo.
    pause
    exit /b 1
)

set "MMCSS_SERVICE=HKLM\SYSTEM\CurrentControlSet\Services\MMCSS"
set "MMCSS_PROFILE=HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"

echo.
echo Current MMCSS values:
reg query "%MMCSS_SERVICE%" /v Start 2>nul
reg query "%MMCSS_PROFILE%" /v SystemResponsiveness 2>nul
reg query "%MMCSS_PROFILE%" /v NetworkThrottlingIndex 2>nul
echo.

echo Restoring Windows defaults...
reg add "%MMCSS_SERVICE%" /v Start /t REG_DWORD /d 2 /f >nul
if errorlevel 1 goto :failed

reg add "%MMCSS_PROFILE%" /v SystemResponsiveness /t REG_DWORD /d 20 /f >nul
if errorlevel 1 goto :failed

reg add "%MMCSS_PROFILE%" /v NetworkThrottlingIndex /t REG_DWORD /d 10 /f >nul
if errorlevel 1 goto :failed

sc start MMCSS >nul 2>&1

echo.
echo New MMCSS values:
reg query "%MMCSS_SERVICE%" /v Start
reg query "%MMCSS_PROFILE%" /v SystemResponsiveness
reg query "%MMCSS_PROFILE%" /v NetworkThrottlingIndex
echo.
echo Reboot Windows, then test the heavy-load scenario again.
echo If Wi-Fi still drops, collect:
echo   C:\SOS\Logs\mmcss.log
echo   netsh wlan show wlanreport
echo.
pause
exit /b 0

:failed
echo.
echo Failed to update the MMCSS registry values.
echo Run the script as administrator and try again.
echo.
pause
exit /b 1

@echo off
setlocal EnableExtensions EnableDelayedExpansion
title SynergyOS Network + Language Fix

:: Restores MMCSS defaults (Wi-Fi drops under heavy load), input policy,
:: TextInputManagementService, ctfmon startup, and the taskbar input indicator.
:: Run as administrator. Sign out or reboot afterwards.

fltmc >nul 2>&1
if errorlevel 1 (
    echo.
    echo This script needs administrator rights.
    echo Right-click it and choose "Run as administrator".
    echo.
    pause
    exit /b 1
)

echo.
echo ============================================================
echo  SynergyOS Network + Language Fix
echo ============================================================
echo.

:: ---------- 1. Network: restore MMCSS defaults ----------
echo [1/3] Restoring MMCSS defaults...
set "MMCSS_SERVICE=HKLM\SYSTEM\CurrentControlSet\Services\MMCSS"
set "MMCSS_PROFILE=HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"

reg add "%MMCSS_SERVICE%" /v Start /t REG_DWORD /d 2 /f >nul
if errorlevel 1 goto :failed
reg add "%MMCSS_PROFILE%" /v SystemResponsiveness /t REG_DWORD /d 20 /f >nul
if errorlevel 1 goto :failed
reg add "%MMCSS_PROFILE%" /v NetworkThrottlingIndex /t REG_DWORD /d 10 /f >nul
if errorlevel 1 goto :failed
sc start MMCSS >nul 2>&1
echo    MMCSS: Start=2, SystemResponsiveness=20, NetworkThrottlingIndex=10

:: ---------- 2. Input policy, text service, ctfmon ----------
echo [2/3] Repairing input policy, text service, and ctfmon...
echo    Removing background-app blocking policies...
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" /v LetAppsRunInBackground /f >nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" /v GlobalUserDisabled /f >nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Search" /v BackgroundAppGlobalToggle /f >nul 2>&1
reg add "HKLM\SOFTWARE\Microsoft\Input" /v InputServiceEnabled /t REG_DWORD /d 1 /f >nul
if errorlevel 1 goto :failed
reg add "HKLM\SOFTWARE\Microsoft\Input" /v InputServiceEnabledForCCI /t REG_DWORD /d 1 /f >nul
if errorlevel 1 goto :failed

set "TIS=HKLM\SYSTEM\CurrentControlSet\Services\TextInputManagementService"
set "TIS_PARAMS=%TIS%\Parameters"
set "TABSVG=%SystemRoot%\System32\TabSvc.dll"

reg query "%TIS%" >nul 2>&1
if errorlevel 1 (
    echo    TextInputManagementService not found; skipping service repair.
) else if not exist "%TABSVG%" (
    echo    WARNING: %TABSVG% was not found. Skipping service repair.
) else (
    set "CURRENT_DLL="
    for /f "tokens=1,2,*" %%A in ('reg query "%TIS_PARAMS%" /v ServiceDll 2^>nul ^| findstr /i "ServiceDll"') do if /i "%%A"=="ServiceDll" set "CURRENT_DLL=%%C"
    if not defined CURRENT_DLL (
        echo    ServiceDll is missing; restoring the default.
    ) else (
        echo    Current ServiceDll: !CURRENT_DLL!
    )
    if /i not "!CURRENT_DLL!"=="%TABSVG%" (
        reg add "%TIS_PARAMS%" /v ServiceDll /t REG_EXPAND_SZ /d "%TABSVG%" /f >nul
        if errorlevel 1 (
            echo    ERROR: Could not write ServiceDll. Run as administrator.
            goto :failed
        )
    )
    reg add "%TIS%" /v Start /t REG_DWORD /d 2 /f >nul
    if errorlevel 1 goto :failed
    sc start TextInputManagementService >nul 2>&1
    echo    TextInputManagementService: ServiceDll=TabSvc.dll, Start=Automatic
)

:: ctfmon.exe is per-user; make it start at sign-in and start it now.
set "CTFMON=%SystemRoot%\System32\ctfmon.exe"
if not exist "%CTFMON%" (
    echo    WARNING: %CTFMON% was not found; skipping ctfmon startup.
) else (
    reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v ctfmon /t REG_SZ /d "%CTFMON%" /f >nul
    if errorlevel 1 (
        echo    WARNING: Could not add ctfmon to startup.
    ) else (
        echo    ctfmon startup entry set.
    )
    tasklist /fi "imagename eq ctfmon.exe" 2>nul | find /i "ctfmon.exe" >nul
    if errorlevel 1 (
        start "" "%CTFMON%"
        echo    Started ctfmon.exe.
    ) else (
        echo    ctfmon.exe is already running.
    )
)

:: ---------- 3. Language bar / input indicator ----------
echo [3/3] Enabling the taskbar input indicator...
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v ShowInputIndicator /t REG_DWORD /d 1 /f >nul
if errorlevel 1 goto :failed
reg add "HKCU\Software\Microsoft\CTF\LangBar" /v ShowStatus /t REG_DWORD /d 4 /f >nul
if errorlevel 1 goto :failed
reg add "HKCU\Software\Microsoft\CTF\LangBar" /v ExtraIconsOnMinimized /t REG_DWORD /d 1 /f >nul

:: If a previous tweak disabled Win+Space, remove the space character
:: from Explorer's DisabledHotkeys list.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; $v=(Get-ItemProperty -Path $p -Name DisabledHotkeys -ErrorAction SilentlyContinue).DisabledHotkeys; if ($null -ne $v -and $v.Contains(' ')) { Set-ItemProperty -Path $p -Name DisabledHotkeys -Value ($v -replace ' ','') -Type String; Write-Host '    Removed Space from DisabledHotkeys.' }"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$l=Get-WinUserLanguageList; $tips=@($l | ForEach-Object { $_.InputMethodTips }); Write-Host ('    Input methods: ' + ($tips -join ', ')); if ($tips.Count -lt 2) { Write-Host '    NOTE: Only one keyboard layout is installed. Add another in Settings > Time & language.' }"

echo.
echo Done. Sign out or reboot, then test Win+Space and the taskbar language icon.
echo If Win+Space still fails, add a second keyboard layout in Settings.
echo.
pause
exit /b 0

:failed
echo.
echo Something failed. Run the script as administrator and try again.
echo.
pause
exit /b 1

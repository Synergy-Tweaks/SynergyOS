@echo off
setlocal EnableExtensions
title SynergyOS Network Fix

:: custom.yml runs this with /quiet so the playbook never waits for a keypress.
set "QUIET="
if /i "%~1"=="/quiet" set "QUIET=1"

:: fltmc is used instead of "net session" because the playbook disables LanmanServer.
fltmc >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator rights...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs"
    exit /b
)

echo [1/5] Resetting network stack...
netsh winsock reset >nul 2>&1
:: An IP stack reset erases static addresses (verified in a VM), so never do it during apply.
if not defined QUIET netsh int ip reset >nul 2>&1
if not defined QUIET netsh int ipv6 reset >nul 2>&1
if not defined QUIET netsh winhttp reset proxy >nul 2>&1
ipconfig /flushdns >nul 2>&1

echo [2/5] Restoring adapter defaults and discovery bindings...
:: A full property reset also wipes user choices such as VLAN. During apply, repair.ps1
:: restores the values the playbook changed, so only reset everything on a manual run.
if not defined QUIET powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetAdapter | ForEach-Object { Reset-NetAdapterAdvancedProperty -Name $_.Name -DisplayName '*' -NoRestart -ErrorAction SilentlyContinue }"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetAdapter | ForEach-Object { Enable-NetAdapterBinding -Name $_.Name -ComponentID ms_lldp,ms_lltdio,ms_implat,ms_rspndr -ErrorAction SilentlyContinue }"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetAdapterPowerManagement -Name '*' -ErrorAction SilentlyContinue | Where-Object { $_.AllowComputerToTurnOffDevice -eq 'Enabled' } | ForEach-Object { $_.AllowComputerToTurnOffDevice = 'Disabled'; $_ | Set-NetAdapterPowerManagement -NoRestart -ErrorAction SilentlyContinue }"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Set-NetOffloadGlobalSetting -ReceiveSegmentCoalescing Enabled -PacketCoalescingFilter Enabled -ErrorAction SilentlyContinue"

echo [3/5] Re-enabling network services...
for %%z in (SSDPSRV fdPHost FDResPub upnphost lfsvc LanmanWorkstation Dnscache NlaSvc PrintNotify) do sc.exe config %%z start= demand >nul 2>&1
sc.exe config LanmanServer start= auto >nul 2>&1
sc.exe config Spooler start= auto >nul 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-Service 'PrintWorkflowUserSvc*' -ErrorAction SilentlyContinue | ForEach-Object { sc.exe config $_.Name start= demand }" >nul 2>&1

if defined QUIET (echo [4/5] Keeping your DNS and proxy settings...) else (echo [4/5] Restoring DNS and proxy...)
if not defined QUIET powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-DnsClientServerAddress | ForEach-Object { Set-DnsClientServerAddress -InterfaceIndex $_.InterfaceIndex -ResetServerAddresses -ErrorAction SilentlyContinue }"
if not defined QUIET reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings" /v ProxyEnable /f >nul 2>&1
if not defined QUIET reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings" /v ProxyServer /f >nul 2>&1

echo [5/5] Restarting adapters...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetAdapter -Physical | Where-Object Status -eq 'Up' | Restart-NetAdapter -Confirm:$false"
:: The IP reset in manual mode erases static addresses but leaves DHCP off, which
:: strands the adapter on 169.254.x.x (seen in a VM). The address is only gone after the restart, so check here.
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Sleep -Seconds 5; Get-NetAdapter -Physical | ForEach-Object { $i = $_.ifIndex; $cfg = Get-NetIPInterface -InterfaceIndex $i -AddressFamily IPv4 -ErrorAction SilentlyContinue; $addr = Get-NetIPAddress -InterfaceIndex $i -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike '169.254.*' }; if ($cfg -and $cfg.Dhcp -eq 'Disabled' -and -not $addr) { Set-NetIPInterface -InterfaceIndex $i -AddressFamily IPv4 -Dhcp Enabled -ErrorAction SilentlyContinue } }"
ipconfig /renew >nul 2>&1

echo.
echo Done. Restart the PC once, then test the connection again.
if not defined QUIET pause

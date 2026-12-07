@echo off
:: Read-only network diagnostics for SynergyOS support.
:: Applies no tweaks - it only collects data into a log for the support team.
:: Run as administrator for the event log section (everything else works without).
setlocal
title SynergyOS Network Check

set "LOG=%USERPROFILE%\Desktop\Network-Check.txt"
set "PS=powershell -NoProfile -ExecutionPolicy Bypass -Command"
if exist "%LOG%" del "%LOG%" >nul 2>&1

echo Collecting network diagnostics, this takes about 30 seconds...

> "%LOG%" echo ==== SynergyOS Network Check ==== %DATE% %TIME%

echo. >> "%LOG%"
echo ==== SYSTEM ==== >> "%LOG%"
%PS% "'Host: '+$env:COMPUTERNAME+'  User: '+$env:USERNAME; Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,LastBootUpTime | Format-List; Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer,Model | Format-List; powercfg /getactivescheme" >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== ADAPTERS ==== >> "%LOG%"
%PS% "Get-NetAdapter | Select-Object Name,InterfaceDescription,Status,LinkSpeed,MacAddress,ifIndex,MediaConnectState,DriverVersion,DriverDate | Format-List" >> "%LOG%" 2>&1
%PS% "Get-CimInstance Win32_PnPSignedDriver | Where-Object DeviceClass -eq 'NET' | Select-Object DeviceName,DriverVersion,DriverDate,DriverProviderName,InfName | Format-List" >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== IP / DNS / DHCP ==== >> "%LOG%"
%PS% "Get-NetIPConfiguration -Detailed | Out-String -Width 200" >> "%LOG%" 2>&1
%PS% "Get-NetIPInterface | Select-Object InterfaceAlias,AddressFamily,ConnectionState,Dhcp,InterfaceMetric | Format-Table -AutoSize | Out-String -Width 200" >> "%LOG%" 2>&1
ipconfig /all >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== DRIVER PROPERTIES (power saving / EEE / offload) ==== >> "%LOG%"
%PS% "Get-NetAdapterAdvancedProperty | Where-Object { $_.DisplayName -match 'Energy|Green|Power|EEE|Wake|Suspend|Idle|Jumbo|Speed|Moderation' } | Select-Object Name,DisplayName,DisplayValue,RegistryKeyword,RegistryValue | Format-Table -AutoSize | Out-String -Width 200" >> "%LOG%" 2>&1
%PS% "Get-NetAdapter | ForEach-Object { $n=$_.Name; try { Get-NetAdapterPowerManagement -Name $n -ErrorAction Stop | Format-List } catch { '['+$n+'] power management not readable' } }" >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== NIC REGISTRY (values the playbook writes) ==== >> "%LOG%"
%PS% "$p='HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'; Get-ChildItem $p -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\d{4}$' } | ForEach-Object { $k=Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue; ''; '['+$k.DriverDesc+']'; 'PnPCapabilities      = '+$k.PnPCapabilities; 'EnablePME            = '+$k.EnablePME; '*EEE                 = '+$k.'*EEE'; 'AutoPowerSaveMode    = '+$k.AutoPowerSaveMode; 'AdvancedEEE          = '+$k.AdvancedEEE; 'EnableGreenEthernet  = '+$k.EnableGreenEthernet; 'PowerSavingMode      = '+$k.PowerSavingMode; 'ULPMode              = '+$k.ULPMode; 'GigaLite             = '+$k.GigaLite; '*JumboPacket         = '+$k.'*JumboPacket'; '*LsoV2IPv4           = '+$k.'*LsoV2IPv4'; '*SpeedDuplex         = '+$k.'*SpeedDuplex'; '*WakeOnMagicPacket   = '+$k.'*WakeOnMagicPacket' }" >> "%LOG%" 2>&1
reg query "HKLM\SYSTEM\CurrentControlSet\Services\NDIS\Parameters" >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== TCP / WINSOCK ==== >> "%LOG%"
netsh int tcp show global >> "%LOG%" 2>&1
netsh int tcp show heuristics >> "%LOG%" 2>&1
netsh interface show interface >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== NETWORK SERVICES ==== >> "%LOG%"
%PS% "Get-Service Dhcp,Dnscache,NlaSvc,netprofm,nsi,Netman,iphlpsvc,LanmanWorkstation,NetBIOS,lltdsvc,lltdio,MsLldp,dot3svc,wlansvc | Select-Object Name,Status,StartType | Format-Table -AutoSize" >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== COUNTERS (errors / discards) ==== >> "%LOG%"
%PS% "Get-NetAdapterStatistics | Select-Object Name,ReceivedUnicastPackets,ReceivedDiscardedPackets,ReceivedPacketErrors,OutboundDiscardedPackets,OutboundPacketErrors | Format-Table -AutoSize | Out-String -Width 200" >> "%LOG%" 2>&1
netstat -e >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== LINK EVENTS (last 7 days, needs admin) ==== >> "%LOG%"
%PS% "try { Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=(Get-Date).AddDays(-7); Level=1,2,3} -MaxEvents 4000 -ErrorAction Stop | Where-Object { $_.ProviderName -match 'rt[0-9]|e1[ird]|Netwtw|Realtek|Intel|NDIS|Tcpip|NetBT|WLAN' } | Select-Object -First 60 TimeCreated,Id,ProviderName,LevelDisplayName,Message | Format-Table -AutoSize -Wrap | Out-String -Width 200 } catch { 'SKIPPED - run this file as administrator: '+$_.Exception.Message }" >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== LIVE TESTS ==== >> "%LOG%"
ping -n 3 8.8.8.8 >> "%LOG%" 2>&1
%PS% "Resolve-DnsName www.microsoft.com -ErrorAction SilentlyContinue | Select-Object Name,Type,IPAddress | Format-Table -AutoSize" >> "%LOG%" 2>&1
%PS% "netsh wlan show interfaces 2>&1 | Out-String" >> "%LOG%" 2>&1
%PS% "Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Select-Object InterfaceAlias,NextHop,RouteMetric | Format-Table -AutoSize" >> "%LOG%" 2>&1

echo. >> "%LOG%"
echo ==== END ==== >> "%LOG%"

echo Done. Log saved to: %LOG%
start "" notepad "%LOG%"
echo Send that file to SynergyOS support.
pause

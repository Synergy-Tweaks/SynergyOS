@echo off
:: Re-applies NIC power-saving fixes that network.bat may skip when a driver
:: does not expose a keyword. Run as administrator.
:: Install the Realtek LAN driver from your board vendor first.
:: Usage: "Network Fix.bat"            -> fixes the adapter named Ethernet
::        "Network Fix.bat" "Ethernet 2" -> fixes any other adapter name
setlocal
title SynergyOS Network Fix

net session >nul 2>&1
if errorlevel 1 (
  echo Requesting administrator rights...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

set "ADAPTER=%~1"
if "%ADAPTER%"=="" set "ADAPTER=Ethernet"

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$n='%ADAPTER%'; $dev=Get-NetAdapter -Name $n -ErrorAction SilentlyContinue; if(-not $dev){ 'Adapter not found: '+$n; 'Available adapters:'; Get-NetAdapter | Format-Table Name,InterfaceDescription,Status -AutoSize | Out-String; exit 1 }; '== Fixing '+$dev.Name+' ('+$dev.InterfaceDescription+') =='; foreach($k in '*EEE','AdvancedEEE','EnableGreenEthernet','PowerSavingMode','AutoPowerSaveMode','GigaLite','ULPMode','*SelectiveSuspend','*WakeOnMagicPacket','*WakeOnPattern','S5WakeOnLan'){ try{ Set-NetAdapterAdvancedProperty -Name $n -RegistryKeyword $k -RegistryValue 0 -ErrorAction Stop }catch{} }; $sub=(Get-ItemProperty ('HKLM:\SYSTEM\CurrentControlSet\Enum\'+$dev.PnPDeviceID) -ErrorAction SilentlyContinue).Driver; $p=''; if($sub){ $p='HKLM:\SYSTEM\CurrentControlSet\Control\Class\'+$sub; Set-ItemProperty -Path $p -Name PnPCapabilities -Value 24 -Type DWord -ErrorAction SilentlyContinue }; '' ; 'Power settings now in effect:'; Get-NetAdapterAdvancedProperty -Name $n -ErrorAction SilentlyContinue | Where-Object { $_.RegistryKeyword -match 'EEE|Green|Power|Wake|Selective' } | Select-Object DisplayName,DisplayValue | Format-Table -AutoSize | Out-String -Width 120; if($p){ 'PnPCapabilities = '+(Get-ItemProperty $p -Name PnPCapabilities -ErrorAction SilentlyContinue).PnPCapabilities+'  ('+$p+')' }else{ 'class key not found - PnPCapabilities skipped' }; Restart-NetAdapter -Name $n -ErrorAction SilentlyContinue; 'Done. The adapter just restarted, give it a few seconds.'"

echo.
echo If the link still drops: install the Realtek LAN driver from your motherboard
echo vendor page (not the Windows Update one), reboot, then run this again.
pause

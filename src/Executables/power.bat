@echo off
SETLOCAL ENABLEDELAYEDEXPANSION

for %%i in (
  EnhancedPowerManagementEnabled
  AllowIdleIrpInD3
  EnableSelectiveSuspend 
  DeviceSelectiveSuspended
  SelectiveSuspendEnabled 
  SelectiveSuspendOn 
  EnumerationRetryCount 
  ExtPropDescSemaphore 
  WaitWakeEnabled
  D3ColdSupported 
  WdfDirectedPowerTransitionEnable 
  EnableIdlePowerManagement 
  IdleInWorkingState
) do for /f "delims=" %%a in ('Reg query "HKLM\SYSTEM\CurrentControlSet\Enum" /s /f "%%i"^| findstr "HKEY"') do Reg add "%%a" /v "%%i" /t REG_DWORD /d "0" /f  

powercfg /h off

reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "EnergyEstimationEnabled" /t REG_DWORD /d "0" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power" /v "SleepStudyDisabled" /t REG_DWORD /d "1" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "CoalescingFlushInterval" /t REG_DWORD /d "0" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "CoalescingTimerInterval" /t REG_DWORD /d "0" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "EventProcessorEnabled" /t REG_DWORD /d "0" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "FxAccountingTelemetryDisabled" /t REG_DWORD /d "1" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "SleepstudyAccountingEnabled" /t REG_DWORD /d "0" /f

reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "MSDisabled" /t REG_DWORD /d "1" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "PlatformAoAcOverride" /t REG_DWORD /d "0" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power" /v "PlatformRoleOverride" /t REG_DWORD /d "0" /f

reg add "HKLM\SYSTEM\CurrentControlSet\Control\usbflags" /v "DisableHCS0Idle" /t REG_DWORD /d "1" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\usbflags" /v "Allow64KLowOrFullSpeedControlTransfers" /t REG_DWORD /d "1" /f

reg add "HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device" /v "DisableDSTThrottle" /t REG_DWORD /d "1" /f
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Storage" /v "StorageD3InModernStandby" /t REG_DWORD /d "0" /f


powershell "Set-CimInstance -Query 'SELECT InstanceName FROM MSPower_DeviceWakeEnable WHERE (Enable = True)' -Namespace 'root\WMI' -Property @{Enable = $false}"
powershell "Set-CimInstance -Query 'SELECT InstanceName FROM MSPower_DeviceEnable WHERE (Enable = True)' -Namespace 'root\WMI' -Property @{Enable = $false}"

:: Windows refuses to delete the active plan, so switch to Balanced first. Otherwise a
:: re-run over an older SynergyOS keeps the old plan.
powercfg -setactive 381b4222-f694-41f0-9685-ff5bb260df2e
powercfg -delete 77777777-7777-7777-7777-777777777777
powercfg -import "%WinDir%\sos.pow" 77777777-7777-7777-7777-777777777777

:: Our plan keeps every core unparked. Ryzen X3D chips with extra cache on only one CCD need
:: core parking to keep games on that CCD, so they stay on Balanced.
powershell -NoProfile -Command "if ((Get-CimInstance Win32_Processor).Name -match '\b(7900X3D|7950X3D|9900X3D|9950X3D|7945HX3D|9955HX3D)\b') { exit 1 }"
if not errorlevel 1 powercfg -setactive 77777777-7777-7777-7777-777777777777

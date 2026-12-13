# visuals.bat and wallpaper.ps1 write HKCU, so running them during OOBE lands in
# the wrong profile and Windows re-applies its defaults at first sign-in. Run
# them once inside the first user session, then remove the task.
$root = $env:SystemRoot
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'visuals.bat') -Destination "$root\SOSVisuals.bat" -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'wallpaper.ps1') -Destination "$root\SOSWallpaper.ps1" -Force

$cmd = "$root\SOSFirstLogon.cmd"
$body = @"
@echo off
call "$root\SOSVisuals.bat" >nul 2>&1
if exist "$root\Web\Wallpaper\sos.png" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$root\SOSWallpaper.ps1" -Mode Desktop -ImagePath "$root\Web\Wallpaper\sos.png" >nul 2>&1
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$root\SOSWallpaper.ps1" -Mode LockScreen -ImagePath "$root\Web\Wallpaper\sos.png" >nul 2>&1
)
schtasks /delete /tn SynergyOSFirstLogon /f >nul 2>&1
"@
Set-Content -LiteralPath $cmd -Value $body -Encoding ascii

$action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c `"$cmd`""
$trigger = New-ScheduledTaskTrigger -AtLogOn
$principal = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-545' -RunLevel Highest
Register-ScheduledTask -TaskName 'SynergyOSFirstLogon' -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
Write-Host "Visuals and wallpaper will run once in the first user session."

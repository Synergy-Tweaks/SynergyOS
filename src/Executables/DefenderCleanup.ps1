# Runs once at startup after NoDefender.cab is installed (registered by DisableDefender.ps1).
# The package removes the services, but leaves the files, the service keys and the scheduled
# tasks behind, and Windows Update can install the platform again, so clean up and pin the
# policy values.
$ErrorActionPreference = 'SilentlyContinue'
$minSudo = "$env:SystemRoot\MinSudo.exe"

# leftovers of the removed platform, owned by TrustedInstaller
$paths = @(
    "$env:ProgramFiles\Windows Defender",
    "$env:ProgramData\Microsoft\Windows Defender",
    "$env:ProgramData\Microsoft\Windows Defender Advanced Threat Protection"
)
foreach ($path in $paths) {
    if (-not (Test-Path -LiteralPath $path)) { continue }
    & $minSudo --NoLogo --TrustedInstaller --Privileged cmd /c rd /s /q $path | Out-Null
}

# service keys the package leaves behind
foreach ($service in 'WinDefend', 'WdFilter', 'WdBoot', 'WdNisSvc', 'WdNisDrv', 'MDCoreSvc') {
    if (-not (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$service")) { continue }
    & $minSudo --NoLogo --TrustedInstaller --Privileged cmd /c reg delete "HKLM\SYSTEM\CurrentControlSet\Services\$service" /f | Out-Null
}

# tasks that would scan or reinstall the platform
Get-ScheduledTask -TaskPath '\Microsoft\Windows\Windows Defender\' | Unregister-ScheduledTask -Confirm:$false

# keep the platform from coming back through policy
New-Item -Path 'HKLM:\SOFTWARE\Microsoft\Windows Defender\Features' -Force | Out-Null
New-Item -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Force | Out-Null
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows Defender' -Name DisableAntiSpyware -Type DWord -Value 1
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Name DisableAntiSpyware -Type DWord -Value 1
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows Defender\Features' -Name TamperProtection -Type DWord -Value 0

# one-shot: remove the task and this script
Unregister-ScheduledTask -TaskName 'SOSDefenderCleanup' -Confirm:$false
Remove-Item -LiteralPath "$env:SystemRoot\SOSDefenderCleanup.ps1" -Force

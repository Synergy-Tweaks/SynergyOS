[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('ColorFeatures', 'HdmiDeepColor', 'OverlayQuality', 'DeepCStates', 'DelayedDetection')]
    [string]$Tweak
)

$ErrorActionPreference = 'Stop'

# The values live under the adapter instance, so the index differs per machine.
$tweaks = @{
    ColorFeatures    = @{ WideGamutFeatureEnable = 0; XVYCCFeatureEnable = 0 }
    HdmiDeepColor    = @{ DeepColorHDMIDisable = 1 }
    OverlayQuality   = @{ Disable_OverlayDSQualityEnhancement = 1 }
    DeepCStates      = @{ AllowDeepCStates = 0 }
    DelayedDetection = @{ DelayedDetectionForDP = 0; DelayedDetectionForHDMI = 0 }
}

$class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4D36E968-E325-11CE-BFC1-08002BE10318}'
$applied = 0
foreach ($key in Get-ChildItem -LiteralPath $class -ErrorAction SilentlyContinue) {
    if ($key.PSChildName -notmatch '^\d{4}$') { continue }
    $desc = (Get-ItemProperty -LiteralPath $key.PSPath -Name DriverDesc -ErrorAction SilentlyContinue).DriverDesc
    if ($desc -notmatch 'Intel') { continue }
    foreach ($name in $tweaks[$Tweak].Keys) {
        Set-ItemProperty -LiteralPath $key.PSPath -Name $name -Value $tweaks[$Tweak][$name] -Type DWord
    }
    Write-Host ("{0}: {1}" -f $key.PSChildName, $desc)
    $applied++
}

if (-not $applied) {
    Write-Host 'No Intel display adapter found.'
    exit 1
}
Write-Host 'Done. Restart the graphics driver or reboot to apply.'
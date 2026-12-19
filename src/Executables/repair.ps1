# Undo the tweaks that earlier versions of this playbook applied.
# Runs on every apply, including an upgrade over an older install.

$ErrorActionPreference = 'SilentlyContinue'

# 1. WebView2 runtime install/update was blocked through the EdgeUpdate policy
$edgeUpdatePolicy = 'HKLM:\Software\Policies\Microsoft\EdgeUpdate'
foreach ($v in 'Install{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'Update{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}') {
    Remove-ItemProperty -Path $edgeUpdatePolicy -Name $v
}

# 2. NIC offloads and jumbo frame went back to their driver defaults
$virtual = 'virtual|miniport|hyper-v|bluetooth|teredo|tunnel|loopback|openvpn|wireguard|vmware|virtualbox|npcap|pppoe|wintun|zerotier|hamachi|tailscale|nordlynx|wi-fi direct|kernel debug'
Get-NetAdapter -Physical | Where-Object { $_.InterfaceDescription -notmatch $virtual } | ForEach-Object {
    $name = $_.Name
    $has = @(Get-NetAdapterAdvancedProperty -Name $name | ForEach-Object { $_.RegistryKeyword })
    foreach ($k in '*LsoV2IPv4', '*LsoV2IPv6', '*RscIPv4', '*RscIPv6', '*PMARPOffload') {
        if ($has -contains $k) { Set-NetAdapterAdvancedProperty -Name $name -RegistryKeyword $k -RegistryValue 1 }
    }
    if ($has -contains '*JumboPacket') { Set-NetAdapterAdvancedProperty -Name $name -RegistryKeyword '*JumboPacket' -RegistryValue 1514 }
}
Enable-NetAdapterBinding -Name '*' -ComponentID ms_lldp, ms_lltdio, ms_implat, ms_rspndr
Set-NetOffloadGlobalSetting -ReceiveSegmentCoalescing Enabled -PacketCoalescingFilter Enabled

# 3. PnP override and 1.8 NIC values that need to return to driver defaults
$nicClass = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4D36E972-E325-11CE-BFC1-08002bE10318}'
Get-ChildItem $nicClass | ForEach-Object {
    Remove-ItemProperty -Path $_.PSPath -Name 'PnPCapabilities'
    $props = Get-ItemProperty -Path $_.PSPath
    if (-not $props.DriverDesc -or $props.DriverDesc -match $virtual) { return }
    if ($props.ITR -eq 0) { Remove-ItemProperty -Path $_.PSPath -Name 'ITR' }
    if ($props.'*TransmitBuffers' -eq 512) { Remove-ItemProperty -Path $_.PSPath -Name '*TransmitBuffers' }
}
Remove-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\NDIS\Parameters' -Name 'DefaultPnPCapabilities'

# 4. a runtime that was never installed has to come back from Microsoft
$webview = "${env:ProgramFiles(x86)}\Microsoft\EdgeWebView\Application"
if (-not (Test-Path $webview) -or -not (Get-ChildItem $webview)) {
    $setup = Join-Path $env:TEMP 'MicrosoftEdgeWebview2Setup.exe'
    try {
        Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile $setup -UseBasicParsing -TimeoutSec 30
        Start-Process -FilePath $setup -ArgumentList '/silent', '/install' -Wait
    } catch {
        Write-Output "WebView2 runtime could not be installed: $($_.Exception.Message)"
    }
}

# 5. the text input service dll was pointed at MSCTF.DLL by older builds
$textInput = 'HKLM:\SYSTEM\CurrentControlSet\Services\TextInputManagementService\Parameters'
$textInputDll = Join-Path $env:SystemRoot 'System32\TabSvc.dll'
$current = (Get-ItemProperty -Path $textInput -Name 'ServiceDll').ServiceDll
if ($current -match 'MSCTF\.DLL$' -and (Test-Path -LiteralPath $textInputDll)) {
    Set-ItemProperty -Path $textInput -Name 'ServiceDll' -Value $textInputDll -Type ExpandString
}

# 6. 1.8 disabled MMCSS on NetAdapterCx adapters and lowered audio task priority
$mmcssService = 'HKLM:\SYSTEM\CurrentControlSet\Services\MMCSS'
$systemProfile = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
$mmcssStart = (Get-ItemProperty -Path $mmcssService -Name 'Start').Start
$mmcssResponsiveness = (Get-ItemProperty -Path $systemProfile -Name 'SystemResponsiveness').SystemResponsiveness
$mmcssRestored = $false
# 1.8 set both values together, but a later tweak may have changed only one.
if ($mmcssStart -eq 4) {
    Set-ItemProperty -Path $mmcssService -Name 'Start' -Value 2 -Type DWord
    $mmcssRestored = $true
}
if ($mmcssResponsiveness -eq 100) {
    Set-ItemProperty -Path $systemProfile -Name 'SystemResponsiveness' -Value 20 -Type DWord
    Set-ItemProperty -Path $systemProfile -Name 'NetworkThrottlingIndex' -Value 10 -Type DWord
    $mmcssRestored = $true
}
if ($mmcssRestored) {
    $taskDefaults = @{
        'Audio' = @{ Priority = 6; Category = 'Medium' }
        'Playback' = @{ Priority = 3; Category = 'Medium' }
        'Pro Audio' = @{ Priority = 1; Category = 'High' }
    }
    foreach ($task in $taskDefaults.Keys) {
        $taskPath = Join-Path $systemProfile "Tasks\$task"
        $state = Get-ItemProperty -Path $taskPath
        if (-not $state) { continue }
        if ($state.Priority -eq 1) {
            Set-ItemProperty -Path $taskPath -Name 'Priority' -Value $taskDefaults[$task].Priority -Type DWord
        }
        if ($state.'Scheduling Category' -eq 'Medium') {
            Set-ItemProperty -Path $taskPath -Name 'Scheduling Category' -Value $taskDefaults[$task].Category -Type String
        }
        if ($state.'Priority When Yielded' -eq 1) {
            Remove-ItemProperty -Path $taskPath -Name 'Priority When Yielded'
        }
    }
    Start-Service -Name 'MMCSS'
    Write-Output 'Restored legacy MMCSS settings.'
}

# 7. 1.7 told Windows the disk write cache is battery backed (CacheIsPowerProtected), so
# it skipped cache flushes and a power loss could corrupt data. 1.7 wrote it together with
# UserWriteCacheSetting on every SCSI/NVMe disk, so only that pair is treated as ours.
$scsi = 'HKLM:\SYSTEM\CurrentControlSet\Enum\SCSI'
Get-ChildItem -Path $scsi -ErrorAction SilentlyContinue | ForEach-Object {
    Get-ChildItem -Path $_.PSPath -ErrorAction SilentlyContinue | ForEach-Object {
        $disk = Join-Path $_.PSPath 'Device Parameters\Disk'
        $state = Get-ItemProperty -Path $disk -ErrorAction SilentlyContinue
        if ($state -and $state.CacheIsPowerProtected -eq 1 -and $state.UserWriteCacheSetting -eq 1) {
            Remove-ItemProperty -Path $disk -Name 'CacheIsPowerProtected'
        }
    }
}

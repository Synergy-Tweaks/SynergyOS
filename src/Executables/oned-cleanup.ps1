$ErrorActionPreference = 'SilentlyContinue'

$log = Join-Path $env:TEMP 'SynergyOS-OneDrive-cleanup.log'
function Write-CleanupLog {
    param([string]$Message)
    try {
        Add-Content -LiteralPath $log -Value ("{0:o} {1}" -f (Get-Date), $Message) -ErrorAction Stop
    }
    catch { }
}

function Remove-RegKey {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Remove-RegChildKeys {
    param([string]$Parent, [string]$Pattern)
    if (!(Test-Path -LiteralPath $Parent)) { return }
    Get-ChildItem -LiteralPath $Parent -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -like $Pattern } |
        ForEach-Object { Remove-Item -LiteralPath $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue }
}

function Reset-OneDriveKnownFolders {
    param([string]$UserRoot)
    $shellFolders = "$UserRoot\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
    if (!(Test-Path -LiteralPath $shellFolders)) { return }

    $folders = @(
        @{ Name = 'Desktop'; Value = '%USERPROFILE%\Desktop' }
        @{ Name = 'Personal'; Value = '%USERPROFILE%\Documents' }
        @{ Name = 'My Pictures'; Value = '%USERPROFILE%\Pictures' }
        @{ Name = '{F42EE2D3-909F-4907-8871-4C22FC0BF756}'; Value = '%USERPROFILE%\Documents' }
        @{ Name = '{0DDD015D-B06C-45D5-8C4C-F59713854639}'; Value = '%USERPROFILE%\Pictures' }
    )

    foreach ($folder in $folders) {
        $current = (Get-ItemProperty -LiteralPath $shellFolders -Name $folder.Name -ErrorAction SilentlyContinue).$($folder.Name)
        if ($current -match '(?i)(^|[\\/])OneDrive([\\/]|$)') {
            New-ItemProperty -LiteralPath $shellFolders -Name $folder.Name -Value $folder.Value `
                -PropertyType ExpandString -Force -ErrorAction SilentlyContinue | Out-Null
            Write-CleanupLog "Reset known folder $($folder.Name) in $UserRoot"
        }
    }
}

function Remove-OneDriveProfileFiles {
    param([string]$ProfilePath)
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'AppData\Local\Microsoft\OneDrive') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'AppData\Roaming\Microsoft\OneDrive') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $ProfilePath 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\OneDrive.lnk') -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath (Join-Path $ProfilePath 'OneDrive')) {
        Write-CleanupLog "OneDrive folder still present: $(Join-Path $ProfilePath 'OneDrive')"
    }
}

function Remove-OneDriveUserRegistry {
    param([string]$Sid)
    $userRoot = "Registry::HKEY_USERS\$Sid"

    Remove-ItemProperty -LiteralPath "$userRoot\SOFTWARE\Microsoft\Windows\CurrentVersion\Run" `
        -Name 'OneDrive', 'OneDriveSetup' -Force -ErrorAction SilentlyContinue
    Remove-ItemProperty -LiteralPath "$userRoot\Environment" -Name 'OneDrive' -Force -ErrorAction SilentlyContinue

    Remove-RegKey "$userRoot\SOFTWARE\Microsoft\OneDrive"
    Remove-RegKey "$userRoot\SOFTWARE\SyncEngines\Providers\OneDrive"

    foreach ($relative in @(
            'SOFTWARE\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
            'SOFTWARE\Classes\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
            'SOFTWARE\Classes\CLSID\{A0A7DEC5-B1A7-4A47-847D-1D005787621E}'
            'SOFTWARE\Classes\WOW6432Node\CLSID\{A0A7DEC5-B1A7-4A47-847D-1D005787621E}'
            'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
            'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{A0A7DEC5-B1A7-4A47-847D-1D005787621E}'
        )) {
        Remove-RegKey "$userRoot\$relative"
    }

    foreach ($relative in @(
            'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\BannerStore'
            'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\Handlers'
            'SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths'
            'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
        )) {
        Remove-RegChildKeys -Parent "$userRoot\$relative" -Pattern '*OneDrive*'
    }

    Reset-OneDriveKnownFolders -UserRoot $userRoot
}

function Remove-OneDriveMachineData {
    foreach ($path in @(
            'HKLM:\SOFTWARE\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
            'HKLM:\SOFTWARE\Classes\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
            'HKLM:\SOFTWARE\Classes\CLSID\{A0A7DEC5-B1A7-4A47-847D-1D005787621E}'
            'HKLM:\SOFTWARE\Classes\WOW6432Node\CLSID\{A0A7DEC5-B1A7-4A47-847D-1D005787621E}'
        )) {
        Remove-RegKey $path
    }

    Remove-RegChildKeys -Parent 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' -Pattern '*OneDrive*'
    Remove-RegChildKeys -Parent 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall' -Pattern '*OneDrive*'
    Remove-RegChildKeys -Parent 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager' -Pattern '*OneDrive*'

    foreach ($path in @(
            "$env:SystemDrive\Program Files\Microsoft OneDrive"
            "$env:SystemDrive\Program Files (x86)\Microsoft OneDrive"
            "$env:ProgramData\Microsoft OneDrive"
            "$env:SystemDrive\OneDriveTemp"
        )) {
        Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\OneDrive.lnk" `
        -Force -ErrorAction SilentlyContinue

    Get-ScheduledTask -ErrorAction SilentlyContinue |
        Where-Object { $_.TaskName -like 'OneDrive*' } |
        ForEach-Object { Unregister-ScheduledTask -InputObject $_ -Confirm:$false -ErrorAction SilentlyContinue }
}

Write-CleanupLog 'Starting OneDrive cleanup'

$profiles = @(Get-ChildItem -LiteralPath "$env:SystemDrive\Users" -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notin @('Public', 'Default', 'Default User', 'All Users') })

$hives = @{}
Get-ChildItem -LiteralPath 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue | ForEach-Object {
    $sid = $_.PSChildName
    $volatile = "Registry::HKEY_USERS\$sid\Volatile Environment"
    if (Test-Path -LiteralPath $volatile) {
        $profilePath = (Get-ItemProperty -LiteralPath $volatile -Name 'USERPROFILE' -ErrorAction SilentlyContinue).USERPROFILE
        if ($profilePath) { $hives[$profilePath] = $sid }
    }
}

foreach ($profile in $profiles) {
    $profilePath = $profile.FullName
    Remove-OneDriveProfileFiles -ProfilePath $profilePath
    if ($hives.ContainsKey($profilePath)) {
        Remove-OneDriveUserRegistry -Sid $hives[$profilePath]
    }
}

Remove-OneDriveMachineData
Write-CleanupLog 'Finished OneDrive cleanup'
exit 0

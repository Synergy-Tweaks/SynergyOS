param (
    [switch]$Chrome,
    [switch]$Brave,
    [switch]$Firefox,
    [switch]$SynToolkit,
    [switch]$RustyFiles,
    [switch]$Windhawk
)

# ----------------------------------------------------------------------------------------------------------- #
# Direct downloads with hidden installers — fast, reliable, and fully silent during playbook execution.       #
# ----------------------------------------------------------------------------------------------------------- #

# --fail is required: without it curl exits 0 on an HTTP 404/500 and happily writes
# the error page to the output path, which then gets Start-Process'd as if it were
# the installer. --proto =https keeps a hijacked redirect from downgrading to http.
$timeouts = @("--fail", "--proto", "=https", "--proto-redir", "=https", "--connect-timeout", "10", "--retry", "5", "--retry-delay", "0", "--retry-all-errors")
$msiArgs = "/qn /quiet /norestart ALLUSERS=1 REBOOT=ReallySuppress"
$arm = ((Get-CimInstance -Class Win32_ComputerSystem).SystemType -match 'ARM64') -or ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64')

function Remove-TempDirectory {
    Pop-Location
    Remove-Item -Path $tempDir -Force -Recurse -EA 0
}

# Download to $Path and refuse to return unless we got a real file. $Sha256 is
# optional; when supplied the file is rejected on mismatch. `if (!$?)` was not a
# reliable check after curl.exe - $LASTEXITCODE is.
function Get-RemoteFile {
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$Sha256
    )

    & curl.exe -LSs $Url -o $Path $timeouts

    if ($LASTEXITCODE -ne 0) {
        Write-Error "Downloading $Name failed (curl exit $LASTEXITCODE)."
        return $false
    }

    if (!(Test-Path $Path) -or (Get-Item $Path).Length -eq 0) {
        Write-Error "Downloading $Name produced no file."
        return $false
    }

    if ($Sha256) {
        $actual = (Get-FileHash -Path $Path -Algorithm SHA256).Hash
        if ($actual -ne $Sha256) {
            Write-Error "$Name failed checksum verification. Expected $Sha256, got $actual."
            Remove-Item -Path $Path -Force -EA 0
            return $false
        }
        # Write-Host, not Write-Output: anything written to the output pipeline inside
        # this function would be returned alongside the boolean and break the callers.
        Write-Host "$Name checksum verified."
    }

    return $true
}

function Get-LatestSynToolkitInstaller {
    param(
        [Parameter(Mandatory = $true)][string]$MetadataPath
    )

    $script:SynToolkitFailureReason = $null
    $releaseApiUrl = 'https://api.github.com/repos/Synergy-Tweaks/SynToolkit/releases?per_page=100'
    if (!(Get-RemoteFile -Url $releaseApiUrl -Path $MetadataPath -Name 'SynToolkit release metadata')) {
        $script:SynToolkitFailureReason = 'release metadata could not be downloaded'
        return $null
    }

    try {
        $releases = Get-Content -LiteralPath $MetadataPath -Raw | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        $script:SynToolkitFailureReason = 'release metadata could not be read'
        Write-Error "SynToolkit release metadata could not be read."
        return $null
    }

    foreach ($release in $releases) {
        if ($release.prerelease -or $release.draft) {
            continue
        }

        $stableAssets = @($release.assets | Where-Object {
                $_.name -match '^SynToolkit-Setup-\d+(?:\.\d+){1,3}-Stable\.exe$'
            })

        if ($stableAssets.Count -eq 0) {
            $stableAssets = @($release.assets | Where-Object {
                    $_.name -match '^SynToolkit-Setup(?:-\d+(?:\.\d+){1,3})?\.exe$'
                })
        }

        if ($stableAssets.Count -ne 1) {
            continue
        }

        $asset = $stableAssets[0]
        try {
            $downloadUri = [Uri]$asset.browser_download_url
        }
        catch {
            continue
        }

        if (($downloadUri.Scheme -ne 'https') -or ($downloadUri.Host -ne 'github.com')) {
            continue
        }

        $digestMatch = [regex]::Match([string]$asset.digest, '^sha256:([A-Fa-f0-9]{64})$')
        if (!$digestMatch.Success) {
            continue
        }

        return [PSCustomObject]@{
            Version = [string]$release.tag_name
            Url     = $downloadUri.AbsoluteUri
            FileName = [string]$asset.name
            Sha256  = $digestMatch.Groups[1].Value.ToUpperInvariant()
        }
    }

    $script:SynToolkitFailureReason = 'no published Stable release with a valid installer and SHA-256 checksum was found'
    Write-Error 'SynToolkit metadata did not contain a published Stable release with a valid installer and SHA-256 checksum.'
    return $null
}

# Resolve the latest GitHub release asset by name regex (skips drafts/prereleases via /releases/latest).
function Get-LatestGitHubReleaseAsset {
    param(
        [Parameter(Mandatory = $true)][string]$OwnerRepo,
        [Parameter(Mandatory = $true)][string]$AssetNameRegex,
        [Parameter(Mandatory = $true)][string]$MetadataPath,
        [Parameter(Mandatory = $true)][string]$DisplayName
    )

    $script:GitHubReleaseFailureReason = $null
    $releaseApiUrl = "https://api.github.com/repos/$OwnerRepo/releases/latest"
    if (!(Get-RemoteFile -Url $releaseApiUrl -Path $MetadataPath -Name "$DisplayName release metadata")) {
        $script:GitHubReleaseFailureReason = 'release metadata could not be downloaded'
        return $null
    }

    try {
        $release = Get-Content -LiteralPath $MetadataPath -Raw | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        $script:GitHubReleaseFailureReason = 'release metadata could not be read'
        Write-Error "$DisplayName release metadata could not be read."
        return $null
    }

    if ($release.prerelease -or $release.draft) {
        $script:GitHubReleaseFailureReason = 'latest release is a draft or prerelease'
        Write-Error "$DisplayName latest release is a draft or prerelease."
        return $null
    }

    $assets = @($release.assets | Where-Object { $_.name -match $AssetNameRegex })
    if ($assets.Count -ne 1) {
        $script:GitHubReleaseFailureReason = "no unique asset matching '$AssetNameRegex' was found"
        Write-Error "$DisplayName release did not contain a unique asset matching '$AssetNameRegex'."
        return $null
    }

    $asset = $assets[0]
    try {
        $downloadUri = [Uri]$asset.browser_download_url
    }
    catch {
        $script:GitHubReleaseFailureReason = 'asset download URL is invalid'
        Write-Error "$DisplayName asset download URL is invalid."
        return $null
    }

    if (($downloadUri.Scheme -ne 'https') -or ($downloadUri.Host -ne 'github.com')) {
        $script:GitHubReleaseFailureReason = 'asset download URL is not a github.com HTTPS link'
        Write-Error "$DisplayName asset download URL is not a github.com HTTPS link."
        return $null
    }

    $sha256 = $null
    $digestMatch = [regex]::Match([string]$asset.digest, '^sha256:([A-Fa-f0-9]{64})$')
    if ($digestMatch.Success) {
        $sha256 = $digestMatch.Groups[1].Value.ToUpperInvariant()
    }

    return [PSCustomObject]@{
        Version  = [string]$release.tag_name
        Url      = $downloadUri.AbsoluteUri
        FileName = [string]$asset.name
        Sha256   = $sha256
    }
}

$tempDir = Join-Path -Path $env:TEMP -ChildPath ([guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
Push-Location $tempDir

if ($SynToolkit) {
    $synToolkitInstaller = Get-LatestSynToolkitInstaller -MetadataPath "$tempDir\SynToolkit-release.json"
    if (!$synToolkitInstaller) {
        Write-Output "SynToolkit was NOT installed: $script:SynToolkitFailureReason. Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest"
        Remove-TempDirectory
        exit 1
    }

    $synToolkitInstallerPath = Join-Path $tempDir $synToolkitInstaller.FileName
    Write-Output "Downloading SynToolkit $($synToolkitInstaller.Version)..."
    if (!(Get-RemoteFile -Url $synToolkitInstaller.Url -Path $synToolkitInstallerPath -Name 'SynToolkit' -Sha256 $synToolkitInstaller.Sha256)) {
        Write-Output "SynToolkit was NOT installed: download or checksum verification failed. Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest"
        Remove-TempDirectory
        exit 1
    }

    Write-Output "Installing SynToolkit..."
    $installerProcess = Start-Process -FilePath $synToolkitInstallerPath -WindowStyle Hidden -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru

    if ($installerProcess.ExitCode -ne 0) {
        Write-Output "SynToolkit was NOT installed: setup failed with exit code $($installerProcess.ExitCode). Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest"
        Write-Error "SynToolkit setup failed with exit code $($installerProcess.ExitCode)."
        Remove-TempDirectory
        exit 1
    }

    Remove-TempDirectory
    exit
}

# Brave
if ($Brave) {
    Write-Output "Downloading Brave..."
    if (!(Get-RemoteFile -Url "https://laptop-updates.brave.com/latest/winx64" `
                         -Path "$tempDir\BraveSetup.exe" -Name "Brave")) {
        Remove-TempDirectory
        exit 1
    }

    Write-Output "Installing Brave..."
    Start-Process -FilePath "$tempDir\BraveSetup.exe" -WindowStyle Hidden -ArgumentList '/silent /install'

    do {
        $processesFound = Get-Process | Where-Object { "BraveSetup" -contains $_.Name } | Select-Object -ExpandProperty Name
        if ($processesFound) {
            Write-Output "Still running BraveSetup."
            Start-Sleep -Seconds 2
        }
        else {
            Remove-TempDirectory
        }
    } until (!$processesFound)

    Stop-Process -Name "brave" -Force -EA 0

    exit
}

# Firefox
if ($Firefox) {
    $firefoxArch = ('win64', 'win64-aarch64')[$arm]

    Write-Output "Downloading Firefox..."
    if (!(Get-RemoteFile -Url "https://download.mozilla.org/?product=firefox-latest-ssl&os=$firefoxArch&lang=en-US" `
                         -Path "$tempDir\firefox.exe" -Name "Firefox")) {
        Remove-TempDirectory
        exit 1
    }

    Write-Output "Installing Firefox..."
    Start-Process -FilePath "$tempDir\firefox.exe" -WindowStyle Hidden -ArgumentList '/S /ALLUSERS=1' -Wait

    Remove-TempDirectory
    exit
}

# Chrome
if ($Chrome) {
    Write-Output "Downloading Google Chrome..."
    $chromeArch = ('64', '_Arm64')[$arm]
    if (!(Get-RemoteFile -Url "https://dl.google.com/dl/chrome/install/googlechromestandaloneenterprise$chromeArch.msi" `
                         -Path "$tempDir\chrome.msi" -Name "Google Chrome")) {
        Remove-TempDirectory
        exit 1
    }

    Write-Output "Installing Google Chrome..."
    Start-Process -FilePath "msiexec.exe" -ArgumentList "/i `"$tempDir\chrome.msi`" /qn /norestart" -WindowStyle Hidden -Wait

    Remove-TempDirectory
    exit
}

# RustyFiles (Velopack Setup.exe — per-user, silent with --silent)
# https://github.com/gelenmedya/rustyfiles
if ($RustyFiles) {
    $rustyFilesAssetRegex = if ($arm) { '^rustyfiles-win-arm64-Setup\.exe$' } else { '^rustyfiles-win-Setup\.exe$' }
    $rustyFilesInstaller = Get-LatestGitHubReleaseAsset -OwnerRepo 'gelenmedya/rustyfiles' -AssetNameRegex $rustyFilesAssetRegex `
        -MetadataPath "$tempDir\rustyfiles-release.json" -DisplayName 'RustyFiles'
    if (!$rustyFilesInstaller) {
        Write-Output "RustyFiles was NOT installed: $script:GitHubReleaseFailureReason. Install it manually: https://github.com/gelenmedya/rustyfiles/releases/latest"
        Remove-TempDirectory
        exit 1
    }

    $rustyFilesInstallerPath = Join-Path $tempDir $rustyFilesInstaller.FileName
    Write-Output "Downloading RustyFiles $($rustyFilesInstaller.Version)..."
    if (!(Get-RemoteFile -Url $rustyFilesInstaller.Url -Path $rustyFilesInstallerPath -Name 'RustyFiles' -Sha256 $rustyFilesInstaller.Sha256)) {
        Write-Output "RustyFiles was NOT installed: download or checksum verification failed. Install it manually: https://github.com/gelenmedya/rustyfiles/releases/latest"
        Remove-TempDirectory
        exit 1
    }

    Write-Output "Installing RustyFiles..."
    Start-Process -FilePath $rustyFilesInstallerPath -ArgumentList '--silent' -WindowStyle Hidden -Wait

    Remove-TempDirectory
    exit
}

# Windhawk (NSIS — silent with /S /STANDARD)
# https://github.com/ramensoftware/windhawk
if ($Windhawk) {
    $windhawkInstaller = Get-LatestGitHubReleaseAsset -OwnerRepo 'ramensoftware/windhawk' -AssetNameRegex '^windhawk_setup\.exe$' `
        -MetadataPath "$tempDir\windhawk-release.json" -DisplayName 'Windhawk'
    if (!$windhawkInstaller) {
        Write-Output "Windhawk was NOT installed: $script:GitHubReleaseFailureReason. Install it manually: https://github.com/ramensoftware/windhawk/releases/latest"
        Remove-TempDirectory
        exit 1
    }

    $windhawkInstallerPath = Join-Path $tempDir $windhawkInstaller.FileName
    Write-Output "Downloading Windhawk $($windhawkInstaller.Version)..."
    if (!(Get-RemoteFile -Url $windhawkInstaller.Url -Path $windhawkInstallerPath -Name 'Windhawk' -Sha256 $windhawkInstaller.Sha256)) {
        Write-Output "Windhawk was NOT installed: download or checksum verification failed. Install it manually: https://github.com/ramensoftware/windhawk/releases/latest"
        Remove-TempDirectory
        exit 1
    }

    Write-Output "Installing Windhawk..."
    Start-Process -FilePath $windhawkInstallerPath -ArgumentList '/S /STANDARD' -WindowStyle Hidden -Wait

    Remove-TempDirectory
    exit
}

#####################
##    Utilities    ##
#####################

# Visual C++ Runtimes (referred to as vcredists for short)
# https://learn.microsoft.com/en-US/cpp/windows/latest-supported-vc-redist
$legacyArgs = '/q /norestart'
$modernArgs = "/install /quiet /norestart"
# 0/3010/1641 are success; 1638 means a newer runtime is already installed.
function Test-VcInstallExitCode {
    param([int]$Code, [string]$Name)
    if ($Code -in 0, 3010, 1641, 1638) { return $true }
    Write-Error "Visual C++ Runtime $Name failed (exit $Code)."
    return $false
}
# Third item: $true when the package must be extracted and its MSIs installed.

$vcredists = [ordered]@{
    # 2005 - version 8.0.50727.6195 (MSI 8.0.61000/8.0.61001) SP1
    "https://download.microsoft.com/download/8/B/4/8B42259F-5D70-43F4-AC2E-4B208FD8D66A/vcredist_x64.exe"       = @("2005-x64", "/c /q /t:", $true)
    "https://download.microsoft.com/download/8/B/4/8B42259F-5D70-43F4-AC2E-4B208FD8D66A/vcredist_x86.exe"       = @("2005-x86", "/c /q /t:", $true)
    # 2008 - version 9.0.30729.6161 (EXE 9.0.30729.5677) SP1
    # The 2008 MSI requires Setup.exe; run the bootstrap directly instead of extracting it.
    "https://download.microsoft.com/download/5/D/8/5D8C65CB-C849-4025-8E95-C3966CAFD8AE/vcredist_x64.exe"       = @("2008-x64", $legacyArgs)
    "https://download.microsoft.com/download/5/D/8/5D8C65CB-C849-4025-8E95-C3966CAFD8AE/vcredist_x86.exe"       = @("2008-x86", $legacyArgs)
    # 2010 - version 10.0.40219.325 SP1
    "https://download.microsoft.com/download/1/6/5/165255E7-1014-4D0A-B094-B6A430A6BFFC/vcredist_x64.exe"       = @("2010-x64", $legacyArgs)
    "https://download.microsoft.com/download/1/6/5/165255E7-1014-4D0A-B094-B6A430A6BFFC/vcredist_x86.exe"       = @("2010-x86", $legacyArgs)
    # 2012 - version 11.0.61030.0
    "https://download.microsoft.com/download/1/6/B/16B06F60-3B20-4FF2-B699-5E9B7962F9AE/VSU_4/vcredist_x64.exe" = @("2012-x64", $modernArgs)
    "https://download.microsoft.com/download/1/6/B/16B06F60-3B20-4FF2-B699-5E9B7962F9AE/VSU_4/vcredist_x86.exe" = @("2012-x86", $modernArgs)
    # 2013 - version 12.0.40664.0
    "https://aka.ms/highdpimfc2013x64enu"                                                                       = @("2013-x64", $modernArgs)
    "https://aka.ms/highdpimfc2013x86enu"                                                                       = @("2013-x86", $modernArgs)
    # 2015-2022 (2015+) - latest version
    "https://aka.ms/vs/17/release/vc_redist.x64.exe"                                                            = @("2015+-x64", $modernArgs)
    "https://aka.ms/vs/17/release/vc_redist.x86.exe"                                                            = @("2015+-x86", $modernArgs)
}

foreach ($a in $vcredists.GetEnumerator()) {
    $vcName = $a.Value[0]
    $vcArgs = $a.Value[1]
    $vcExtract = [bool]$a.Value[2]
    $vcUrl = $a.Name
    $vcExePath = "$tempDir\vcredist-$vcName.exe"

    Write-Output "Downloading and installing Visual C++ Runtime $vcName..."
    if (!(Get-RemoteFile -Url $vcUrl -Path $vcExePath -Name "Visual C++ Runtime $vcName")) {
        Write-Output "Skipping Visual C++ Runtime $vcName."
        continue
    }

    if ($vcExtract) {
        $msiDir = "$tempDir\vcredist-$vcName"
        $extract = Start-Process -FilePath $vcExePath -ArgumentList "$vcArgs`"$msiDir`"" -Wait -WindowStyle Hidden -PassThru
        if ($extract.ExitCode -ne 0) {
            Write-Error "Failed to extract MSI for $vcName (exit $($extract.ExitCode))."
            continue
        }

        $msiPaths = (Get-ChildItem -Path $msiDir -Filter *.msi -EA 0).FullName
        if (!$msiPaths) {
            Write-Output "Failed to extract MSI for $vcName, not installing."
        }
        else {
            $msiPaths | ForEach-Object {
                $msi = Start-Process -FilePath "msiexec.exe" -ArgumentList "/log `"$msiDir\logfile.log`" /i `"$_`" $msiArgs" -WindowStyle Hidden -Wait -PassThru
                if (!(Test-VcInstallExitCode -Code $msi.ExitCode -Name $vcName)) {
                    Write-Output "Visual C++ Runtime $vcName failed, continuing."
                }
            }
        }
    }
    else {
        $vc = Start-Process -FilePath $vcExePath -ArgumentList $vcArgs -Wait -WindowStyle Hidden -PassThru
        if (!(Test-VcInstallExitCode -Code $vc.ExitCode -Name $vcName)) {
            Write-Output "Visual C++ Runtime $vcName failed, continuing."
        }
    }
}

# 7-Zip
# Resolved through the GitHub releases API (ip7z/7zip, official mirror) instead of
# scraping the 7-zip.org homepage, which broke on layout changes. The asset digest
# provided by GitHub is used for SHA-256 verification.
$7zipArch = ('x64', 'arm64')[$arm]
$7zipMeta = "$tempDir\7zip-release.json"
$7zipAsset = $null

if (Get-RemoteFile -Url 'https://api.github.com/repos/ip7z/7zip/releases/latest' -Path $7zipMeta -Name '7-Zip release metadata') {
    try {
        $release = Get-Content -LiteralPath $7zipMeta -Raw | ConvertFrom-Json -ErrorAction Stop
        $7zipAsset = @($release.assets | Where-Object { $_.name -match "^7z\d+-$7zipArch\.exe$" })
    }
    catch {
        Write-Error '7-Zip release metadata could not be read.'
    }
}

if ($7zipAsset.Count -ne 1) {
    Write-Error "Could not determine the 7-Zip installer ($($7zipAsset.Count) candidates). Skipping 7-Zip."
}
else {
    $sha = if ([string]$7zipAsset[0].digest -match '^sha256:([A-Fa-f0-9]{64})$') { $Matches[1].ToUpperInvariant() }
    Write-Output "Downloading 7-Zip $($release.tag_name)..."
    if (Get-RemoteFile -Url $7zipAsset[0].browser_download_url -Path "$tempDir\7zip.exe" -Name '7-Zip' -Sha256 $sha) {
        Write-Output "Installing 7-Zip..."
        Start-Process -FilePath "$tempDir\7zip.exe" -WindowStyle Hidden -ArgumentList '/S' -Wait
    }
}

# Legacy DirectX runtimes
Write-Output "Downloading legacy DirectX runtimes..."
if (Get-RemoteFile -Url "https://download.microsoft.com/download/8/4/A/84A35BF1-DAFE-4AE8-82AF-AD2AE20B6B14/directx_Jun2010_redist.exe" `
                   -Path "$tempDir\directx.exe" -Name "legacy DirectX runtimes") {
    Write-Output "Extracting legacy DirectX runtimes..."
    Start-Process -FilePath "$tempDir\directx.exe" -WindowStyle Hidden -ArgumentList "/q /c /t:`"$tempDir\directx`"" -Wait

    if (Test-Path "$tempDir\directx\dxsetup.exe") {
        Write-Output "Installing legacy DirectX runtimes..."
        Start-Process -FilePath "$tempDir\directx\dxsetup.exe" -WindowStyle Hidden -ArgumentList '/silent' -Wait
    }
    else {
        Write-Error "DirectX redist did not extract as expected, skipping install."
    }
}

Remove-TempDirectory

# Static policy guard for SynergyOS. Fails the build when a change brings back
# a known-bad tweak or removes the opt-in gate from a security-sensitive task.
# Read-only: it only scans text files, nothing here touches the registry.
param([string]$Root = 'src')

$ErrorActionPreference = 'Stop'
$failed = $false

function Fail($file, $line, $message) {
    $script:failed = $true
    $rel = $file.Substring((Resolve-Path .).Path.Length + 1).Replace('\', '/')
    Write-Host "::error file=$rel,line=$line::$message"
}

$files = Get-ChildItem -Path $Root -Recurse -File |
    Where-Object { $_.Extension -in '.yml', '.yaml', '.bat', '.cmd', '.ps1', '.reg' }

foreach ($file in $files) {
    $isRepair = $file.Name -eq 'repair.ps1'   # repair legitimately names the bad values to undo them
    $lines = @(Get-Content -LiteralPath $file.FullName)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $text = $lines[$i]
        $n = $i + 1
        if ($text -match '^\s*(#|::|REM\b)') { continue }

        # 1. Defender must stay on unless the task is behind an option.
        if ($file.Extension -in '.yml', '.yaml' -and
            $text -match '!(registryValue|service|cmd|powerShell)' -and
            $text -match 'Windows Defender|WinDefend|WdFilter|WdNisSvc|DisableDefender' -and
            $text -notmatch 'option:') {
            Fail $file.FullName $n 'Defender-related task has no option: gate (Defender must stay enabled by default).'
        }

        if ($isRepair) { continue }

        # 2. 1.7 regression: text input service switched off.
        if ($text -match 'reg(\.exe)?\s+delete\b.*InputServiceEnabled') {
            Fail $file.FullName $n 'InputServiceEnabled must not be deleted; the Windows default is 1.'
        }
        if ($text -match 'InputServiceEnabled' -and
            ($text -match '/d\s+"?0\b' -or $text -match "data:\s*'0'" -or $text -match '-Value\s+0\b')) {
            Fail $file.FullName $n 'InputServiceEnabled must not be set to 0 (breaks the language bar / touch keyboard).'
        }

        # 3. 1.7 regression: ServiceDll replaced with MSCTF.DLL.
        if ($text -match 'ServiceDll' -and $text -match 'MSCTF') {
            Fail $file.FullName $n 'ServiceDll must not point at MSCTF.DLL.'
        }

        # 4. 1.7 regression: fake battery-backed disk cache (data-loss risk).
        if ($text -match 'CacheIsPowerProtected' -and $text -notmatch 'delete|Remove-ItemProperty|operation:\s*delete') {
            Fail $file.FullName $n 'CacheIsPowerProtected must not be written (skips disk cache flush).'
        }

        # 5. Opting drivers out of DMA remapping weakens Kernel DMA Protection for everyone.
        if ($text -match 'DmaRemappingCompatible' -and ($text -match '/d\s+"?0\b' -or $text -match "data:\s*'0'" -or $text -match '-Value\s+0\b')) {
            Fail $file.FullName $n 'DmaRemappingCompatible must not be set to 0 (lowers security, no known gaming benefit).'
        }
    }
}

if ($failed) { exit 1 }
Write-Host "Policy check OK: $($files.Count) files"

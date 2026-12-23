# Self-check for ab-bench.ps1. Safe to run anywhere: registry writes go to a scratch key,
# and boot, power plan and memory settings are faked.
$ErrorActionPreference = 'Stop'
$dir = Join-Path ([IO.Path]::GetTempPath()) "ab-bench-$PID"
$scratch = 'HKCU:\Software\SynAbBenchTest'
if (Test-Path $scratch) { throw "$scratch already exists" }
. (Join-Path $PSScriptRoot 'ab-bench.ps1') -DataDir $dir

$script:fake = @{ boot = (Get-Date).AddHours(-1); bcd = $null; plan = $synergyPlan; mma = $false }
function Get-BootTime { $fake.boot }
function Get-MMAgent { [pscustomobject]@{ MemoryCompression = $fake.mma } }
function Enable-MMAgent([switch]$MemoryCompression) { $fake.mma = $true }
function Disable-MMAgent([switch]$MemoryCompression) { $fake.mma = $false }
function Invoke-Native($Exe, $Arguments) {
    switch ("$Exe $($Arguments[0])") {
        'bcdedit /enum' { 'identifier              {current}'; if ($fake.bcd) { "disabledynamictick      $($fake.bcd)" } }
        'bcdedit /set' { $fake.bcd = $Arguments[3] }
        'bcdedit /deletevalue' { $fake.bcd = $null }
        'powercfg /getactivescheme' { "Power Scheme GUID: $($fake.plan)  (Test)" }
        'powercfg /setactive' { $fake.plan = $Arguments[1] }
        default { throw "unexpected native call: $Exe $Arguments" }
    }
}
foreach ($t in $Tweaks.Values) { foreach ($s in $t.Settings) { if ($s[0] -eq 'reg') { $s[1] = "$scratch\" + ($s[1] -replace '[:\\]', '_') } } }

$script:failed = 0
function Check($Name, $Condition) {
    if ($Condition) { "ok    $Name" } else { $script:failed++; "FAIL  $Name" }
}
function Throws($Block) { try { & $Block | Out-Null; $false } catch { $true } }
function New-Run($Name, $FrameMs, $Swing, $Extra) {
    $file = Join-Path $dir $Name
    $lines = @('Application,SwapChainAddress,PresentMode,MsBetweenPresents,DisplayLatency,MsAllInputToPhotonLatency')
    for ($i = 0; $i -lt 1000; $i++) {
        $ms = if ($i % 100 -eq 0) { $FrameMs * 3 } else { $FrameMs + $Swing * (($i % 5) - 2) }
        $lines += [string]::Format([Globalization.CultureInfo]::InvariantCulture, 'g.exe,0x1,Hardware: Independent Flip,{0},{1},{2}', $ms, 20, $(if ($i % 10) { 'NA' } else { 30 }))
    }
    $lines + $Extra | Set-Content -LiteralPath $file -Encoding UTF8
    $file
}

try {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    foreach ($name in $Tweaks.Keys) {
        $t = $Tweaks[$name]
        $before = @($t.Settings | ForEach-Object { "$(Get-Setting $_)" }) -join '|'
        foreach ($order in 'AB', 'BA') {   # restoring has to work from either state
            $switched = $true
            foreach ($side in $order.ToCharArray()) { Set-TweakState $name "$side"; $switched = $switched -and (Get-ActiveState $t) -eq "$side" }
            Restore-Original | Out-Null
            $after = @($t.Settings | ForEach-Object { "$(Get-Setting $_)" }) -join '|'
            Check "$name switches $order and restores '$before'" ($switched -and $before -eq $after)
        }
    }

    Set-TweakState 'dynamictick' 'A'
    Check 'only one tweak at a time' (Throws { Set-TweakState 'priority' 'A' })
    Check 'restart is due after a change' (Test-RestartDue $Tweaks.dynamictick (Read-State).Current)
    Set-TweakState 'dynamictick' 'A'
    Check 'restart is still due after repeating Set' (Test-RestartDue $Tweaks.dynamictick (Read-State).Current)
    $fake.boot = (Get-Date).AddMinutes(1)
    Check 'restart is not due after a restart' (-not (Test-RestartDue $Tweaks.dynamictick (Read-State).Current))
    Restore-Original | Out-Null
    Check 'boot value restored to default' ($null -eq $fake.bcd)

    $overlay = 1..50 | ForEach-Object { 'g.exe,0x2,Composed: Flip,100,90,NA' }
    $r = Read-Run (New-Run 'one.csv' 10 0 $overlay)
    Check 'average FPS (990x10 ms + 10x30 ms)' ([math]::Abs($r.Fps - 1000 / 10.2) -lt 0.01)
    Check '1% low uses the slowest frames' ([math]::Abs($r.Low1 - 1000 / 30) -lt 0.01)
    Check 'latency medians and present mode' ($r.Display -eq 20 -and $r.Input -eq 30 -and $r.PresentMode -eq 'Hardware: Independent Flip')
    'Application,SwapChainAddress,PresentMode,MsBetweenPresents', 'g.exe,0x1,x,10' | Set-Content (Join-Path $dir 'short.csv')
    Check 'too few frames is an error' (Throws { Read-Run (Join-Path $dir 'short.csv') })

    Check 'p-value matches the exact 2/70' ([math]::Abs((Get-PValue @(1, 2, 3, 4) @(11, 12, 13, 14)) - 2 / 70) -lt 1e-9)
    Check 'identical runs give p = 1' ((Get-PValue @(5, 5, 5, 5) @(5, 5, 5, 5)) -eq 1)
    Check 'large samples still work' ((Get-PValue (1..8) (21..28)) -lt 0.01)

    $make = { param($fps) foreach ($f in $fps) { [pscustomobject]@{ Fps = $f; Low1 = $f / 2; Display = 2000 / $f; Input = $null; PresentMode = 'x' } } }
    $win = Compare-Runs (& $make @(110, 111, 112, 113)) (& $make @(100, 101, 102, 103))
    Check 'higher FPS and lower latency both favour A' ($win[0].Verdict -eq 'A is better' -and $win[2].Verdict -eq 'A is better')
    Check 'missing input latency is reported' ($win[3].Verdict -like 'not enough data*')
    Check 'noise is not called a win' ((Compare-Runs (& $make @(100, 104, 98, 103)) (& $make @(101, 99, 105, 97)))[0].Verdict -eq 'no difference shown')
    Check 'tiny differences are not called a win' ((Compare-Runs (& $make @(100.5, 100.51, 100.52, 100.53)) (& $make @(100, 100.01, 100.02, 100.03)))[0].Verdict -like 'under 1%*')
} finally {
    Remove-Item -Path $scratch -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { "$failed check(s) failed"; exit 1 }
'All checks passed'

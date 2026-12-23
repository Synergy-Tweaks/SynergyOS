<#
Measures whether a SynergyOS tweak changes frame rate or latency, one tweak at a time.
State A is what SynergyOS sets, state B is the alternative. See README.md for the steps.

  .\ab-bench.ps1 List
  .\ab-bench.ps1 Set     -Tweak dynamictick -State A
  .\ab-bench.ps1 Capture -Tweak dynamictick -Process game.exe
  .\ab-bench.ps1 Compare -Tweak dynamictick
  .\ab-bench.ps1 Restore
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][ValidateSet('List', 'Set', 'Capture', 'Compare', 'Restore')][string]$Action = 'List',
    [string]$Tweak,
    [ValidateSet('A', 'B')][string]$State,
    [string]$Process,
    [ValidateRange(10, 600)][int]$Seconds = 60,
    [ValidateRange(1, 20)][int]$Runs = 2,
    [ValidateRange(0, 60)][int]$Delay = 10,
    [string]$PresentMon,
    [string]$DataDir
)
$ErrorActionPreference = 'Stop'
# Not a parameter default: Windows PowerShell leaves $PSScriptRoot empty there with -File.
if (-not $DataDir) { $DataDir = Join-Path $PSScriptRoot 'results' }

$kernel = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
$gameBar = 'HKCU:\Software\Microsoft\GameBar'
$synergyPlan = '77777777-7777-7777-7777-777777777777'
$balancedPlan = '381b4222-f694-41f0-9685-ff5bb260df2e'

# Each setting is Kind, Path, Name, A, B. $null means "not set" (the Windows default).
$Tweaks = [ordered]@{
    priority       = @{ Reboot = $false; A = '38, foreground boost'; B = '36, no boost'
        Settings = @(, @('reg', 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl', 'Win32PrioritySeparation', 38, 36)) }
    gamemode       = @{ Reboot = $false; A = 'Game Mode on'; B = 'Game Mode off'
        Settings = @(@('reg', $gameBar, 'AutoGameModeEnabled', 1, 0), @('reg', $gameBar, 'AllowAutoGameMode', 1, 0)) }
    powerplan      = @{ Reboot = $false; A = 'SynergyOS plan'; B = 'Balanced'
        Settings = @(, @('plan', '', 'active plan', $synergyPlan, $balancedPlan)) }
    dynamictick    = @{ Reboot = $true; A = 'disabledynamictick yes'; B = 'Windows default'
        Settings = @(, @('bcd', '', 'disabledynamictick', 'Yes', $null)) }
    serializetimer = @{ Reboot = $true; A = 'SerializeTimerExpiration 1'; B = 'Windows default'
        Settings = @(, @('reg', $kernel, 'SerializeTimerExpiration', 1, $null)) }
    timercheck     = @{ Reboot = $true; A = 'TimerCheckFlags 0'; B = 'Windows default'
        Settings = @(, @('reg', $kernel, 'TimerCheckFlags', 0, $null)) }
    steering       = @{ Reboot = $true; A = 'InterruptSteeringFlags 2'; B = 'Windows default'
        Settings = @(, @('reg', $kernel, 'InterruptSteeringFlags', 2, $null)) }
    memcompression = @{ Reboot = $true; A = 'compression off'; B = 'compression on'
        Settings = @(, @('mma', '', 'MemoryCompression', $false, $true)) }
}

# --- system access, kept in small functions so the tests can replace them ---
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Get-BootTime { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime }
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    $output = & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe $Arguments failed: $output" }
    $output
}
function Get-Setting($s) {
    switch ($s[0]) {
        'reg' { (Get-ItemProperty -LiteralPath $s[1] -ErrorAction SilentlyContinue).($s[2]) }
        'bcd' {
            $line = Invoke-Native bcdedit @('/enum', '{current}') | Where-Object { $_ -match "^$($s[2])\s+(\S+)" }
            if ($line) { ($line -split '\s+')[1] }
        }
        'plan' { if ((Invoke-Native powercfg @('/getactivescheme')) -join ' ' -match '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}') { $Matches[0] } }
        'mma' { (Get-MMAgent).MemoryCompression }
    }
}
function Set-Setting($s, $value) {
    switch ($s[0]) {
        'reg' {
            if ($null -eq $value) {
                if ($null -ne (Get-Setting $s)) { Remove-ItemProperty -LiteralPath $s[1] -Name $s[2] }
            } else {
                if (-not (Test-Path -LiteralPath $s[1])) { New-Item -Path $s[1] -Force | Out-Null }
                Set-ItemProperty -LiteralPath $s[1] -Name $s[2] -Value ([int]$value) -Type DWord
            }
        }
        'bcd' {
            if ($null -ne $value) { Invoke-Native bcdedit @('/set', '{current}', $s[2], $value) | Out-Null }
            elseif ($null -ne (Get-Setting $s)) { Invoke-Native bcdedit @('/deletevalue', '{current}', $s[2]) | Out-Null }
        }
        'plan' { Invoke-Native powercfg @('/setactive', $value) | Out-Null }
        'mma' { if ($value) { Enable-MMAgent -MemoryCompression } else { Disable-MMAgent -MemoryCompression } }
    }
}

# --- state file: original values, so Restore can undo everything ---
$stateFile = Join-Path $DataDir 'state.json'
function Read-State {
    if (Test-Path -LiteralPath $stateFile) { Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json }
    else { [pscustomobject]@{ Original = @(); Current = $null } }
}
function Save-State($data) {
    New-Item -ItemType Directory -Path $DataDir -Force | Out-Null
    ConvertTo-Json -InputObject $data -Depth 5 | Set-Content -LiteralPath $stateFile -Encoding UTF8
}
function Get-ActiveState($t) {
    foreach ($side in 'A', 'B') {
        $index = if ($side -eq 'A') { 3 } else { 4 }
        $wrong = @($t.Settings | Where-Object { "$(Get-Setting $_)" -ne "$($_[$index])" })
        if ($wrong.Count -eq 0) { return $side }
    }
}
function Set-TweakState([string]$Name, [string]$Side) {
    $t = $Tweaks[$Name]
    $data = Read-State
    if ($data.Current -and $data.Current.Tweak -ne $Name) {
        throw "'$($data.Current.Tweak)' is still being tested. Run Restore first, so only one tweak changes at a time."
    }
    # Save the originals before the first change, and never overwrite them.
    if (-not $data.Current) {
        $data.Original = @(foreach ($s in $t.Settings) {
            $value = Get-Setting $s
            # "No output" is saved to JSON as {} instead of null, which Restore could not undo.
            if ($null -eq $value) { $value = $null }
            [pscustomobject]@{ Kind = $s[0]; Path = $s[1]; Name = $s[2]; Value = $value }
        })
    }
    $changed = (Get-ActiveState $t) -ne $Side
    # A second Set without a restart in between must not hide that one is still due.
    $since = if ($changed -or -not $data.Current) { (Get-Date).ToString('o') } else { $data.Current.Since }
    $data.Current = [pscustomobject]@{ Tweak = $Name; Side = $Side; Since = $since; Changed = $changed -or ($data.Current -and $data.Current.Changed) }
    Save-State $data
    $index = if ($Side -eq 'A') { 3 } else { 4 }
    foreach ($s in $t.Settings) { Set-Setting $s $s[$index] }
    if ((Get-ActiveState $t) -ne $Side) { throw "$Name did not switch to $Side." }
}
function Test-RestartDue($t, $current) {
    $t.Reboot -and $current.Changed -and (Get-BootTime) -lt [datetime]$current.Since
}
function Restore-Original {
    $data = Read-State
    if (-not $data.Current) { return 'Nothing to restore.' }
    foreach ($o in $data.Original) { Set-Setting @($o.Kind, $o.Path, $o.Name) $o.Value }
    $name = $data.Current.Tweak
    $data.Original = @(); $data.Current = $null
    Save-State $data
    "Restored the original value of '$name'." + $(if ($Tweaks[$name].Reboot) { ' Restart the PC to finish.' })
}

# --- measurements ---
function Get-Median([double[]]$Values) {
    $v = @($Values | Sort-Object); $n = $v.Count
    if ($n % 2) { $v[($n - 1) / 2] } else { ($v[$n / 2 - 1] + $v[$n / 2]) / 2 }
}
function Read-Run([string]$Path) {
    $rows = @(Import-Csv -LiteralPath $Path)
    if ($rows.Count -eq 0) { throw "$Path has no frames." }
    # Overlays have their own swap chain; the game's is the one with the most frames.
    $rows = @(($rows | Group-Object SwapChainAddress | Sort-Object Count -Descending)[0].Group)
    $columns = $rows[0].PSObject.Properties.Name
    $read = {
        param($names)
        $column = $names | Where-Object { $columns -contains $_ } | Select-Object -First 1
        if (-not $column) { return }
        foreach ($r in $rows) {
            $x = 0.0
            if ([double]::TryParse($r.$column, 'Float', [Globalization.CultureInfo]::InvariantCulture, [ref]$x) -and $x -gt 0) { $x }
        }
    }
    $frames = @(& $read @('MsBetweenPresents', 'FrameTime'))
    if ($frames.Count -lt 300) { throw "$Path has only $($frames.Count) frames. Check the process name and that the game was running." }
    $worst = @($frames | Sort-Object -Descending | Select-Object -First ([math]::Ceiling($frames.Count / 100)))
    $display = @(& $read @('DisplayLatency', 'MsUntilDisplayed'))
    $inputLag = @(& $read @('MsAllInputToPhotonLatency', 'MsClickToPhotonLatency', 'ClickToPhotonLatency'))
    [pscustomobject]@{
        Fps         = 1000 / ($frames | Measure-Object -Average).Average
        Low1        = 1000 / ($worst | Measure-Object -Average).Average
        Display     = if ($display.Count) { Get-Median $display } else { $null }
        Input       = if ($inputLag.Count -ge 30) { Get-Median $inputLag } else { $null }
        PresentMode = ($rows | Group-Object PresentMode | Sort-Object Count -Descending)[0].Name
    }
}
# Two-sided permutation test: how often would shuffled A/B labels differ at least this much?
function Get-PValue([double[]]$A, [double[]]$B) {
    $all = @($A) + @($B); $n = $all.Count; $k = $A.Count
    $sum = ($all | Measure-Object -Sum).Sum
    $gap = { param($s) [math]::Abs($s / $k - ($sum - $s) / ($n - $k)) }
    $seen = & $gap (($A | Measure-Object -Sum).Sum)
    $hits = 0; $total = 0
    if ($n -le 12) {
        for ($mask = 0; $mask -lt (1 -shl $n); $mask++) {
            $count = 0; $s = 0.0
            for ($i = 0; $i -lt $n; $i++) { if ($mask -band (1 -shl $i)) { $count++; $s += $all[$i] } }
            if ($count -ne $k) { continue }
            $total++; if ((& $gap $s) -ge $seen - 1e-9) { $hits++ }
        }
    } else {
        $random = New-Object Random 1
        $hits = 1; $total = 4001
        for ($j = 0; $j -lt 4000; $j++) {
            $pool = $all.Clone(); $s = 0.0
            for ($i = 0; $i -lt $k; $i++) { $r = $random.Next($i, $n); $x = $pool[$r]; $pool[$r] = $pool[$i]; $pool[$i] = $x; $s += $x }
            if ((& $gap $s) -ge $seen - 1e-9) { $hits++ }
        }
    }
    $hits / $total
}
function Compare-Runs($A, $B) {
    $metrics = @(@('Fps', 'Average FPS', $true), @('Low1', '1% low FPS', $true), @('Display', 'Display latency (ms)', $false), @('Input', 'Input latency (ms)', $false))
    foreach ($m in $metrics) {
        $x = @($A | ForEach-Object { $_.($m[0]) } | Where-Object { $null -ne $_ })
        $y = @($B | ForEach-Object { $_.($m[0]) } | Where-Object { $null -ne $_ })
        if ($x.Count -lt 4 -or $y.Count -lt 4) {
            [pscustomobject]@{ Metric = $m[1]; A = $null; B = $null; 'A vs B %' = $null; p = $null; Verdict = "not enough data ($($x.Count) A, $($y.Count) B runs; need 4 each)" }
            continue
        }
        $meanA = ($x | Measure-Object -Average).Average; $meanB = ($y | Measure-Object -Average).Average
        $percent = 100 * ($meanA - $meanB) / $meanB
        $p = Get-PValue $x $y
        $verdict = if ($p -ge 0.05) { 'no difference shown' }
        elseif ([math]::Abs($percent) -lt 1) { 'under 1%, too small to matter' }
        elseif (($percent -gt 0) -eq $m[2]) { 'A is better' } else { 'B is better' }
        [pscustomobject]@{ Metric = $m[1]; A = [math]::Round($meanA, 2); B = [math]::Round($meanB, 2); 'A vs B %' = [math]::Round($percent, 1); p = [math]::Round($p, 3); Verdict = $verdict }
    }
}
function Get-PresentMonPath {
    $path = if ($PresentMon) { $PresentMon } else { Get-ChildItem -Path $PSScriptRoot -Filter 'PresentMon-*.exe' | Sort-Object Name | Select-Object -Last 1 -ExpandProperty FullName }
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { throw 'PresentMon not found. Put PresentMon-<version>-x64.exe next to this script, or pass -PresentMon <path>.' }
    $path
}

if ($MyInvocation.InvocationName -eq '.') { return }   # dot-sourced by the tests

# --- commands ---
if ($Action -eq 'List') {
    $Tweaks.GetEnumerator() | ForEach-Object { [pscustomobject]@{ Tweak = $_.Key; 'A (SynergyOS)' = $_.Value.A; B = $_.Value.B; Restart = $_.Value.Reboot } } | Format-Table -AutoSize
    return
}
if ($Action -ne 'Restore' -and -not $Tweaks.Contains($Tweak)) { throw "Pass -Tweak with one of: $($Tweaks.Keys -join ', ')" }
if ($Action -ne 'Compare' -and -not (Test-Admin)) { throw 'Run this from an administrator PowerShell window.' }

switch ($Action) {
    'Set' {
        if (-not $State) { throw 'Pass -State A or -State B.' }
        Set-TweakState $Tweak $State
        $t = $Tweaks[$Tweak]
        Write-Host "$Tweak is now $State ($($t.$State))."
        if (Test-RestartDue $t (Read-State).Current) { Write-Host 'Restart the PC, wait 2 minutes, then run Capture.' -ForegroundColor Yellow }
        else { Write-Host 'Restart the game, then run Capture.' }
    }
    'Restore' { Restore-Original }
    'Capture' {
        if (-not $Process) { throw 'Pass -Process with the game, for example -Process cs2.exe' }
        $exe = Get-PresentMonPath
        $t = $Tweaks[$Tweak]; $current = (Read-State).Current
        if (-not $current -or $current.Tweak -ne $Tweak) { throw "Run Set -Tweak $Tweak -State A (or B) first." }
        if ((Get-ActiveState $t) -ne $current.Side) { throw "$Tweak is no longer in state $($current.Side). Run Set again." }
        if (Test-RestartDue $t $current) { throw 'Restart the PC first: this tweak only applies after a restart.' }
        $folder = Join-Path $DataDir $Tweak
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        for ($i = 1; $i -le $Runs; $i++) {
            Read-Host "Run $i of $Runs, state $($current.Side). Go to the start of your test scene, press Enter here, then switch to the game (recording starts after $Delay s)" | Out-Null
            $file = Join-Path $folder ('{0}_{1}.csv' -f $current.Side, (Get-Date -Format 'yyyyMMdd-HHmmss'))
            Invoke-Native $exe @('--process_name', $Process, '--output_file', $file, '--delay', $Delay, '--timed', $Seconds, '--terminate_after_timed', '--stop_existing_session', '--no_console_stats') | Out-Null
            [Console]::Beep(880, 300)
            try { $r = Read-Run $file } catch {
                if (Test-Path -LiteralPath $file) { Rename-Item -LiteralPath $file -NewName ((Split-Path $file -Leaf) + '.bad') }
                throw
            }
            Write-Host ('  {0:N1} FPS, 1% low {1:N1}' -f $r.Fps, $r.Low1)
        }
    }
    'Compare' {
        $folder = Join-Path $DataDir $Tweak
        $load = { param($side) @(Get-ChildItem -Path $folder -Filter "${side}_*.csv" -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { Read-Run $_.FullName }) }
        $a = @(& $load 'A'); $b = @(& $load 'B')
        $t = $Tweaks[$Tweak]
        Write-Host "$Tweak   A = $($t.A) ($($a.Count) runs)   B = $($t.B) ($($b.Count) runs)"
        Compare-Runs $a $b | Format-Table -AutoSize
        $modes = @(@($a) + @($b) | ForEach-Object { $_.PresentMode } | Select-Object -Unique)
        if ($modes.Count -gt 1) { Write-Warning "Runs used different present modes ($($modes -join ', ')). Use the same window mode for every run and measure again." }
    }
}

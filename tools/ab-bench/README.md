# A/B benchmark for SynergyOS tweaks

Shows whether one tweak changes FPS, 1% lows or latency in a real game, or whether the difference is just noise. It changes one tweak at a time and can put the original value back.

This is a developer tool. It is not part of the playbook or the release.

## You need

- Windows 10 or 11 and an administrator PowerShell window
- `PresentMon-<version>-x64.exe` from [PresentMon releases](https://github.com/GameTechDev/PresentMon/releases), placed in this folder
- A game with a built-in benchmark, or a scene you can repeat exactly. Avoid online matches: they are never the same twice.

`dynamictick` changes the boot configuration. If BitLocker is on, have your recovery key ready.

## Before you measure

- Turn off V-Sync and any FPS cap, and keep the same graphics settings and window mode.
- For CPU and latency tweaks, lower the resolution so the graphics card is not the limit.
- Close other apps, plug in laptops, and let the game warm up for a few minutes.

## Steps

See the tweaks you can test:

```powershell
.\ab-bench.ps1 List
```

Then measure in the order **A, B, B, A**, two runs each time, so slow changes such as heat affect both sides equally. For each one:

```powershell
.\ab-bench.ps1 Set -Tweak priority -State A
```

Restart the PC if it asks you to, start the game, then:

```powershell
.\ab-bench.ps1 Capture -Tweak priority -Process game.exe
```

After all four rounds:

```powershell
.\ab-bench.ps1 Compare -Tweak priority
```

```powershell
.\ab-bench.ps1 Restore
```

Always run `Restore` before testing another tweak. The original values are kept in `results\state.json`, so don't delete that folder until you have restored.

## Reading the result

| Verdict | Meaning |
| --- | --- |
| A is better / B is better | At least 1% apart, and unlikely to be chance (p below 0.05) |
| under 1%, too small to matter | A real but tiny difference |
| no difference shown | Within the normal variation between runs. It does not prove the two are equal. |
| not enough data | Fewer than 4 runs on one side |

- **1% low FPS** is the average of the slowest 1% of frames. It shows stutter better than average FPS.
- **Display latency** is the time from the start of a frame until it is on screen.
- **Input latency** needs mouse or keyboard input during the run, so a hands-off benchmark won't show it. It does not include the delay inside your mouse or monitor.

One game on one PC is not proof for everyone. Repeat a win on another PC before changing the playbook.

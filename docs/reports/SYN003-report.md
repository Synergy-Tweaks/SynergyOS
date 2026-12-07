# SYN-003 step 1 — 1.8.0 audit (read at `78b67c6`, no files changed)

Range: `1.7..upstream/main` = **77 commits, 84 files**.
Scope files were read from a throwaway worktree at `upstream/main` (`C:\Users\wintuner\AppData\Local\Temp\opencode\audit-18`); the working branch was not touched.

## Parse checks

| type | files | failures |
|---|---|---|
| `Configuration/**/*.yml` (repo `!tag` syntax) | 10 | 0 |
| `Executables/**/*.ps1` (`[Parser]::ParseFile`) | 13 | 0 |
| `Executables/**/*.bat`, `*.cmd` | 28 | no parser available — diff review only |

## Commits that touch network / Defender / services / mitigations / MMCSS

| sha | subject | sensitive files |
|---|---|---|
| 78b67c6 | Update settings.yml | settings.yml |
| ee65bb5 | mmcss nic | settings.yml, final.bat, mmcss.ps1 |
| eded40d | Merge #23 | components.yml, settings.yml, services.yml |
| 7d89d79 | Drop the task header fields AME ignores | components.yml, privacy.yml, settings.yml, repair.yml, services.yml |
| 1193781 | Also clear the values older builds wrote | final.bat |
| 7506d41 | Stop disabling text input and background apps | final.bat |
| 9f80d2b | Fixed Copilot application not being removed… | services.yml |
| df46be1 | Fixed Copilot application being installed… | components.yml |
| e3f6e23 | Disable the Game DVR service by its template name | services.yml |
| f86af34 | typo | services.yml |
| 5eb5ad2 | Entry to enable MSI Mode for PCI devices | settings.yml |
| 3a561c3 | Merge #26 | final.bat, network.bat |
| 774d45e | changed nolazymode value to 0… | final.bat |
| d77042f | Kept Sysmain enabled and removed from services.yml | services.yml |
| 5225fea | Merge #27 | final.bat |
| e464ce9 | Merge #28 | edge.bat |
| 3f46963 | Repair installs that were made with an older playbook | repair.yml, repair.ps1 |
| 8b33dc3 | Keep the WebView2 runtime when removing Edge | components.yml, edge.bat |
| 5a3871d | Fix startmen.cmd syntax error and final.bat exit code | final.bat |
| 019af45 | Remove placebo network tweaks… | final.bat, network.bat |
| 309f9da | fix(scripts): correct encoding and per-user AppX removal | edge.bat |
| 0bcf2d1 | fix(playbook): correct action definitions and service names | components.yml, settings.yml, services.yml |
| 0c75654 | fix(batch): correct broken registry writes and command loops | final.bat, network.bat |
| e6b9047 | revamped network with nic specific settings | network.bat |
| 3fca429 | removed disable device power savings script | settings.yml |
| c1afac8 | Added Disable Device Power Savings Script / OEM Firmware download block | settings.yml |
| 701ada3 | revamped post install folder | SOS bat/lnk set |
| 512412f | fixed up iso injectio a little bit | settings.yml, custom.yml, startmen.cmd, wallpaper scripts |
| 42c7022 | Merge #17 | settings.yml, final.bat |
| cb06c35 | added the option for disabling defender / fixed defender | settings.yml, DisableDefender.ps1, DisableDefenderServices.bat, NoDefender.cab |
| 2c2e0c9 | added mouse regs | settings.yml |
| 6eb59af | added a command to remove ms edge from startup | final.bat |
| 2844e8b | fix(mitigations): leave VBS to vbs.bat… | mitigations.bat |
| 5a606db | fix(final, network): remove data-loss and network-breaking tweaks | final.bat, network.bat |
| 0770c35 | same message (duplicate of 5a606db) | final.bat, network.bat |
| e415e61 | fix(settings): widgets via policy, memory compression before SysMain off | settings.yml |
| c62eed1 | same message (duplicate of e415e61) | settings.yml |
| 9fb14f1 | fix(defender): keep Windows Security UI unless Defender is disabled | settings.yml |
| b1a0e58 | same message (duplicate of 9fb14f1) | settings.yml |
| 2e6313e | fix(mitigations): write DWORD values as REG_DWORD, add missing vbs.bat | mitigations.bat, vbs.bat |
| 0f1a24e | same message (duplicate of 2e6313e) | mitigations.bat, vbs.bat |

Note: pairs marked "duplicate" are the PR-17 commits and their cherry-picks; their file stat is identical, but the content was not compared line by line.

## Mismatches: message vs diff

1. **`9f80d2b`** — message: "Fixed Copilot application not being removed despite APPX packages removed". Diff: changes `BcastDVRUserService_389fd` → `BcastDVRUserService` in `services.yml`. Wrong message, unrelated change.
2. **`df46be1`** — message: "Fixed Copilot application being installed despite APPX packages being removed". Diff adds a `!powerShell` that finds an Uninstall entry with `DisplayName -eq 'Copilot'` and runs its `UninstallString`. On stock 25H2 Copilot runs as `copilotapp.exe` / `copilotapphost.exe` with no such Uninstall entry (bry's scan: 9 processes running, no appx entry, `ms-copilot` protocol registered), so this is likely a no-op.
3. **`5eb5ad2`** — message: "Entry to enable MSI Mode for PCI devices". Diff also replaces `Set-Service SysMain -StartupType Manual; Start-Service SysMain -EA 0; Disable-MMAgent -MemoryCompression` with `Disable-MMAgent -MemoryCompression`. So SysMain's startup type is no longer set to Manual and it is no longer started. Undisclosed behavioural change.

   Tested on the VM (26200): with SysMain stopped but enabled, `Disable-MMAgent -MemoryCompression` succeeds. With `StartupType Disabled`, it fails: "The service cannot be started, either because it is disabled or because it has no enabled devices associated with it."

   This is a real upgrade-path risk, not just a cleanup. Tags `1.6` and `1.7` disable SysMain themselves: `1.6:Configuration/Tasks/services.yml:51` and `1.7:Configuration/Tasks/services.yml:46` both carry `- !service: {name: 'sysmain', operation: change, startup: 4, iso: true}`, and `1.6:Executables/final.bat:83-84` / `1.7:Executables/final.bat:86-87` run `sc stop sysmain` + `sc config sysmain start=disabled`. `d77042f` ("Kept Sysmain enabled and removed from services.yml") later removed the line, and `final.bat` on `main` no longer touches SysMain. But `repair.ps1` does not restore it and `UpgradableFrom` is `any`, so a machine that applied 1.6 or 1.7 and then applies 1.8.0 arrives with SysMain Disabled; `5eb5ad2` removed the `Set-Service SysMain -StartupType Manual; Start-Service` line that used to cover exactly that case, so `Disable-MMAgent` fails there. A fresh install is not affected: the stock startup type on Windows 11 is Automatic (Microsoft's IoT service table lists SysMain as Automatic, "Don't disable"). Related: the comment at `Configuration/Tasks/registry/settings.yml:135` still says "services.yml disables SysMain afterwards", which is no longer true.
4. **`e431e21`** — merge commit (merge of `main` into bry's branch) carrying the feature message "Added entry to enable MSI Mode for PCI devices". No content of its own.
5. **`78b67c6`** — "Update settings.yml" removes `HKLM\SOFTWARE\Policies\Microsoft\Dsh\AllowNewsAndInterests`. Reason not in the message; two machines hit Access denied on that value (SYN-002).
6. **`ee65bb5`** — "mmcss nic" adds the 374-line `Executables/mmcss.ps1` and rewires `settings.yml` + `final.bat`. Scope is not recoverable from the message (PR #32 closed; topic moves here).
7. **`512412f`** — "fixed up iso injectio a little bit" touches 7 files, +158/−45: `.DEFAULT` hive writes, `oobe:` flags on the xcopy steps, RunOnce wallpaper, `LayoutModification.json`, new `wallpaper.ps1`, and a rewritten `startmen.cmd`. Understated message.

Checked and **not** mismatches: `774d45e` (84 changed lines in `visuals.bat` are whitespace/EOL only; `--ignore-all-space` leaves just the `NoLazyMode` line), `3fca429`, `1193781`, `0c75654`, `7506d41`, `e3f6e23`.

## Not covered

- 28 `.bat`/`.cmd` have no parser; only the diffs above were read.
- No runtime/apply test in this pass; nothing was run.
- Copilot removal is judged from bry's stock-25H2 scan, not from a build where `df46be1` has run.

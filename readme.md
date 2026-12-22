<div align="center">

<img src="assets/readme/banner.webp" alt="SynergyOS" width="100%">

**A Windows 10 and 11 playbook for gaming.**<br>
Less running in the background, less tracking, and the risky options are left to you.

[![Release](https://img.shields.io/github/v/release/Synergy-Tweaks/SynergyOS?style=flat-square&label=release&color=1A91FF)](https://github.com/Synergy-Tweaks/SynergyOS/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Synergy-Tweaks/SynergyOS/total?style=flat-square&label=downloads&color=1A91FF)](https://github.com/Synergy-Tweaks/SynergyOS/releases)
[![Discord](https://img.shields.io/discord/1395215998646489211?style=flat-square&logo=discord&logoColor=white&label=discord&color=1A91FF)](https://discord.gg/rpKVgutq6F)
![Windows 10 and 11](https://img.shields.io/badge/Windows-10%20%26%2011-1A91FF?style=flat-square)

[**Download**](https://github.com/Synergy-Tweaks/SynergyOS/releases/latest) · [Installation guide](docs/Installation%20Guide.md) · [What changes](#what-it-changes) · [Security options](#security-options) · [Discord](https://discord.gg/rpKVgutq6F)

</div>

SynergyOS is applied to a fresh Windows installation with [AME Wizard](https://amelabs.net). It is made by [Kwanteks](https://github.com/kwanteks) and [Bry1k](https://github.com/bry1k).

## What it changes

<table>
<tr>
<td width="50%" valign="top"><img src="assets/readme/services.svg" width="100%" alt="Names of Windows background services that SynergyOS disables, such as DiagTrack, WerSvc and MapsBroker"><br><b>Fewer background services</b><br>Disables services most gaming PCs don't use, along with preinstalled apps, OneDrive and Copilot.</td>
<td width="50%" valign="top"><img src="assets/readme/mouse.svg" width="100%" alt="Illustration: with pointer acceleration the cursor speeds up as a curve; with SynergyOS it is a straight line"><br><b>Tuned for games</b><br>Turns off mouse acceleration, applies the SynergyOS power plan, and stops the Xbox button opening Game Bar.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src="assets/readme/privacy.svg" width="100%" alt="Diagnostic data, advertising ID, Recall and Click to Do, web results in Start search and location, all switched off"><br><b>Less tracking</b><br>Turns off telemetry, ads, Recall, and web results in Start search.</td>
<td width="50%" valign="top"><img src="assets/readme/desktop.svg" width="100%" alt="Right-click menu of a taskbar app with an End task entry"><br><b>A handier desktop</b><br>Adds End task to the taskbar, brings back the classic right-click menu, and shows file extensions.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src="assets/readme/choices.svg" width="100%" alt="Setup options for Defender, exploit mitigations and VBS, all unticked, with UAC kept on"><br><b>You decide on security</b><br>Defender, exploit mitigations, VBS and UAC stay on unless you choose otherwise.</td>
<td width="50%" valign="top"><img src="assets/readme/sos.svg" width="100%" alt="The SOS folder with Print, Wi-Fi, Xbox, UAC and VBS folders and a script to enable printing"><br><b>Switches for later</b><br>The SOS shortcut on your desktop has scripts to turn printing, Wi-Fi, Xbox services and more on or off.</td>
</tr>
</table>

## Install

You need a fresh Windows 10 or 11 installation (22H2 through 26H2, LTSC supported), an internet connection, a password on your Windows account, and no third-party antivirus. Keep laptops plugged in.

1. Download [AME Wizard](https://amelabs.net) and [`SynergyOS.apbx`](https://github.com/Synergy-Tweaks/SynergyOS/releases/latest).
2. Open AME Wizard and load `SynergyOS.apbx`.
3. Follow the prompts and pick your options.

The [installation guide](docs/Installation%20Guide.md) shows every step with screenshots.

> [!IMPORTANT]
> Only download `SynergyOS.apbx` from this repo or our official Discord. We are not responsible for modified or repackaged copies distributed elsewhere.

## Before you install

These apply to everyone, whichever options you pick.

| What | After installing |
| --- | --- |
| Windows Update | Paused until 2038, including security updates. You can resume it in Settings. After updating, reopen AME Wizard and click `Run Again`. |
| Printing | Off. Turn it on from the SOS shortcut: `2. Main Configuration` → `Print` → `Enable Print`. |
| Built-in apps | Many are removed, including Photos, Camera, Calculator, Sticky Notes and Outlook. |
| OneDrive | Removed. Save your files elsewhere first. |
| Windows Hello | Fingerprint and face sign-in are turned off. |
| Location and hibernation | Turned off. |
| Sharing files from this PC | Turned off. |

Microsoft Edge is also removed unless you untick **Remove Edge**.

## Security options

These trade Windows security for compatibility or performance. **None is applied unless you choose it.**

| Option | What it does | Why you might not want it |
| --- | --- | --- |
| Disable Defender | Installs a NoDefender CBS package and disables Defender services | Permanent; you are left with no built-in antivirus |
| Disable Exploit Mitigations | Forces DEP, ASLR, SEHOP and CFG off machine-wide | Applies to every process, not just games; most anti-cheats refuse to run |
| Disable User Account Control | `EnableLUA=0`, no elevation prompts | Everything you launch runs fully elevated, and UWP/Store apps stop working |
| Disable VBS / HVCI / Credential Guard | Turns off virtualisation-based security and LSA Protection | LSA Protection stops credential-dumping tools reading `lsass` |

## Contributing

Pick up a bug or feature from [Issues](https://github.com/Synergy-Tweaks/SynergyOS/issues), or see what's in progress on the [project board](https://github.com/orgs/Synergy-Tweaks/projects). Every contribution helps.

> [!TIP]
> Comment on an issue before you start so we can assign it to you. Read the [AME documentation](https://docs.amelabs.net) and the [repository structure](docs/STRUCTURE.md) before changing the playbook.

<a href="https://github.com/Synergy-Tweaks/SynergyOS/graphs/contributors"><img src="https://contrib.rocks/image?repo=Synergy-Tweaks/SynergyOS&columns=18" alt="Avatars of all contributors"></a>

## Credits and contact

- **Lead developers:** Kwanteks, Bry1k and ~~Chr~~ (no longer working on this project)
- **Framework:** [AME Wizard](https://amelabs.net) by Ameliorated
- **Community:** [Discord](https://dsc.gg/kwanteks) · [YouTube](https://youtube.com/@kwanteks) · [Discussions](https://github.com/Synergy-Tweaks/SynergyOS/discussions)
- **Business email:** khanwbizz@gmail.com

<details>
<summary>Star history</summary>
<br>
<a href="https://www.star-history.com/?repos=kwanteks%2Fsynergyos&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=kwanteks/synergyos&type=date&theme=dark&legend=top-left" />
   <img alt="Star history chart" src="https://api.star-history.com/chart?repos=kwanteks/synergyos&type=date&legend=top-left" />
 </picture>
</a>
</details>

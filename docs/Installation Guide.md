# SynergyOS Installation Guide

[Releases](https://github.com/synergy-tweaks/synergyos/releases) · [SynToolkit](https://github.com/synergy-tweaks/syntoolkit) · [Video guide](https://youtu.be/Gat-aVYo8uY) · [Discord](https://dsc.gg/kwanteks)

> [!WARNING]
> SynergyOS is already tweaked. Don't run other tweakers, optimizers or external Playbooks on top of it. [SynToolkit](https://github.com/synergy-tweaks/syntoolkit) is the exception.

## Before you start

- A fresh installation of Windows 10 or 11 ([video guide](https://youtu.be/Gat-aVYo8uY))
- [AME Wizard](https://download.ameliorated.io/AME%20Beta.zip)
- The [latest SynergyOS release](https://github.com/synergy-tweaks/synergyos/releases)

## 1. Load the Playbook

1. Run **AME Wizard** as Administrator.
2. Drag `SynergyOS.apbx` into the window. If that doesn't work, click **Use Existing** and select the file.

<img width="684" height="480" alt="Loading SynergyOS.apbx in AME Wizard" src="https://github.com/user-attachments/assets/42567c5a-e9e3-43b1-bf4f-93e982c3468b" />

## 2. Turn off Windows Security

Click **Run Action**, then **Open Windows Security**, and turn off these four settings:

- Real-time protection
- Cloud-delivered protection
- Automatic sample submission
- Tamper protection

This is only for the installation. You turn them back on in [step 7](#7-turn-windows-security-back-on).

<details>
<summary>Screenshots</summary>
<br>

<img width="846" height="577" alt="Disable Security screen in AME Wizard" src="https://github.com/user-attachments/assets/5bbae8b2-ae97-460e-b81b-215d87f85412" />
<img width="653" height="1350" alt="Windows Security protection toggles" src="https://github.com/user-attachments/assets/a65b3829-e212-4c2d-8d8d-b6521813a889" />
<img width="849" height="579" alt="AME Wizard after security is disabled" src="https://github.com/user-attachments/assets/3a33423d-285a-41ac-aee4-4e67313afdfb" />

</details>

## 3. Check compatibility

Click **Next** so AME Wizard can check that your Windows version is compatible, then click **Next** again to accept the license agreements.

<details>
<summary>Screenshots</summary>
<br>

<img width="689" height="477" alt="Windows version check" src="https://github.com/user-attachments/assets/0f99a18e-3bb5-4a85-9b86-2c540f5d6329" />
<img width="689" height="481" alt="License agreement" src="https://github.com/user-attachments/assets/2fde25db-a204-4bb0-8406-824b26e6cc59" />
<img width="687" height="477" alt="License agreement, continued" src="https://github.com/user-attachments/assets/c33dc5c9-c234-49ab-a957-b29bc4abca15" />

</details>

## 4. Choose a browser

Click **Select Features** and pick one:

| Option | Notes |
| --- | --- |
| Brave | Default |
| Firefox | |
| Google Chrome | Not recommended for privacy reasons |
| None | If you already have a browser installed |

<img width="690" height="475" alt="Select Features screen" src="https://github.com/user-attachments/assets/4b2b77b5-dfbc-46ab-afcd-da2be7be020c" />
<img width="694" height="480" alt="Browser selection" src="https://github.com/user-attachments/assets/07e88bcf-4b65-4f82-b6d4-9a65cae2aff4" />

## 5. Choose your Preferences

### General

| Option | Notes |
| --- | --- |
| Install SynToolkit | App for managing your system after installation |
| Remove Edge | Selected by default. Irreversible, but Edge can be reinstalled later |
| Disable Xbox Services | Reversible with SynToolkit or the Post Installation folder |
| Disable VBS / HVCI | Reduces security. Reversible |

### Optional security trade-offs

Leave these unchecked unless you accept the risks. Read [Security Options](https://github.com/Synergy-Tweaks/SynergyOS#security-options) first.

| Option | Notes |
| --- | --- |
| Disable Defender | Reduces security. **Irreversible** |
| Disable Exploit Mitigations | Reduces security. Reversible. Some anti-cheat games require mitigations |

### User Account Control

- **Enable UAC** (recommended)
- **Disable UAC** removes all elevation prompts. Reduces security. Reversible. Only choose this if you fully understand the risk.

## 6. Install

Click **OK** to confirm your choices, then **Next** to start.

<img width="688" height="479" alt="General tweak options" src="https://github.com/user-attachments/assets/1b81cd8a-6abb-44b6-833a-90a6ea671646" />
<img width="691" height="475" alt="Security options" src="https://github.com/user-attachments/assets/0aacc19d-6919-4c79-9f25-c44b167e589d" />
<img width="689" height="475" alt="User Account Control options" src="https://github.com/user-attachments/assets/53bf3267-2f4a-4255-801d-19930fdf8d2e" />

## 7. Turn Windows Security back on

Skip this step if you selected **Disable Defender**.

SynergyOS does not turn the settings from step 2 back on for you. When the installation is finished and your PC has restarted:

1. Open **Windows Security** > **Virus & threat protection** > **Manage settings**.
2. Turn on **Real-time protection**, **Cloud-delivered protection** and **Tamper protection**. Windows may have turned some of them on already.
3. **Automatic sample submission** is your choice. It sends suspicious files to Microsoft.

---

Need help? [Join our Discord](https://dsc.gg/kwanteks).

# Repository structure

## Top level

| Path | Purpose |
| --- | --- |
| `Configuration/` | AME entry point and task files. `custom.yml` is loaded first; `Tasks/` contains the ordered task files. |
| `Executables/` | Scripts and payloads used by the playbook. AME runs commands from this directory (`exeDir: true`). |
| `Images/` | Icons used by `playbook.conf` feature pages and the release package. |
| `docs/` | Public documentation. |
| `assets/readme/` | Images used by `readme.md`, drawn by `build.py`. Run it again after changing options, services or SOS scripts. Not packaged into the release. |
| `playbook.conf` | AME manifest: version, supported builds, options, packages. |
| `playbook.png` | Playbook icon. Kept at the root because `playbook.conf` and the release workflow reference it. |
| `readme.md` | Public project overview. |

## Executables

| Path | Purpose |
| --- | --- |
| `Executables/*.ps1`, `*.bat`, `*.cmd`, `*.reg` | Scripts called from `Configuration/custom.yml` or `Configuration/Tasks/`. Keep the filename stable unless every caller is updated. |
| `Executables/SOS/` | Copied to `%SystemDrive%\SOS` and shown in the SOS menu. Folder names are user-facing. |
| `Executables/Windows/` | Copied to `%windir%` (wallpaper files, `StartMenuCache.ps1`, `WallpaperStartup.cmd`, MinSudo, NoDefender, SOS.pow). |
| `Executables/User Account Pictures/` | Copied to `%ProgramData%\Microsoft\User Account Pictures`. |
| `Executables/Assets/` | Static assets that are not referenced by the playbook. |
| `Executables/Tools/` | Manual utilities that are not called by the playbook. |

## Adding files

- A script that AME runs goes in `Executables/` and is referenced from `Configuration/custom.yml` or the relevant `Configuration/Tasks/*.yml` with `exeDir: true`.
- A manual utility goes in `Executables/Tools/`.
- A static asset that nothing references goes in `Executables/Assets/`.
- A powershell script is called in YAML that copies the profiles into Windows goes in `Executables/Windows/`, `Executables/SOS/`, or `Executables/User Account Pictures/`, and the matching copy step in `Configuration/custom.yml` must be updated.
- Internal reports, task notes, and local tool state are ignored by `.gitignore`; keep them out of commits.

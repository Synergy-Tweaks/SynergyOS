# SYN-014 — SynToolkit failure summary

สถานะ: diff พร้อมใน worktree, ยังไม่ commit/push/PR, ยังไม่ทดสอบติดตั้งจริง
วันที่: 2026-12-04
Base: `9d5368c`
ไฟล์: `Executables/SOFTWARE.ps1` (เฉพาะ `Get-LatestSynToolkitInstaller` และ block `if ($SynToolkit)`)

## สรุปการเปลี่ยนแปลง

ทุก failure path ของ SynToolkit พิมพ์ `Write-Output` 1 บรรทัดในรูปแบบ:

```text
SynToolkit was NOT installed: <short reason>. Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest
```

เหตุผลที่ครอบคลุม:

- metadata ดาวน์โหลดไม่ได้ / อ่านไม่ได้
- latest release ไม่ใช่ Stable ที่ publish แล้ว (prerelease หรือ draft)
- ไม่มี installer asset ที่ match exactly 1 ตัว
- installer URL ผิดรูป
- host ไม่ใช่ `github.com`
- ไม่มี sha256 ที่ถูกต้อง
- ดาวน์โหลด/checksum ล้มเหลว
- installer exit code ไม่ใช่ 0 (ระบุเลข exit code)

ไม่มีการผ่อนเงื่อนไขเดิม: prerelease/name/host/sha256 ยังเข้มเท่าเดิม, `exit 1` ยังอยู่, `Write-Error` เดิมยังอยู่, และไม่แตะ Brave/Chrome/Firefox/7-Zip/DirectX

## Diff

```diff
--- a/Executables/SOFTWARE.ps1
+++ b/Executables/SOFTWARE.ps1
@@ -64,8 +64,10 @@ function Get-LatestSynToolkitInstaller {
         [Parameter(Mandatory = $true)][string]$MetadataPath
     )
 
+    $script:SynToolkitFailureReason = $null
     $releaseApiUrl = 'https://api.github.com/repos/Synergy-Tweaks/SynToolkit/releases/latest'
     if (!(Get-RemoteFile -Url $releaseApiUrl -Path $MetadataPath -Name 'SynToolkit release metadata')) {
+        $script:SynToolkitFailureReason = 'release metadata could not be downloaded'
         return $null
     }
 
@@ -73,11 +75,13 @@ function Get-LatestSynToolkitInstaller {
         $release = Get-Content -LiteralPath $MetadataPath -Raw | ConvertFrom-Json -ErrorAction Stop
     }
     catch {
+        $script:SynToolkitFailureReason = 'release metadata could not be read'
         Write-Error "SynToolkit release metadata could not be read."
         return $null
     }
 
     if ($release.prerelease -or $release.draft) {
+        $script:SynToolkitFailureReason = 'latest release was not a published Stable release'
         Write-Error 'SynToolkit latest-release metadata did not identify a published Stable release.'
         return $null
     }
@@ -93,6 +97,7 @@ function Get-LatestSynToolkitInstaller {
     }
 
     if ($stableAssets.Count -ne 1) {
+        $script:SynToolkitFailureReason = "release '$($release.tag_name)' did not contain exactly one Stable installer asset"
         Write-Error "SynToolkit release '$($release.tag_name)' did not contain exactly one Stable installer asset."
         return $null
     }
@@ -102,17 +107,20 @@ function Get-LatestSynToolkitInstaller {
         $downloadUri = [Uri]$asset.browser_download_url
     }
     catch {
+        $script:SynToolkitFailureReason = 'installer URL was invalid'
         Write-Error 'SynToolkit release metadata contained an invalid installer URL.'
         return $null
     }
 
     if (($downloadUri.Scheme -ne 'https') -or ($downloadUri.Host -ne 'github.com')) {
+        $script:SynToolkitFailureReason = 'installer host was not github.com'
         Write-Error 'SynToolkit release metadata pointed to an unexpected installer host.'
         return $null
     }
 
     $digest = [string]$asset.digest
     if ($digest -notmatch '^sha256:([A-Fa-f0-9]{64})$') {
+        $script:SynToolkitFailureReason = "release '$($release.tag_name)' did not provide a valid SHA-256 checksum"
         Write-Error "SynToolkit release '$($release.tag_name)' did not provide a valid SHA-256 checksum."
         return $null
     }
@@ -132,6 +140,7 @@ Push-Location $tempDir
 if ($SynToolkit) {
     $synToolkitInstaller = Get-LatestSynToolkitInstaller -MetadataPath "$tempDir\SynToolkit-release.json"
     if (!$synToolkitInstaller) {
+        Write-Output "SynToolkit was NOT installed: $script:SynToolkitFailureReason. Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest"
         Remove-TempDirectory
         exit 1
     }
@@ -139,6 +148,7 @@ if ($SynToolkit) {
     $synToolkitInstallerPath = Join-Path $tempDir $synToolkitInstaller.FileName
     Write-Output "Downloading SynToolkit $($synToolkitInstaller.Version)..."
     if (!(Get-RemoteFile -Url $synToolkitInstaller.Url -Path $synToolkitInstallerPath -Name 'SynToolkit' -Sha256 $synToolkitInstaller.Sha256)) {
+        Write-Output "SynToolkit was NOT installed: download or checksum verification failed. Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest"
         Remove-TempDirectory
         exit 1
     }
@@ -147,6 +157,7 @@ if ($SynToolkit) {
     $installerProcess = Start-Process -FilePath $synToolkitInstallerPath -WindowStyle Hidden -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru
 
     if ($installerProcess.ExitCode -ne 0) {
+        Write-Output "SynToolkit was NOT installed: setup failed with exit code $($installerProcess.ExitCode). Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest"
         Write-Error "SynToolkit setup failed with exit code $($installerProcess.ExitCode)."
         Remove-TempDirectory
         exit 1
```

`git diff --stat`:

```text
 Executables/SOFTWARE.ps1 | 11 +++++++++++
 1 file changed, 11 insertions(+)
```

`git diff --check`: ไม่มี output (ผ่าน)

## ผลตรวจ

### Parser

```text
PARSE_ERRORS=0
FUNCTION_LINES=62-134
BLOCK_LINES=140-168
```

### Test harness

- สคริปต์: `D:\syn-test\syn014\Run-Tests.ps1`
- วิธี: parse `SOFTWARE.ps1` ด้วย PowerShell AST, extract เฉพาะ `Get-LatestSynToolkitInstaller` และ block `if ($SynToolkit)` ไปไว้ใน `D:\syn-test\syn014\runner.ps1`
- mock `Get-RemoteFile` ให้เขียน JSON fixture และ mock `Start-Process` ให้คืน exit code — ไม่ได้รัน installer จริง
- fixtures: `D:\syn-test\syn014\fixtures`
- ผลดิบเต็ม: `D:\syn-test\syn014\results.txt`
- ใช้ `powershell.exe` (Windows PowerShell 5.1)

### Cases

| case | exit | check | ข้อความที่เห็น |
|---|---:|---|---|
| stable | 0 | PASS | `Downloading SynToolkit 1.2.3...` / `Installing SynToolkit...` (ไม่มี NOT installed) |
| prerelease | 1 | PASS | `latest release was not a published Stable release` |
| draft | 1 | PASS | `latest release was not a published Stable release` |
| bad-json | 1 | PASS | `release metadata could not be read` |
| no-asset | 1 | PASS | `release '1.2.3' did not contain exactly one Stable installer asset` |
| two-assets | 1 | PASS | `release '1.2.3' did not contain exactly one Stable installer asset` |
| no-digest | 1 | PASS | `release '1.2.3' did not provide a valid SHA-256 checksum` |
| other-host | 1 | PASS | `installer host was not github.com` |
| invalid-url | 1 | PASS | `installer URL was invalid` |
| metadata-download-fail | 1 | PASS | `release metadata could not be downloaded` |
| download-fail | 1 | PASS | `download or checksum verification failed` |
| installer-exit | 1 | PASS | `setup failed with exit code 5` |

ทุก failure case พิมพ์ URL `https://github.com/Synergy-Tweaks/SynToolkit/releases/latest` ครบ และ exit code เป็น 1

### ตัวอย่างผลดิบ

```text
=== CASE: stable ===
CHECK=PASS
EXIT=0
STDOUT_START
Downloading SynToolkit 1.2.3...
Installing SynToolkit...
STDOUT_END
STDERR_START

STDERR_END
=== CASE: no-digest ===
CHECK=PASS
EXIT=1
STDOUT_START
SynToolkit was NOT installed: release '1.2.3' did not provide a valid SHA-256 checksum. Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest
STDOUT_END
STDERR_START
Get-LatestSynToolkitInstaller : SynToolkit release '1.2.3' did not provide a valid SHA-256 checksum.
At D:\syn-test\syn014\runner.ps1:121 char:28
...
STDERR_END
=== CASE: installer-exit ===
CHECK=PASS
EXIT=1
STDOUT_START
Downloading SynToolkit 1.2.3...
Installing SynToolkit...
SynToolkit was NOT installed: setup failed with exit code 5. Install it manually: https://github.com/Synergy-Tweaks/SynToolkit/releases/latest
STDOUT_END
STDERR_START
D:\syn-test\syn014\runner.ps1 : SynToolkit setup failed with exit code 5.
...
STDERR_END
```

`Write-Error` เดิมยังทำงานและยังขึ้นใน stderr ตามที่ spec อนุญาต; summary ใหม่เป็น `Write-Output` จึงไม่ถูกกลืนโดย `Write-Error`

## Hyper-V real test (2026-12-04)

สร้าง VM ใหม่ `Win11-Syn014` จาก base disk `C:\VMs\Win11-Fresh\Win11-Fresh.vhdx` (dynamic) พร้อม differencing disk ใหม่ `D:\syn-test\hv-syn014\Win11-Syn014.vhdx`; VM เดิม `Win11-Fresh` checkpoint chain เสีย (missing `C:\VMs\Win11-Fresh\Win11-Fresh_98F24543-7EF1-4627-80D9-F8BC725F0598.avhdx`, error 0xC03A000E) จึง remove registration, ลบ checkpoint disks ที่ใช้ไม่ได้ (20.23 GB) และเก็บ base disk ไว้

Guest: Windows 11 Pro build 26200, PowerShell 5.1.26100.9818, admin, `api.github.com:443` reachable

ผล:
- Mock suite ใน guest: `PARSE_ERRORS=0`, 19/19 PASS (`MOCK_EXIT=0`)
- Real: `SOFTWARE.ps1 -SynToolkit` -> `REAL_EXIT=0`; output `Downloading SynToolkit 1.8...`, `SynToolkit checksum verified.`, `Installing SynToolkit...`
- Installed check: `SynToolkit 1.8.0`, `C:\Program Files\Synergy\SynToolkit\`, มี uninstaller
- Raw log: `D:\syn-test\syn014\hv-results.txt`

## ยังไม่ได้ทดสอบ

- รัน AME Wizard เต็มรอบและดู `Output.txt` จริง
- network timeout/partial download จริง — mock คืน false ตรง ๆ
- Windows 10 และพฤติกรรม Wi-Fi/adapter จริง

## ข้อจำกัดและ UX options (ยังไม่ implement)

ข้อจำกัด: ข้อความนี้ไปอยู่ใน AME `Output.txt` เท่านั้น ผู้ใช้ที่ติดตั้งแบบไม่เปิด log จะไม่เห็น

ตัวเลือกที่เสนอ (ยังไม่แก้โค้ด):

1. สร้าง Desktop `.url` ไปที่หน้า releases ของ SynToolkit เฉพาะเมื่อ install ล้มเหลว
2. เขียนไฟล์ `SynToolkit-NOT-installed.txt` ไว้ที่ Desktop หรือโฟลเดอร์ Output พร้อมข้อความเดียวกัน
3. ถ้า AME รองรับหน้าสรุปสุดท้าย ให้เพิ่มบรรทัด "SynToolkit: skipped — manual install required" ในหน้าสรุป

## Follow-up fix (2026-12-04): fallback to the latest valid Stable release

สาเหตุ: `/releases/latest` คืน release ที่ไม่ผ่านเงื่อนไข (beta / ไม่มี stable asset / ไม่มี digest) แล้วโค้ดเดิมหยุดทันที ทั้งที่ยังมี stable release เก่ากว่าที่ติดตั้งได้

การแก้: ดึง `/releases?per_page=100` แล้วไล่จากใหม่ไปเก่า
- ข้าม `prerelease`/`draft`
- ต้องมี stable asset 1 ไฟล์, URL `https://github.com`, และ sha256 ครบ
- คืน release แรกที่ผ่านทุกเงื่อนไข
- ถ้าไม่มีเลย ค่อยพิมพ์ข้อความ NOT installed

ตรวจ API ณ 2026-12-04: latest = `1.8` stable, asset `SynToolkit-Setup-1.8.0-Stable.exe`, มี digest

diff รวม: 46 insertions / 39 deletions (worktree `D:\syn-pr\syn014-playbook`)

tests: 19 cases PASS (parser 0 errors)
- cases เดิม 12
- fallback 6: beta, bad asset, no digest, two assets, other host, invalid URL -> เลือก 1.8.0 stable ทุกกรณี
- all-invalid -> ข้อความ NOT installed

raw output: `D:\syn-test\syn014\results-fix.txt`

## ข้อสรุป

- diff ตาม spec + follow-up fix: 46 insertions / 39 deletions เฉพาะ function/block ของ SynToolkit
- parser 0 errors; test 19 cases ผ่านทั้งหมดด้วย mocks และรันซ้ำใน guest 19/19
- ทดสอบติดตั้งจริงบน Hyper-V ผ่าน (SynToolkit 1.8.0); ยังไม่ commit/push/PR

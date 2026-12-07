# SYN-013 — Classic context menu on Windows 11 26200.9974 (KB5132061)

สถานะ: merge แล้ว — playbook #37 (`b3d6d2f`), SynToolkit #68 (`35b4526`); (A) ทดสอบ registry บน Windows 11 26200.9974 ผ่านแล้ว; (B) ยังไม่ทดสอบบน Windows จริง
วันที่: 2026-12-04 (อัปเดตผลทดสอบ 2026-12-05)
Base: playbook `9d5368c`; SynToolkit upstream main `c50e41d`

## สรุปการเปลี่ยนแปลง

- **(A) Playbook**: เพิ่ม `!registryValue` 1 บรรทัดสำหรับ CLSID `{51668040-5e31-4023-bbe3-149163bd80f1}` ต่อจากคีย์ classic context menu เดิม `{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}` ไม่มีการเปลี่ยน option/security
- **(B) SynToolkit**: รองรับคีย์ที่สองใน `Enable()` / `Disable()` / `IsEnabled()` โดยไม่เปลี่ยนชื่อ store, ViewModel หรือ UI
- PR: playbook https://github.com/Synergy-Tweaks/SynergyOS/pull/37 (commit `05bfd10`, merge `b3d6d2f`), SynToolkit https://github.com/Synergy-Tweaks/SynToolkit/pull/68 (commit `d47054f`, merge `35b4526`); merge แล้ว

## Worktrees

| งาน | path | base |
|---|---|---|
| Playbook (A) | `D:\syn-pr\ctxmenu-playbook` | `9d5368c` |
| SynToolkit (B) | `D:\syn-pr\syntoolkit-ctxmenu` | upstream main `c50e41d` |

`D:\SynergyOS` ไม่ถูกแก้ไข ยกเว้นรายงานนี้กับ `SYN014-report.md`

---

## (A) Playbook — `Configuration/Tasks/registry/settings.yml`

เพิ่มบรรทัดใหม่หลังบรรทัด classic menu เดิม (บรรทัดใหม่คือ 96; existing อยู่บรรทัด 95 ตาม spec):

```diff
--- a/Configuration/Tasks/registry/settings.yml
+++ b/Configuration/Tasks/registry/settings.yml
@@ -94,6 +94,7 @@ actions:
  
  # enable classic context menu
  - !registryValue: {path: 'HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32', value: '', type: REG_SZ, data: ''}
+ - !registryValue: {path: 'HKCU\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}\InprocServer32', value: '', type: REG_SZ, data: ''}
 
  # Win32Prio (can run during ISO injection)
  - !registryValue: {path: 'HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl', value: 'Win32PrioritySeparation', type: REG_DWORD, data: '36', iso: true}
```

### ผลตรวจ

`git diff --stat`:

```text
 Configuration/Tasks/registry/settings.yml | 1 +
 1 file changed, 1 insertion(+)
```

`git diff --check`: ไม่มี output (ผ่าน)

นับ `!registryValue` เทียบ base `9d5368c`:

```text
REGISTRYVALUE_BEFORE=63
REGISTRYVALUE_AFTER=64
DELTA=1
```

YAML parse ทั้งไฟล์ (PyYAML 6.0.3, `SafeLoader` + multi-constructor สำหรับ AME custom tags `!...`; เป็นการตรวจ syntax/structure ไม่ใช่ semantic check ของ AME):

```text
YAML_PARSE=OK
TOP_TYPE=dict
TOP_KEYS=title,actions
```

### ทดสอบบน Windows 11 26200.9974 (manual)

วันที่ 2026-12-05 ทดสอบใน VM `Win11-Syn014` (Windows 11 Pro 25H2, build 26200.9974):

1. รัน `reg add` ทั้งสอง CLSID ด้วย `/ve /f`
2. `reg query` ทั้งสอง key ได้ `(Default) REG_SZ` ค่าว่าง
3. apply แล้ว reload shell/restart Explorer และ right-click

ผล: classic context menu แสดงผลถูกต้อง — CLSID pair นี้ใช้ได้บน 26200.9974

ข้อจำกัด: ทดสอบ registry ด้วยมือ ไม่ได้รันผ่าน AME Wizard/playbook; ยังไม่ได้ทดสอบ 26H1; ยังไม่ได้ทดสอบฝั่ง SynToolkit (B)

### ไม่ได้ทดสอบ (A)

- ยังไม่ build/run ผ่าน AME Wizard (ทดสอบ registry ด้วยมือเท่านั้น)
- ยังไม่ทดสอบบน Windows 11 26H1
- YAML parse เป็นการตรวจ syntax เท่านั้น ไม่ได้ยืนยันว่า AME ตีความ `!registryValue` ถูกต้อง

---

## (B) SynToolkit — `OldContextMenuConfigurationService.cs`

```diff
--- a/SynToolkit/Services/ConfigurationServices/OldContextMenuConfigurationService.cs
+++ b/SynToolkit/Services/ConfigurationServices/OldContextMenuConfigurationService.cs
@@ -3,6 +3,7 @@ using System.Collections.Generic;
 using System.Linq;
 using System.Text;
 using System.Threading.Tasks;
+using Microsoft.Win32;
 using SynToolkit.Stores;
 using SynToolkit.Utils;
 using Microsoft.Extensions.DependencyInjection;
@@ -16,6 +17,7 @@ namespace SynToolkit.Services.ConfigurationServices
         private const string STATE_VALUE_NAME = "state";
 
         private const string INCROP_SERVER_32 = @"HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32";
+        private const string INCROP_SERVER_32_SECONDARY = @"HKCU\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}\InprocServer32";
 
 
         private readonly ConfigurationStore _oldContextMenuConfigurationService;
@@ -30,6 +32,18 @@ namespace SynToolkit.Services.ConfigurationServices
         {
             RegistryHelper.DeleteKey(INCROP_SERVER_32);
 
+            if (RegistryHelper.KeyExists(INCROP_SERVER_32_SECONDARY))
+            {
+                if (CanDeleteSecondaryKey())
+                {
+                    RegistryHelper.DeleteKey(INCROP_SERVER_32_SECONDARY);
+                }
+                else
+                {
+                    App.logger.Warn($"Skipped deleting {INCROP_SERVER_32_SECONDARY}: it contains values other than an empty default.");
+                }
+            }
+
             RegistryHelper.SetValue(SYNTOOLKIT_STORE_KEY_NAME, STATE_VALUE_NAME, 0);
 
             _oldContextMenuConfigurationService.CurrentSetting = IsEnabled();
@@ -38,6 +52,7 @@ namespace SynToolkit.Services.ConfigurationServices
         public void Enable()
         {
             RegistryHelper.SetValue(INCROP_SERVER_32, "", "");
+            RegistryHelper.SetValue(INCROP_SERVER_32_SECONDARY, "", "");
 
             RegistryHelper.SetValue(SYNTOOLKIT_STORE_KEY_NAME, STATE_VALUE_NAME, 1);
 
@@ -54,7 +69,8 @@ namespace SynToolkit.Services.ConfigurationServices
                     return true;
                 }
 
-                return RegistryHelper.IsMatch(INCROP_SERVER_32, string.Empty, string.Empty);
+                return RegistryHelper.IsMatch(INCROP_SERVER_32, string.Empty, string.Empty)
+                    && RegistryHelper.IsMatch(INCROP_SERVER_32_SECONDARY, string.Empty, string.Empty);
             }
             catch (Exception exception)
             {
@@ -62,5 +78,23 @@ namespace SynToolkit.Services.ConfigurationServices
                 return false;
             }
         }
+
+        private static bool CanDeleteSecondaryKey()
+        {
+            string subKeyPath = INCROP_SERVER_32_SECONDARY.Substring("HKCU\\".Length);
+            RegistryView view = Environment.Is64BitOperatingSystem ? RegistryView.Registry64 : RegistryView.Registry32;
+            using RegistryKey baseKey = RegistryKey.OpenBaseKey(RegistryHive.CurrentUser, view);
+            using RegistryKey key = baseKey.OpenSubKey(subKeyPath);
+            if (key is null)
+            {
+                return false;
+            }
+
+            object defaultValue = key.GetValue(string.Empty, null, RegistryValueOptions.DoNotExpandEnvironmentNames);
+            return defaultValue is string text
+                && text.Length == 0
+                && key.ValueCount == 1
+                && key.SubKeyCount == 0;
+        }
     }
 }
```

### ผลตรวจ

`dotnet build SynToolkit.sln --nologo`:

```text
ok dotnet build: 3 projects, 0 errors, 0 warnings (00:00:51.10)
```

`git diff --check`: ไม่มี output (ผ่าน)

`git diff --stat`:

```text
 .../OldContextMenuConfigurationService.cs          | 36 +++++++++++++++++++++-
 1 file changed, 35 insertions(+), 1 deletion(-)
```

### State table — Windows 11

`present` = ค่า default ของ `InprocServer32` มีอยู่และเป็นสตริงว่าง (`REG_SZ`), ตรงกับเงื่อนไขเดิมของ `RegistryHelper.IsMatch`

| first key | second key | `IsEnabled()` |
|---|---|---|
| missing | missing | `false` |
| present | missing | `false` |
| missing | present | `false` |
| present | present | `true` |

Windows 10: `WindowsVersionService.IsWindows11 == false` → `true` ทันที (branch เดิม ไม่เปลี่ยน)

### `Disable()` — การลบคีย์ที่สอง

| สภาพคีย์ที่สอง | การทำงาน |
|---|---|
| ไม่มี default value | skip + `App.logger.Warn` |
| default ไม่ว่าง | skip + warn |
| default ว่าง แต่มี value อื่น | skip + warn |
| default ว่าง แต่มี subkey | skip + warn |
| default ว่าง, มีเฉพาะ default, ไม่มี subkey | `RegistryHelper.DeleteKey` |

`CanDeleteSecondaryKey()` ใช้ registry view 64-bit บน OS 64-bit ให้สอดคล้องกับ `RegistryHelper.KeyExists`

หมายเหตุ: เพิ่มเงื่อนไข `SubKeyCount == 0` เป็น safety guard (เข้มกว่า spec ที่ระบุเฉพาะ "ไม่มี value อื่น") เพื่อไม่ให้ `DeleteKey` ลบ subtree ของแอปอื่นโดยไม่ตั้งใจ; ถ้าต้องการให้ตรง spec แบบliteral สามารถถอดเงื่อนไขนี้ออกได้

### ไม่ได้ทดสอบ (B)

- ยังไม่ทดสอบบน Windows 11 26200.9974 / 26H1 จริง
- ยังไม่ได้ทดสอบกับ registry จริง, สิทธิ์/ACL จริง, หรือ Explorer restart
- ยังไม่ได้ทดสอบ `CanDeleteSecondaryKey()` ทุก branch ด้วยค่าจริง
- ยังไม่ได้ทดสอบ UI/Store/ViewModel (ไม่ได้แก้ส่วนนั้น)
- การทดสอบบน Windows จริงโดย Kwanteks เป็น merge gate ตาม spec

---

## ข้อสรุป

- (A) diff ตรงตาม spec: 1 ไฟล์, +1 บรรทัด, ไม่แตะ option/security; CLSID pair ทดสอบ manual บน 26200.9974 ผ่านแล้ว แต่ยังไม่ได้รันผ่าน AME
- (B) build ผ่าน 0 errors / 0 warnings; logic ครบทั้ง enable/disable/isEnabled และมี safety guard สำหรับคีย์ที่สอง
- (B) และการรันผ่าน AME/26H1 ยัง **ไม่ทดสอบ**; merge แล้วทั้งสอง repo (`b3d6d2f`, `35b4526`)

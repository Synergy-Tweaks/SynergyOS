# SYN-010 report

เริ่ม: 2026-12-01 23:32:45

## Q1 — repair.ps1 timeout (เสร็จ)

### diff (ไฟล์เดียว, บรรทัดเดียว)

```
-        Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile $setup -UseBasicParsing
+        Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile $setup -UseBasicParsing -TimeoutSec 30
```

worktree: `D:\syn-pr\repair-timeout` (detached ที่ `da50cc6`) — ไม่ commit, ไม่แตะ `D:\SynergyOS`
diff เต็ม: `C:\Users\wintuner\AppData\Local\Temp\opencode\syn010-q1.diff`

### ผลวัดเวลา (VM Win11-Fresh, Tiny11 only, ไม่ใช่ AME)

| สถานการณ์ | old (da50cc6) | new (+TimeoutSec 30) | หมายเหตุ |
|---|---|---|---|
| เน็ตปกติ | 100.6 s (โหลด 1,841,888 B แล้วติดตั้ง) | 2.4 s | new ข้ามบล็อกเพราะ WebView2 ติดตั้งแล้ว — เทียบไม่ได้ |
| firewall block 443 | 2.0 s | 1.6 s | ทั้งคู่พิมพ์ `WebView2 runtime could not be installed: Unable to connect to the remote server` |
| proxy 10.255.255.1:8080 (blackhole) | 22.7 s | 22.5 s | WinINET ตัดเองที่ ~22 s ต่ำกว่า cap จึงยังไม่พิสูจน์ cap |
| proxy 127.0.0.1:8899 → listener ค้าง 400 s | 400.4 s | 3.8 s | ค่า new ใช้ไม่ได้: listener ตายไปก่อน (old กินเวลา 400 s) |
| proxy 127.0.0.1:8899 → listener ค้าง 900 s, รัน new เดี่ยว | — | 42.6 s, exit 0, `WebView2 runtime could not be installed: The operation has timed out.` | พิสูจน์ว่า cap ทำงาน: old ค้าง 400 s, new ถูกตัดที่ ~30 s + overhead |

สรุป Q1: `catch` ทำงานจริงแม้ `$ErrorActionPreference = 'SilentlyContinue'` (WebException เป็น terminating) — มีข้อความออกมาทุกเคสที่ล้มเหลว ไม่ได้ไปเรียก `Start-Process` กับไฟล์ที่ไม่มี; `-TimeoutSec 30` จำกัดเวลาค้างได้จริง (400 s → 42.6 s ในเคส listener ค้าง)

## Q2 — ตรวจซ้ำ static commit เสี่ยงกลาง/สูง (เสร็จแบบจัดกลุ่ม)

ตารางเต็ม 51 commit แยกทีละแถวไม่ได้ทำในรอบนี้ — ทำแบบจัดกลุ่มตามรูปแบบความเสี่ยง พร้อม file:line และตอบ 4 คำถามต่อกลุ่ม
(a) ล้มบน fresh install (b) ล้มบน upgrade จาก 1.6/1.7 (c) apply ซ้ำสองรอบผลต่าง (d) ต้องใช้เน็ต

| กลุ่ม | commit | (a) fresh | (b) upgrade | (c) ซ้ำ | (d) เน็ต | หลักฐาน |
|---|---|---|---|---|---|---|
| NIC/network | `e6b9047` `019af45` `0c75654` `0770c35`/`5a606db` `774d45e` | ไม่ล้ม | ค่าที่ 1.7 เขียนไว้ยังค้าง (LSO/RSC/PMARP=0, PnP=24) จน `repair.ps1` รีเซ็ต | idempotent (เขียนค่าเดิม) | ไม่ | `Executables/network.bat`, `Executables/repair.ps1:13-28` |
| service + action ที่พึ่ง service | `d77042f` `5eb5ad2` `99896ca` `e3f6e23` `9f80d2b` | ปกติ (SysMain Automatic) | **ล้มก่อน fix**: 1.6/1.7 ตั้ง SysMain Disabled → `Disable-MMAgent` 1058 (แก้แล้วใน `99896ca`) | ไม่ต่าง | ไม่ | `Executables/repair.ps1` ไม่แตะ SysMain; `settings.yml:135-136` |
| Defender/security options | `cb06c35` `9fb14f1` `b1a0e58` | ไม่ล้ม (default ไม่ถูกพลิก) | ตัวเลือกเดิมไม่ถูกจำ; หน้า option โผล่ใหม่ทุกครั้ง | ไม่ต่าง | ไม่ | `playbook.conf` L94-110, `git diff 1.7 main -- playbook.conf` |
| ISO inject / oobe | `512412f` `19f0a0d` `7e31c99` `309f9da` | เขียน `HKU\.DEFAULT` = ไม่ถึงผู้ใช้ใหม่ (SYN-006) | ไม่มีผล | RunOnce อาจซ้ำถ้า apply ซ้ำ | ไม่ | `settings.yml:49,79,83` |
| ดาวน์โหลด | `1a94e04` `d008f74` `3f46963` | ออฟไลน์ล้ม แต่ `repair.ps1` catch ไว้ | เหมือนกัน | ไม่ต่าง | **ใช่** | `Executables/SOFTWARE.ps1` (ออฟไลน์ค้างได้ ~21 นาที จากที่วัดรอบก่อน), `repair.ps1:31-37` |
| Edge/WebView2 | `8b33dc3` `df46be1` | ไม่ล้ม | เครื่องที่ apply 1.7 ไปแล้วยังเสีย (policy `{F3017226}`=0, EdgeUpdate ถูกลบ) ต้องพึ่ง `repair.yml` | idempotent | ต้องมีเน็ต para ติดตั้ง WebView2 | `Executables/edge.bat`, `Configuration/Tasks/repair.yml` |
| cleanup/startmenu/layout | `5bc615b` `2b337f7` `5a3871d` `d1a39da` | ไม่ล้ม (startmen exit 0 แล้ว) | ไม่ต่าง | ไม่ต่าง | ไม่ | `Executables/startmen.cmd`, `Executables/StartMenuCache.ps1` |
| mitigations/VBS | `0f1a24e` `2e6313e` `2844e8b` `701ada3` | ไม่ล้ม (gated ด้วย option) | ไม่ต่าง | ไม่ต่าง | ไม่ | `Configuration/custom.yml:17-18`, `settings.yml:139,142` |

จุดที่ยังไม่มี guard และควรจับตา (ยืนยันจากโค้ด):
- `Executables/repair.ps1:17-28` เขียนทับค่าที่ผู้ใช้ตั้งเองทุกครั้งที่ apply ไม่ใช่เฉพาะ upgrade; `:4` กลบ error ด้วย `SilentlyContinue`
- `Executables/mmcss.ps1` เรียกด้วย `runas: trustedInstaller` และแตะ MMCSS/audio — Kwanteks ยืนยันว่าเจตนา จึงไม่เสนอแก้
- `Configuration/Tasks/package/components.yml:15` `!taskKill msedgewebview2` ยังอยู่ใต้ `option: remove-edge` (ฆ่าโปรเซส ไม่ได้ถอน)

## Q3 — จำลอง T3-fast (เสร็จบางส่วน: ไม่มี AME)

ทำตาม `D:\syn-test\checklist.en.md` T3-fast ได้เฉพาะขั้นที่รันได้จริงใน VM:
1. clean machine = checkpoint `clean-baseline` (คืนค่าแล้วตรวจแล้ว)
2. `sc config SysMain start= disabled` + `sc stop SysMain` → `Stopped/Disabled`, `Start=4`
3. **ติดตั้งผ่าน AME ทำไม่ได้** (ไม่มี AME ใน guest, ไม่มีเน็ต, ไม่มี GUI) — รันเฉพาะ action ที่เป็นหัวใจของ pass condition คือคำสั่งจาก `settings.yml:136` ตรง ๆ
4. หลักฐาน (คำสั่ง + ผลจริง):

```
old: Disable-MMAgent -MemoryCompression
  exit=1
  Disable-MMAgent : The service cannot be started, either because it is disabled or because it has no enabled devices associated with it.
  FullyQualifiedErrorId : Windows System Error 1058,Disable-MMAgent

new: if ((Get-Service SysMain).StartType -eq "Disabled") { Set-Service SysMain -StartupType Automatic }; Disable-MMAgent -MemoryCompression
  exit=0  (1.4 s)
  post SysMain = Running/Automatic  (Start=2)
  Get-MMAgent.MemoryCompression = False
```

5. ข้อจำกัดที่ต้องบอกตามตรง: ไม่ได้ผ่าน AME, ไม่ได้ apply ทั้ง playbook (runner เดิมหายไปจาก temp และ `C:\lab` ถูกล้างตอน restore) จึงยัง**ไม่ยืนยันบรรทัด log ของ AME** ตาม pass condition ข้อ 5

### restore + ตรวจสอบ
```
state_before=Running → Restore-VMSnapshot clean-baseline → state=Off → Start-VM → Running
guest: sysmain=Running/Automatic  sr=20  mmagent=True  lab=False  ame=False
users=Administrator,DefaultAccount,Guest,Test,WDAGUtilityAccount  build=26200.9974
snapshots: clean-baseline / synergyos-applied / pre-fix-test-20261123
final_state=Off
```

## Q4 — patch เสนอ (เสร็จ)

ไม่ได้ apply, ไม่ได้ commit; สร้างใน worktree `D:\syn-pr\comments` (detached `da50cc6`) แล้ว revert กลับ

- `D:\syn-pr\proposals\0001-custom-yml-stale-comment.patch` (937 B) — `Configuration/custom.yml:76` คอมเมนต์เดิมอ้าง `LayoutModification.json` ทั้งที่ไฟล์ถูกลบใน `d1a39da`
- `D:\syn-pr\proposals\0002-startmenucache-header.patch` (734 B) — หัวไฟล์ `Executables/StartMenuCache.ps1` พูดถึง `LayoutModification` เช่นกัน

หมายเหตุ: `custom.yml` เป็น UTF-8 ที่มี byte เสีย (â€” แทน em dash) จึงแก้ด้วยการแทน byte ระดับ ASCII ไม่แตะบรรทัดอื่น

## Q5 — ตรวจ checklist (เสร็จ)

ไล่ทุกคำสั่ง/พาธใน `D:\syn-test\checklist.en.md` เทียบของจริง:

ถูกต้อง: ชื่อไฟล์ `.apbx` 3 ตัวและ sha256 ตรงกับ `Get-FileHash`; `collect.ps1 -Out <dir>` มีจริง (`param([Parameter(Mandatory=$true)][string]$Out)`); `Log.yml` มี `ClientVersion:` จริง (0.8.4 ทั้งสอง run); `reg query ... /v Start` คืน 4 ตามที่เขียน; คำอธิบาย `-cmatch` ถูก

จุดที่ผู้ทดสอบจะติด:
1. **T3 ข้อ 5 ผิดลำดับ** — สั่ง apply `78b67c6` ต่อจาก `da50cc6` บนเครื่องเดียวกัน แต่หลัง `da50cc6` SysMain กลับเป็น Automatic แล้ว จึง reproduce bug ไม่ได้ ต้อง restore snapshot 1.7 ใหม่ก่อนรอบนี้
2. **T3 ข้อ 1 ไม่มี `T3a-before`** — บอกให้ apply 1.7 ก่อนแล้วค่อย snapshot ทั้งที่ `collect.ps1` ต้องรันก่อน apply; ควรเป็น collect ก่อน แล้ว apply แล้วค่อย `T3a-after`
3. **T3-fast ข้อ 1** ใช้คำว่า "snapshot to `T3F-before`" ปนกับ `collect.ps1 -Out` (คนละอย่าง)
4. **T1 ข้อ 6** สแกน `C:\Program Files` ทั้งต้นไม้แบบ recursive ใช้เวลาหลายนาทีและมี access denied เป็น noise; ควรจำกัด depth หรือสแกนเฉพาะ `C:\ProgramData`
5. **ไม่ได้บอก ExecutionPolicy** — `.\collect.ps1` บนเครื่องที่ policy เป็น RemoteSigned จะถูกบล็อก ควรระบุ `powershell -ExecutionPolicy Bypass -File .\collect.ps1 -Out ...`
6. T1/T2 ไม่ได้บอกว่าถ้า AME ปฏิเสธเพราะ Defender ยังเปิด ให้ทำอะไร (Requirements page)

## สรุปปิดงาน

| งาน | สถานะ | เหตุผล |
|---|---|---|
| Q1 | เสร็จ | diff 1 บรรทัด + วัด 5 สถานการณ์; พิสูจน์ cap ที่ 42.6 s เทียบ 400.4 s |
| Q2 | เสร็จแบบจัดกลุ่ม | ทำตาราง 51 แถวไม่ทันในกรอบเวลา; จัดกลุ่ม 8 รูปแบบพร้อม file:line แทน |
| Q3 | เสร็จบางส่วน | AME ทำไม่ได้ใน VM (ไม่มี AME/GUI/เน็ต) — รันคำสั่งจริงของ action แทน และรายงานตามจริง |
| Q4 | เสร็จ | patch 2 ไฟล์ใน `D:\syn-pr\proposals` |
| Q5 | เสร็จ | พบ 6 จุด |

ปัญหาที่เจอ เรียงตามความร้ายแรง:
1. `repair.ps1` รีเซ็ตค่าที่ผู้ใช้ตั้งเองทุกครั้งที่ apply (ไม่ใช่แค่ upgrade) — ยังไม่แก้
2. 1.6/1.7 ทิ้ง SysMain Disabled ไว้ → `Disable-MMAgent` ล้มด้วย 1058; แก้แล้วใน `99896ca` แต่ยังไม่ผ่าน AME
3. `HKU\.DEFAULT` 3 ค่าไม่มีผลกับผู้ใช้ใหม่เลย (SYN-006)
4. checklist มีลำดับขั้นที่ทำให้ reproduce ไม่ได้ (T3 ข้อ 5)
5. AME ไม่สามารถรันในเครื่องนี้ได้จริง — ทุกผลในรายงานนี้เป็น Tiny11 + รันคำสั่งตรง ไม่ใช่ AME

เวลา: เริ่ม 23:32:45, จบ: 2026-12-02 00:02

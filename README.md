# Huawei Y6 2019 (MRD-LX1 / `madrid`) — LK Ramdisk Fix & Root Toolkit

Reproducible **1-byte LK bootloader patch**, normal-boot Magisk root workflow, EMUI 9.1 debloat scripts, and persistent eMMC/VM tuning for the **Huawei Y6 2019** (`MRD-LX1` / `MRD-L21A`, codename `madrid`, MediaTek `MT6761` Helio A22, EMUI `9.1.0` / Android 9).

## Why This Exists

On Huawei EMUI 9.1 System-as-Root (SAR) devices whose stock `boot.img` has `RAMDISK_SZ = 0`, Magisk normally has to be installed into `recovery_ramdisk` and booted by holding **Volume Up**. On `MRD-LX1`, booting via `recovery_ramdisk` sets `ro.bootmode=recovery`, which causes MediaTek's LK bootloader to skip initializing the cellular modem (`[ccci] recovery mode, no need load modem`). Without the modem, `gsm.operator.iso-country` is never populated, Wi-Fi falls back to the `US` regulatory domain, and EU channels 12–13 disappear.

Disassembling LK (`madrid-kaeru.bin` v1.0.0) revealed an **off-by-`page_size` (`0x800`) bug in `get_ramdisk_addr()` / `get_kernel_sz()`** (`platform/common/boot/boot_info.c`): in `NORMAL_BOOT`, LK copies `boot.img`'s ramdisk starting `0x800` bytes too early (forgetting the Android boot header page), so Linux rejects the corrupted initramfs and falls straight through to unrooted stock `/system`.

Changing **1 byte** at file offset `0x046B51` (`0xF0` → `0x40`, turning `mul r0, r4, r0` into `mla r0, r4, r0, r4` at VA `0x4804694E`) fixes `NORMAL_BOOT` ramdisk loading in-place with zero file-size growth:

- **Normal power-on (no buttons held)** boots **Magisk v28.1 root** directly from `boot`.
- **`ro.bootmode=normal`** with full cellular modem (`md1img` / SIM / RIL) and native regional Wi-Fi channels (e.g. `HR` channels 1–13).
- **`Volume Up + Power`** keeps clean stock `recovery_ramdisk` (or custom recovery).
- **`Volume Down + Power`** keeps unlocked Fastboot.
- Stock `boot.img` (`RAMDISK_SZ = 0`) still boots identically if restored.

See [`docs/lk-ramdisk-bug.md`](docs/lk-ramdisk-bug.md) for the full disassembly and memory-layout analysis.

---

## Tested Target

| Field | Value |
| --- | --- |
| Device | Huawei Y6 2019 (`MRD-LX1` / `MRD-L21A`, codename `madrid`) |
| SoC / RAM / Storage | MediaTek `MT6761` (Helio A22), 2 GB RAM, 32 GB eMMC |
| Firmware | EMUI `9.1.0.437(C431E6R2P1)` (Android 9, Feb 2022 security patch) |
| Kernel | `4.9.117+` (`Mon Feb 21 16:41:04 CST 2022`) |
| Base LK | `R0rt1z2/kaeru` `v1.0.0` `madrid-kaeru.bin` (`1,517,176` bytes, LK build `k61v1_64_mexico-410e2f3-20220221161929-20220221163537`) |
| Magisk | **v28.1 (`28100`)** — avoid `28.2+` / `29+` on stock EMUI due to upstream regression (`topjohnwu/Magisk#9950`) |

---

## Repository Layout

- `docs/lk-ramdisk-bug.md` — Full LK disassembly, `0x48172000` `.bss` ceiling notes, and `recovery_ramdisk` modem/Wi-Fi analysis.
- `scripts/patch_lk.py` — Standalone zero-dependency Python 3 patcher for `v1.0.0` `madrid-kaeru.bin` + Magisk `boot.img` verifier.
- `scripts/debloat_phase1.sh` — Safe Huawei login/cloud/push bloat disable list (reversible).
- `scripts/debloat_phase2.sh` — Additional optional EMUI/Google bloat disable list (reversible, protects WebView & keyboard).
- `scripts/restore_packages.sh` — Re-enables any disabled package cleanly.
- `scripts/tune_animations.sh` — Sets Android window/transition/animator scales to `0.5x`.
- `magisk-module/mrd-lx1-tuner/` — Persistent Magisk module (`noop` eMMC scheduler, `iostats=0`, `read_ahead_kb=128`, VM tuning, boot `fstrim`).
- `scripts/install_tuner_module.sh` — Pushes and installs `mrd-lx1-tuner` over ADB using `su`.

---

## Quickstart: Normal-Boot Magisk Root

### Prerequisites

1. Bootloader unlocked via [`R0rt1z2/kaeru`](https://github.com/R0rt1z2/kaeru) (`v1.0.0` `madrid-kaeru.bin`, unlocked `seccfg`, `vbmeta` disabled via `mtk da vbmeta 3`).
   > **Important LK size constraint:** Never flash an oversized custom LK build that grows past `0x48172000`. Stock LK places `.bss` globals starting at `0x48172000` (`g_adapt_pops` at `0x4817201C`), so overflowing `0x48172000` triggers an early data abort at `0x48001afe`. Official `v1.0.0` `madrid-kaeru.bin` (`1,517,176` bytes, ends at `0x481715F8`) and this 1-byte in-place patch both stay safely below `0x48172000`.
   >
   > **Arch Linux `mtkclient` v2.1.x note:** If `mtkclient` fails with `Couldn't detect partition`, check `/usr/lib/python3.*/site-packages/mtkclient/Library/partition.py` for the upstream `data[:7] == b"EFI PART"` length typo (`7` vs `8`) and ensure `/etc/udev/rules.d/51-edl-mtk.rules` allows USB vendor `0e8d`.
2. Stock `boot.img` patched with **Magisk v28.1** (**Options → uncheck Recovery Mode**, then **Install → Select and Patch a File**), and stock `recovery_ramdisk.img` on `recovery_ramdisk`.

### 1. Patch `madrid-kaeru.bin` and verify your patched `boot.img`

```bash
python3 scripts/patch_lk.py madrid-kaeru.bin madrid-kaeru-ramdiskfix.bin \
  --verify-boot magisk_patched-28100_*.img
```

Expected checksums:
- Input (`v1.0.0` `madrid-kaeru.bin`): `6d8765534b486a1ab708ef0932dd95cae0ecefe87619e7cd776415015ada293e`
- Output (`madrid-kaeru-ramdiskfix.bin`): `46d9a24f6697d3738d722428b905eb09d8edbaacfe65d287b8818bad8e728c52`

### 2. Flash via Fastboot

```bash
adb reboot bootloader
fastboot flash lk madrid-kaeru-ramdiskfix.bin
fastboot flash boot magisk_patched-28100_*.img
fastboot flash recovery_ramdisk stock_recovery_ramdisk.img
fastboot reboot
```

*(Leaving `lk2` as stock `v1.0.0` `madrid-kaeru.bin` preserves a built-in fallback slot. If anything goes wrong, `Volume Down + Power` enters Fastboot to restore `fastboot flash lk madrid-kaeru.bin`, and BROM + `mtkclient` remains a full recovery path.)*

### 3. Verify normal rooted boot + modem + regional Wi-Fi

Let the phone power on normally (**hold no buttons**), then run:

```bash
adb shell "su -c sh" <<'EOF'
id
getprop ro.bootmode
getprop gsm.operator.iso-country
dumpsys wifi | grep -iE "CountryCode|Wi-Fi is"
EOF
```

Expected output:
```text
uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0
normal
hr
Wi-Fi is enabled
CountryCode sent to driver: HR
```

---

## Debloating & Performance Tuning

> **ADB + MagiskSU note:** On MagiskSU, avoid `adb shell su -c '<multiline>'` (ADB splits whitespace before `su` parses `-c`). Always pipe into `adb shell "su -c sh" <<'EOF' ... EOF`.

```bash
# Phase 1: disable Huawei ID / AppGallery / Cloud / Push / Tips / Clone bloat
./scripts/debloat_phase1.sh

# Phase 2 (optional): additional EMUI/Google bloat (keeps Chrome WebView & SwiftKey)
./scripts/debloat_phase2.sh

# Install persistent eMMC/VM Magisk tuner module (reboot after installing)
./scripts/install_tuner_module.sh

# Optional: snappier 0.5x UI animations
./scripts/tune_animations.sh
```

### Packages You Should **NOT** Disable on Stock EMUI 9.1

- `com.android.chrome` — sole WebView provider on this ROM (install an alternative WebView first if removing)
- `com.touchtype.swiftkey` — sole preinstalled keyboard (install another IME first if removing)
- `com.huawei.powergenie`, `com.huawei.systemmanager`, `com.huawei.android.thememanager`, `com.huawei.android.launcher`, `com.huawei.ims`, `com.huawei.hwddmp`, `com.huawei.android.dsdscardmanager`

# Technical Analysis: MediaTek/Huawei `MRD-LX1` LK Ramdisk Offset Bug

Target binary analyzed:
- **File:** `R0rt1z2/kaeru` `v1.0.0` `madrid-kaeru.bin` (`1,517,176` bytes)
- **SHA-256:** `6d8765534b486a1ab708ef0932dd95cae0ecefe87619e7cd776415015ada293e`
- **Base LK build:** `k61v1_64_mexico-410e2f3-20220221161929-20220221163537` (ARM Thumb-2, load VA `0x48000000`, file offset `0x200`, LK length `0x1715F8`, `cert1` at `0x171800`, `cert2` at `0x1720B0`)

---

## 1. Why `recovery_ramdisk` Root Breaks Regional Wi-Fi (Channels 12–13)

When Magisk is booted through `recovery_ramdisk` (`Volume Up + Power`), `g_boot_mode == 2` (`RECOVERY_BOOT`):

- At `0x4802acb4` (`cmp r7, #2; beq 0x4802ad84`), LK skips calling the modem loader (`0x48033998`) and logs at `0x4802add0`:
  ```text
  [ccci] recovery mode, no need load modem
  ```
- Without `md1img`, Android boots with `ro.bootmode=recovery` and zero `gsm.*` operator properties (`gsm.operator.iso-country` is unset).
- `WifiCountryCode` never receives a cellular ISO country code (e.g. `hr`) and leaves the WLAN driver on the default `US` regulatory domain (2.4 GHz channels 1–11 only), making routers on channels 12–13 invisible.

---

## 2. Why Direct Magisk-Patched `boot.img` Booted Without Root

Patching stock `boot.img` (`HEADER_VER=1`, `PAGESIZE=2048`, `RAMDISK_SZ=0`) with Magisk v28.1 produces a valid image:
- `kernel` patched with `skip_initramfs` → `want_initramfs` (so Linux 4.9 `populate_rootfs()` still unpacks initramfs even when LK passes `skip_initramfs` on `/proc/cmdline`).
- `ramdisk` added as an uncompressed `newc` CPIO (`070701...`) containing `magiskinit` (`/init`).
- `boot_hdr->ramdisk_addr = 0x51B00000`.

Tracing `NORMAL_BOOT` (`g_boot_mode == 0`) through LK reveals an **off-by-`page_size` (`0x800`) bug in `platform/common/boot/boot_info.c`**:

### 2.1 `load_vfy_boot(0)` (`0x480569d4`)

For a 64-bit kernel (`g_is_64bit_kernel` at `0x4817B238 != 0`), LK loads the **entire** raw `boot` partition starting from byte `0` (including the `0x800`-byte `"ANDROID!"` header) into `0x48B00000` (`get_relocate_addr()` at `0x48008e88`):

```text
0x48B00000 .. 0x48B007FF : Android boot header ("ANDROID!", 1 page = 0x800 bytes)
0x48B00800 .. 0x495F0FFF : Gzipped kernel + appended DTB (PAGE_ALIGN(kernel_sz))
0x495F1000 .. 0x4963459B : Magisk ramdisk CPIO (ramdisk_sz bytes)
```

At `0x48056ec8`, LK records the raw buffer base (`0x48B00000`) via `set_bootimg_loaded(0x48B00000)` (`0x48046b90`), storing `g_boot_info.bootimg_addr = 0x48B00000` (`[g_boot_info + 0x14]`).

### 2.2 `boot_linux_fdt()` (`0x48026cfc`) — Kernel Offset Is Correct

When decompressing the kernel, `boot_linux_fdt()` explicitly skips the header page:

```armasm
0x48026d34: bl   #0x48008e88      ; sl = 0x48B00000
0x48026d38: mov  sl, r0
0x48026d3a: bl   #0x480468a4      ; r0 = get_page_size() = 0x800
0x48026d3e: add  sl, r0           ; sl = 0x48B00800 (correct kernel start)
```

### 2.3 `get_ramdisk_addr()` (`0x48046a08`) & `get_kernel_sz()` (`0x4804692c`) — Missing `+ page_size`

In `boot_linux_from_storage()` (`0x48028792..0x480287ee`), `NORMAL_BOOT` copies the ramdisk to `0x51B00000`:

```armasm
0x48028798: bl   #0x480469c4      ; r7 = get_ramdisk_target_addr() = 0x51B00000
0x4802879e: bl   #0x48046a08      ; fp = get_ramdisk_addr()
0x480287a4: bl   #0x48046a78      ; r8 = get_ramdisk_real_sz()
...
0x480287d4: bl   #0x48021400      ; arch_mmu_map(r7, 0, r7, 0x1c, 0x9600000)
...
0x480287e8: mov  r1, fp
0x480287ea: mov  r0, r7
0x480287ec: mov  r2, r8
0x480287ee: blx  #0x480369c8      ; memcpy(0x51B00000, fp, r8)
```

Inside `get_ramdisk_addr()` (`0x48046a08`):

```armasm
0x48046a1a: bl       #0x4804692c  ; r0 = get_kernel_sz() = PAGE_ALIGN(kernel_size)
0x48046a1e: cbz      r0, #0x48046a2c
0x48046a20: ldr      r3, [r4, #0x1c] ; hdr_is_mkimg (0)
0x48046a22: ldr      r2, [r4, #0x14] ; bootimg_addr = 0x48B00000
0x48046a24: add      r0, r2          ; r0 = 0x48B00000 + PAGE_ALIGN(kernel_size) <-- OFF BY -0x800!
0x48046a26: cbz      r3, #0x48046a2c
0x48046a28: sub.w    r0, r0, #0x200
```

Inside `get_kernel_sz()` (`0x4804692c`), whose **sole caller** in the entire binary is `0x48046a1a`:

```armasm
0x48046940: ldr  r4, [r3, #0x24]  ; r4 = boot_hdr->page_size (0x800)
0x48046942: ldr  r0, [r3, #8]     ; r0 = boot_hdr->kernel_size
0x48046944: mov  r1, r4
0x48046946: add  r0, r4
0x48046948: subs r0, #1
0x4804694a: bl   #0x4806cd1c      ; r0 = ceil(kernel_size / page_size)
0x4804694e: mul  r0, r4, r0       ; 04 fb 00 f0 -> PAGE_ALIGN(kernel_size) (no +page_size!)
0x48046952: add  sp, #8
0x48046954: pop  {r4, pc}
```

Because `get_ramdisk_addr()` omits the `0x800`-byte boot header page, `memcpy` copies the last `0x800` bytes of the kernel's DTB/zero-padding followed by a truncated ramdisk to `0x51B00000`. Linux's `unpack_to_rootfs()` fails silently and falls back to mounting `root=PARTUUID=...` (`/system`) directly — booting stock unrooted Android.

---

## 3. The 1-Byte Fix

In Thumb-2 encoding T1, `MUL Rd, Rn, Rm` is literally `MLA Rd, Rn, Rm, Ra` with `Ra = 0xF` (no accumulate). Replacing `Ra = 0xF` with `Ra = 0x4` (`r4 = boot_hdr->page_size`) at VA `0x4804694E` (file offset `0x046B4E`):

| Field | Original | Patched |
| --- | --- | --- |
| VA / File offset | `0x4804694E` / `0x046B4E` | `0x4804694E` / `0x046B4E` |
| Bytes | `04 fb 00 f0` | `04 fb 00 40` |
| Instruction | `mul r0, r4, r0` | `mla r0, r4, r0, r4` |
| Formula | `ceil(ksz / pgsz) * pgsz` | `ceil(ksz / pgsz) * pgsz + pgsz` |

### Why This Fix Is Safe

1. **Works for any `page_size`** (`2048`, `4096`, etc.) because `r4` holds `boot_hdr->page_size`.
2. **Zero size growth (`1,517,176` bytes exact):** Stock LK places exception stacks at `0x4816FA94..0x48172000` and the first `.bss` globals at `0x48172000` (`g_adapt_pops` at `0x4817201C`). Official `v1.0.0` `madrid-kaeru.bin` ends at `0x481715F8` — patching in-place guarantees no `.bss` overlap.
3. **Single caller:** Exhaustive scan of all `BL` / `B.W` branches and literal pools confirms `0x48046a1a` (`get_ramdisk_addr()`) is the only reference to `0x4804692c`.
4. **Stock `boot.img` compatible:** When `RAMDISK_SZ == 0`, `memcpy(0x51B00000, fp, 0)` copies 0 bytes and `linux,initrd-start == linux,initrd-end`, behaving identically to unpatched LK.
5. **Recovery & Fastboot untouched:** `RECOVERY_BOOT` (`g_boot_mode == 2`) uses `load_vfy_ramdisk()` (`0x48021cd8`) instead of `get_ramdisk_addr()`.
6. **Boot chain integration with Magisk v28.1:**
   - LK loads `md1img` normally (`g_boot_mode == 0`) and appends `skip_initramfs ro rootwait init=/init` + `enter_recovery=0`.
   - Patched kernel (`want_initramfs`) ignores `skip_initramfs` and unpacks the CPIO ramdisk from `0x51B00000`.
   - `magiskinit` reads `skip_initramfs` from `/proc/cmdline` → runs `legacy_system_as_root()` → mounts `/system`, patches rootdir & sepolicy, injects `magiskd`, and execs `/system_root/init` with `ro.bootmode=normal`.

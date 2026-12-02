#!/usr/bin/env python3
"""
In-place 1-byte LK ramdisk-offset patcher for Huawei Y6 2019 (MRD-LX1 / madrid).

Fixes MediaTek/Huawei LK's get_kernel_sz() (VA 0x4804692C, file offset 0x046B4E)
in R0rt1z2/kaeru v1.0.0 madrid-kaeru.bin so NORMAL_BOOT copies boot.img's ramdisk
from (bootimg_addr + page_size + PAGE_ALIGN(kernel_size)) instead of missing the
Android boot header page.

Patch (1 byte at file offset 0x046B51):
  VA 0x4804694E: 04 fb 00 f0  (mul r0, r4, r0)
              -> 04 fb 00 40  (mla r0, r4, r0, r4)
"""

import argparse
import gzip
import hashlib
import struct
import sys
from pathlib import Path

EXPECTED_LK_SIZE = 1_517_176
EXPECTED_IN_SHA256 = "6d8765534b486a1ab708ef0932dd95cae0ecefe87619e7cd776415015ada293e"
EXPECTED_OUT_SHA256 = "46d9a24f6697d3738d722428b905eb09d8edbaacfe65d287b8818bad8e728c52"

PATCH_FILE_OFF = 0x046B4E  # VA 0x4804694E - 0x48000000 + 0x200
ORIG_INSN = bytes.fromhex("04fb00f0")  # mul r0, r4, r0
PATCH_INSN = bytes.fromhex("04fb0040")  # mla r0, r4, r0, r4


def verify_boot_image(boot_path: Path) -> None:
    data = boot_path.read_bytes()
    if data[:8] != b"ANDROID!":
        raise SystemExit(f"[!] {boot_path}: missing ANDROID! magic")

    ksz, kaddr, rsz, raddr, _ssz, _saddr, taddr, pgsz = struct.unpack_from("<8I", data, 8)
    rd_off = pgsz + ((ksz + pgsz - 1) // pgsz) * pgsz

    print(f"[*] Boot image: {boot_path} ({len(data)} bytes)")
    print(
        f"    page_size={pgsz} kernel_sz={ksz} kernel_addr={kaddr:#x} "
        f"ramdisk_sz={rsz} ramdisk_addr={raddr:#x} tags_addr={taddr:#x}"
    )

    if rsz == 0:
        print("    [!] RAMDISK_SZ is 0 (stock boot.img — no Magisk ramdisk present)")
        return

    rd = data[rd_off : rd_off + rsz]
    if rd[:6] == b"070701":
        fmt = "raw newc CPIO"
        cpio = rd
    elif rd[:2] == b"\x1f\x8b":
        fmt = "gzip CPIO"
        cpio = gzip.decompress(rd)
    else:
        raise SystemExit(
            f"[!] Unexpected ramdisk magic at {rd_off:#x}: {rd[:8].hex()}"
        )

    has_init = b"init\x00" in cpio
    rec_mode = b"RECOVERYMODE=true" in cpio
    print(f"    ramdisk @ {rd_off:#x}: {fmt} ({len(cpio)} bytes), has_init={has_init}")
    if rec_mode:
        print(
            "    [!] Note: RECOVERYMODE=true found in ramdisk config "
            "(will add ~5s Vol-Up wait on boot; re-patch with Recovery Mode unchecked to skip it)"
        )
    else:
        print("    [+] RECOVERYMODE=true not set (fast normal boot)")


def patch_lk(in_path: Path, out_path: Path) -> None:
    data = bytearray(in_path.read_bytes())
    in_sha = hashlib.sha256(data).hexdigest()

    if len(data) != EXPECTED_LK_SIZE:
        raise SystemExit(
            f"[!] Unexpected LK file size: {len(data)} bytes (expected {EXPECTED_LK_SIZE})"
        )
    if in_sha != EXPECTED_IN_SHA256:
        raise SystemExit(
            f"[!] Input SHA-256 mismatch:\n"
            f"    got:      {in_sha}\n"
            f"    expected: {EXPECTED_IN_SHA256}\n"
            f"    Make sure you are using official R0rt1z2/kaeru v1.0.0 madrid-kaeru.bin."
        )

    found = bytes(data[PATCH_FILE_OFF : PATCH_FILE_OFF + 4])
    if found != ORIG_INSN:
        raise SystemExit(
            f"[!] Unexpected instruction at {PATCH_FILE_OFF:#x}: {found.hex()} "
            f"(expected {ORIG_INSN.hex()})"
        )

    data[PATCH_FILE_OFF : PATCH_FILE_OFF + 4] = PATCH_INSN
    out_sha = hashlib.sha256(data).hexdigest()
    if out_sha != EXPECTED_OUT_SHA256:
        raise SystemExit(f"[!] Internal error: output SHA-256 mismatch ({out_sha})")

    out_path.write_bytes(data)
    print(f"[+] Patched LK written to: {out_path} ({len(data)} bytes)")
    print(f"    Patch:  file offset {PATCH_FILE_OFF:#08x} (VA 0x4804694e): "
          f"{ORIG_INSN.hex()} -> {PATCH_INSN.hex()} (mul -> mla +page_size)")
    print(f"    SHA256: {out_sha}")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Apply 1-byte ramdisk-offset fix to MRD-LX1 kaeru v1.0.0 LK image."
    )
    parser.add_argument("input_lk", type=Path, help="Path to official v1.0.0 madrid-kaeru.bin")
    parser.add_argument(
        "output_lk",
        type=Path,
        nargs="?",
        default=Path("madrid-kaeru-ramdiskfix.bin"),
        help="Output path (default: madrid-kaeru-ramdiskfix.bin)",
    )
    parser.add_argument(
        "--verify-boot",
        type=Path,
        default=None,
        help="Optional Magisk-patched boot.img to verify header and ramdisk offset",
    )
    args = parser.parse_args()

    if args.verify_boot is not None:
        verify_boot_image(args.verify_boot)

    patch_lk(args.input_lk, args.output_lk)


if __name__ == "__main__":
    main()

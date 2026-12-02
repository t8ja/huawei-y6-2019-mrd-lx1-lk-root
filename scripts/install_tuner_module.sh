#!/usr/bin/env bash
# Install the mrd-lx1-tuner Magisk module onto the connected device via ADB + MagiskSU.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOD_SRC="${SCRIPT_DIR}/../magisk-module/mrd-lx1-tuner"
MOD_DST="/data/adb/modules/mrd-lx1-tuner"

echo "[*] Pushing mrd-lx1-tuner module files to /data/local/tmp/mrd-lx1-tuner..."
adb shell "rm -rf /data/local/tmp/mrd-lx1-tuner && mkdir -p /data/local/tmp/mrd-lx1-tuner"
adb push "${MOD_SRC}/module.prop" /data/local/tmp/mrd-lx1-tuner/module.prop
adb push "${MOD_SRC}/service.sh" /data/local/tmp/mrd-lx1-tuner/service.sh

echo "[*] Installing into ${MOD_DST} via MagiskSU..."
adb shell "su -c sh" <<'EOF'
set -e
mkdir -p /data/adb/modules/mrd-lx1-tuner
cp /data/local/tmp/mrd-lx1-tuner/module.prop /data/adb/modules/mrd-lx1-tuner/module.prop
cp /data/local/tmp/mrd-lx1-tuner/service.sh /data/adb/modules/mrd-lx1-tuner/service.sh
chmod 0644 /data/adb/modules/mrd-lx1-tuner/module.prop
chmod 0755 /data/adb/modules/mrd-lx1-tuner/service.sh
rm -rf /data/local/tmp/mrd-lx1-tuner
ls -la /data/adb/modules/mrd-lx1-tuner
EOF

echo "[+] Installed! Reboot the device to apply persistently (or run /data/adb/modules/mrd-lx1-tuner/service.sh now as root)."

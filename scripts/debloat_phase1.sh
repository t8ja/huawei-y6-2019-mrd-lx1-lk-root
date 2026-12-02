#!/usr/bin/env bash
# Phase 1 EMUI 9.1 debloat for Huawei Y6 2019 (MRD-LX1)
# Disables Huawei login/account, AppGallery, Cloud, Push, Tips, and Clone bloat.
# Reversible with: ./scripts/restore_packages.sh <package>
set -euo pipefail

PACKAGES=(
  com.huawei.hwid
  com.huawei.appmarket
  com.huawei.android.hsf
  com.huawei.android.pushagent
  com.huawei.hicloud
  com.huawei.hifolder
  com.huawei.contacts.sync
  com.huawei.phoneservice
  com.huawei.himovie.overseas
  com.huawei.android.tips
  com.huawei.autoinstallapkfrommcc
  com.huawei.android.hwupgradeguide
  com.huawei.android.chr
  com.hicloud.android.clone
)

echo "[*] Disabling Phase 1 Huawei bloat packages via ADB..."
for pkg in "${PACKAGES[@]}"; do
  if adb shell pm list packages | tr -d '\r' | grep -qx "package:${pkg}"; then
    if out=$(adb shell pm disable-user --user 0 "${pkg}" 2>&1); then
      echo "  [+] ${pkg}: ${out}"
    else
      echo "  [!] ${pkg}: ${out}"
    fi
  else
    echo "  [-] ${pkg}: not installed (skipped)"
  fi
done
echo "[*] Done."

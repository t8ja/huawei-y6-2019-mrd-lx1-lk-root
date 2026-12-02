#!/usr/bin/env bash
# Phase 2 EMUI 9.1 debloat for Huawei Y6 2019 (MRD-LX1)
# Safe telemetry / companion / unused preinstalled apps.
# Deliberately keeps:
#   - com.android.chrome (sole WebView provider on stock EMUI 9.1)
#   - com.touchtype.swiftkey (sole stock keyboard)
#   - powergenie, systemmanager, thememanager, launcher, ims, hwddmp, dsdscardmanager
# Reversible with: ./scripts/restore_packages.sh <package>
set -euo pipefail

# Core safe Round 2A packages (Huawei telemetry / legacy services / demos)
PACKAGES_SAFE=(
  com.huawei.hiview
  com.huawei.hiviewtunnel
  com.huawei.bd
  com.huawei.android.hwaps
  com.huawei.android.karaoke
  com.huawei.gameassistant
  com.huawei.parentcontrol
  com.huawei.compass
  com.huawei.mirror
  com.huawei.hitouch
  com.huawei.vassistant
  com.huawei.search
  com.huawei.iaware
  com.huawei.imedia.sws
  com.huawei.HwMultiScreenShot
  com.huawei.hwstartupguide
  com.huawei.wallet
  com.huawei.health
  com.huawei.KoBackup
  com.huawei.android.totemweather
)

# Optional Round 2B packages (Google bloat — pass --include-google to also disable these)
PACKAGES_GOOGLE=(
  com.google.android.apps.tachyon
  com.google.android.videos
  com.google.android.music
  com.google.android.apps.docs
  com.google.android.apps.photos
  com.google.android.feedback
  com.google.android.partnersetup
  com.google.android.printservice.recommendation
  com.android.partnerbrowsercustomizations.tmobile
)

TARGET=("${PACKAGES_SAFE[@]}")
if [[ "${1:-}" == "--include-google" ]]; then
  TARGET+=("${PACKAGES_GOOGLE[@]}")
fi

echo "[*] Disabling Phase 2 bloat packages via ADB..."
for pkg in "${TARGET[@]}"; do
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
echo "[*] Done. (Pass --include-google to also disable optional Google media/Duo/Docs apps.)"

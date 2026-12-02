#!/usr/bin/env bash
# Set Android UI animation scales (default: 0.5 for snappier feel on MT6761).
# Usage: ./scripts/tune_animations.sh [scale]   (e.g. 0.5 or 1.0 to restore)
set -euo pipefail

SCALE="${1:-0.5}"
adb shell settings put global window_animation_scale "${SCALE}"
adb shell settings put global transition_animation_scale "${SCALE}"
adb shell settings put global animator_duration_scale "${SCALE}"
echo "[+] Animation scales set to ${SCALE}"

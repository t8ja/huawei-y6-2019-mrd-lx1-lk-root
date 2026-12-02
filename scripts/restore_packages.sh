#!/usr/bin/env bash
# Re-enable one or more previously disabled packages on Huawei Y6 2019 (MRD-LX1).
# Usage: ./scripts/restore_packages.sh com.example.pkg1 [com.example.pkg2 ...]
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "Usage: $0 <package.name> [package.name ...]" >&2
  echo "Tip: list disabled packages with: adb shell pm list packages -d" >&2
  exit 1
fi

for pkg in "$@"; do
  adb shell pm enable --user 0 "${pkg}"
done

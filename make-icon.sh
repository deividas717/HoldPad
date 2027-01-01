#!/bin/bash
# Draws AppIcon.icns from make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/AppIcon.iconset"
xcrun swiftc make-icon.swift -o "$WORK/make-icon"
for s in 16 32 128 256 512; do
  "$WORK/make-icon" "$s" "$WORK/AppIcon.iconset/icon_${s}x${s}.png"
  "$WORK/make-icon" "$((s * 2))" "$WORK/AppIcon.iconset/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$WORK/AppIcon.iconset" -o AppIcon.icns

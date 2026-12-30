#!/bin/sh
# Rebuilds Resources/AppIcon.icns from scripts/make-icon.swift.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
swift scripts/make-icon.swift "$work/1024.png"
mkdir "$work/AppIcon.iconset"
for s in 16 32 128 256 512; do
    sips -z $s $s "$work/1024.png" --out "$work/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) "$work/1024.png" --out "$work/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$work/AppIcon.iconset" -o Resources/AppIcon.icns
cp "$work/1024.png" docs/icon.png

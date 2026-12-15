#!/bin/bash
# Regenerates scripts/AppIcon.icns from the repo's logo.png.
# Run this whenever logo.png changes, then ./scripts/build_app.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f logo.png ]; then
    echo "logo.png not found in repo root." >&2
    exit 1
fi

ICONSET="build/Tock.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"

for size in 16 32 128 256 512; do
    sips -z "$size" "$size" logo.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" logo.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
# 512@2x is the 1024 marketing size.
sips -z 1024 1024 logo.png --out "$ICONSET/icon_512x512@2x.png" >/dev/null

iconutil -c icns "$ICONSET" -o scripts/AppIcon.icns
rm -rf "$ICONSET"
# Keep the in-app/tray logo resource in sync (bundled via Package.swift resources).
mkdir -p Sources/Tock/Resources
cp logo.png Sources/Tock/Resources/logo.png
echo "Wrote scripts/AppIcon.icns from logo.png"

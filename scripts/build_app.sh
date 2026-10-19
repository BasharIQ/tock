#!/bin/bash
# Builds Tock.app from source (release configuration, ad-hoc signed).
# Usage: ./scripts/build_app.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${DEVELOPER_DIR:-}" ] && [ "$(xcode-select -p)" = "/Library/Developer/CommandLineTools" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

VERSION="${VERSION:-1.0.0}"
BUILD_FLAGS=(-c release --arch arm64 --arch x86_64)
swift build "${BUILD_FLAGS[@]}"
BIN_PATH="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)"

APP="build/Tock.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH/Tock" "$APP/Contents/MacOS/Tock"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Tock</string>
    <key>CFBundleDisplayName</key>
    <string>Tock</string>
    <key>CFBundleIdentifier</key>
    <string>com.bashar.tock</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleExecutable</key>
    <string>Tock</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Bashar. MIT License.</string>
</dict>
</plist>
EOF

echo -n "APPL????" > "$APP/Contents/PkgInfo"

# Tray/app logo at runtime: Bundle.main looks up logo.png in Resources.
if [ -f "Sources/Tock/Resources/logo.png" ]; then
    cp "Sources/Tock/Resources/logo.png" "$APP/Contents/Resources/logo.png"
    echo "Bundled logo.png"
elif [ -f "logo.png" ]; then
    cp "logo.png" "$APP/Contents/Resources/logo.png"
    echo "Bundled logo.png (from repo root)"
fi

if [ -d "Sources/Tock/Resources/Fonts" ]; then
    cp -R "Sources/Tock/Resources/Fonts" "$APP/Contents/Resources/Fonts"
    echo "Bundled fonts"
fi

# Optional icon: drop your AppIcon.icns into scripts/ (or Resources/) to bundle it.
ICONSRC=""
for candidate in scripts/AppIcon.icns Resources/AppIcon.icns; do
    if [ -f "$candidate" ]; then ICONSRC="$candidate"; break; fi
done
if [ -n "$ICONSRC" ]; then
    cp "$ICONSRC" "$APP/Contents/Resources/AppIcon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist"
    echo "Bundled icon from $ICONSRC"
else
    echo "No AppIcon.icns found — building without an icon (drop scripts/AppIcon.icns and rebuild)."
fi

codesign --force --sign - "$APP"
echo "Built $APP"

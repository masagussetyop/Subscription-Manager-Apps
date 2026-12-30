#!/bin/sh
# Builds build/SubscriptionManager.app (notifications need a real app bundle).
set -eu
cd "$(dirname "$0")/.."
swift build -c release
app=build/SubscriptionManager.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/SubscriptionManager" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
# SwiftPM records the deployment target as the SDK version, which makes macOS draw the old pre-26 look.
bin="$app/Contents/MacOS/SubscriptionManager"
vtool -set-build-version macos 14.0 "$(xcrun --show-sdk-version)" -replace -output "$bin" "$bin"
mkdir -p "$app/Contents/Resources"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
if [ -d Resources/Logos ]; then
    mkdir -p "$app/Contents/Resources"
    cp -R Resources/Logos "$app/Contents/Resources/"
fi
codesign --force --sign - "$app"
echo "Selesai: $app"

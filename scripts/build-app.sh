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
if [ -d Resources/Logos ]; then
    mkdir -p "$app/Contents/Resources"
    cp -R Resources/Logos "$app/Contents/Resources/"
fi
codesign --force --sign - "$app"
echo "Selesai: $app"

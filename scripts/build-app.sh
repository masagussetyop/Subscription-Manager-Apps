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
# The desktop widget is an app extension inside the app.
widget="$app/Contents/PlugIns/SubscriptionWidget.appex"
mkdir -p "$widget/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/SubscriptionWidget" "$widget/Contents/MacOS/"
cp Resources/Widget-Info.plist "$widget/Contents/Info.plist"
vtool -set-build-version macos 14.0 "$(xcrun --show-sdk-version)" -replace -output \
    "$widget/Contents/MacOS/SubscriptionWidget" "$widget/Contents/MacOS/SubscriptionWidget"
codesign --force --sign - --entitlements Resources/Widget.entitlements "$widget"
codesign --force --sign - "$app"
echo "Selesai: $app"

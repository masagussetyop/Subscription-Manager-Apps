#!/bin/sh
# Builds a universal app and packs it into build/SubscriptionManager.dmg.
set -eu
cd "$(dirname "$0")/.."
UNIVERSAL=1 ./scripts/build-app.sh
# No version in the name, so the "latest release" download link never changes.
dmg="build/SubscriptionManager.dmg"
stage=build/dmg
rm -rf "$stage" "$dmg"
mkdir -p "$stage"
cp -R build/SubscriptionManager.app "$stage/"
ln -s /Applications "$stage/Applications"
hdiutil create -volname "Subscription Manager" -srcfolder "$stage" -ov -format UDZO "$dmg" >/dev/null
rm -rf "$stage"
echo "Selesai: $dmg"

#!/bin/sh
# Type-checks the files the iPhone app shares with the Mac app, without needing the Xcode project.
set -eu
cd "$(dirname "$0")/.."
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
triple=arm64-apple-ios17.0-simulator
swift build --target SubscriptionCore --triple $triple --sdk "$sdk" --scratch-path .build/ios >/dev/null
modules=$(dirname "$(find .build/ios -name SubscriptionCore.swiftmodule | head -1)")
cd Sources/SubscriptionManager
xcrun --sdk iphonesimulator swiftc -typecheck -target $triple -swift-version 5 -module-name SubscriptionManager -I "../../$modules" \
    AppState.swift Backup.swift BackupSettings.swift CalendarSync.swift ImportStore.swift Labels.swift LogoStore.swift MethodDraft.swift \
    NotificationScheduler.swift Persistence.swift RateStore.swift ReleaseNotes.swift SubscriptionDraft.swift Trash.swift
echo "iOS: ok"

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SubscriptionManager",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SubscriptionCore"),
        .testTarget(name: "SubscriptionCoreTests", dependencies: ["SubscriptionCore"]),
    ],
    swiftLanguageModes: [.v5]
)

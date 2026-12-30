// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SubscriptionManager",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SubscriptionCore"),
        .executableTarget(name: "SubscriptionManager", dependencies: ["SubscriptionCore"]),
        .testTarget(name: "SubscriptionCoreTests", dependencies: ["SubscriptionCore"]),
        .testTarget(name: "SubscriptionManagerTests", dependencies: ["SubscriptionManager", "SubscriptionCore"]),
    ],
    swiftLanguageModes: [.v5]
)

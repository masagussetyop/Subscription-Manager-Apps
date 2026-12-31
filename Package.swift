// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SubscriptionManager",
    platforms: [.macOS(.v14), .iOS(.v17)],
    // The iPhone project in iOS/ links the logic as a library.
    products: [.library(name: "SubscriptionCore", targets: ["SubscriptionCore"])],
    targets: [
        .target(name: "SubscriptionCore"),
        .executableTarget(name: "SubscriptionManager", dependencies: ["SubscriptionCore"]),
        // Packaged as an app extension by scripts/build-app.sh.
        .executableTarget(name: "SubscriptionWidget", dependencies: ["SubscriptionCore"],
                          swiftSettings: [.unsafeFlags(["-application-extension"])],
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])]),
        .testTarget(name: "SubscriptionCoreTests", dependencies: ["SubscriptionCore"]),
        .testTarget(name: "SubscriptionManagerTests", dependencies: ["SubscriptionManager", "SubscriptionCore"]),
    ],
    swiftLanguageModes: [.v5]
)

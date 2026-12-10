// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProstoTok",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "ProstoTokPatcher", targets: ["ProstoTokPatcher"]),
        .library(name: "ProstoTokCore", targets: ["ProstoTokCore"]),
        .library(name: "ProstoTokDesignSystem", targets: ["ProstoTokDesignSystem"]),
        .library(name: "ProstoTokMedia", targets: ["ProstoTokMedia"]),
        .library(name: "ProstoTokFeed", targets: ["ProstoTokFeed"]),
        .library(name: "ProstoTokProfile", targets: ["ProstoTokProfile"]),
        .library(name: "ProstoTokSettings", targets: ["ProstoTokSettings"]),
        .library(name: "ProstoTokBackend", targets: ["ProstoTokBackend"])
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.21")
    ],
    targets: [
        .target(name: "ProstoTokPatcher", dependencies: ["ZIPFoundation"], path: "Sources/ProstoTokPatcher"),
        .testTarget(name: "ProstoTokPatcherTests", dependencies: ["ProstoTokPatcher", "ZIPFoundation"], path: "Tests/ProstoTokPatcherTests"),
        .target(name: "ProstoTokCore"),
        .target(name: "ProstoTokDesignSystem", dependencies: ["ProstoTokCore"]),
        .target(name: "ProstoTokMedia", dependencies: ["ProstoTokCore"]),
        .target(name: "ProstoTokFeed", dependencies: ["ProstoTokCore", "ProstoTokDesignSystem", "ProstoTokMedia"]),
        .target(name: "ProstoTokProfile", dependencies: ["ProstoTokCore", "ProstoTokDesignSystem"]),
        .target(name: "ProstoTokSettings", dependencies: ["ProstoTokCore", "ProstoTokDesignSystem"]),
        .target(name: "ProstoTokBackend"),
        .testTarget(name: "ProstoTokCoreTests", dependencies: ["ProstoTokCore", "ProstoTokFeed"])
    ]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProstoTok",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "ProstoTokCore", targets: ["ProstoTokCore"]),
        .library(name: "ProstoTokDesignSystem", targets: ["ProstoTokDesignSystem"]),
        .library(name: "ProstoTokMedia", targets: ["ProstoTokMedia"]),
        .library(name: "ProstoTokFeed", targets: ["ProstoTokFeed"]),
        .library(name: "ProstoTokProfile", targets: ["ProstoTokProfile"]),
        .library(name: "ProstoTokSettings", targets: ["ProstoTokSettings"]),
        .library(name: "ProstoTokBackend", targets: ["ProstoTokBackend"])
    ],
    targets: [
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

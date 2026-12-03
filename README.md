# Prosto Tok for iOS

Independent iOS implementation of **Prosto Tok**, developed alongside the Android project.

The goal is feature parity where the platforms and available integrations allow it. The iOS app will use native Apple technologies and a shared product specification, not attempt to run Android code or transplant Android hooks.

## Repositories

- Android: [eldar2013/Prosto-Tok](https://github.com/eldar2013/Prosto-Tok)
- iOS: this repository

## Project status

**Stage: architecture and parity audit.** This repository currently contains the initial Swift Package module skeleton and engineering documentation. It is not yet a complete, installable iOS app.

## Technology direction

- Swift 6
- SwiftUI for the interface
- AVFoundation / AVKit for media playback and capture
- PhotosUI and the system document picker for user-selected media
- Swift Concurrency for asynchronous work
- Swift Package Manager for modular code
- XCTest for unit and integration tests

The deployment target is initially iOS 17. Revisit it only when a required feature or device-support decision justifies doing so.

## Architecture

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for module boundaries and dependency rules.

## Android feature parity

See [docs/FEATURE_PARITY.md](docs/FEATURE_PARITY.md). Features are deliberately marked **Needs audit** until they have been checked against the current Android source and verified on-device. Similar-looking features are not automatically equivalent.

## Roadmap

See [docs/ROADMAP.md](docs/ROADMAP.md) for the implementation sequence.

## Important platform boundary

MargyT's Android-side implementation, including DEX/Smali patching and Android runtime hooks, cannot be copied directly into iOS. iOS requires native implementations and is subject to code signing, sandboxing, and platform API restrictions. The project will distinguish native iOS features from features that depend on modifying or integrating with the TikTok client.

## Development

Open the package in Xcode or build it with Swift Package Manager on macOS:

```sh
swift build
swift test
```

An Xcode application target, signing configuration, app bundle identifiers, and distribution workflow will be added when the first app shell is implemented. No signing credentials or private keys belong in this repository.

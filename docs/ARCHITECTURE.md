# iOS Architecture

## Product direction

Prosto Tok for iOS is a native implementation of the Prosto Tok product. Android and iOS should share product behavior, terminology, settings semantics, and interaction rules. Platform-specific implementation details remain native.

The iOS port is not an Android emulator and will not contain Java, Kotlin, DEX, or Smali runtime code.

## Technology choices

| Concern | Initial choice | Notes |
|---|---|---|
| UI | SwiftUI | UIKit may be used behind focused adapters where SwiftUI is insufficient |
| Language | Swift 6 | Strict concurrency should be adopted deliberately |
| Media playback | AVFoundation / AVKit | Native playback lifecycle, buffering, audio session, and PiP where supported |
| Media selection | PhotosUI / UniformTypeIdentifiers | Request only the access the user grants |
| Async work | async/await, actors | Avoid shared mutable global state |
| Persistence | SwiftData or a small persistence adapter | Choose after settings and cache requirements are specified |
| Networking | URLSession behind protocols | No undocumented private TikTok endpoints assumed |
| Tests | XCTest | Unit tests first, then device-level integration tests |

Initial minimum deployment target: iOS 17. This is a starting decision, not a promise that every future feature will support every iOS 17 device.

## Package layout

- **ProstoTokCore**: shared domain models, identifiers, app configuration, and cross-feature contracts. No UI framework dependency.
- **ProstoTokDesignSystem**: colors, typography, spacing, reusable controls, and design tokens.
- **ProstoTokMedia**: media abstractions and platform-facing playback/capture adapters.
- **ProstoTokFeed**: feed presentation state, feed domain logic, and feed UI.
- **ProstoTokProfile**: profile presentation and profile-related domain logic.
- **ProstoTokSettings**: settings models, persistence contracts, and settings UI.

The future Xcode app target will compose these modules. It should remain a thin composition root.

## Dependency rules

1. Feature modules may depend on Core and DesignSystem.
2. Core must not depend on feature modules or UI frameworks.
3. Media-specific Apple APIs stay inside ProstoTokMedia or narrowly scoped platform adapters.
4. Features depend on protocols, not concrete networking or persistence implementations.
5. Cross-feature navigation is coordinated by the app shell, not by importing one feature's internal implementation into another.
6. No global mutable singleton for view ownership, playback state, or user settings.
7. Keep Android parity identifiers stable in documentation and tests, even when iOS implementation differs.

## Feature structure

Each substantial feature should separate:
- Domain: models, rules, and use cases.
- Data: repositories and persistence/network adapters.
- Presentation: SwiftUI views and view models.
- Tests: domain tests and presentation-state tests.

Do not create layers that merely forward every call. Add abstractions where they protect a platform boundary, isolate a dependency, or make behavior testable.

## Media/feed lifecycle

The feed must own a clear playback coordinator. It should:
- Play only the active item unless product requirements explicitly say otherwise.
- Pause on app backgrounding, navigation away, interruptions, and loss of visibility.
- Release observers and player resources deterministically.
- Respect mute, looping, and autoplay settings.
- Avoid retaining an unbounded number of decoded videos or player instances.
- Handle audio-session interruptions and route changes.

## Settings

Settings should have typed keys, defaults, validation, and migration behavior. A setting's meaning must match Android even if its storage mechanism differs. Do not scatter raw UserDefaults keys throughout views.

## Security and privacy

- Keep tokens, signing certificates, provisioning profiles, and API secrets out of Git.
- Use Keychain for secrets if the app later needs them.
- Request Photos, camera, microphone, and notification permissions only when the related feature is invoked.
- Explain permission use in user-facing copy.
- Do not rely on private or undocumented TikTok APIs as a core product dependency.

## Current limitations

This package is an architectural skeleton, not a finished application. It has no Xcode app target, app icon, signing setup, backend, or functional TikTok integration yet. Those will be added only after the product requirements and platform feasibility are audited.

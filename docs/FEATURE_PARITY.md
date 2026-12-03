# Android / iOS Feature Parity

This is the source of truth for feature-by-feature parity. A feature is not complete because a screen exists: behavior, settings, edge cases, and tests must also match.

## Status definitions

- **Needs audit**: inspect current Android implementation and verify actual behavior.
- **Planned**: requirements are understood, implementation has not started.
- **In progress**: implementation is underway.
- **Implemented**: code exists on iOS, but parity is not yet fully verified.
- **Verified**: tested on supported devices and compared against the Android behavior.
- **Blocked**: platform, API, legal, or external dependency prevents the intended behavior.

## Initial matrix

| Area | Capability | Android reference | iOS plan | Status |
|---|---|---|---|---|
| Product foundation | App navigation and screen structure | Prosto Tok Android | Native SwiftUI app shell | Needs audit |
| Feed | Vertical, swipe-based feed | Prosto Tok / MargyT-derived behavior where present | SwiftUI feed with native media playback | Needs audit |
| Playback | Play, pause, loop, mute, autoplay | Android implementation and settings | AVPlayer-based coordinator | Needs audit |
| Media | Select local videos/photos | Android implementation | PhotosUI / document picker | Needs audit |
| Profile | Avatar display and profile presentation | Android implementation | Native profile feature | Needs audit |
| Avatar customization | Shape, contour, animation, and related options | Inspect MargyT and Prosto Tok changes | Native rendering implementation where feasible | Needs audit |
| Settings | Setting names, defaults, persistence, reset behavior | Android settings source | Typed settings store with matching semantics | Needs audit |
| Gestures | Swipe, tap, long press, navigation gestures | Android interaction behavior | Native SwiftUI gestures with equivalent outcomes | Needs audit |
| Appearance | Theme, colors, typography, layout | Android UI and customization | Shared design specification, native rendering | Needs audit |
| Network content | Online feed or remote content | Verify source and permitted integration | Only documented/authorized APIs or owned backend | Needs audit |
| Notifications | User notifications and preferences | Android implementation | UserNotifications, subject to permission | Needs audit |
| Accessibility | VoiceOver, Dynamic Type, contrast, reduced motion | Android accessibility behavior | Native iOS accessibility | Planned |
| Import/export | Backup or transfer of settings | Android implementation | Document/share APIs and versioned format | Planned |

## Audit rules

For every row, record:
1. Android source file(s), commit SHA, and the exact behavior.
2. User-visible controls and default values.
3. Persistence format and migration behavior.
4. Platform dependencies or external services.
5. iOS implementation decision.
6. Tests and device verification evidence.

Do not mark a row Verified until the same scenario has been exercised on Android and iOS. Record intentional platform differences explicitly rather than hiding them.

## Important distinction: MargyT vs Prosto Tok

Track three origins separately:
- Original MargyT behavior.
- Prosto Tok modifications layered on top of MargyT.
- New Prosto Tok product features not present in MargyT.

The current Android default-branch README describes a standalone Android app and does not itself document the full MargyT feature set. The current source tree must therefore be audited before this matrix is treated as a definitive feature inventory. Prior inspected changes to MargyT-related code are useful leads, not proof of what is currently shipped on the default branch.

## iOS feasibility labels

Use **Native** when iOS can implement the feature using public Apple APIs.
Use **Alternative** when the user-visible outcome can be reproduced but the internal mechanism must differ.
Use **Blocked** when the feature requires unavailable private APIs, unsupported modification of another app, or capabilities iOS does not expose.

Do not promise a 1:1 port of Android injection or patching mechanisms. Aim for parity of user-visible behavior where technically and legally feasible.

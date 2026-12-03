# Android / iOS Feature Parity

This is the source of truth for feature-by-feature parity. A feature is not complete because a screen exists: behavior, settings, edge cases, and tests must also match.

The Android baseline is the working branch `work/prostotok-margyt-adaptation`, not the Android repository's minimal `main` branch. The current source audit is in [ANDROID_AUDIT.md](ANDROID_AUDIT.md), pinned to Android commit `13d5315d4a65a368a136da0c839ba7a93e8602ea`.

## Status definitions

- **Needs audit**: inspect current Android implementation and verify actual behavior.
- **Planned**: requirements are understood, implementation has not started.
- **Implemented**: code exists on iOS, but parity is not yet fully verified.
- **Verified**: tested on supported devices and compared against the Android behavior.
- **Alternative**: user-visible outcome can be reproduced, but not with the Android mechanism.
- **Blocked**: platform, API, legal, or external dependency prevents the intended behavior.

## Initial parity matrix

| Area | Capability | Android reference / evidence | iOS direction | Status |
|---|---|---|---|---|
| Product foundation | App navigation and screen structure | MargyT settings row inserted into TikTok settings; injected SettingsActivity | Native SwiftUI app shell, independent of TikTok process | Needs audit |
| Feed | Feed list filtering | Active `rewrite_feed_items`; `Feed.java` | Native filter engine for app-owned feed entries | Implemented |
| Feed | Hide ads, LIVE, photos, videos, blocked authors/cards | `Feed.java`, `FeedBlacklist.java`; confirmed defaults off, bounded lists | Pure iOS feed filter engine; native settings UI; applies only to Prosto Tok-owned feed entries | Implemented |
| Playback | TikTok player controls and player feature hooks | Many source modules exist; broad model rewrites are not enabled in current build config | AVPlayer for media owned/available to this app | Needs audit |
| Media | Save/download TikTok media and remove watermarks | MargyT source contains download modules; current active rewrite set does not establish full enablement | Only user-owned/licensed media and authorized sources | Blocked |
| Media | Local media import and playback | Main branch has ExoPlayer local-file prototype, not the mod baseline | PhotosUI, file importer, AVPlayer | Native |
| Offline | Extra offline download counts and custom count | Active `rewrite_offline_choices`; `OfflineChoices.java` | No TikTok offline-sheet integration; own-app offline queue if required | Alternative |
| Comments | Saved comments settings/library | Added through `OfflineChoices.row`; implementation in `OfflineComments.java` | Own-app notes/archive only; no access to TikTok private comments | Alternative |
| Profile | Avatar masks and story-ring shapes | Active `rewrite_avatar_shapes`; `AvatarShape.java`, `Repost.java` | Native SwiftUI/Core Graphics shape rendering for Prosto Tok profiles | Alternative |
| Profile | Avatar spin/rotation and animation | Present in source; exact runtime path needs verification | Native animation if confirmed requirement | Needs audit |
| Profile | Profile layout, gradients, badges, friend avatars | Source modules exist; not proven active in current build | Reimplement only confirmed product requirements | Needs audit |
| Settings | Feed settings screen, defaults and persistence | Android settings toggles; native `@AppStorage` settings | SwiftUI settings screen with persistent feed controls | Implemented |
| Appearance | Accent, themes, fonts, emoji packs, custom styles | MargyT source modules and `docs/mtui.md` | Native SwiftUI design tokens and theme engine | Alternative |
| Region | Change Android carrier/SIM/network metadata answers | Active `rewrite_smali`; `Region.java` | Cannot spoof iOS carrier/system identity with public APIs | Blocked |
| Account | Google sign-in browser fallback after APK resigning | Active `force_false` compatibility patch | Use supported native OAuth for an app-owned account, if needed | Alternative |
| Messaging | Automated streak messages/stickers | `Streaks.java` source; not in active rewrite list | No TikTok private messaging/service integration | Blocked |
| Plugins | Load arbitrary DEX plugins inside TikTok | `Plugins.java`, `docs/plugins.md` | Arbitrary in-process executable plugin loading is not an App Store-compatible design | Blocked |
| Diagnostics | Diary, diagnostics, crash consent/reports | Margyt source modules | Native diagnostics with explicit privacy controls | Alternative |
| Backup | Export/import allow-listed settings | `Backup.java` | Versioned JSON export/import using Files and Share APIs | Native |
| Companion | Android APK patcher | `patcher/` Kotlin app | No equivalent iOS TikTok APK patcher | Blocked |
| Online content | TikTok For You, account, profile, comments and inbox services | Depends on TikTok APK and private app/server integration | No private TikTok API assumption; requires authorized API or own backend | Blocked |
| Accessibility | VoiceOver, Dynamic Type, contrast, reduced motion | Android accessibility behavior needs audit | Native iOS accessibility | Planned |

## Confirmed active Android rewrite scope

At the audited Android revision, the active rewrite coordinator enables:
- Settings-row insertion.
- Google Play Services availability fallback.
- Offline download choice extensions and saved-comment entry points.
- Selected telephony region metadata calls.
- Feed-list filtering.
- Avatar shape/story-ring hooks.

The presence of other MargyT Java classes or rewrite functions does not prove that they are wired into the current Prosto Tok build. See [ANDROID_AUDIT.md](ANDROID_AUDIT.md) for the distinction and source paths.

## Origin tracking

For every capability, track three origins separately:
1. Original MargyT upstream behavior.
2. Prosto Tok modifications layered on top.
3. New Prosto Tok product features.

Do not silently label an upstream feature as a Prosto Tok original, or a dormant source module as an enabled feature.

## Audit and verification rules

For every feature, record:
1. Android source file(s), exact commit SHA, and the active hook/build path.
2. User-visible controls, default values, account/device scope, and persistence keys.
3. Behavior, edge cases, and relevant permissions.
4. Platform dependencies and external services.
5. iOS Native / Alternative / Blocked decision.
6. Tests and device verification evidence.

Do not mark a row Verified until the same scenario has been exercised on Android and iOS. Record intentional platform differences explicitly rather than hiding them.

## iOS feasibility labels

Use **Native** when iOS can implement the feature using public Apple APIs.
Use **Alternative** when the user-visible outcome can be reproduced but the internal mechanism must differ.
Use **Blocked** when the feature requires unavailable private APIs, unsupported modification of another app, or capabilities iOS does not expose.

Do not promise a 1:1 port of Android injection or patching mechanisms. Aim for parity of user-visible behavior where technically and legally feasible. A standalone iOS app cannot simply inherit TikTok's authenticated feed, account session, messaging services, or server feature flags.


## First iOS implementation (2026-12-03)

The first behavior slice is now implemented in source:
- `FeedFilterSettings` is a typed, Codable, Sendable settings model with Android-compatible age presets and list bounds.
- `FeedFilter` applies content-kind, author, card-type, and relative-age filters deterministically.
- Own posts are preserved against author/card filters; stories, unknown entries, and entries without timestamps are not accidentally removed.
- `ProstoTokSettingsView` exposes the confirmed feed switches and age filter using persistent `@AppStorage` keys.
- Unit tests cover defaults, each content filter, own-post/story handling, age boundaries, pass-through behavior, and list limits.

This is app-owned feed functionality, not a connection to TikTok's private For You feed. The settings view is a SwiftUI module view and still needs an Xcode app target/navigation host before it is runnable as an installed app. CI run: [iOS Package Checks](https://github.com/eldar2013/Prosto-Tok-iPhone-port/actions/runs/47169732389).

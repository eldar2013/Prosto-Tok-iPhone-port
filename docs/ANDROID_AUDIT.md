# Android Source Audit

Audit date: 2026-12-03

## Repositories and exact source revision

- Android repository: [eldar2013/Prosto-Tok](https://github.com/eldar2013/Prosto-Tok)
- Default branch: `main`, HEAD `842d5c33a2c1fe56b1700488b1ed5ee4ce0e6ec5`
- Actual MargyT adaptation branch: `work/prostotok-margyt-adaptation`
- Audited adaptation HEAD: `13d5315d4a65a368a136da0c839ba7a93e8602ea`
- Audited vendored MargyT source tree: `4101e4382d5f76d20d5e97d953fce4772b2ddd41`
- Vendored MargyT version file: `2.3.0`
- Upstream snapshot identifier recorded by the import workflow: `a0089402f266a67700432fdb56a36fe7e45da6a3`

The audit is tied to these immutable revisions. Re-check the branch head before using this inventory to implement a feature, because the Android project is actively changing.

## Critical branch distinction

The default `main` branch is a small standalone Android application. Its `MainActivity.java` uses AndroidX Media3 ExoPlayer and a document picker to play a user-selected local video. Its README accurately describes that minimal state.

The separate `work/prostotok-margyt-adaptation` branch is the actual mod project. It contains the vendored MargyT source, build/patching toolchain, injected Java code, Android patcher companion app, tests, server and website assets. The iOS port must use this branch as its Android behavior reference, not the current default branch.

Useful links:
- [Working branch](https://github.com/eldar2013/Prosto-Tok/tree/work/prostotok-margyt-adaptation)
- [Audited commit](https://github.com/eldar2013/Prosto-Tok/commit/13d5315d4a65a368a136da0c839ba7a93e8602ea)
- [Vendored MargyT README at audited revision](https://github.com/eldar2013/Prosto-Tok/blob/13d5315d4a65a368a136da0c839ba7a93e8602ea/vendor/margyt/README.md)
- [Prosto Tok README at audited revision](https://github.com/eldar2013/Prosto-Tok/blob/13d5315d4a65a368a136da0c839ba7a93e8602ea/README.MD)

## Repository shape

At the audited MargyT subtree revision, the tree contains approximately:
- 689 tracked files in the vendored source snapshot.
- 249 Java source files under `inject/java/cat/narezany/margyt` and its subpackages.
- 83 Python test modules/files named `tests/test_*.py`.
- A Python APK build/patching toolchain under `margyt/`.
- An Android Kotlin companion patcher under `patcher/`.
- A backend/bot and supporting services under `server/`.
- A static website and project assets.

These counts describe repository contents, not a count of features that are active in the generated APK.

## What the Android build actually does

MargyT is an APK patcher, not a conventional app rebuilt from a complete TikTok source tree. It takes a user-supplied universal TikTok APK, rewrites selected manifest/resource/DEX content, compiles injected Java to DEX, then repacks and signs the result.

The build:
- Expects a universal APK, not an APKS/split bundle.
- Keeps TikTok's package identifier, so the mod replaces rather than coexists with the official TikTok install.
- Is arm64-focused according to the vendored README.
- Uses bytecode/DEX rewrites instead of root or Xposed runtime hooks.
- Adds the Prosto Tok settings entry and legal/source notices.
- Has a separate Kotlin Android patcher app in `patcher/`; this companion is not the TikTok client itself.

The build workflow on the working branch downloads a TikTok APK from the Actions secret `TIKTOK_APK_URL`, runs `vendor/margyt/build.sh`, and uploads an APK artifact. No TikTok APK is stored in the repository.

## Important: source modules are not proof of enabled features

The vendored tree contains many feature classes inherited from MargyT. However, the active rewrite list in `vendor/margyt/margyt/dexpatch.py` is intentionally narrower than the complete MargyT source inventory.

At the audited revision, `rewrite_everything()` explicitly enables:
1. `rewrite_settings_row`: inserts the Prosto Tok settings row into TikTok settings.
2. `force_false`: changes the Play Services Google-auth availability check so TikTok can use its browser OAuth fallback after APK re-signing.
3. `rewrite_offline_choices`: adds offline video-count choices and custom count support; the injected `OfflineChoices` code also exposes saved-comment settings/library rows in the native offline sheet.
4. `rewrite_smali`: routes selected TelephonyManager country/operator reads through `Region`.
5. `rewrite_feed_items`: routes native feed-list reads through Prosto Tok feed filtering.
6. `rewrite_avatar_shapes`: installs the selected avatar shape/story-ring hooks and the owner/root hooks needed for avatar drawing.

The function's comments state that broad MargyT model rewrites are not enabled for Prosto Tok. Other rewrite functions exist in the file but are not automatically active just because their implementation or corresponding Java class is present.

There is also a stale, contradictory comment in `margyt/build.py` saying that only the legal-notices settings-row hook is retained. The actual `dexpatch.rewrite_everything()` implementation is the more direct source of truth for enabled rewrites at this revision. This comment should be reconciled in the Android project, but this iOS audit does not modify it.

## Confirmed active behavior at the audited revision

### Feed filters

Source: `inject/java/cat/narezany/margyt/Feed.java`; hook: `rewrite_feed_items()`.

The feed hook routes native feed-list access through Prosto Tok filtering. The implementation has settings/logic for:
- Hide ads.
- Hide LIVE rooms.
- Hide photo-mode posts.
- Hide ordinary videos.
- Exclude selected authors and recommendation-card types through `FeedBlacklist.java` (bounded to 50 author UIDs and 32 card types in the inspected implementation).
- Exclude posts older than a selected relative age through `FeedDates.java`: off, 6, 12, 24, 48, 72, 120 or 168 hours.

The feed filter preserves the user's own posts. Unknown/unrecognized feed items are passed through rather than aggressively removed. Stories are explicitly not filtered in `Feed.without()`. Hashtag matching code exists in `Tags.java`, but `Tags.isEnabled()` currently returns false unconditionally, so hashtag blocking is dormant at this revision. A legacy suggestions preference is still read by the feed filter, but no current control for it was found in the inspected Prosto Tok home/settings path; treat it as an unresolved legacy behavior, not a confirmed user-facing feature.

Do not assume every filter is on by default. The basic page defaults switches off unless stored otherwise; date filtering defaults to off. Record actual persisted settings and device behavior before porting.

### Offline download choices and saved comments

Source: `inject/java/cat/narezany/margyt/OfflineChoices.java`.

The native offline sheet can receive extra choices for 480, 600, 800, 1200, 1500 and 2400 videos, plus a custom count from 1 to 10,000. The injected logic also adds entries to configure comment saving and open a saved-comments library. Older TikTok sheet layouts have a fallback path.

### Avatar appearance

Sources: `AvatarShape.java`, `Repost.java`, and related avatar/profile classes.

The active rewrite path redirects selected avatar mask and story-ring drawing operations to native Prosto Tok drawing code. The current visible shape list in `AvatarShape.ALL` is circle, square, clover, sun, cookie. The implementation also contains rotation/spin-related code; this needs a focused code-and-device verification before claiming every animation or bitmap-rotation path works. The current revision's `burst` handling is not in the `ALL` list, so it must not be presented as a selectable shape without fixing and testing it on Android first.

### Region metadata

Source: `Region.java`; active rewrite path: `rewrite_smali()`.

Selected Android telephony country/operator metadata calls are redirected through a Prosto Tok setting. This does not change the account's server-side store region, public IP address, or actual physical location. It is not equivalent to changing the iOS device carrier or system region.

### Settings entry, identity and legal notices

The build inserts a Prosto Tok row into TikTok's own Settings and privacy screen and injects a separate settings activity for the mod's own UI. The mod must retain MargyT's required author/legal notices under its additional terms.

### Sign-in compatibility

The build forces the Play Services Google provider to report unavailable so the app takes TikTok's existing browser-based OAuth fallback. This is a compatibility workaround for a re-signed Android APK, not a general Google-login feature to copy into iOS.

## MargyT source feature families found

The source inventory includes substantial implementations for:
- Appearance: accent/palette, themes, dynamic colors, fonts, emoji packs, custom UI styles, Material 3 / Liquid Glass / Fluent styling, gradients, glass effects, icons, animation and motion.
- Feed/player: feed filtering, feed dates, feed rails, player controls, seekbar, speed gestures, video stats/actions, loading and visual effects.
- Profile/avatar: avatar shapes, story rings, profile layout/head components, profile gradients, badges, friend avatars and repost-related UI.
- Comments/inbox: comment styling/selection/clipboard/links/limits, offline comment archive, inbox styling/folders, message timestamps, stickers and favorite stickers.
- Media/downloads: download quality and sheets, download tasks, gallery/media file handling, frame capture and media queues.
- Social extras: streak automation, repost-related UI, badges, share links/folders, notifications and social library.
- Extensibility: DEX plugins (`.mtp`), plugin catalog/editor/admin and a plugin API.
- Diagnostics/safety: diary/log, diagnostics, crash consent/reports, lag/performance probes and plugin safety warnings.
- Companion/backend: Android patcher, server/bot, site and update/catalog infrastructure.

**These are source families, not a promise that each one is active in the Prosto Tok APK built by the current rewrite configuration.** Each needs an enabled-hook check and Android runtime verification before it becomes a parity requirement.

## iOS feasibility implications

The Android mechanism is built around modifying another app's APK and rewriting DEX call sites. iOS does not provide an equivalent public workflow for modifying the installed TikTok app. Swift/SwiftUI code cannot be injected into TikTok's iOS process using the Android technique.

Likely paths:
- **Native:** reproduce product-owned UI and behavior inside a standalone Prosto Tok iOS app, using public Apple APIs.
- **Alternative:** reproduce a user-visible outcome with a different native mechanism, where the underlying capability is available.
- **Blocked:** direct TikTok process patching, Android DEX/Smali hooks, arbitrary in-process plugin loading, carrier/system identity spoofing, and calls to TikTok's private internal services.

A standalone iOS app cannot simply inherit TikTok's authenticated For You feed, private models, messaging services, or server feature flags. Any online experience needs a documented/authorized API or a service the project owns. This is a product boundary to resolve before implementation, not a small technical detail.

## Licensing and branding checkpoint

The vendored MargyT snapshot includes GPL-3.0 and `ADDITIONAL-TERMS.md`. The additional terms require prominent author/source notices in the mod settings and distinguish the MargyT name/icon from a derivative product's own branding. The README's old badge text is inconsistent with the GPL/additional-terms files; use the actual license files and obtain appropriate legal review before copying or redistributing code/assets.

The iOS implementation should prefer a clean native reimplementation of behavior and visual specifications rather than copying Android implementation code or assets. Track any code/assets intentionally reused and their exact license obligations.

## First settings UI pass

Source: `inject/java/cat/narezany/margyt/SettingsActivity.java`.

The settings navigation defines these groups/shelves:
- Appearance/style: interface style, Material 3 TikTok styling, theme, fonts, typing animation and motion blur.
- Profile: badges, frames, profile gradient, profile layout, account identifiers and repost-related controls.
- Feed/video: feed filters, simple feed, date filter, video/player options, FPS, sponsor controls, burn/dimming, motion and region.
- Utilities: downloads, clean links, backup, diagnostics and diary.
- Project: updates/channel, links and thanks.
- Plugins.
- Privacy/notifications: ghost mode, streaks and notifications.
- Experimental/fun effects: rubble, Tilcayo animation, screamers, Avariyka, lag and cat widget.

The Prosto Tok home screen shown by `homeMenu()` currently exposes four top-level destinations: **Основные**, **Оформление**, **О проекте**, and **Авторство и исходный проект**. The basic page exposes the region switch and feed toggles for hiding videos, photos, ads and LIVE. The appearance page exposes avatar shape customization.

The source's `shelvesOf()` explicitly hides the `downloads` and `sponsor` shelves in this Prosto Tok safe profile. Other shelves are conditional on the build variant. Do not treat every section in the large shared MargyT settings implementation as currently reachable in the Prosto Tok UI.

The shared settings implementation contains additional controls and code for:
- Native UI styles, loading indicator, navigation capsule, feed/profile/inbox MD3 styling and comment styling.
- AMOLED mode, dynamic wallpaper-derived colors, theme presets and per-role theme colors.
- Fonts, emoji packs, custom icons, frames and profile gradients.
- Badges and account display information.
- Feed filters, date-based filtering, simple-feed mode, playback speed/hold-to-speed lock, FPS choices, motion cues and dimming.
- Download controls, frame quality, saving avatars/stickers, backup import/export/reset.
- Plugins, streak automation and notifications.

These are source-defined controls, not all confirmed as reachable or enabled in the current Prosto Tok build. The safe profile and actual settings navigation decide reachability.

### Avatar controls clarified

The current settings UI exposes five selectable masks from `AvatarShape.ALL`: circle, square, clover, sun and cookie. It also exposes a separate **Вращать фото аватаров** switch and speed choices 1.00×, 1.25×, 1.75× and 2.00×. The bitmap-rotation drawing path still needs static call-site and real-device verification; the existence of the switch is not proof that every avatar bitmap path rotates correctly.

## Open audit items

- Record every reachable settings control, default, account scope, and persistence key; the first pass above is a navigation map, not a complete settings specification.
- Trace the enabled rewrite paths to their exact TikTok methods for the target APK version.
- Finish tracing `FeedBlacklist.java`, legacy suggestions preferences, and all feed-filter UI/persistence details.
- Verify avatar mask, spin and story-ring behavior on a real Android device; reconcile `burst` handling and bitmap draw hooks.
- Inspect the current working-branch build workflow and most recent successful APK artifact/log.
- Compare the current vendored MargyT source snapshot with its upstream source revision and separate upstream behavior from Prosto Tok modifications.
- Record screenshots and behavior videos for each active feature before designing the iOS equivalent.

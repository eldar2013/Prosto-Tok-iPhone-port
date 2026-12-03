# iOS Port Roadmap

## Phase 0: Foundation and Android audit

- [x] Create a dedicated iOS repository.
- [x] Establish Swift Package module boundaries.
- [x] Document platform constraints and parity rules.
- [x] Identify the correct Android working branch.
- [x] Pin an immutable Android/MargyT source revision for the first audit.
- [x] Inventory repository structure and the active DEX rewrite coordinator.
- [x] Create a first source-backed feature parity matrix.
- [ ] Audit every visible setting, default, account scope, and persistence key.
- [ ] Verify active Android behavior on a real device and capture reference screenshots.
- [ ] Compare the vendored MargyT snapshot with its upstream source and classify Prosto Tok-specific changes.
- [ ] Resolve the Android build.py comment that contradicts the actual active rewrite list.

The first audit is documented in [ANDROID_AUDIT.md](ANDROID_AUDIT.md). It is pinned to Android commit `13d5315d4a65a368a136da0c839ba7a93e8602ea`. The current Android `main` branch is only a local-video prototype; the mod baseline is `work/prostotok-margyt-adaptation`.

## Phase 1: Product specification

- [ ] Map every required Android screen, navigation path, setting, and interaction.
- [ ] Capture screenshots and short behavior recordings for reference.
- [ ] Separate MargyT upstream behavior from Prosto Tok modifications.
- [ ] Define iOS Native / Alternative / Blocked feasibility for every confirmed feature.
- [ ] Decide whether iOS is a standalone Prosto Tok media/social app or a more limited companion. Directly modifying the installed TikTok iOS app is not an available public-API path.
- [ ] Agree on shared design tokens and terminology.

## Phase 2: App shell

- [ ] Add an Xcode iOS application target.
- [ ] Add app lifecycle and navigation composition.
- [ ] Add design system and localization foundation.
- [ ] Add typed settings storage and migration tests.
- [ ] Add CI for build and unit tests on macOS.

## Phase 3: Core user experience

- [ ] Implement user-authorized media selection.
- [ ] Implement feed UI and playback lifecycle.
- [ ] Implement profile and avatar presentation.
- [ ] Implement settings UI and matching semantics for supported features.
- [ ] Add accessibility and performance tests.

## Phase 4: Advanced capabilities

- [ ] Implement each audited customization feature that is feasible on iOS.
- [ ] Integrate only supported, documented network services or a project-owned backend.
- [ ] Add backup/import/export if required.
- [ ] Verify backgrounding, interruptions, memory pressure, and supported devices.

## Phase 5: Parity and release readiness

- [ ] Run the same applicable scenario checklist on Android and iOS.
- [ ] Resolve or document every intentional difference and blocked capability.
- [ ] Add UI regression tests and release automation.
- [ ] Configure signing and distribution outside the repository.
- [ ] Prepare privacy disclosures and App Store compliance review.

## Working rule

Do not start a feature from its name alone. First establish how it behaves on Android, whether it is enabled in the current APK build, which parts are MargyT upstream, which parts are Prosto Tok changes, and what iOS can legitimately reproduce.

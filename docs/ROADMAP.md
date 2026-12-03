# iOS Port Roadmap

## Phase 0: Foundation (current)

- [x] Create a dedicated iOS repository.
- [x] Establish Swift Package module boundaries.
- [x] Document platform constraints and parity rules.
- [ ] Audit the current Android default branch and relevant MargyT baseline.
- [ ] Produce a source-backed feature inventory with Android file paths and commit references.
- [ ] Confirm product identity, supported iOS versions, and first target devices.

## Phase 1: Product specification

- [ ] Map every Android screen, navigation path, setting, and interaction.
- [ ] Capture screenshots and short behavior recordings for reference.
- [ ] Separate MargyT upstream behavior from Prosto Tok modifications.
- [ ] Define iOS Native / Alternative / Blocked feasibility for each capability.
- [ ] Agree on shared design tokens and terminology.

## Phase 2: App shell

- [ ] Add an Xcode iOS application target.
- [ ] Add app lifecycle and navigation composition.
- [ ] Add design system and localization foundation.
- [ ] Add typed settings storage and migration tests.
- [ ] Add CI for build and unit tests on macOS.

## Phase 3: Core user experience

- [ ] Implement media selection.
- [ ] Implement feed UI and playback lifecycle.
- [ ] Implement profile and avatar presentation.
- [ ] Implement settings UI and matching semantics.
- [ ] Add accessibility and performance tests.

## Phase 4: Advanced capabilities

- [ ] Implement each audited customization feature.
- [ ] Integrate only supported, documented network services.
- [ ] Add backup/import/export if required.
- [ ] Verify backgrounding, interruptions, memory pressure, and older supported devices.

## Phase 5: Parity and release readiness

- [ ] Run the same scenario checklist on Android and iOS.
- [ ] Resolve or document every intentional difference.
- [ ] Add UI regression tests and release automation.
- [ ] Configure signing and distribution outside the repository.
- [ ] Prepare privacy disclosures and App Store compliance review.

## Working rule

Do not start a feature from its name alone. First establish how it behaves on Android, which parts are MargyT upstream, which parts are Prosto Tok changes, and what iOS can legitimately reproduce.

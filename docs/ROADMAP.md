# Prosto Tok iOS Roadmap

## Phase 0: Product direction reset

- [x] Confirm that the target is a modification of the official TikTok iOS app, not a standalone social network.
- [x] Confirm user-side IPA signing and installation as the intended distribution flow.
- [x] Record code-signing, bundle-ID, version-compatibility, and security constraints.
- [ ] Inventory the current standalone SwiftUI/Supabase prototype and mark reusable vs. obsolete components.
- [ ] Keep Supabase out of the target runtime architecture; do not delete the existing project/resources without an explicit decision.

See [PROSTO_TOK_MOD_DIRECTION.md](PROSTO_TOK_MOD_DIRECTION.md).

## Phase 1: Feasibility audit

- [x] Receive a TikTok iOS IPA from the project owner and record its package version; provenance still requires confirmation.
- [x] Complete a static structure/signing-metadata audit of TikTok 47.4.0 (474032). See [IPA_AUDIT_47_4_0.md](IPA_AUDIT_47_4_0.md).
- [ ] Record the target iOS versions and devices.
- [ ] Determine whether the official TikTok App Store installation must coexist with the modified IPA.
- [ ] Validate a clean, unmodified baseline with a user-side signing workflow on a test device; the supplied ESign-processed IPA is not yet a verified installable baseline.
- [ ] Evaluate supported sideloading/signing workflows and their limitations.
- [ ] Identify which integration approaches are supported, experimental, or unavailable without jailbreak.
- [ ] Do not attempt to bypass DRM, account security, anti-abuse controls, or server authorization.

## Phase 2: Owner-defined feature specification

- [ ] Collect the feature list defined by the project owner.
- [ ] For each feature, document expected UI, behavior, persistence, and compatibility.
- [ ] Use MargyT/BHTikTok/BHTikTok++ only as references where useful; do not assume their features are required.
- [ ] Verify licenses before reusing any third-party source code.

## Phase 3: Implementation decision

- [ ] Select a technically and legally supportable extension/modification approach based on the exact IPA and target devices.
- [ ] Build a minimal proof of concept for one harmless UI customization.
- [ ] Validate installation, launch, login, and core TikTok behavior on a test device.
- [ ] Add automated build checks for the chosen toolchain.
- [ ] Keep signing credentials and private keys entirely on the user's side.

## Phase 4: Feature implementation and release

- [ ] Implement owner-approved features in priority order.
- [ ] Test each supported TikTok version and iOS version explicitly.
- [ ] Publish versioned IPA artifacts with compatibility notes and checksums.
- [ ] Document user-side signing and installation without collecting Apple credentials.

## On hold: standalone social app prototype

The existing SwiftUI app, Supabase adapter, database migrations, and social UI are retained for reference. Do not add more standalone social-network features unless the product owner changes the direction.

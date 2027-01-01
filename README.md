# Prosto Tok for iOS

**Product direction:** a user-sideloaded modification of the official TikTok iOS app, not a separate social network.

The intended result is a modified IPA that users sign with their own compatible sideloading tool and install on their iPhone. The user's existing TikTok account and TikTok's own services remain the source of truth for feeds, posts, likes, comments, follows, and messages.

## Current status

The repository began as a standalone SwiftUI/Supabase social-app prototype. That implementation is on hold and is retained as historical work; it is not the target product.

The supplied TikTok 47.4.0 (474032) reference IPA is already modified: it contains `ASJTok.dylib` and a weak load command for it. It is not a clean baseline and must not be used for a controlled first test.

The iOS repo currently contains:
- A separate **Prosto Installer** app target with an integrated Swift ZIPFoundation patcher. It validates the TikTok bundle ID and exact supported version, checks the module manifest and arm64 Mach-O, injects a dylib load command, and exports an unsigned IPA.
- A Python CLI patcher with automated tests.
- A real Objective-C runtime (`runtime/ProstoTokRuntime.m`) targeting TikTok 48.2.0: guarded feed hooks, local region profile (locale/time zone/carrier metadata), avatar masks and rotation, weather overlay, persistent settings, JSON backup/import, local diagnostics, and the floating PT menu.
- A maintainer-only build script at `tools/build_unsigned_ipa.sh` for generating one unsigned IPA from a compatible TikTok IPA and a module ZIP.

No finished Prosto Tok-modified TikTok IPA has been tested on a physical iPhone. The runtime is built for TikTok 48.2.0 (482034); GitHub Actions run `#199` (`53194057946`) built the runtime, module ZIP and installer and passed the test suites. Every hook is still optional and must be confirmed in the diagnostics page on a device. No compatibility claim is made for iOS 27.2.1 or any other device/OS combination.

See [docs/RELEASES.md](docs/RELEASES.md) for the single-maintainer build model, release policy, and release gates.

See [docs/IPA_AUDIT_47_4_0.md](docs/IPA_AUDIT_47_4_0.md), [docs/IPA_PATCHER.md](docs/IPA_PATCHER.md), [docs/PROSTO_INSTALLER.md](docs/PROSTO_INSTALLER.md), and [docs/RUNTIME_BOOTSTRAP.md](docs/RUNTIME_BOOTSTRAP.md) for implementation details and limitations.

See [docs/IPA_AUDIT_48_2_0.md](docs/IPA_AUDIT_48_2_0.md) for the TikTok 48.2.0 integration audit and [docs/BUILD_48_2_0.md](docs/BUILD_48_2_0.md) for build, ZIP and injection instructions. The supplied IPA identifies itself as 48.2.0 (482034); runtime compatibility remains unverified.

See [docs/PROSTO_TOK_MOD_DIRECTION.md](docs/PROSTO_TOK_MOD_DIRECTION.md) for the product definition and constraints.

See [docs/TEST_READINESS.md](docs/TEST_READINESS.md) for verified archive facts and device-test gates.

See [docs/FEATURE_FEASIBILITY.md](docs/FEATURE_FEASIBILITY.md) for the feature-by-feature feasibility assessment and real-device test plan.

See [docs/IOS_INTEGRATION_RESEARCH.md](docs/IOS_INTEGRATION_RESEARCH.md) for research into Apple's documented iOS extension points and TikTok's official SDKs.

See [docs/SKYTOK_BINARY_REVIEW.md](docs/SKYTOK_BINARY_REVIEW.md) for the static review of the supplied SkyTok-containing IPA.

See [docs/SKYSTORE_1_4_3_REVIEW.md](docs/SKYSTORE_1_4_3_REVIEW.md) for the static analysis of the supplied SkyStore 1.4.3 patcher IPA.

## Reference projects

- Android project: [eldar2013/Prosto-Tok](https://github.com/eldar2013/Prosto-Tok)
- iOS project: this repository
- MargyT / BHTikTok / BHTikTok++ are reference and inspiration projects only. Their code is not copied without an applicable license or permission.

## Engineering principles

- Preserve TikTok's own account and service behavior wherever a supported integration makes that possible.
- Do not create a separate Prosto Tok social graph or backend.
- Do not rely on undocumented private server APIs as a guaranteed foundation.
- Do not bypass DRM, account security, anti-abuse controls, or server authorization.
- Never store signing credentials, Apple ID passwords, or 2FA codes in the repository.
- Do not claim an IPA works until tested against its exact TikTok and iOS versions.

The previous standalone-app documentation and source files remain until a safe, reviewed transition plan exists.

# Prosto Tok for iOS

**Product direction:** a user-sideloaded modification of the official TikTok iOS app, not a separate social network.

The intended result is a modified IPA that users sign with their own compatible sideloading tool and install on their iPhone. The user's existing TikTok account and TikTok's own services should remain the source of truth for feeds, posts, likes, comments, follows, and messages.

## Current status

The repository began as a standalone SwiftUI/Supabase social-app prototype. That implementation is now **on hold** and is retained as historical work; it is not the target product.

A static audit of the supplied TikTok 47.4.0 (474032) IPA has now confirmed that it is **already modified**: it contains an embedded `ASJTok.dylib` and the main executable has a weak load command for it. It is therefore a pre-modified reference sample, not a clean TikTok baseline. The package also carries an ESign marker, but its main-app signature/provisioning state is not verifiable from the archive. Do not treat it as a known-good installable IPA.

A separate **Prosto Installer** iOS app target has now been added. Its first UI milestone supports selecting a TikTok IPA and a Prosto Tok module ZIP; it currently validates file extensions only and does not yet patch or export an IPA. See [docs/PROSTO_INSTALLER.md](docs/PROSTO_INSTALLER.md). The independent IPA patcher and an arm64 runtime bootstrap exist. Patcher unit tests pass, and CI successfully builds the bootstrap dylib. The bootstrap currently only logs that it loaded; it does not implement TikTok feature hooks. The patcher has not yet been used to create a device-tested Prosto Tok IPA. No on-device compatibility is claimed. See [docs/IPA_AUDIT_47_4_0.md](docs/IPA_AUDIT_47_4_0.md), [docs/IPA_PATCHER.md](docs/IPA_PATCHER.md), and [docs/RUNTIME_BOOTSTRAP.md](docs/RUNTIME_BOOTSTRAP.md).

See [docs/PROSTO_TOK_MOD_DIRECTION.md](docs/PROSTO_TOK_MOD_DIRECTION.md) for the agreed product definition, constraints, and required inputs.

See [docs/TEST_READINESS.md](docs/TEST_READINESS.md) for the verified archive facts, current CI scope, and the gates required before an on-device IPA test.

See [docs/FEATURE_FEASIBILITY.md](docs/FEATURE_FEASIBILITY.md) for the feature-by-feature feasibility assessment and real-device test plan.

See [docs/IOS_INTEGRATION_RESEARCH.md](docs/IOS_INTEGRATION_RESEARCH.md) for research into Apple's documented iOS extension points and TikTok's official SDKs. The current finding is that no supported stock-iOS plugin route into TikTok's native feed/player has been identified.

See [docs/SKYTOK_BINARY_REVIEW.md](docs/SKYTOK_BINARY_REVIEW.md) for the static review of the supplied SkyTok-containing IPA, including region feature strings and the portability limits of its tweak architecture.

See [docs/SKYSTORE_1_4_3_REVIEW.md](docs/SKYSTORE_1_4_3_REVIEW.md) for the direct static analysis of the user-supplied SkyStore 1.4.3 patcher IPA.

See [docs/IPA_PATCHER.md](docs/IPA_PATCHER.md) for the first implementation of the independent unsigned IPA patcher, its manifest format, limitations, and tests.

See [docs/RUNTIME_BOOTSTRAP.md](docs/RUNTIME_BOOTSTRAP.md) for the minimal arm64 runtime dylib bootstrap and its device-test gates.

## Reference projects

- Android project: [eldar2013/Prosto-Tok](https://github.com/eldar2013/Prosto-Tok)
- iOS project: this repository
- MargyT / BHTikTok / BHTikTok++ are reference and inspiration projects only. Their code is not copied without an applicable license or permission; their features do not define Prosto Tok's feature list.

## Engineering principles

- Preserve TikTok's own account and service behavior wherever a supported integration makes that possible.
- Do not create a separate Prosto Tok social graph or backend.
- Do not rely on undocumented private server APIs as a guaranteed foundation.
- Do not bypass DRM, account security, anti-abuse controls, or server authorization.
- Never store signing credentials, Apple ID passwords, or 2FA codes in the repository.
- Do not claim an IPA works until tested against its exact TikTok and iOS versions.

The previous standalone-app documentation and source files remain until a safe, reviewed transition plan exists.

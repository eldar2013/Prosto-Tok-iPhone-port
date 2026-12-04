# Prosto Tok for iOS

**Product direction:** a user-sideloaded modification of the official TikTok iOS app, not a separate social network.

The intended result is a modified IPA that users sign with their own compatible sideloading tool and install on their iPhone. The user's existing TikTok account and TikTok's own services should remain the source of truth for feeds, posts, likes, comments, follows, and messages.

## Current status

The repository began as a standalone SwiftUI/Supabase social-app prototype. That implementation is now **on hold** and is retained as historical work; it is not the target product.

The new direction requires a version-specific feasibility audit of the official TikTok iOS app, iOS code signing, sideloading constraints, and the user's own feature specification. No IPA modification or installation compatibility is claimed yet.

See [docs/PROSTO_TOK_MOD_DIRECTION.md](docs/PROSTO_TOK_MOD_DIRECTION.md) for the agreed product definition, constraints, and required inputs.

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

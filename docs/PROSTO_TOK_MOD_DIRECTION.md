# Prosto Tok iOS: product direction

## Decision (2026-12-04)

The intended product is **a modification layer for the official TikTok iOS app**, not a separate social network.

The desired user flow is:
1. The project publishes a modified IPA package.
2. The user obtains and signs that IPA with their own sideloading tool and signing identity (for example, a compatible ESign/AltStore-style workflow).
3. The user installs it on their own iPhone and signs in to their existing TikTok account.
4. TikTok's own services remain responsible for the account, For You feed, posts, likes, comments, follows, and messages.

The project must not create separate Prosto Tok accounts, a parallel social graph, or a replacement feed backend.

## Important technical reality

An IPA that merely contains a new SwiftUI shell is not a TikTok modification. A real modification needs a legally obtained, exact-version TikTok iOS app package and a compatible, technically valid extension/integration approach.

iOS code signing, entitlements, app integrity checks, bundle identifiers, app extensions, and sideloading tool behavior constrain what can be installed. ESign or another signer does not itself make arbitrary injected code compatible. A modified build may conflict with the App Store copy when it reuses the same bundle identifier. A separate bundle identifier may affect keychain groups, app links, push notifications, and TikTok's own assumptions.

No guarantee is made that every feature can run without jailbreak. Each proposed feature must be classified as:
- **Supported**: achievable with documented iOS APIs or a supported integration.
- **Experimental**: requires app-version-specific runtime research and may break on updates.
- **Unavailable**: depends on inaccessible private services, server-side behavior, or protections that cannot legitimately be bypassed.

Do not bypass DRM, account security, anti-abuse controls, or server authorization. Do not collect or transmit user credentials. Do not claim compatibility until tested against the exact TikTok version and iOS version.

## Repository transition

The existing SwiftUI/Supabase social-app implementation is retained as historical work for now. It is not the product direction and must not be extended as a parallel social network. Do not delete it until the new technical feasibility audit identifies reusable components and a safe migration plan.

Supabase is not part of the target runtime architecture. Existing Supabase project resources should be left untouched until the owner explicitly decides whether to decommission them.

## Required inputs for implementation

Before attempting an IPA-specific build, record:
- exact TikTok IPA source and version, supplied by the project owner from a legitimate source;
- target iOS versions and devices;
- feature list authored by the project owner;
- whether the official TikTok app must coexist with the modified app;
- supported signing/install workflow and its constraints.

Never request Apple ID passwords, signing certificate private keys, or two-factor codes. The user signs the final IPA locally with their own credentials.

## Credits

MargyT, BHTikTok, and BHTikTok++ may be acknowledged as inspiration/reference projects where appropriate. Their source code must not be copied unless its license or explicit permission allows it. Their feature set is not the product specification: Prosto Tok's feature list is defined by its owner.

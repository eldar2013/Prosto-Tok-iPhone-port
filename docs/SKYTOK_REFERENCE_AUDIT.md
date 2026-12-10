# SkyTok reference audit for Prosto Tok iOS

Date: 2026-12-10

This document records a functional and architectural review of the user-supplied SkyTok source archive. It is an audit, not a port of SkyTok source. No SkyTok source files, function bodies, or implementation algorithms are copied into Prosto Tok.

## Attribution and license notes

The supplied archive identifies SkyTok as © 2025-2026 @nebeesny (небесный), licensed under GPL-3 with additional terms in `LICENSE`. Those terms require visible attribution and clear identification of modified/derivative versions when SkyTok code is reused, and protect the SkyTok name and branding.

For this project, the credit is deliberately phrased as a functional reference, not as a claim that SkyTok code is included:

- Functional reference: SkyTok — © @nebeesny (небесный).
- Prosto Tok is an independent iOS implementation.
- No SkyTok source code is included.
- Prosto Tok is not an official SkyTok build and is not made by its author.

If a future change actually reuses SkyTok code or a derivative implementation, licensing must be reassessed before distribution; the visible credit and corresponding GPL source-distribution obligations would then need to be handled accurately.

## What the SkyTok patcher does

The supplied patcher is an on-device SwiftUI app backed by a C++ bridge and a vendored signing/archive toolchain. The documented workflow is:

1. Obtain a TikTok IPA from the configured release feed.
2. Obtain the matching mod package and verify its SHA-256 digest.
3. Read the IPA's bundle identifier and version from its embedded app metadata.
4. Check compatibility between the TikTok build and the mod package.
5. Apply patch options such as app display name, bundle identifier, icon, and extension handling.
6. Inject the mod runtime and required support frameworks into the app bundle.
7. Sign using the user's own certificate/profile when requested, or export an unsigned/ad-hoc IPA for later signing.
8. Package the modified app as an IPA and show staged progress and diagnostics.

The patcher also includes certificate import/storage, release-feed handling, downloads, local install handoff, export, logs, localization, and storage cleanup. These are architectural observations only; Prosto Installer continues to use its own independently written patching implementation.

## Mod feature inventory and port decision

### First-wave candidates

| Feature family | User-visible behavior described in SkyTok | Prosto Tok iOS decision |
|---|---|---|
| Feed ad filtering | Hide posts marked as advertisements | Candidate for independent implementation; only after validating the TikTok build's model/UI path |
| LIVE filtering | Hide LIVE entries from feeds | Candidate; verify feed behavior and avoid hiding unrelated content |
| AI-labelled post filtering | Hide posts TikTok labels as AI-generated | Candidate; depends on metadata being present in the selected build |
| Video/photo/audio saving | Offer media-saving choices from the share surface | Candidate; use supported media URLs and Photos permission flow; no DRM circumvention |
| Privacy controls | Local controls for read receipts, profile/story views, typing/online indicators | Candidate only where TikTok exposes a safe client-side setting; no promise of server-side invisibility |
| Region preference UI | Choose a preferred region | UI and explanation can be built; server/account/IP region remain authoritative, so no guarantee of feed or account-region change |
| Avatar/profile appearance | Avatar shapes, profile layout and cover appearance | Good early cosmetic candidates, subject to app-version UI validation |
| Accent/theme | Accent colors, surfaces, text and navigation appearance | Good early cosmetic candidates |
| Rounded covers and post metadata | Cosmetic changes to cover corners and author/post metadata | Candidate after UI compatibility checks |

### Later candidates

- Hashtag and feed filters with user-managed lists.
- Exact dates and additional video metadata.
- Comment copy helpers and saved comment snippets.
- Read-all inbox convenience actions, if they use normal user-authorized app actions.
- Deleted-message presentation, if the local message model still contains the content.
- Performance mode and lightweight animation preferences.
- Avatar animation and decorative effects.
- Settings backup/export/import and diagnostics.

### Not part of the initial port

- Automated streak/message sending: it can send content on the user's behalf and depends on account/server behavior; defer until a safe, explicit user-controlled design exists.
- Admin panels, badge grants, remote promotion systems, account/beta roles, and SkyTok's server-backed community features: these belong to SkyTok's own service ecosystem, not the Prosto Tok iOS mod.
- Any feature whose only implementation path would require bypassing DRM, authentication, server authorization, or anti-abuse controls.

## Engineering sequence

1. Stabilize the runtime menu lifecycle and persistent settings.
2. Add independent feature modules behind default-off switches.
3. Implement cosmetic features that can be validated without altering network/account behavior.
4. Add feed filters one at a time and verify them against the exact TikTok build.
5. Add media-saving UI and permission handling.
6. Evaluate region and privacy controls with explicit limitations and no compatibility promises until device-tested.

Every feature must be marked as one of: implemented, experimental, unavailable on this TikTok build, or UI-only. A visible switch is not evidence that the underlying feature works.

## Source boundaries

The supplied archive includes source for the tweak, patcher, and server. This audit used it to understand product behavior and broad architecture. Prosto Tok will not transplant SkyTok source files or reproduce their implementation algorithms. Any later reuse of code from another project must have a verified compatible license and a separate attribution/compliance review.

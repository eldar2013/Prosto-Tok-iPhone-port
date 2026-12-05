# Prosto Tok iOS: feature feasibility and device test plan

**Status:** updated after official iOS/TikTok integration research  
**Date:** 2026-12-05

## Product constraint

The target remains the official TikTok app, its existing accounts, and TikTok-operated social features. The user will install and sign a finished IPA locally and test it on their own iPhones.

On a stock, non-jailbroken iPhone, iOS does not provide a public third-party API that lets another app inject code into TikTok, hook its internal Objective-C classes, replace its feed/player UI, or alter its network behavior. An iOS app extension runs in its documented host/context; a Safari Web Extension is not an extension point inside TikTok.

The official TikTok OpenSDK provides Login Kit and Share Kit for apps that integrate with TikTok. Login Kit is OAuth sign-in to the integrating app, with basic profile scopes and additional scopes subject to approval. Share Kit sends media from the integrating app to TikTok. Content Posting API supports publishing or draft uploads under TikTok's app setup, testing, and review requirements. None of these APIs is a plugin system for the official TikTok app.

See [IOS_INTEGRATION_RESEARCH.md](IOS_INTEGRATION_RESEARCH.md) for the documented integration points, official source links, and engineering decision.

## Initial feature classification

The classifications below describe the requested behavior **inside the official TikTok app on a stock iPhone**, not whether a separate companion app could offer a different workflow.

| Feature idea | Initial status | Reason / safe next step |
|---|---|---|
| Hide TikTok ads in its feed | Unavailable | Requires control over TikTok's own feed/rendering or network behavior |
| Download current TikTok video from an in-app button | Unavailable | No public third-party hook into TikTok's player or controls; a user-invoked share/export workflow is a separate companion feature |
| Download music/audio from TikTok | Unavailable | No public in-app integration; respect creator rights and platform restrictions |
| Hide/show TikTok UI elements | Unavailable | Requires changing TikTok's own view hierarchy |
| Copy video description/link/music link | Experimental outside TikTok | Could be explored through user-invoked Share Sheet/Shortcuts flows where TikTok exposes share data; cannot add controls inside TikTok |
| Auto-play next / skip feed items | Unavailable | Requires controlling TikTok's player/feed state |
| Add playback progress UI or speed controls | Unavailable | Requires access to TikTok's player |
| Confirm likes/comments/follows | Unavailable | Requires intercepting TikTok's own actions |
| Save profile image / copy profile details | Experimental outside TikTok | Only through content the user explicitly shares or public information available through supported interfaces |
| Expand bio/comment text or replies | Unavailable | Requires modifying TikTok's UI |
| Always open TikTok links in Safari | Experimental | User-configured link handling may be possible in some contexts, but cannot override TikTok's own routing universally |
| Change TikTok account region | Unavailable | Account/server-side behavior; do not spoof or bypass server controls |
| Fake verification/follower counts | Unavailable | Misrepresents account state; not a legitimate feature |
| App lock with Face ID/passcode | Supported only for a separate companion app | iOS LocalAuthentication can protect our own app, not lock TikTok itself |
| Auto-clear local history | Supported only for data stored by our own app | Cannot clear TikTok's private app data |
| Anonymous message/story views | Unavailable | Server-side/account behavior; no supported client-side route |
| Custom comment composer / emoji bar | Unavailable | Requires modifying TikTok's comment UI |

Status definitions:
- **Supported:** can be implemented using documented iOS APIs in an app we own.
- **Experimental:** a user-driven companion workflow may be possible, but requires a proof of concept and device testing.
- **Unavailable:** cannot be delivered inside the official TikTok app through documented, supported iOS integration on a stock device.

## Engineering decision gate

The research found no supported no-jailbreak route to modify the original TikTok app. Do not silently substitute another product and call it the requested mod.

1. **Stock-iOS companion:** a separate utility app with documented integrations such as Share Sheet, TikTok Login Kit/Share Kit, and LocalAuthentication. It cannot replace TikTok's UI or modify its feed.
2. **Official TikTok app modification:** blocked unless TikTok provides an explicit supported integration/extension point or grants authorization covering the required behavior.
3. **Standalone TikTok-like client:** not equivalent to the requested product; it cannot be assumed to provide TikTok's private account/feed/messaging APIs.

Do not start binary patching, dynamic-library injection, DRM circumvention, signature bypass, or private server API work.

## Real-device test information

First physical-device target recorded from the user:

| Device | iOS version | Status |
|---|---|---|
| iPhone 12 | 27.2.1 | Not tested; no legitimate Prosto Tok test IPA exists |

For every future test device, record:
- iPhone model and exact iOS version/build (Settings → General → About)
- region and language settings
- whether the official App Store TikTok remains installed
- sideloading tool and version (ESign, AltStore, etc.)
- installation result and exact error text
- launch result, crash timing, and a screen recording if available
- whether the test used a clean install or an update

Never send Apple ID passwords, two-factor codes, certificate private keys, or device passcodes. Redact account names, phone numbers, emails, and private messages from screenshots/logs.

## First test sequence once a legitimate test build exists

1. Install without deleting the official TikTok app or its data.
2. Confirm installation completes and the app opens.
3. Confirm the app does not request credentials outside the official TikTok sign-in flow.
4. Test navigation and video playback.
5. Test sign-in only after the package provenance and signing state are verified.
6. Record failures with device/iOS/build details.

There is no Prosto Tok test IPA at this stage. The existing CI job builds the historical SwiftUI prototype for Simulator and is not evidence of a TikTok-modified device build.

# iOS integration research: official TikTok and Apple extension points

**Checked:** 2026-12-05  
**Target device:** iPhone 12, reported iOS 27.2.1  
**Product target:** modified official TikTok app, user-signed IPA, stock iOS

## Executive finding

No documented, supported public integration route was found that lets a third-party app inject controls or code into the official TikTok iOS app, hook its internal classes, replace its feed/player UI, or change its private app behavior on a stock iPhone.

Apple app extensions are defined integration points. The host app or system determines when an extension runs and what API/context it receives. A third-party app cannot declare an extension that TikTok has not implemented as a host extension point. Safari extensions apply to Safari, not to TikTok's native feed/player.

TikTok's official OpenSDK is real and useful, but it is an integration surface for an app that we own:
- Login Kit: OAuth sign-in to our app, with basic profile data and additional scopes only after TikTok approval.
- Share Kit: send media from our app to TikTok through the TikTok app.
- Content Posting API: publish or upload drafts from our app subject to TikTok's app configuration, testing, and review.
- Display API: access only the data and scopes that TikTok exposes and approves.

These APIs do not turn our app into a plugin for TikTok and do not provide general access to the official app's feed, player, comments, messages, or internal view hierarchy.

## Findings from official documentation

### Apple app extensions

Apple documents specific extension points such as Share, Action, Safari, App Intents, and others. Extensions run in a separate process and work in the context defined by the host/system. The host defines the API and controls when an extension is invoked.

Implication: a Share Extension or Action Extension can provide a user-invoked workflow from supported system share surfaces. It cannot add a button to TikTok's own feed unless TikTok itself exposes that integration point.

Sources:
- https://developer.apple.com/documentation/technologyoverviews/app-extensions
- https://developer.apple.com/documentation/extensionfoundation/adding-support-for-app-extensions-to-your-app
- https://developer.apple.com/documentation/safariservices/safari-app-extensions

### TikTok OpenSDK for iOS

TikTok's iOS Quickstart describes OpenSDK as supporting login and sharing images/videos to TikTok. The documented SDK products include TikTokOpenAuthSDK, TikTokOpenSDKCore, and TikTokOpenShareSDK. TikTok requires an app registration and approval to obtain its app credentials.

The current documented minimum is iOS 11.0. The reported iPhone 12 / iOS 27.2.1 is above that SDK minimum, but this says nothing about whether the supplied third-party IPA installs or whether a modified TikTok build is compatible.

Sources:
- https://developers.tiktok.com/docs/en/mobile-sdk-ios-quickstart
- https://github.com/tiktok/tiktok-opensdk-ios

### Login Kit

Login Kit uses OAuth 2.0. The baseline user.info.basic scope provides display name and avatar. Additional data scopes require pre-approval. On iOS, the documented flow uses TikTok OpenSDK and a registered HTTPS universal-link redirect. The authorization code is exchanged server-side; client secrets and refresh tokens must remain server-side.

Implication: this can authenticate a separate Prosto Tok companion app as an approved third-party client. It does not sign the user into a modified copy of TikTok or grant the companion app the same private session as TikTok.

Source:
- https://developers.tiktok.com/docs/en/login-kit-overview

### Share Kit and Content Posting API

Share Kit accepts media selected from the app's photo library and sends a share request to TikTok. The documented request includes media identifiers, media type, and redirect URI; TikTok returns a success/failure response. Content Posting API supports publishing directly or uploading drafts, subject to the documented integration and review flow.

Implication: these APIs can support a creator utility or share workflow that hands media to TikTok. They do not expose the current video being played inside TikTok or add download controls to TikTok's UI.

Sources:
- https://developers.tiktok.com/docs/en/share-kit-ios-quickstart-v2
- https://developers.tiktok.com/docs/en/content-publishing-landing

## Feature impact

| Desired behavior | Stock iOS route | Result |
|---|---|---|
| Add mod buttons to TikTok feed/player | No documented host extension point | Unavailable |
| Hide ads or TikTok UI elements | No supported access to TikTok's native views/feed | Unavailable |
| Auto-scroll, auto-play-next, playback speed/progress overlays | No supported player control API | Unavailable |
| Intercept likes, follows, comments, messages | No supported hook into TikTok app actions/session | Unavailable |
| Change region or anonymous view state | No supported account/server control | Unavailable |
| Sign into a separate app with TikTok | Login Kit + approved scopes | Supported for a companion app only |
| Send a video/photo from a separate app to TikTok | Share Kit | Supported for a companion app only |
| Publish/upload drafts from a separate app | Content Posting API + app review | Supported subject to approval |
| Process content explicitly shared through iOS Share Sheet | Share/Action Extension | Experimental; depends on what the host shares |
| Lock the companion app with Face ID | LocalAuthentication in our own app | Supported for a companion app only |

## Engineering decision

Do not build a fake modified-TikTok wrapper around a web view or a separate social feed and call it the requested product.

Do not attempt to patch TikTok's proprietary executable, inject tweak libraries, defeat FairPlay/DRM or signature/integrity checks, reuse private app sessions, or call undocumented private APIs.

The no-jailbreak modified-original-TikTok goal is currently **blocked** because no supported integration mechanism has been identified. A companion app can be built with official APIs, but it is a different product and must not be silently substituted for the requested mod.

The only legitimate ways to revisit the original goal are:
1. TikTok provides an official plugin/extension point for the desired functionality; or
2. the project obtains an authorized integration/permission from TikTok that explicitly covers the required behavior.

## Device test status

The iPhone 12 / iOS 27.2.1 is recorded as the first physical test target. No compatible Prosto Tok-modified IPA exists, so installation, launch, login, and playback tests are **not started**. The reported OS version only establishes the user's target configuration; it is not a compatibility result.

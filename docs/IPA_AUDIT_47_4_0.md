# TikTok IPA audit: 47.4.0 (474032)

**Audit date:** 2026-12-05  
**Input file:** `tiktok-v47.4.0-iosvizor.ipa`  
**SHA-256:** `341ee1309c792640db64fa749787e406bbe8805e7c01e1fb802135570c49ed9c`

This is a static package-structure audit. It does not execute the app, validate TikTok account access, establish the legal provenance of the package, or prove that the IPA can be installed on a device.

## 1. Identity and package facts

| Field | Observed value |
|---|---|
| App name | TikTok |
| Bundle ID | `com.zhiliaoapp.musically` |
| Short version | `47.4.0` |
| Build | `474032` |
| Main executable | `TikTok` |
| Main executable size | 66,720 bytes |
| Main app declared MinimumOSVersion | `10.0` |
| Supported device family | iPhone and iPad |
| Required architecture capability | arm64 |

The IPA contains the original TikTok bundle identifier. A sideloaded copy using this identifier may conflict with an App Store installation of TikTok. Changing it is not a harmless rename: keychain access groups, URL routing, push, app groups, and other integrations may depend on the original identity.

## 2. Application layout

- The small `TikTok` executable loads `@rpath/MusicallyCore.framework/MusicallyCore`.
- `MusicallyCore` is approximately 881 MB in this package and is the dominant application framework.
- The app includes 16 top-level embedded frameworks, plus numerous resource and feature bundles.
- The embedded Safari web extension is `OpenTikTokSafariExtension.appex`, with bundle ID `com.zhiliaoapp.musically.OpenTikTok.Extension`.
- The Safari extension is specifically a Safari web extension. Its presence does not provide a general-purpose plugin interface for changing TikTok's own feed, player, comments, or account behavior.

The package is therefore not a small app with a replaceable UI. Most application behavior is coupled to a very large proprietary framework and its embedded dependencies.

## 3. Signing and package-integrity observations

Observed in the supplied archive:

- A `SignedByEsign` marker states that the package was signed by ESign.
- No `embedded.mobileprovision` file was found.
- No top-level `Payload/TikTok.app/_CodeSignature/CodeResources` was found, so the main app's current bundle signature cannot be validated from this archive.
- Some nested frameworks and the Safari extension contain their own `_CodeSignature/CodeResources` files.
- `SC_Info` FairPlay-related metadata remains in the package.
- The inspected Mach-O executables/frameworks contain an encryption-info command with `cryptid = 0`. This is a structural observation only. It is not proof of a valid Apple signature, proof of provenance, or permission to bypass any licensing or app-integrity mechanism.
- The `SC_Info/Manifest.plist` refers to several app extensions that are not present in the supplied `PlugIns` directory. Only `OpenTikTokSafariExtension.appex` is present there. This may indicate package processing or trimming; the reason is not established by static inspection.

**Conclusion:** the supplied IPA appears to have been post-processed for ESign, but its main app signature and provisioning state are not verifiable from the supplied archive. It must not be treated as a known-good installable baseline. Do not distribute this file as a working Prosto Tok build.

## 4. Compatibility signals

The main Info.plist reports `MinimumOSVersion = 10.0`, but the embedded `MusicallyCore` framework reports `MinimumOSVersion = 15.0`. The app's build metadata also reports `DTSDKName = iphoneos27.0` while `DTPlatformBuild` and `DTSDKBuild` are `24A430`. These metadata values are inconsistent enough that the app-level minimum version must not be used as a reliable device-compatibility promise.

A real compatibility result requires testing the exact IPA on the intended iOS release and device, with a valid user-side signing workflow. Static metadata alone cannot establish successful installation, launch, login, push delivery, or normal TikTok operation.

## 5. What this audit does and does not establish

### Established

- The package identifies itself as TikTok 47.4.0 (474032).
- It uses TikTok's original bundle identifier.
- Its main executable loads the large `MusicallyCore` framework.
- The package has been marked as processed/signed by ESign.
- The archive does not contain a top-level app CodeResources directory or an embedded provisioning profile.

### Not established

- That the package came from an official or otherwise authorized source.
- That the package installs or launches on any particular iPhone/iOS version.
- That its current signature or entitlements are valid.
- That the original App Store TikTok can coexist with it.
- That arbitrary code injection, runtime hooks, or modification of proprietary TikTok internals will work without jailbreak.
- That any undocumented TikTok endpoint or internal interface is stable or available for third-party use.

## 6. Engineering decision

Do not patch `MusicallyCore`, inject runtime hooks, or produce a release IPA based on this audit alone. This audit intentionally does not attempt to defeat DRM, signature validation, account security, anti-abuse controls, or server authorization.

The next safe engineering steps are:

1. Obtain a package with a documented, legitimate provenance and record that provenance separately from the filename.
2. Select the target iOS versions and test devices.
3. Establish a reproducible user-side signing workflow and validate a clean, unmodified baseline on a test device.
4. Define the owner's actual feature list.
5. For each requested feature, classify it as **Supported**, **Experimental**, or **Unavailable** based on documented APIs and a permitted integration path.
6. Only then decide whether a minimal, harmless proof of concept is technically supportable.

The existing standalone SwiftUI/Supabase prototype remains historical work and is not part of this target architecture.

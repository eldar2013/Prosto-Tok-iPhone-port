# Prosto Tok iOS: test readiness

**Checked:** 2026-12-05  
**Repository branch:** `main`

## Current result

There is no installable Prosto Tok-modified TikTok IPA yet.

The supplied `tiktok-v47.4.0-iosvizor.ipa` is an ESign-processed TikTok package, not a Prosto Tok build. Its SHA-256 is:

```
341ee1309c792640db64fa749787e406bbe8805e7c01e1fb802135570c49ed9c
```

Static archive inspection confirms:

- TikTok version `47.4.0`, build `474032`.
- Bundle identifier `com.zhiliaoapp.musically`.
- 2,924 ZIP entries.
- Approximately 981 MB uncompressed app payload; `MusicallyCore.framework` is approximately 881 MB uncompressed.
- ESign marker files are present.
- The archive has no top-level app `_CodeSignature/CodeResources` and no `embedded.mobileprovision`.
- Some nested frameworks and the Safari extension have their own CodeResources files. These do not establish that the main app signature is valid.

The archive must not be treated as a known-good installable baseline. Static inspection does not establish provenance, installation, launch, login, or runtime compatibility.

## Device test matrix

| Device | iOS version | Role | Compatibility status |
|---|---|---|---|
| iPhone 12 | 27.2.1 | First physical-device target | Not tested; recorded from user report |

The reported device and OS version define the first target for a future proof-of-concept test. They do not establish that the supplied TikTok IPA or a future modified build can install or run on this device. Record the exact build only after a real signed test artifact exists.

## CI status

The latest GitHub Actions run checked for the current documentation commit completed successfully:

- Run: [#62](https://github.com/eldar2013/Prosto-Tok-iPhone-port/actions/runs/47491325328)
- Steps: generate Xcode project, build the existing iOS app for Simulator, build the Swift package, run unit tests.

This workflow validates the historical standalone SwiftUI/Supabase prototype. It does **not** build, patch, sign, or package TikTok, and it does not produce a sideloadable IPA. Its success is not a Prosto Tok mod release.

## Test gates

| Gate | Status | What is needed |
|---|---|---|
| Identify supplied package | Complete | Version, bundle ID, archive hash recorded |
| Verify main app signature/provisioning | Blocked | A package with verifiable signing state and legitimate provenance |
| Confirm device/iOS compatibility | Not tested | Install and launch a legitimate test artifact on the recorded iPhone 12 / iOS 27.2.1 |
| Establish permitted integration path | Blocked | A supported extension/integration mechanism; no DRM, signature, account-security, or anti-abuse bypass |
| Define owner feature list | Pending | Explicit list of desired mod features |
| Produce modified IPA | Not started | Only after a feasible and permitted implementation path is established |
| ESign installation test | Not started | A real test build, signed by the user with their own signing tool |

## Next engineering actions

1. Keep the supplied IPA unchanged as an audit input; do not redistribute or install it as a Prosto Tok release.
2. Do not patch proprietary TikTok binaries, inject jailbreak tweaks, or attempt to defeat DRM or integrity checks.
3. Investigate documented iOS extension points and other permitted integration routes. An ordinary Safari web extension is not a plugin interface into TikTok's feed or player.
4. Classify each requested feature as Supported, Experimental, or Unavailable based on an actual supported route.
5. If a permitted route exists, build a minimal proof of concept and test it on the recorded iPhone 12 before promising an IPA.

The user's desired distribution model remains unchanged: the user signs a finished IPA locally with their own compatible sideloading tool. No Apple ID password, 2FA code, or private signing key should be requested or stored.

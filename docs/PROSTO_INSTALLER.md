# Prosto Installer for iOS

## Current state

The repository contains a separate SwiftUI application target named `ProstoInstaller` (`com.prostotok.installer`). It has a dark black/graphite interface with yellow accents and two file pickers:

1. TikTok IPA (`.ipa`)
2. Prosto Tok module archive (`.zip`)

The integrated `ProstoIPAPatcher` performs archive extraction, TikTok bundle/version checks, module manifest validation, arm64 Mach-O validation, load-command injection, dylib/framework copying, and unsigned IPA export through the share sheet.

## Limitations

- Only thin little-endian 64-bit arm64 Mach-O is supported. Fat/universal and arm64e-specific slices are not supported.
- The patcher does not sign or install the app. The resulting IPA must be signed by the user with a compatible sideloading tool.
- Existing embedded mod dylibs are rejected to avoid layering multiple mod runtimes.
- Framework dependencies and runtime compatibility require separate validation.
- The current Prosto Tok runtime is bootstrap-only: it logs that it loaded and does not implement TikTok feature hooks.
- No resulting IPA has been validated on a physical iPhone. In particular, iOS 27.2.1 compatibility is not claimed.

## Maintainer release workflow

Normal users should not need this installer if a release package is provided. A maintainer can build one unsigned IPA with `tools/build_unsigned_ipa.sh`; see [RELEASES.md](RELEASES.md).

The app does not collect Apple ID credentials, certificates, private keys, or provisioning profiles.

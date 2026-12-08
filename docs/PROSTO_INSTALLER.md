# Prosto Installer for iOS

## Current state

The repository now contains a separate SwiftUI application target named `ProstoInstaller` (`com.prostotok.installer`). It has a dark black/graphite interface with yellow accents and two file pickers:

1. TikTok IPA (`.ipa`)
2. Prosto Tok module archive (`.zip`)

The selected filenames are shown in the interface. The app currently performs extension checks only.

## Not implemented yet

- Reading and validating the IPA's ZIP structure and `Info.plist`
- Checking TikTok bundle ID and exact supported version
- Reading and validating the module manifest
- Native Mach-O inspection and safe load-command insertion
- Packaging the patched app into an unsigned IPA
- Exporting the output through the iOS share sheet

The build button intentionally does not claim to patch anything. It reports that the patching engine is not connected yet. The Python CLI patcher in `tools/ipa_patcher.py` remains a separate desktop/CI tool and is not bundled into this iOS app.

## Build

Generate the Xcode project with XcodeGen, then build scheme `ProstoInstaller` for an iOS Simulator. CI builds this scheme alongside the historical `ProstoTokApp` target.

The app does not sign IPA files. Users will sign a successfully generated unsigned IPA themselves using a compatible sideloading tool.

# TikTok IPA audit: 47.4.0 (474032)

**Audit date:** 2026-12-07  
**Input file:** `tiktok-v47.4.0-iosvizor.ipa`  
**SHA-256:** `341ee1309c792640db64fa749787e406bbe8805e7c01e1fb802135570c49ed9c`  
**Archive size:** 500,996,372 bytes  
**ZIP entries:** 2,924

This is a static package audit. The app and its embedded libraries were not executed. The audit does not establish provenance, safety, valid signing, or device compatibility.

## 1. Identity

| Field | Observed value |
|---|---|
| App name | TikTok |
| Bundle ID | `com.zhiliaoapp.musically` |
| Short version | `47.4.0` |
| Build | `474032` |
| Main executable | `TikTok` |
| Main executable size | 66,720 bytes |
| Main app declared MinimumOSVersion | `10.0` |
| Device family | iPhone and iPad |
| Main executable architecture | thin arm64 |

## 2. Important correction: this is not a clean TikTok IPA

The package already contains a third-party modification:

- `Payload/TikTok.app/Frameworks/ASJTok.dylib` exists and is 1,269,216 bytes.
- The main `TikTok` executable has an `LC_LOAD_WEAK_DYLIB` entry for `@rpath/ASJTok.dylib`.
- Its run-path list includes `@executable_path/Frameworks`, which resolves that dependency to the bundled file.
- The embedded ASJTok binary is a thin arm64 Mach-O.
- Printable strings in ASJTok include preference keys and UI text for ad removal, downloads, profile tools, direct-message privacy, playback, stories, and region settings. These strings are evidence of implemented feature surfaces, not proof that every feature works in this TikTok build.

The ASJTok binary contains the string `ASJTok-1.3_47.0.0.dylib`. This is a version-related string only; it does not prove that the binary is compatible with TikTok 47.4.0. The archive's filename `iosvizor` is not proof of provenance.

**Engineering consequence:** do not treat this file as an untouched upstream TikTok baseline. Injecting ProstoTok into it would create a layered modification with an existing third-party dylib. That may be useful for static comparison, but it is not the clean baseline required for a controlled first ProstoTok test.

## 3. Main executable layout

The small app executable loads:

- `@rpath/MusicallyCore.framework/MusicallyCore`
- `@rpath/ASJTok.dylib` (weak load)
- `@executable_path/libswiftIU.dylib`

The app declares `@executable_path/Frameworks` as a run path. The dominant `MusicallyCore` binary is approximately 881 MB in this archive.

The main executable has 32 Mach-O load commands and a load-command table ending at byte 2,752. Its first non-empty file-backed segment begins at byte 32,768, leaving 30,016 bytes between the load-command table and that segment. This is a structural measurement, not a guarantee that an edited binary will pass code-signing, dyld, or iOS validation.

The main executable reports `cryptid = 0` and has no `LC_CODE_SIGNATURE` command in the inspected Mach-O. ASJTok itself has an `LC_CODE_SIGNATURE` command and reports `cryptid = 0`. These facts do not validate either signature.

## 4. Signing and package-integrity observations

Observed:

- `Payload/TikTok.app/SignedByEsign` is present.
- No `embedded.mobileprovision` was found.
- No top-level `Payload/TikTok.app/_CodeSignature/CodeResources` was found.
- Some nested frameworks and the Safari extension have their own `_CodeSignature/CodeResources` files.
- The Safari extension is `OpenTikTokSafariExtension.appex`.
- The app bundle does not provide enough evidence to validate its current main-app signature or provisioning state.

**Conclusion:** the archive appears to have been post-processed and carries an ESign marker, but it is not a known-good installable baseline. Do not distribute it as a working Prosto Tok build.

## 5. What this audit establishes and what it does not

### Established by static inspection

- Package identity is TikTok 47.4.0 (474032), bundle ID `com.zhiliaoapp.musically`.
- Main executable is thin arm64 and contains a weak load command for ASJTok.
- ASJTok is already embedded under `Frameworks`.
- ASJTok contains strings associated with several tweak feature areas, including region settings.
- The package has an ESign marker but lacks the main app CodeResources directory and an embedded provisioning profile.

### Not established

- That the IPA came from an official or authorized source.
- That the ASJTok features function on TikTok 47.4.0.
- That the package installs or launches on iPhone 12 / iOS 27.2.1.
- That its current signature or entitlements are valid.
- That the original App Store TikTok can coexist with it.
- That ASJTok source code may legally be copied or modified.
- That any undocumented TikTok interface or server endpoint is stable.

## 6. Decision and next steps

1. Keep this archive as a **pre-modified reference sample**, not as the clean release base.
2. Obtain a clean TikTok IPA from a legitimate source, then record its hash and repeat this audit.
3. Keep the patcher fail-closed on exact TikTok version and architecture. Detect and report pre-existing third-party dylib load commands instead of silently layering another mod.
4. Do not inject a SkyTok 47.9.0 binary into TikTok 47.4.0. The exact version compatibility has not been demonstrated.
5. Implement ProstoTok features only after a clean baseline and a compatible, licensed runtime implementation are available.
6. Keep signing separate: the user signs the resulting IPA with their own sideloading tool. Never collect Apple ID credentials, private keys, or certificates.

## 7. Method

The ZIP directory, Info.plist, main executable, Mach-O load commands, ASJTok binary header/load commands, signature marker paths, and printable ASJTok strings were inspected statically. No binary was executed, no app was installed, no code signature was forged or bypassed, and no IPA was modified during this audit.

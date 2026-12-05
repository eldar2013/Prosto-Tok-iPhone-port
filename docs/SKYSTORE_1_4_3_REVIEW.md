# SkyStore 1.4.3 static review

## Scope and method

Reviewed the user-supplied `SkyStore-1.4.3.ipa` as a ZIP archive and statically inspected its app metadata, Mach-O header/load commands, and printable strings. The app was not executed. This is a reverse-engineering note, not a security certification or proof of runtime behavior.

- IPA SHA-256: `2b09ab3ebcd66c7ab486e6d11cbca9cc55da599cb12c3244fd5ee057fdf08067`
- Archive size: about 2.4 MB
- Archive entries: 12
- App bundle: `Payload/SkytokPatcher.app`
- Bundle ID: `com.skytok.patcher`
- Display name: `SkyStore`
- Version/build: `1.4.3 (31)`
- Minimum iOS: `15.0`
- Supported platform/device family: iPhoneOS, iPhone and iPad
- Main executable: `SkytokPatcher`, arm64 Mach-O
- Mach-O encryption field: `cryptid = 0`

The archive contains no `embedded.mobileprovision` or `_CodeSignature/CodeResources` entry. The executable does contain an `LC_CODE_SIGNATURE` load command. These observations do not establish whether this particular IPA can be installed as-is; it should be signed through a trusted sideloading workflow.

## What the binary directly confirms

The executable contains Swift symbols and diagnostic strings for these components:

- `IPAPatcher`
- `PatchOptions`, `PatchStage`, `PatchReport`, `PatchError`
- `AppInstaller`, `InstalledApp`, `AppInstallMode`
- `SigningIdentity`, `ProvisionInfo`, `CertificateStore`
- Native entry points named `patch(...)` and `signApp(...)`
- A bundled `zsign` signing implementation (identified from strings/symbol names)

The patcher accepts IPA files and also declares document types for PKCS#12 certificates (`.p12`) and provisioning profiles (`.mobileprovision`). It has URL schemes `skytokpatcher` and `skystore`.

## IPA patching pipeline inferred from the implementation strings

The following operations are explicitly represented by function names, path constants, or user-facing failure messages in the executable:

1. Unpack the selected TikTok IPA and locate `Payload/*.app`.
2. Read the app's `Info.plist`, bundle identifier, and executable name.
3. Unpack a mod package and parse its `mod.json`.
4. Locate the dylib named by the mod manifest; fail if it is missing.
5. Copy the mod dylib into the app, and copy any declared frameworks.
6. Process optional bundle/plugin/extension content, including `.appex` entries.
7. Apply additional plist changes through paths named `Info-additions.plist` and `Info-merge.plist`.
8. Process URL schemes and optional binary patches.
9. Add `LC_LOAD_DYLIB` or `LC_LOAD_WEAK_DYLIB` to the target Mach-O so dyld loads the injected library.
10. Repack the modified app as an IPA.
11. Optionally sign the app using a supplied certificate and provisioning profile.

The binary includes explicit failure messages for a missing `mod.json`, a missing dylib declared by that manifest, failed framework/extension copying, invalid patches, unreadable Mach-O, and insufficient room in the Mach-O load-command area. This is strong evidence for the above processing stages.

### Manifest details: what is and is not known

Static strings reveal manifest-related names including:

- `dylib`
- `tiktok`
- `patches`
- `find` and `replace`
- `plugins`
- `urlSchemes`

The binary also references `/payload`, `/Frameworks`, `/Bundle`, `/PlugIns`, and `/Extensions`.

This does **not** reveal the complete JSON schema, field types, nesting rules, patch encodings, or validation rules. We must not invent a supposedly SkyStore-compatible `mod.json` from these string fragments. Obtain an actual mod package and inspect its manifest, or inspect the parser's data flow, before claiming compatibility.

## Installation and signing modes

The executable's user-facing strings explicitly mention:

- AltStore, SideStore and Sideloadly
- eSign, Feather, KSign, Scarlet and GBox
- Importing a user's own `.p12` certificate and provisioning profile
- TrollStore
- A separate Dopamine + AppSync Unified path

It also distinguishes building an IPA for later signing/installing from direct installation modes. Its text says a free Apple ID may be unable to sign app extensions, and offers a build without widgets/share extension. It warns that a mod built for a different TikTok version may have hooks that do not work.

Therefore, the important finding is not that every install mode works without jailbreak. The supported paths differ: ordinary sideloading signs the modified IPA; TrollStore is a separate install route; the direct AppSync route is explicitly described as requiring Dopamine jailbreak. The user's no-jailbreak experience is consistent with the ordinary patched-IPA + sideload/signing path.

## Compatibility implications for Prosto Tok iPhone

- This proves that a standalone iOS app can prepare a modified TikTok IPA by embedding a dylib and editing the target Mach-O before the user signs/installs it. It is not an Apple-supported plugin API; it is offline app-bundle modification.
- It gives us a concrete architecture for Prosto Tok: a patch package, an IPA patching stage, then user-controlled signing/installing.
- The supplied TikTok IPA in this project is version 47.4.0 (474032). The previously reviewed SkyTok-containing IPA identifies TikTok 47.9.0 (479032). SkyStore itself warns that a mod built for a different TikTok version may have non-working hooks. We must not inject the 47.9.0 SkyTok binary into 47.4.0 and call it compatible.
- The current SkyTok dylib is a reference implementation, not our finished Prosto Tok mod. We still need to implement and test our own feature set against an exact TikTok build.
- SkyTok source reuse is a separate licensing question. A credit line alone does not grant permission to copy code. Until the source license/permission is verified, use this review to understand the packaging model and independently implement the required behavior.
- iOS 27.2.1 compatibility is not established by the patcher's `MinimumOSVersion=15.0`. It must be tested on the actual device and with the exact signing method.

## Next engineering steps

1. Obtain one genuine SkyTok mod package for the exact TikTok version and inspect its `mod.json`, dylib, frameworks, and extensions. Record its checksum and version metadata.
2. Implement an independent, reproducible IPA-patching tool in this repository. It should validate archive paths, bundle identity, executable architecture, manifest fields, dylib architecture, and load-command capacity; fail closed on unknown manifest fields or unsupported binaries.
3. Keep signing separate from patching. The default deliverable should be an unsigned modified IPA for the user to sign with their own tool; never collect Apple ID credentials or private signing keys.
4. Build a minimal test mod for a harmless test app first, then a controlled TikTok test build. Validate app launch, dyld loading, crash logs, and the original TikTok account/feed behavior before adding feature hooks.
5. Implement Prosto Tok features incrementally and pin each build to an exact TikTok version. Do not claim compatibility based on successful ZIP creation alone.

## Important limits

- No source code was recovered from this IPA; the app is a compiled arm64 binary.
- The SkyTok source host was not accessible during this review, and the full `mod.json` schema was not recovered.
- The binary was not run and no patch operation was performed against the user's TikTok IPA.
- No IPA produced by this review is ready to install.

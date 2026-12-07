# Prosto Tok IPA patcher: first implementation

## What is implemented

`tools/ipa_patcher.py` is an offline command-line IPA packager. It accepts a TikTok IPA and a Prosto Tok mod ZIP, validates the bundle ID and exact TikTok version, copies the mod dylib into `Frameworks`, inserts an `LC_LOAD_DYLIB` command into the app executable, and writes a new unsigned IPA.

The patcher streams unchanged IPA entries instead of unpacking the entire 500+ MB archive into memory. It rejects path traversal, unknown manifest keys, version mismatches, non-arm64 or fat Mach-O files, duplicate dylib destinations, malformed load commands, and insufficient unused load-command space. It does not shift Mach-O segments to make room.

## Verified against the supplied TikTok 47.4.0 archive

The archive's main executable is a thin arm64 Mach-O. Its load-command table ends at byte 2,752 and the first non-empty file-backed segment begins at byte 32,768, leaving 30,016 bytes of structural space before that segment. This is enough for the current simple load-command insertion logic, but does not prove that the edited app will pass signature validation, dyld loading, or iOS installation.

**Critical:** the supplied `tiktok-v47.4.0-iosvizor.ipa` is not a clean baseline. It already contains `Frameworks/ASJTok.dylib`, and the main executable already has an `LC_LOAD_WEAK_DYLIB` reference to `@rpath/ASJTok.dylib`. A Prosto Tok build layered on this package would contain two separate mod runtimes. Do not use this sample for the first controlled device test. See [IPA_AUDIT_47_4_0.md](IPA_AUDIT_47_4_0.md).

## Current limitations

- Initial implementation supports thin, little-endian 64-bit arm64 Mach-O only. Universal/fat binaries and arm64e-specific slices are not supported yet.
- It does not sign the app, install it, or create certificates/provisioning profiles. The user signs the resulting IPA with their own sideloading tool.
- It does not implement any TikTok feature hooks. The current runtime bootstrap only checks the bundle ID and logs that it loaded.
- No Prosto Tok IPA has been built and tested on a device.
- The supplied SkyStore 1.4.3 binary exposes manifest-related names, but its complete `mod.json` schema was not recovered. The format below is a new, deliberately small Prosto Tok format. It is not claimed to be SkyStore-compatible.
- Framework payload copying is implemented as a packaging operation, but each framework's binary architecture and runtime dependencies still need a separate validation pass.
- The patcher now detects and rejects a standalone dylib linked from the app's `Frameworks` directory when that dylib is already present in the input IPA. This prevents accidental layering of a second mod runtime. The guard is intentionally conservative and should be expanded if future clean TikTok builds use additional standalone dylibs.

## Prosto Tok mod ZIP format, schema version 1

Example `mod.json`:

```json
{
  "schema_version": 1,
  "bundle_id": "com.zhiliaoapp.musically",
  "tiktok_versions": ["47.4.0"],
  "dylib": "ProstoTok.dylib",
  "frameworks": [],
  "url_schemes": [],
  "info_plist_additions": {}
}
```

The ZIP contains `mod.json`, the dylib at the exact path named by `dylib`, and optionally framework directories named in `frameworks`. Version matching is exact and intentional: hooks must not be injected into a TikTok version they were not built for.

## Run

```bash
python3 tools/ipa_patcher.py \
  --input TikTok.ipa \
  --mod ProstoTok-mod.zip \
  --output ProstoTok-unsigned.ipa
```

The output is unsigned. Sign it yourself using a trusted sideloading app. Never upload Apple ID passwords, two-factor codes, private keys, or certificate files to this repository.

## Tests

```bash
python3 -m unittest discover -s tests -v
```

The test suite uses synthetic Mach-O fixtures. Passing these tests validates the patcher's parsing and packaging logic, not compatibility with a real TikTok binary or a real device.

## Why this differs from SkyStore

SkyStore is a compiled app that contains its own patching/signing implementation, including references to `mod.json`, `LC_LOAD_DYLIB`, and zsign. This repository implements a separate, auditable patching pipeline. No SkyStore executable code is copied. Its observed workflow informed the packaging design only.

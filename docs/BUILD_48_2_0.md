# Build and inject Prosto Tok for TikTok 48.2.0

## Requirements

- macOS with Xcode command-line tools (`xcrun`, `clang`, `otool`).
- Python 3.9+ for the CLI patcher.
- A clean, lawfully obtained TikTok 48.2.0 IPA (`com.zhiliaoapp.musically`, build `482034`).
- Your own signing tool and signing identity. This repository never signs or uploads an IPA.

## Build the dylib

```bash
bash tools/build_runtime.sh
```

Output: `build/runtime/ProstoTok.dylib` (thin arm64, minimum iOS 15.0).

## Build the module ZIP

```bash
mkdir -p build/mod
cp build/runtime/ProstoTok.dylib build/mod/ProstoTok.dylib
cp mod.json build/mod/mod.json
(cd build/mod && /usr/bin/zip -qr ../ProstoTok-mod.zip .)
```

The ZIP must contain at its root:

- `mod.json`
- `ProstoTok.dylib`

`mod.json` lists only TikTok `48.2.0` and bundle ID `com.zhiliaoapp.musically`.

## Patch the IPA

```bash
python3 tools/ipa_patcher.py \
  --input /path/to/TikTok-48.2.0.ipa \
  --mod build/ProstoTok-mod.zip \
  --output build/ProstoTok-48.2.0-unsigned.ipa
```

The patcher:

- checks the bundle ID and exact TikTok version;
- rejects a pre-patched IPA that already links an embedded mod dylib;
- adds `LC_LOAD_DYLIB` for `@executable_path/Frameworks/ProstoTok.dylib`;
- copies `ProstoTok.dylib` into `Payload/TikTok.app/Frameworks/`;
- leaves the rest of the archive unchanged.

## Sign and install

Sign the unsigned IPA with your own sideloading tool, then install it on your iPhone. Keep a clean TikTok backup and use a non-production account for the first test.

## First-run verification

1. Launch TikTok and confirm it reaches the feed without crashing.
2. Open the yellow **PT** button and go to **Дополнительно → Диагностика и журнал**.
3. Check which hooks are marked `OK` and which are `MISS`.
4. Test one feed switch at a time, then scroll the feed.
5. Test region, avatar shape/rotation, weather, export/import, and a full app restart.
6. Record any crash log and the diagnostics text.

A `MISS` line means the corresponding class or selector was not found in the running TikTok build; that feature is inactive and must not be described as working.

## Current verification status

The 48.2.0 IPA was checked statically: arm64, 4257 ZIP entries, no existing mod dylib in the checked framework/load-command inventory. The runtime source and build pipeline were updated, but the remote Mac build did not run and no signed IPA was launched on a device. Treat compatibility as **runtime-unverified** until the diagnostics page and feature tests pass.

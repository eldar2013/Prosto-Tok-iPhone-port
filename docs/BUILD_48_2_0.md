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
2. Open **Settings and privacy** → **Настройки Prosto Tok** (a row added at the top of TikTok's settings list; the old floating PT button is removed).
3. Inside the menu open **О проекте → Диагностика и журнал** and check which hooks are marked `OK` and which are `MISS`.
4. Test one feed switch at a time, then scroll the feed and pause a video to confirm TikTok does not freeze.
5. Test region, avatar shape/rotation, weather, export/import, and a full app restart.
6. Record any crash log and the diagnostics text.

A `MISS` line means the corresponding class or selector was not found in the running TikTok build; that feature is inactive and must not be described as working.

## Current verification status

GitHub Actions run `#199` (`53194057946`, commit `929c5d6`) passed:
- runtime dylib built;
- module ZIP contains `mod.json` and `ProstoTok.dylib`;
- Prosto Installer built for simulator and physical iPhone;
- Python patcher tests: 10 passed;
- Swift package tests: 6 passed.

Artifacts are on the run page:

- `prostotok-runtime` — `runtime` artifact, SHA-256 `c1c0057c3019a644d49f9130bd100cd8b2b3bbc886b8c9f6e7be29f4527a424d`
- `prostotok-mod` — module ZIP, SHA-256 `1eccca11a7926ec92bfe13962edf409a82907aa13b696e5975a7b2175f1e4b5a`
- `prostotok-installer-unsigned-ipa` — unsigned installer IPA, SHA-256 `d3d565f3e0b5057b5bc819ffec55b4de9625647d7eb6c1fbc91dc0265babccae`

The 48.2.0 IPA was checked statically: arm64, 4257 ZIP entries, no existing mod dylib in the checked framework/load-command inventory. No signed IPA was launched on a device, so compatibility remains **runtime-unverified** until the diagnostics page and feature tests pass.


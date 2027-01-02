# TikTok 48.2.0 — integration audit

## Supplied IPA

The Dropbox IPA was read directly with HTTP range requests; the full 532 MB archive was not stored in the repository.

| Field | Result |
|---|---|
| Bundle ID | `com.zhiliaoapp.musically` |
| Version / build | `48.2.0` / `482034` |
| Minimum iOS | `15.0` |
| Main executable | `Payload/TikTok.app/TikTok`, thin arm64 (`0x0100000c`), 11 linked libraries; links `@rpath/MusicallyCore.framework/MusicallyCore` |
| ZIP entries | 4257 |
| Main code | `Frameworks/MusicallyCore.framework/MusicallyCore`, 985,674,016 bytes uncompressed |
| Existing mod dylibs | None found in the framework inventory or `LC_LOAD_DYLIB` names checked |
| Runtime load | Not tested on a device |

## Mach-O facts confirmed from the archive

- `MusicallyCore` is a thin little-endian 64-bit arm64 Mach-O (`LC_BUILD_VERSION` platform 2, minimum iOS 15.0).
- Its load-command table has 190 commands and 167 linked libraries; no `ASJTok`, `SkyTok`, `ProstoTok`, `Substrate`, `Frida`, `Cydia`, `Substitute` or `ellekit` dependency was found in the checked load-command names.
- The 16 embedded frameworks are dominated by `MusicallyCore`; the other frameworks are small helpers (FFmpeg, crypto, codec, SDK helpers).
- ZIP member names, sizes and offsets were parsed from the central directory; no archive member was extracted or executed.

## Integration points currently implemented in the runtime

The runtime is built for TikTok 48.2.0 and refuses to install if the host version is different. Every hook is optional and records `OK` or `MISS` in the local diagnostics log.

### Feed

Reference names taken from the supplied SkyTok source (47.5.0) and guarded at runtime:

- `AWEAwemeResponseModel -setAwemeList:`
- `TTKFeedBaseResponseModel -setAwemeList:`
- `TTKFeedDataResponseResult -setAwemeList:`

Filtering uses KVC on `AWEAwemeModel` fields (`isAds`, `isAdsOrPseudoAds`, `promoteTagInfo`, `awemeType`, `isLive`, `liveId`, `roomFeedCellStruct`, `photoModeImageInfo`, `images`, `author`, `createTime`, `recommendCardType`). Unknown entries are kept. If a class or setter is missing in 48.2.0, the hook is skipped and the feature is inactive; the diagnostics page reports it.

### Region

The implemented region option changes only client-visible values:

- `+[NSLocale currentLocale]` and `+[NSLocale autoupdatingCurrentLocale]`
- `+[NSTimeZone systemTimeZone]` and `+[NSTimeZone localTimeZone]`
- `CTCarrier` `mobileCountryCode`, `mobileNetworkCode`, `isoCountryCode`, `carrierName`

It does **not** rewrite network request parameters, account region, IP address, or server-side recommendation region. The UI states this limitation explicitly.

### Avatar appearance

`UIImageView -layoutSubviews` and `-didMoveToWindow` are wrapped; only image views whose class or ancestor name contains `avatar`, `userhead`, `headimage`, `profileimage`, or `useravatar` are touched. The shape is applied as a `CAShapeLayer` mask; rotation is a `CABasicAnimation`. Original masks/corner radii are restored when the feature is disabled.

### Settings entry (new in 0.3.0)

Static class-name scan of `MusicallyCore` (48.2.0) found TikTok's settings implementation: `TTKSettingsViewController` (a collection-view controller with `setupCollectionView`, `collectionView:didSelectItemAtIndexPath:`, `viewDidAppear:`), `TTKSettingsViewModel`, `TTKSettingsBaseCellPlugin`, `TTKSettingsSectionRegister`, `TTKSettingsRegisterHolder` and many `TTKSettings…CellPlugin` classes. The runtime now swizzles `-[TTKSettingsViewController viewDidAppear:]` and `-[TTKSettingsViewController viewDidLayoutSubviews]` to insert a «Настройки Prosto Tok» row at the top of the settings collection view and open the graphite/yellow menu modally. The old floating PT window and its `UIImageView -layoutSubviews` / `-didMoveToWindow` swizzles were removed to avoid touch interception and main-thread stalls.

### Weather / fun

A transparent `CAEmitterLayer` overlay implements snow, blizzard and rain with adjustable speed. It does not modify TikTok media or account state.

### Settings, backup and diagnostics

- Settings persist in `NSUserDefaults` suite `com.prostotok.runtime`.
- Export writes a versioned JSON file and opens the system share sheet.
- Import uses `UIDocumentPickerViewController` with `UTTypeJSON`; unknown keys are ignored and numeric values are clamped.
- Diagnostics shows hook installation status and a local log in Application Support.

## Not yet adapted

- Native offline-download count sheet: the 48.2.0 class/method path has not been confirmed. No nonfunctional switch is shown.
- Saved-comment library: no safe, verified comment-list integration point was confirmed. No nonfunctional switch is shown.
- Fake streak: no verified 48.2.0 streak integration point. The menu states that it is not adapted.
- Server-side region change: not claimed and not implemented.

## Build and test status

- GitHub Actions run `#199` (`53194057946`) passed on commit `929c5d6`:
  - runtime dylib built successfully;
  - module ZIP contains `mod.json` and `ProstoTok.dylib`;
  - Prosto Installer built for simulator and physical iPhone;
  - Python patcher tests: 10 passed;
  - Swift package tests: 6 passed.
- Artifacts:
  - `prostotok-runtime`: 59.2 KB, SHA-256 `c1c0057c3019a644d49f9130bd100cd8b2b3bbc886b8c9f6e7be29f4527a424d`
  - `prostotok-mod`: 56.8 KB, SHA-256 `1eccca11a7926ec92bfe13962edf409a82907aa13b696e5975a7b2175f1e4b5a`
  - `prostotok-installer-unsigned-ipa`: 314 KB, SHA-256 `d3d565f3e0b5057b5bc819ffec55b4de9625647d7eb6c1fbc91dc0265babccae`
- **Not verified:** a signed IPA was not installed on a physical iPhone; TikTok 48.2.0 launch, feed stability, individual hooks and restart persistence were not tested. Compatibility is **static-build complete, runtime-unverified**.



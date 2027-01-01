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

- The runtime source is now a real Objective-C feature runtime, not the previous bootstrap-only overlay.
- The build script and CI manifest target TikTok 48.2.0.
- **Not verified in this session:** compilation on the remote Mac failed to connect, and no signed IPA was launched on a physical iPhone. Therefore compatibility is **static-audit complete, runtime-unverified**. No claim is made that every hook fires on 48.2.0 until the diagnostics page is checked on a device and each feature is exercised.


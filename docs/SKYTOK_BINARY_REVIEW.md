# SkyTok binary review

**Reviewed:** 2026-12-05  
**Input:** `VK.-2.2-unsigned.zip` from release `Test`  
**SHA-256:** `a46e8aed1dc530c279afc523c1971b2f1a0e2d006cdc64160e4a0dcc07c2e73a`  
**Method:** read-only ZIP metadata inventory and printable-ASCII string extraction from the embedded SkyTok dynamic library. No code was executed and no archive member was extracted during analysis.

## Package identity

The archive contains:

- Main app: `Payload/TikTok.app`
- Bundle ID: `com.zhiliaoapp.musically`
- Display name: `VK Музыка`
- TikTok version/build declared in Info.plist: `47.9.0 (479032)`
- Minimum iOS declared by the main app: `15.0`
- SkyTok library: `Payload/TikTok.app/Frameworks/SkyTok.dylib`
- Safari extension: `Payload/TikTok.app/PlugIns/SkyTokSafari.appex`
- Safari extension point: `com.apple.Safari.web-extension`

The archive's hash matches the release asset hash supplied by the owner. This proves byte identity with that release asset, not safety, authenticity of the original upstream project, or installability.

## SkyTok region feature: direct binary-string evidence

The library contains a settings description:

> The chosen country applies to TikTok's requests, carrier data, locale and time zone after a restart. What content you get is up to the server. With the switch off no region handlers are installed.

It also contains these related strings and identifiers:

- UI/settings: `TikTok region, carrier and time zone`, `Region change`, `feature.regionSpoof`
- TikTok/device region keys: `carrier_region`, `carrier_region1`, `sys_region`, `sim_region`, `network_sim_region`, `system_region`, `device_region`, `app_region`, `account_region`, `home_region`, `op_region`, `passport_region`, `priority_region`, `user_region`
- Carrier/telephony: `CTCarrier`, `carrierName`, `carrierType`, `mcc_mnc`
- Locale/time zone: `NSLocale`, `localeIdentifier`, `NSTimeZone`, `systemTimeZone`, `setLocale:`, `setTimeZone:`
- Network/request-related: `_deviceRegionParamsDict`, `BDRegionDataCollector`, `BDRegionManager`, `rpc-persist-pns-region` and numbered variants
- Diagnostic: `region: installed network hooks on %@`

### Interpretation

The feature is broader than changing a single SIM-country value. The embedded UI text describes a selected country being reflected in TikTok requests, carrier data, locale, and time zone, with changes applied after restart. The explicit caveat that the resulting content is determined by the server is important: client-side region presentation does not guarantee account-store migration, server-side eligibility, or a particular For You feed.

This differs from the Android MargyT implementation notes in the Android project. MargyT describes redirection of Android telephony answers and distinguishes client-visible carrier/system region from server-fixed store region and IP-based region. SkyTok's strings indicate additional locale/time-zone and request-parameter handling. Do not assume the two implementations are identical.

**Evidence limit:** printable strings reveal labels, selectors, class names, and diagnostics. They do not prove the exact code path, country list, persistence format, hook implementation, or successful runtime behavior. The full Mach-O control flow has not been disassembled or dynamically tested.

## Other feature families indicated by strings

The binary contains user-facing labels and diagnostics for the following feature groups. These are feature leads, not verified runtime tests.

| Group | Evidence in the binary | Confidence from static strings |
|---|---|---|
| Ads/sponsor handling | `No ads`, sponsor phrases/audio matching, skip/seek diagnostics | Strong indication of an implemented feature family |
| Downloads | video/audio/photo download UI, no-watermark URL, save-to-photos paths | Strong indication |
| Playback | remembered speed, seek wave/progress, auto-advance/PiP diagnostics | Strong indication |
| Profiles/appearance | avatar shapes/frames, profile plates, counters, backgrounds, repost/profile tools | Strong indication |
| Privacy/DM | anonymous read/view text, story/profile view wording, recalled/deleted message handling, inbox filters | Strong indication |
| Hooks/integration | `_MSHookMessageEx`, MobileSubstrate dynamic-library path, Objective-C runtime symbols | Strong indication of a runtime-hook based tweak architecture |

The strings include many TikTok internal class names and hook-related symbols. This is consistent with a dynamic-library tweak intended to run inside the TikTok process, not a standalone iOS app feature module.

## Stock-iOS portability assessment

The supplied binary contains a tweak-style dynamic library and hook symbols. The archive also references a MobileSubstrate dynamic-library path. A normal App Store/stock iOS app cannot load an arbitrary third-party tweak into another app's process through a public extension point.

The Safari Web Extension is hosted by Safari. Its presence does not provide a hook into TikTok's native feed or player.

Therefore:

- Do not package `SkyTok.dylib` into a new app and claim it will work on a stock iPhone.
- Do not attempt signature bypass, private-process injection, DRM circumvention, or modification of TikTok's protected executable.
- Do not copy SkyTok implementation code until its source license/permission is verified. The source host was not accessible during this review.
- A feature-by-feature independent implementation is only valid where a documented public API supports the behavior. A companion app cannot add buttons inside TikTok or alter TikTok's server-side account state.

## Region feature decision for Prosto Tok iPhone

The desired behavior can be documented as a functional specification, but the original in-app implementation is blocked on stock iOS without an authorized TikTok extension/integration point.

Functional specification to preserve for any future authorized implementation:

1. Country selector and explicit enable/disable state.
2. Persist selection and apply after a full app restart.
3. Keep app display language independent unless the user explicitly changes it.
4. Clearly distinguish client-visible region signals from account/store region and IP region.
5. Explain that server-side content and feature availability remain server-controlled.
6. Restore original values when the feature is disabled.
7. Do not claim that changing carrier/locale/time-zone values migrates the TikTok account's registration country.

This is a specification only, not a working iOS region spoofing implementation.

## Artifacts and reproducibility

The GitHub Actions run that generated the reports:

- https://github.com/eldar2013/Prosto-Tok-iPhone-port/actions/runs/47545074072

Generated report files in the workflow artifact:

- `ipa-triage.md`
- `ipa-triage.json`
- `skytok-string-triage.md`
- `skytok-string-triage.json`

The string triage script is in `tools/skytok_string_triage.py`. It reads the target binary stream directly from the ZIP and writes a report; it does not extract or execute the library.

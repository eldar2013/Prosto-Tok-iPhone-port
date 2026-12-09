# Prosto Tok runtime overlay

## Implemented

The arm64 runtime checks the host bundle identifier and, when loaded in TikTok,
creates a transparent UIKit overlay for the foreground window scene. A yellow
floating PT launcher opens a black/graphite panel with yellow accents.

The panel lists planned feature areas (region, ad filtering, video download,
privacy) as **In development**. These entries are informational only. The
overlay does not change TikTok requests, feed, player, account region, ads, or
privacy behavior.

## Build and verification

Build on macOS with Xcode command-line tools using `tools/build_runtime.sh`.
The output is an unsigned arm64 dynamic library. The host IPA must be signed
locally. A successful build does not prove that iOS loads the library or that
TikTok remains stable. Test with a non-production account/device and retain
crash logs.

## Compatibility

The CI module manifest currently targets TikTok 47.4.0 only. Do not broaden
that list without testing the exact executable. The previously examined
47.4.0 iOSVizor IPA already contains `ASJTok.dylib`; the patcher rejects
pre-patched apps to avoid stacking unknown runtimes. Use a clean, lawfully
obtained TikTok IPA for controlled tests.

No compatibility claim is made for iOS 27.2.1 until a signed build is tested
on the physical iPhone 12.

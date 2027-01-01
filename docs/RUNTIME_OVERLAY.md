# Prosto Tok runtime overlay

## Implemented

The arm64 runtime checks the host bundle identifier and exact TikTok version (48.2.0), then installs a transparent UIKit overlay for the foreground window scene. A yellow floating PT launcher opens a graphite panel with yellow accents and the same section structure as the Android mod: «Основные», «Оформление», «Приколчик», «Дополнительно», «О проекте», «Авторство и исходный проект».

The panel controls are wired to real settings keys in `NSUserDefaults` suite `com.prostotok.runtime`. Feed filters read the settings when TikTok builds feed lists; the region profile updates locale/time-zone/carrier getters; avatar masks and rotation are applied to recognized avatar image views; weather uses a transparent emitter overlay. Export/import uses a versioned JSON file and `UIDocumentPickerViewController`; diagnostics shows hook status and the local log.

## Not implemented

The native offline-download count sheet and a saved-comment library are not connected because no safe, verified 48.2.0 integration point was confirmed. The UI states this rather than showing dead switches. Server-side account/IP region is not changed.

## Build and verification

Build on macOS with Xcode command-line tools using `tools/build_runtime.sh`. The output is an unsigned arm64 dynamic library. The host IPA must be signed locally. A successful build does not prove that iOS loads the library or that TikTok remains stable. Test with a non-production account/device and retain crash logs.

The CI module manifest targets TikTok 48.2.0. The supplied 48.2.0 IPA was checked statically: arm64, 4257 ZIP entries, no existing mod dylib in the checked framework/load-command inventory. GitHub Actions run `#199` (`53194057946`, commit `929c5d6`) built the runtime, module ZIP, installer and passed the test suites. Device launch, feed stability, every feature and restart persistence are still unverified.

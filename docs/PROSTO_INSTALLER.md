# Prosto Installer for iOS

## Current flow

The repository contains a separate SwiftUI application target named `ProstoInstaller` (`com.prostotok.installer`).

1. The installer opens with a preconfigured direct HTTPS Dropbox download URL. The source field is collapsed under “Источник TikTok · изменить”; the normal flow requires no URL entry. It also accepts a release-feed URL if the user configures one.
2. In catalog mode, `ReleaseCatalogClient` reads a GitHub Releases-compatible JSON array, ignores draft and prerelease entries, and selects the newest release containing `TikTok-<version>.ipa`.
3. Catalog downloads require a SHA-256 digest from the asset's `digest` field or the release notes. The installer checks the downloaded size when provided and verifies SHA-256 before accepting the file.
4. The integrated `ProstoIPAPatcher` validates the TikTok bundle ID and exact supported version, module manifest, and arm64 Mach-O; injects a dylib load command; copies the dylib/frameworks; and exports an unsigned IPA.
5. The finished IPA is saved in the app's persistent storage. The “Сохранить IPA в Файлы” action opens the iOS document exporter so the user can choose a folder in Files. The export document wraps the existing file URL instead of eagerly reading the entire IPA into a second in-memory Data value.

The release-feed format and checksum rules are documented in [RELEASE_CATALOG.md](RELEASE_CATALOG.md).

## Source configuration

The existing saved default remains a direct Dropbox IPA URL for backward compatibility. A release-feed URL can be entered in the same field and is saved on the device. The repository does not yet publish its own TikTok IPA feed; catalog mode needs a Prosto-owned HTTPS endpoint with published release assets and checksums before it can become the default source.

Direct URL mode remains available for private/manual sources, but does not have catalog metadata and therefore cannot perform catalog-based size or checksum verification.

## Limitations

- Only thin little-endian 64-bit arm64 Mach-O is supported. Fat/universal and arm64e-specific slices are not supported.
- The patcher does not sign or install the app. The resulting IPA must be signed by the user with a compatible sideloading tool.
- Existing embedded mod dylibs are rejected to avoid layering multiple mod runtimes.
- Framework dependencies and runtime compatibility require separate validation.
- The current Prosto Tok runtime is bootstrap-only: it logs that it loaded and does not implement TikTok feature hooks.
- The exporter currently reads the completed IPA into a file document; very large files may create memory pressure on older devices.
- No resulting IPA has been validated on a physical iPhone. In particular, iOS 27.2.1 compatibility is not claimed.

## Maintainer release workflow

A maintainer can build one unsigned IPA with `tools/build_unsigned_ipa.sh`; see [RELEASES.md](RELEASES.md). The app does not collect Apple ID credentials, certificates, private keys, or provisioning profiles.

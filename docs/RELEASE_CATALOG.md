# Prosto Installer release catalog

The installer can resolve the latest TikTok IPA from an HTTPS release feed instead of requiring a fixed IPA download URL.

## Feed format

The feed is a JSON array compatible with the public GitHub Releases response. Each release may contain:

- `tag_name`, `name`, `body`, `published_at`, `draft`, and `prerelease`
- `assets[]` with `name`, `browser_download_url`, `size`, and `digest`

The installer selects the newest non-draft, non-prerelease release containing an asset named `TikTok-<version>.ipa`. The asset URL must use HTTPS.

## Integrity checks

A catalog-based release must publish a SHA-256 digest in the asset's `digest` field as `sha256:<64 hex characters>`, or include a release-note line in this format:

```text
sha256 TikTok-<version>.ipa: <64-hex-character-digest>
```

The installer checks the downloaded byte count when `size` is present and always verifies SHA-256 for catalog downloads. A mismatch deletes the downloaded file and prevents patching.

A direct HTTPS URL ending in `.ipa` remains supported for private/manual sources. Direct-link downloads do not have catalog metadata and therefore cannot receive the catalog's size or checksum verification.

## Configure a feed

Paste the HTTPS URL of the release JSON endpoint into the download field in Prosto Installer. The value is saved on the device. The repository does not currently publish a TikTok IPA release feed, so a Prosto-owned endpoint must be configured before catalog mode can be used as the default source.

The catalog client is an independent implementation using the standard GitHub Releases JSON shape. It does not depend on a SkyTok server or any third-party release host.

## Current limitations

- The catalog is fetched as one JSON document; pagination is not implemented.
- Only the latest eligible release containing a matching TikTok IPA is selected.
- Catalog downloads require a SHA-256 digest. If it is absent, the installer refuses the download.
- TikTok bundle ID, supported app version, Mach-O architecture, and module compatibility are still checked later by `ProstoIPAPatcher`.
- The app still needs an iOS build and real-device validation.

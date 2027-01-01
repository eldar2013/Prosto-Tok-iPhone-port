# Prosto Installer release catalog

The installer resolves the latest TikTok IPA from the SkyTok HTTPS release feed:

`https://skytok.site/releases.json`

## Feed format

The feed is expected to be a JSON array compatible with the public GitHub Releases response. Each release may contain:

- `tag_name`, `name`, `body`, `published_at`, `draft`, and `prerelease`
- `assets[]` with `name`, `browser_download_url`, `size`, and `digest`

The installer selects the newest non-draft, non-prerelease release containing an asset named `TikTok-<version>.ipa`. The asset URL must use HTTPS.

## Integrity checks

A catalog-based release must publish a SHA-256 digest in the asset's `digest` field as `sha256:<64 hex characters>`, or include a release-note line in this format:

```text
sha256 TikTok-<version>.ipa: <64-hex-character-digest>
```

The installer checks the downloaded byte count when `size` is present and verifies SHA-256 for catalog downloads. A mismatch deletes the downloaded file and prevents patching.

A direct HTTPS URL ending in `.ipa` remains supported for private/manual sources. Direct-link downloads do not have catalog metadata and therefore cannot receive catalog size or checksum verification.

## Network access

The feed and its asset host are separate requests. A release can be listed successfully while its IPA asset request is denied. In particular, the SkyTok asset host may return HTTP 403 depending on the user's network or VPN exit address. iOS URLSession follows the device's system network route, including an active system VPN. Prosto Installer does not provide a built-in VPN, proxy, or access-control bypass. If an asset request returns 403, try a different VPN server or region; the status is a server-side access denial, not an IPA archive-validation result.

## Current limitations

- The catalog is fetched as one JSON document; pagination is not implemented.
- Only the latest eligible release containing a matching TikTok IPA is selected.
- Catalog downloads require a SHA-256 digest. If it is absent, the installer refuses the download.
- TikTok bundle ID, supported app version, Mach-O architecture, and module compatibility are still checked later by `ProstoIPAPatcher`.
- The app still needs an iOS build and real-device validation.

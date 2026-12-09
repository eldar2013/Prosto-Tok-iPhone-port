# Prosto Tok release process

## Release model

One maintainer builds and verifies the modified package. End users should not need
Prosto Installer for the normal release flow.

There are two distinct outputs:

- **Developer build:** a locally generated unsigned IPA, made from a TikTok IPA
  that the maintainer is entitled to use and a version-matched Prosto Tok module.
- **Public GitHub Release:** source, release notes, and Prosto Tok-only module
  assets. Do not upload TikTok.app, a full TikTok IPA, extracted proprietary
  frameworks, or other TikTok-owned assets unless explicit redistribution rights
  have been obtained.

This separation avoids redistributing TikTok's proprietary application while
still allowing users to build from their own lawful copy. If redistribution
permission is obtained, the release policy can be revisited.

## Maintainer build

From the repository root:

```bash
bash tools/build_unsigned_ipa.sh \
  --input /path/to/TikTok.ipa \
  --module /path/to/ProstoTok-mod.zip \
  --output ./build/ProstoTok-unsigned.ipa
```

The script calls the audited Python patcher, checks the module manifest, prints
the TikTok version and SHA-256 values, and leaves the output unsigned. The IPA
must be signed locally by the maintainer for device testing. No Apple ID,
certificate, private key, or provisioning profile is collected by this project.

The current bootstrap module is deliberately blocked by default. For internal
packaging tests only, pass `--allow-bootstrap`. That switch does not enable any
TikTok mod features and must never be treated as release approval.

## Release gates

Do not mark a build as a public user release until all of these are true:

1. Runtime feature hooks are implemented, version-scoped, and documented.
2. The exact TikTok version is listed in the module manifest.
3. Static validation and automated tests pass.
4. The resulting IPA is signed by the tester using their own signing method.
5. The app launches and core TikTok flows are tested on a physical iPhone.
6. Each enabled feature has a test result; unsupported features remain disabled.
7. Release notes state the TikTok version, supported iOS range, known issues,
   SHA-256, and whether the build is experimental.

The currently checked-in runtime only logs that it loaded. There is no feature
complete Prosto Tok IPA yet, and no compatibility claim for iOS 27.2.1.

## End-user flow after a release is approved

1. Download the Prosto Tok release assets.
2. Obtain a compatible TikTok IPA independently.
3. Apply the version-matched module using the maintainer build process or a
   published patcher workflow.
4. Sign the resulting unsigned IPA with ESign, SideStore, or another compatible
   tool. Signing compatibility depends on the tool and iOS version.

The project does not provide signing certificates or signing services.

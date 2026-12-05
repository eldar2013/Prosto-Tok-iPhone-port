# IPA triage helper

This helper lets you generate a compact static report from the large release archive without uploading the archive to ChatGPT.

## Run

1. Download `VK.-2.2-unsigned.zip` from the project's [Test release](https://github.com/eldar2013/Prosto-Tok-iPhone-port/releases/tag/Test).
2. Extract the outer ZIP locally. Inside it, locate the `.ipa` file. Do not install or launch the app for this audit.
3. Install Python 3.9 or newer if needed.
4. From the repository root, run the script against the extracted `.ipa` file:

```bash
python3 tools/ipa_triage.py "/full/path/to/VK.-2.2-unsigned.zip"
```

On Windows, use:

```powershell
py -3 tools/ipa_triage.py "C:\path\to\VK.-2.2-unsigned.zip"
```

The script creates an `ipa-triage-report` folder containing:
- `ipa-triage.md`: compact report to review/share.
- `ipa-triage.json`: detailed machine-readable report.

It calculates SHA-256, reads ZIP paths and plist metadata, inventories frameworks/extensions/dylibs/signature resources, and searches large binary members for selected feature and region-related strings. It does not extract files, execute app code, install profiles, or modify the archive.

## Important limits

This is static triage, not a complete reverse-engineering report. Stripped symbols, encrypted strings, obfuscation, and runtime-generated behavior can hide features. A keyword hit is only a lead, not proof that a feature works. The report does not verify signature validity, app safety, or installability.

Share only the two generated report files, not the original 552 MB archive. Review the report first for personal paths or identifiers before sharing.

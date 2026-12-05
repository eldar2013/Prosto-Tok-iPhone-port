#!/usr/bin/env python3
"""Read-only targeted string triage for SkyTok.dylib inside a ZIP/IPA archive.

Streams the binary directly from the ZIP; it does not extract or execute it.
Strings are investigative leads, not proof of implementation or runtime behavior.
"""
import argparse
import json
import re
import zipfile
from pathlib import Path

TARGET = "Payload/TikTok.app/Frameworks/SkyTok.dylib"
RULES = {
    "region": re.compile(r"region|carrier|sys_region|store_region|sim.?country|country.?iso|mcc|mnc|telephon|timezone|locale|geoip", re.I),
    "ads": re.compile(r"ad.?block|no.?ads|advert|sponsor|promot", re.I),
    "download": re.compile(r"download|save.?video|watermark|save.?music", re.I),
    "playback": re.compile(r"autoplay|auto.?play|next.?video|progress|seek|speed", re.I),
    "profile": re.compile(r"verified|follower|following|avatar|profile|bio", re.I),
    "privacy": re.compile(r"anonymous|seen|read.?receipt|message|inbox", re.I),
    "hooks": re.compile(r"substrate|ellekit|libhooker|fishhook|hook|interpose|substitute|objc_|swift_", re.I),
}
PRINTABLE = re.compile(rb"[ -~]{4,}")

def main():
    p = argparse.ArgumentParser()
    p.add_argument("archive", type=Path)
    p.add_argument("--out", type=Path, default=Path("ipa-triage-report"))
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(a.archive) as z:
        try:
            info = z.getinfo(TARGET)
        except KeyError:
            raise SystemExit(f"Target not found: {TARGET}")
        hits = {k: set() for k in RULES}
        total = 0
        with z.open(info) as f:
            tail = b""
            while True:
                chunk = f.read(1024 * 1024)
                if not chunk:
                    break
                data = tail + chunk
                strings = PRINTABLE.findall(data)
                for raw in strings:
                    s = raw.decode("ascii", "replace").strip()
                    if not s:
                        continue
                    total += 1
                    for group, rx in RULES.items():
                        if rx.search(s):
                            hits[group].add(s[:300])
                tail = data[-3:]
    result = {
        "target": TARGET,
        "size_bytes": info.file_size,
        "printable_ascii_strings_scanned": total,
        "groups": {k: sorted(v) for k, v in hits.items()},
        "limitations": [
            "ASCII printable strings only; UTF-16, encrypted, compressed, generated, or stripped data may be missed.",
            "A string does not prove a feature is implemented, enabled, or functional.",
            "No code was executed and no archive member was extracted to disk."
        ]
    }
    (a.out / "skytok-string-triage.json").write_text(json.dumps(result, indent=2, ensure_ascii=False), encoding="utf-8")
    lines = ["# SkyTok.dylib targeted string triage", "", f"- Target: {TARGET}", f"- Binary size: {info.file_size} bytes", f"- Printable ASCII strings scanned: {total}", ""]
    for group, values in result["groups"].items():
        lines += [f"## {group}", *(f"- `{v}`" for v in values)] if values else [f"## {group}", "- No matching strings"]
        lines.append("")
    lines += ["## Limitations", *(f"- {x}" for x in result["limitations"]), ""]
    (a.out / "skytok-string-triage.md").write_text("\n".join(lines), encoding="utf-8")
    print("SkyTok targeted string triage complete")

if __name__ == "__main__":
    main()

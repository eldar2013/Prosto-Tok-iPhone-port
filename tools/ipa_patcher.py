#!/usr/bin/env python3
"""Build an unsigned TikTok IPA from a Prosto Tok mod ZIP.

This tool only edits the app bundle. It does not sign, install, or bypass iOS
security. The output must be signed by the user with their own sideloading tool.
Initial support: thin, little-endian arm64 Mach-O executables.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import plistlib
import shutil
import stat
import struct
import sys
import tempfile
import zipfile
from pathlib import PurePosixPath

MACHO_MAGIC_64 = 0xFEEDFACF
CPU_TYPE_ARM64 = 0x0100000C
LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0xC
LC_LOAD_WEAK_DYLIB = 0x80000018
HEADER_SIZE = 32
DYLIB_COMMAND_SIZE = 24


class PatchError(Exception):
    pass


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def safe_member(name: str) -> str:
    if not name or "\\" in name or "\x00" in name:
        raise PatchError(f"Unsafe archive path: {name!r}")
    raw = name[:-1] if name.endswith("/") else name
    if not raw or raw.startswith("/") or any(p in ("", ".", "..") for p in raw.split("/")):
        raise PatchError(f"Unsafe archive path: {name!r}")
    return str(PurePosixPath(raw))


def read_member(zf: zipfile.ZipFile, name: str, limit: int = 1024 * 1024 * 1024) -> bytes:
    try:
        info = zf.getinfo(name)
    except KeyError as exc:
        raise PatchError(f"Missing archive member: {name}") from exc
    if info.file_size > limit:
        raise PatchError(f"Archive member is too large: {name}")
    if stat.S_ISLNK((info.external_attr >> 16) & 0xFFFF):
        raise PatchError(f"Symlink entries are not supported: {name}")
    return zf.read(name)


def parse_arm64(data: bytes, label: str) -> tuple[int, int, int]:
    if len(data) < HEADER_SIZE:
        raise PatchError(f"{label}: file is too small for a 64-bit Mach-O")
    magic, cpu, _, _, ncmds, sizeofcmds, _, _ = struct.unpack_from("<IiiIIIII", data, 0)
    if magic != MACHO_MAGIC_64:
        raise PatchError(f"{label}: expected thin little-endian 64-bit Mach-O; fat/32-bit files are not supported")
    if cpu != CPU_TYPE_ARM64:
        raise PatchError(f"{label}: expected arm64, got cputype 0x{cpu & 0xffffffff:08x}")
    end = HEADER_SIZE + sizeofcmds
    if end > len(data):
        raise PatchError(f"{label}: load-command area extends beyond file")
    return ncmds, sizeofcmds, end


def has_load_command(data: bytes, install_name: str) -> bool:
    ncmds, sizeofcmds, _ = parse_arm64(data, "Mach-O")
    offset, end = HEADER_SIZE, HEADER_SIZE + sizeofcmds
    for _ in range(ncmds):
        if offset + 8 > end:
            raise PatchError("Malformed Mach-O load command")
        cmd, size = struct.unpack_from("<II", data, offset)
        if size < 8 or offset + size > end:
            raise PatchError("Malformed Mach-O load command size")
        if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB) and size >= DYLIB_COMMAND_SIZE:
            name_offset = struct.unpack_from("<I", data, offset + 8)[0]
            if 24 <= name_offset < size:
                name = data[offset + name_offset:offset + size].split(b"\0", 1)[0]
                if name.decode("utf-8", "replace") == install_name:
                    return True
        offset += size
    return False


def linked_dylibs(data: bytes) -> list[str]:
    """Return dylib install names referenced by the Mach-O load-command table."""
    ncmds, sizeofcmds, _ = parse_arm64(data, "Mach-O")
    offset, end = HEADER_SIZE, HEADER_SIZE + sizeofcmds
    names: list[str] = []
    dylib_commands = {
        LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB,
        0x9,  # LC_LOAD_DYLIB is handled above; retained for explicit table clarity
        0x8000001F,  # LC_REEXPORT_DYLIB
        0x80000023,  # LC_LOAD_UPWARD_DYLIB
    }
    for _ in range(ncmds):
        if offset + 8 > end:
            raise PatchError("Malformed Mach-O load command")
        cmd, size = struct.unpack_from("<II", data, offset)
        if size < 8 or offset + size > end:
            raise PatchError("Malformed Mach-O load command size")
        if cmd in dylib_commands and size >= DYLIB_COMMAND_SIZE:
            name_offset = struct.unpack_from("<I", data, offset + 8)[0]
            if 24 <= name_offset < size:
                name = data[offset + name_offset:offset + size].split(b"\\0", 1)[0]
                names.append(name.decode("utf-8", "replace"))
        offset += size
    return names


def find_preexisting_embedded_dylibs(binary: bytes, app_root: str, archive_names: set[str]) -> list[str]:
    """Detect standalone dylibs already embedded and linked from the app Frameworks directory."""
    found = []
    for install_name in linked_dylibs(binary):
        if not install_name.startswith("@rpath/") or not install_name.endswith(".dylib"):
            continue
        candidate = app_root + "Frameworks/" + PurePosixPath(install_name).name
        if candidate in archive_names:
            found.append(candidate)
    return sorted(set(found))


def inject_load_command(data: bytes, install_name: str) -> bytes:
    ncmds, sizeofcmds, end = parse_arm64(data, "TikTok executable")
    if has_load_command(data, install_name):
        return data

    offset, first_fileoff = HEADER_SIZE, None
    for _ in range(ncmds):
        if offset + 8 > end:
            raise PatchError("Malformed Mach-O load command table")
        cmd, size = struct.unpack_from("<II", data, offset)
        if size < 8 or offset + size > end:
            raise PatchError("Malformed Mach-O load command table")
        if cmd == LC_SEGMENT_64:
            if size < 72:
                raise PatchError("Malformed LC_SEGMENT_64")
            fileoff = struct.unpack_from("<Q", data, offset + 40)[0]
            filesize = struct.unpack_from("<Q", data, offset + 48)[0]
            if fileoff and filesize:
                first_fileoff = fileoff if first_fileoff is None else min(first_fileoff, fileoff)
        offset += size
    if first_fileoff is None:
        raise PatchError("Mach-O has no non-empty file-backed segment after the header; refusing unsafe injection")

    name = install_name.encode("utf-8") + b"\0"
    command_size = (DYLIB_COMMAND_SIZE + len(name) + 7) & ~7
    free_space = first_fileoff - end
    if free_space < command_size:
        raise PatchError(
            f"Not enough unused Mach-O load-command space: need {command_size}, have {max(0, free_space)}. "
            "The tool deliberately does not shift binary sections."
        )

    command = bytearray(command_size)
    struct.pack_into("<IIIIII", command, 0, LC_LOAD_DYLIB, command_size, 24, 0, 0, 0)
    command[24:24 + len(name)] = name
    output = bytearray(data)
    output[end:end + command_size] = command
    struct.pack_into("<I", output, 16, ncmds + 1)
    struct.pack_into("<I", output, 20, sizeofcmds + command_size)
    return bytes(output)


def find_app(ipa: zipfile.ZipFile) -> tuple[str, str, dict]:
    roots = [n[:-len("Info.plist")] for n in ipa.namelist()
             if n.startswith("Payload/") and n.endswith(".app/Info.plist")]
    if len(roots) != 1:
        raise PatchError(f"Expected one Payload/*.app bundle, found {len(roots)}")
    root = roots[0]
    info = plistlib.loads(read_member(ipa, root + "Info.plist"))
    executable = info.get("CFBundleExecutable")
    if not executable or not info.get("CFBundleIdentifier"):
        raise PatchError("Info.plist lacks CFBundleExecutable or CFBundleIdentifier")
    return root, executable, info


def validate_manifest(raw: bytes) -> dict:
    try:
        manifest = json.loads(raw.decode("utf-8"))
    except Exception as exc:
        raise PatchError(f"mod.json is not valid UTF-8 JSON: {exc}") from exc
    if not isinstance(manifest, dict):
        raise PatchError("mod.json root must be a JSON object")
    allowed = {"schema_version", "bundle_id", "tiktok_versions", "dylib",
               "frameworks", "url_schemes", "info_plist_additions"}
    unknown = set(manifest) - allowed
    if unknown:
        raise PatchError("Unknown mod.json keys: " + ", ".join(sorted(unknown)))
    if manifest.get("schema_version") != 1:
        raise PatchError("schema_version must be 1")
    if manifest.get("bundle_id") != "com.zhiliaoapp.musically":
        raise PatchError("Only bundle ID com.zhiliaoapp.musically is supported")
    if not isinstance(manifest.get("dylib"), str):
        raise PatchError("mod.json requires a dylib path")
    manifest["dylib"] = safe_member(manifest["dylib"])
    if not manifest["dylib"].endswith(".dylib"):
        raise PatchError("dylib path must end in .dylib")
    versions = manifest.get("tiktok_versions")
    if not isinstance(versions, list) or not versions or not all(isinstance(v, str) for v in versions):
        raise PatchError("tiktok_versions must list exact TikTok versions")
    frameworks = manifest.get("frameworks", [])
    if not isinstance(frameworks, list) or not all(isinstance(x, str) for x in frameworks):
        raise PatchError("frameworks must be an array of relative path strings")
    manifest["frameworks"] = [safe_member(x) for x in frameworks]
    if not all(x.endswith(".framework") for x in manifest["frameworks"]):
        raise PatchError("frameworks entries must be .framework directories")
    schemes = manifest.get("url_schemes", [])
    if not isinstance(schemes, list) or not all(isinstance(x, str) and x for x in schemes):
        raise PatchError("url_schemes must contain non-empty strings")
    manifest["url_schemes"] = schemes
    additions = manifest.get("info_plist_additions", {})
    if not isinstance(additions, dict):
        raise PatchError("info_plist_additions must be an object")
    manifest["info_plist_additions"] = additions
    return manifest


def manifest_bytes(path: str) -> bytes:
    with zipfile.ZipFile(path) as archive:
        return read_member(archive, "mod.json", 1024 * 1024)


def patch_ipa(input_path: str, mod_path: str, output_path: str) -> dict:
    if os.path.realpath(output_path) in {os.path.realpath(input_path), os.path.realpath(mod_path)}:
        raise PatchError("Output path must differ from both input files")

    with zipfile.ZipFile(input_path) as ipa, zipfile.ZipFile(mod_path) as mod:
        app_root, executable, info = find_app(ipa)
        version = str(info.get("CFBundleShortVersionString", ""))
        manifest_raw = read_member(mod, "mod.json", 1024 * 1024)
        manifest = validate_manifest(manifest_raw)
        if info["CFBundleIdentifier"] != manifest["bundle_id"]:
            raise PatchError("TikTok bundle identifier does not match mod.json")
        if version not in manifest["tiktok_versions"]:
            raise PatchError(f"TikTok {version!r} is not listed in mod.json; refusing version-mismatched hooks")

        dylib = read_member(mod, manifest["dylib"])
        parse_arm64(dylib, "Mod dylib")
        executable_path = app_root + executable
        binary = read_member(ipa, executable_path)
        preexisting = find_preexisting_embedded_dylibs(binary, app_root, set(ipa.namelist()))
        if preexisting:
            raise PatchError(
                "Target IPA already links standalone embedded dylib(s): "
                + ", ".join(preexisting)
                + ". Use a clean TikTok IPA; refusing to layer another mod runtime."
            )
        dylib_name = PurePosixPath(manifest["dylib"]).name
        install_name = "@executable_path/Frameworks/" + dylib_name
        patched_binary = inject_load_command(binary, install_name)

        replacements = {executable_path: patched_binary}
        dylib_destination = app_root + "Frameworks/" + dylib_name
        if dylib_destination in ipa.namelist():
            raise PatchError(f"Refusing to overwrite existing app file: {dylib_destination}")
        replacements[dylib_destination] = dylib

        for framework in manifest["frameworks"]:
            prefix = framework.rstrip("/") + "/"
            members = [n for n in mod.namelist() if n.startswith(prefix)]
            if not members:
                raise PatchError(f"Framework folder missing or empty: {framework}")
            for member in members:
                safe_member(member)
                relative = member[len(prefix):]
                if relative:
                    destination = app_root + "Frameworks/" + PurePosixPath(framework).name + "/" + relative
                    if destination in replacements or destination in ipa.namelist():
                        raise PatchError(f"Refusing to overwrite an existing or duplicate app file: {destination}")
                    replacements[destination] = read_member(mod, member)

        if manifest["info_plist_additions"] or manifest["url_schemes"]:
            plist = dict(info)
            for key, value in manifest["info_plist_additions"].items():
                if key in {"CFBundleIdentifier", "CFBundleExecutable", "CFBundlePackageType"}:
                    raise PatchError(f"Refusing to overwrite protected Info.plist key: {key}")
                plist[key] = value
            if manifest["url_schemes"]:
                url_types = plist.setdefault("CFBundleURLTypes", [])
                if not isinstance(url_types, list):
                    raise PatchError("CFBundleURLTypes is not an array")
                url_types.append({"CFBundleURLSchemes": manifest["url_schemes"]})
            replacements[app_root + "Info.plist"] = plistlib.dumps(plist, fmt=plistlib.FMT_XML, sort_keys=False)

        output_dir = os.path.dirname(os.path.abspath(output_path))
        fd, temporary = tempfile.mkstemp(prefix=".prostotok-", suffix=".ipa", dir=output_dir)
        os.close(fd)
        try:
            with zipfile.ZipFile(temporary, "w") as out:
                for item in ipa.infolist():
                    if item.filename in replacements:
                        continue
                    if stat.S_ISLNK((item.external_attr >> 16) & 0xFFFF):
                        raise PatchError(f"Symlink entry is not supported: {item.filename}")
                    if item.is_dir():
                        out.writestr(item, b"")
                    else:
                        with ipa.open(item) as source, out.open(item, "w") as target:
                            shutil.copyfileobj(source, target, 1024 * 1024)
                for name, data in replacements.items():
                    out.writestr(name, data, compress_type=zipfile.ZIP_DEFLATED)
            os.replace(temporary, output_path)
        except Exception:
            if os.path.exists(temporary):
                os.unlink(temporary)
            raise

    return {
        "input_sha256": sha256_file(input_path),
        "mod_manifest_sha256": sha256(manifest_raw),
        "output_sha256": sha256_file(output_path),
        "bundle_id": info["CFBundleIdentifier"],
        "tiktok_version": version,
        "executable": executable,
        "output": os.path.abspath(output_path),
        "signing": "not performed; sign the IPA yourself",
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Build an unsigned Prosto Tok-modified TikTok IPA")
    parser.add_argument("--input", required=True, help="Original TikTok IPA")
    parser.add_argument("--mod", required=True, help="Prosto Tok mod ZIP containing mod.json and dylib")
    parser.add_argument("--output", required=True, help="Output IPA path (unsigned)")
    args = parser.parse_args()
    try:
        print(json.dumps(patch_ipa(args.input, args.mod, args.output), ensure_ascii=False, indent=2))
        return 0
    except (PatchError, zipfile.BadZipFile, plistlib.InvalidFileException, OSError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())

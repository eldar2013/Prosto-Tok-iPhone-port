import json
import os
import plistlib
import struct
import tempfile
import unittest
import zipfile

from tools.ipa_patcher import (
    CPU_TYPE_ARM64,
    HEADER_SIZE,
    LC_SEGMENT_64,
    MACHO_MAGIC_64,
    PatchError,
    has_load_command,
    inject_load_command,
    parse_arm64,
    patch_ipa,
    safe_member,
    validate_manifest,
)


def synthetic_macho(first_fileoff=512):
    data = bytearray(1024)
    struct.pack_into("<IiiIIIII", data, 0, MACHO_MAGIC_64, CPU_TYPE_ARM64, 0, 2, 1, 72, 0, 0)
    segment = bytearray(72)
    struct.pack_into("<II", segment, 0, LC_SEGMENT_64, 72)
    struct.pack_into("<Q", segment, 40, first_fileoff)
    struct.pack_into("<Q", segment, 48, 1024 - first_fileoff)
    data[HEADER_SIZE:HEADER_SIZE + 72] = segment
    return bytes(data)


class MachOTests(unittest.TestCase):
    def test_injects_load_command(self):
        install_name = "@executable_path/Frameworks/ProstoTok.dylib"
        patched = inject_load_command(synthetic_macho(), install_name)
        ncmds, sizeofcmds, _ = parse_arm64(patched, "test")
        self.assertEqual(ncmds, 2)
        self.assertGreater(sizeofcmds, 72)
        self.assertTrue(has_load_command(patched, install_name))

    def test_injection_is_idempotent(self):
        name = "@executable_path/Frameworks/ProstoTok.dylib"
        once = inject_load_command(synthetic_macho(), name)
        self.assertEqual(once, inject_load_command(once, name))

    def test_refuses_insufficient_padding(self):
        with self.assertRaisesRegex(PatchError, "Not enough unused"):
            inject_load_command(synthetic_macho(110), "@executable_path/X.dylib")

    def test_rejects_non_arm64_and_fat_macho(self):
        bad_cpu = bytearray(synthetic_macho())
        struct.pack_into("<i", bad_cpu, 4, 0x01000007)
        with self.assertRaises(PatchError):
            parse_arm64(bytes(bad_cpu), "bad")
        fat = bytearray(synthetic_macho())
        struct.pack_into("<I", fat, 0, 0xCAFEBABE)
        with self.assertRaises(PatchError):
            parse_arm64(bytes(fat), "fat")


class ManifestTests(unittest.TestCase):
    def test_accepts_v1_manifest(self):
        data = {
            "schema_version": 1,
            "bundle_id": "com.zhiliaoapp.musically",
            "tiktok_versions": ["47.4.0"],
            "dylib": "ProstoTok.dylib",
        }
        self.assertEqual(validate_manifest(json.dumps(data).encode())["schema_version"], 1)

    def test_rejects_unknown_fields_and_path_traversal(self):
        data = {
            "schema_version": 1,
            "bundle_id": "com.zhiliaoapp.musically",
            "tiktok_versions": ["47.4.0"],
            "dylib": "../outside.dylib",
        }
        with self.assertRaises(PatchError):
            validate_manifest(json.dumps(data).encode())
        data["dylib"] = "ProstoTok.dylib"
        data["unrecognized"] = True
        with self.assertRaisesRegex(PatchError, "Unknown"):
            validate_manifest(json.dumps(data).encode())

    def test_rejects_windows_traversal(self):
        with self.assertRaises(PatchError):
            safe_member(r"..\outside.dylib")


class EndToEndTests(unittest.TestCase):
    def make_inputs(self, folder, supported_version="47.4.0"):
        ipa_path = os.path.join(folder, "input.ipa")
        mod_path = os.path.join(folder, "mod.zip")
        output_path = os.path.join(folder, "output.ipa")
        info = {
            "CFBundleIdentifier": "com.zhiliaoapp.musically",
            "CFBundleExecutable": "TikTok",
            "CFBundleShortVersionString": "47.4.0",
        }
        manifest = {
            "schema_version": 1,
            "bundle_id": "com.zhiliaoapp.musically",
            "tiktok_versions": [supported_version],
            "dylib": "ProstoTok.dylib",
        }
        with zipfile.ZipFile(ipa_path, "w") as archive:
            archive.writestr("Payload/TikTok.app/Info.plist", plistlib.dumps(info))
            archive.writestr("Payload/TikTok.app/TikTok", synthetic_macho())
            archive.writestr("Payload/TikTok.app/Assets.bin", b"unchanged")
        with zipfile.ZipFile(mod_path, "w") as archive:
            archive.writestr("mod.json", json.dumps(manifest))
            archive.writestr("ProstoTok.dylib", synthetic_macho())
        return ipa_path, mod_path, output_path

    def test_builds_unsigned_ipa(self):
        with tempfile.TemporaryDirectory() as folder:
            ipa, mod, output = self.make_inputs(folder)
            report = patch_ipa(ipa, mod, output)
            self.assertEqual(report["tiktok_version"], "47.4.0")
            self.assertIn("not performed", report["signing"])
            with zipfile.ZipFile(output) as archive:
                self.assertIn("Payload/TikTok.app/Frameworks/ProstoTok.dylib", archive.namelist())
                self.assertEqual(archive.read("Payload/TikTok.app/Assets.bin"), b"unchanged")
                binary = archive.read("Payload/TikTok.app/TikTok")
                self.assertTrue(has_load_command(binary, "@executable_path/Frameworks/ProstoTok.dylib"))

    def test_refuses_prepatched_app_with_existing_embedded_dylib(self):
        with tempfile.TemporaryDirectory() as folder:
            ipa, mod, output = self.make_inputs(folder)
            prepatched = os.path.join(folder, "prepatched.ipa")
            with zipfile.ZipFile(ipa) as source, zipfile.ZipFile(prepatched, "w") as target:
                for item in source.infolist():
                    payload = source.read(item.filename)
                    if item.filename == "Payload/TikTok.app/TikTok":
                        payload = inject_load_command(payload, "@rpath/ASJTok.dylib")
                    target.writestr(item, payload)
                target.writestr("Payload/TikTok.app/Frameworks/ASJTok.dylib", synthetic_macho())
            with self.assertRaisesRegex(PatchError, "already links standalone embedded dylib"):
                patch_ipa(prepatched, mod, output)

    def test_refuses_wrong_tiktok_version(self):
        with tempfile.TemporaryDirectory() as folder:
            ipa, mod, output = self.make_inputs(folder, "47.9.0")
            with self.assertRaisesRegex(PatchError, "not listed"):
                patch_ipa(ipa, mod, output)


if __name__ == "__main__":
    unittest.main()

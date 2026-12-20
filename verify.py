#!/usr/bin/env python3
"""Verify unsigned MiaoPrint IPA integrity before release."""
import plistlib
import struct
import sys
import zipfile


def main():
    if len(sys.argv) < 2:
        sys.exit("Usage: verify.py <path-to-ipa>")
    ipa_path = sys.argv[1]

    with zipfile.ZipFile(ipa_path, "r") as zf:
        names = set(zf.namelist())
        plist_name = "Payload/MiaoPrint.app/Info.plist"
        bin_name = "Payload/MiaoPrint.app/MiaoPrint"
        assert plist_name in names, "Missing Info.plist"
        assert bin_name in names, "Missing MiaoPrint binary"

        info = plistlib.loads(zf.read(plist_name))
        assert info.get("CFBundleIdentifier") == "com.leoter.miaoprint", (
            f"Unexpected bundle ID: {info.get('CFBundleIdentifier')}"
        )
        assert info.get("CFBundleDisplayName") == "MiaoPrint", (
            f"Unexpected display name: {info.get('CFBundleDisplayName')}"
        )
        assert info.get("NSBluetoothAlwaysUsageDescription"), (
            "Missing NSBluetoothAlwaysUsageDescription"
        )
        assert info.get("NSPhotoLibraryUsageDescription"), (
            "Missing NSPhotoLibraryUsageDescription"
        )

        binary = zf.read(bin_name)
        magic = struct.unpack("<I", binary[:4])[0]
        assert magic in (0xFEEDFACF, 0xCAFEBABE, 0xBEBAFECA), (
            f"Invalid Mach-O magic: {hex(magic)}"
        )

        has_assets = any(n.endswith("Assets.car") for n in names)
        assert has_assets, "Missing compiled Assets.car (AppIcon)"

        print(f"OK: {ipa_path}")
        print(
            f"  BundleID: {info['CFBundleIdentifier']} | "
            f"Version: {info.get('CFBundleShortVersionString')}"
        )
        print(f"  Binary:   {len(binary):,} bytes | Mach-O magic: {hex(magic)}")


if __name__ == "__main__":
    main()

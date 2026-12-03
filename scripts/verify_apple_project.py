#!/usr/bin/env python3
"""
Comprehensive static & structural verifier for the universal Daily Reading Xcode project:
1. Audits all 5 SwiftData @Model classes for CloudKit Private Database compliance
   (no @Attribute(.unique), default values or optionals on all stored properties).
2. Audits all SwiftUI views for unguarded iOS-only or macOS-only APIs.
3. Validates XML/Plist syntax of entitlements and shared xcscheme.
4. Validates Assets.xcassets JSON manifests and PNG dimensions.
5. Enforces 100% English policy (zero CJK characters in code/strings/JSON).
"""

import json
import pathlib
import plistlib
import re
import subprocess
import xml.etree.ElementTree as ET
from PIL import Image

ROOT = pathlib.Path("/home/antigravity/DailyReading")


def check_cloudkit_models() -> None:
    models_file = ROOT / "App/Persistence/SwiftDataModels.swift"
    txt = models_file.read_text(encoding="utf-8")
    code_only = "\n".join(ln for ln in txt.splitlines() if not ln.strip().startswith("//"))

    assert "@Attribute(.unique)" not in code_only, "CloudKit Private DB forbids @Attribute(.unique)!"
    expected_models = ["ReadingEntry", "VocabWord", "CraftNote", "WeeklyCraftQuiz", "MonthlyExam"]
    for m in expected_models:
        assert f"public final class {m}" in txt, f"Missing required @Model class {m}"

    # Verify every stored `public var` in SwiftDataModels.swift has `= ` default value
    for lineno, line in enumerate(txt.splitlines(), start=1):
        stripped = line.strip()
        if stripped.startswith("public var ") and "{" not in stripped:
            assert "=" in stripped, f"Line {lineno} in SwiftDataModels.swift lacks CloudKit default value: {stripped}"


def check_universal_platform_guards() -> None:
    for path in sorted((ROOT / "App").rglob("*.swift")):
        txt = path.read_text(encoding="utf-8")
        if ".navigationBarTitleDisplayMode" in txt:
            assert "#if os(iOS)" in txt, f"Unguarded navigationBarTitleDisplayMode in {path}"
        if "UIPasteboard" in txt or "UIApplication" in txt:
            assert "os(iOS)" in txt or "canImport(UIKit)" in txt, f"Unguarded UIKit symbol in {path}"
        if "NSPasteboard" in txt or "NSApplication" in txt:
            assert "os(macOS)" in txt or "canImport(AppKit)" in txt, f"Unguarded AppKit symbol in {path}"


def check_plists_and_scheme() -> None:
    for ent in ["App/Resources/DailyReading.entitlements", "App/Resources/DailyReading.CloudKit.entitlements"]:
        with (ROOT / ent).open("rb") as f:
            data = plistlib.load(f)
            assert isinstance(data, dict), f"Invalid plist {ent}"

    scheme = ROOT / "DailyReading.xcodeproj/xcshareddata/xcschemes/DailyReading.xcscheme"
    tree = ET.parse(scheme)
    assert tree.getroot().tag == "Scheme"


def check_asset_catalog() -> None:
    icon_dir = ROOT / "App/Resources/Assets.xcassets/AppIcon.appiconset"
    manifest = json.loads((icon_dir / "Contents.json").read_text(encoding="utf-8"))
    for entry in manifest["images"]:
        fn = entry["filename"]
        img_path = icon_dir / fn
        assert img_path.exists(), f"Missing icon file {fn}"
        w, h = Image.open(img_path).size
        base_w = int(entry["size"].split("x")[0])
        scale = int(entry.get("scale", "1x").replace("x", ""))
        assert (w, h) == (base_w * scale, base_w * scale), f"Icon {fn} expected {base_w*scale}px, got {w}x{h}"


def check_english_only_policy() -> None:
    cjk_re = re.compile(r"[\u4e00-\u9fff]")
    checked = 0
    for ext in ("*.swift", "*.json"):
        for p in ROOT.rglob(ext):
            if ".build" in p.parts:
                continue
            checked += 1
            content = p.read_text(encoding="utf-8")
            m = cjk_re.search(content)
            assert not m, f"Non-English character '{m.group(0)}' found in {p}"
    assert checked >= 25


def check_swift_ast_both_platforms() -> None:
    swiftc = "/home/antigravity/.local/swift/usr/bin/swiftc"
    swift_files = [str(p) for p in sorted((ROOT / "App").rglob("*.swift"))] + [
        str(p) for p in sorted((ROOT / "Tests").rglob("*.swift"))
    ]
    subprocess.check_call([swiftc, "-parse", *swift_files])


def main() -> None:
    check_cloudkit_models()
    check_universal_platform_guards()
    check_plists_and_scheme()
    check_asset_catalog()
    check_english_only_policy()
    check_swift_ast_both_platforms()
    print("ALL STATIC, CLOUDKIT, ASSET, PLIST, AND 100% ENGLISH AUDITS PASSED!")


if __name__ == "__main__":
    main()

"""Compare bounded Studio-import image samples and bindings with Bold V3 source art.

Input is a Studio audit JSON, never a full-image proof. Each image has four 4x4
RGBA windows; packed glTF roughness is compared on the green channel only.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
IMPORT = ROOT / "assets/models/lunar-art-sample/bold-v3/import"
EXPECTED_IMAGES = IMPORT / "texture-embedding-verification.json"
MATERIALS = IMPORT / "material-contract-verification.json"
MANIFEST = IMPORT / "manifest.json"
WINDOWS = {1024: [(0, 0), (512, 512), (993, 993), (245, 747)], 128: [(0, 0), (64, 64), (97, 97), (31, 93)]}
ROLES = {"color": "ColorMap", "normal": "NormalMap", "roughness": "RoughnessMap"}
ASSET_ID = re.compile(r"^rbxassetid://[1-9][0-9]*$")


def load_json(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as stream:
        value = json.load(stream)
    if not isinstance(value, dict):
        raise ValueError(f"Expected JSON object: {path}")
    return value


def expected_bindings() -> dict[str, dict[str, str]]:
    manifest = load_json(MANIFEST)
    materials = load_json(MATERIALS)["checks"]
    result = {}
    for prototype, entry in manifest["prototypes"].items():
        source_materials = materials[prototype]["materials"]
        for child in entry["children"]:
            if child["role"] == "collider":
                continue
            name = child["name"]
            if "MINERAL_" in name:
                images = {
                    "color": f"{prototype.lower()}_mineral_color",
                    "normal": "bedrock_normal",
                    "roughness": "bedrock_roughness",
                }
            else:
                matches = [value["shader"]["images"] for visual, value in source_materials.items() if visual in name]
                if len(matches) != 1:
                    raise ValueError(f"Cannot derive material binding for {prototype}/{name}")
                images = matches[0]
            result[f"{prototype}/{name}"] = {ROLES[role]: image for role, image in images.items()}
    for swatch, entry in manifest["swatches"].items():
        family = entry["family"]
        result[f"swatch/{swatch}"] = {role: f"{family}_{source}" for source, role in ROLES.items()}
    return result


def compare(audit: dict) -> dict:
    issues: list[str] = []
    warnings: list[str] = []
    phase = audit.get("phase", "raw")
    if phase not in ("raw", "normalized"):
        issues.append(f"phase must be raw or normalized, got {phase!r}")
    if audit.get("placeId") != 114300851838412:
        issues.append("Wrong or missing Game placeId")

    expected = {item["name"]: item for item in load_json(EXPECTED_IMAGES)["textures"]}
    textures = audit.get("textures")
    if not isinstance(textures, list):
        textures = []
        issues.append("textures must be a list")
    seen_names: set[str] = set()
    ids: dict[str, str] = {}
    pixels = 0
    for item in textures:
        if not isinstance(item, dict):
            issues.append("Invalid texture entry")
            continue
        name = item.get("name")
        if name not in expected or name in seen_names:
            issues.append(f"Unexpected or duplicate texture name {name!r}")
            continue
        seen_names.add(name)
        source = expected[name]
        role = "ColorMap" if name.endswith("_color") else "NormalMap" if name.endswith("_normal") else "RoughnessMap"
        if item.get("role") != role:
            issues.append(f"{name}: role must be {role}")
        asset_id = item.get("id")
        if not isinstance(asset_id, str) or not ASSET_ID.fullmatch(asset_id):
            issues.append(f"{name}: invalid asset ID")
        elif asset_id in ids.values():
            issues.append(f"{name}: asset ID reused by another image")
        else:
            ids[name] = asset_id
        if item.get("readOk") is not True:
            issues.append(f"{name}: Studio image read failed")
        if item.get("creatorGroupId") != 751477154:
            issues.append(f"{name}: image is not attributed to FishyStudio group")
        image = item.get("image") or {}
        size = image.get("size")
        if size != source["size"]:
            issues.append(f"{name}: size {size!r} differs from source {source['size']!r}")
            continue
        windows = image.get("samples")
        expected_positions = WINDOWS[size[0]]
        if not isinstance(windows, list) or len(windows) != 4:
            issues.append(f"{name}: expected four sample windows")
            continue
        png = ROOT / source["source"]
        if hashlib.sha256(png.read_bytes()).hexdigest() != source["sourceSha256"]:
            issues.append(f"{name}: source PNG changed since bundle verification")
            continue
        with Image.open(png) as opened:
            original = opened.convert("RGBA")
            for index, (x, y) in enumerate(expected_positions):
                window = windows[index]
                if not isinstance(window, dict) or (window.get("x"), window.get("y")) != (x, y):
                    issues.append(f"{name}: sample window {index} has wrong coordinate")
                    continue
                rgba = window.get("rgba")
                if not isinstance(rgba, list) or len(rgba) != 64 or any(type(v) is not int or not 0 <= v <= 255 for v in rgba):
                    issues.append(f"{name}: sample window {index} needs 64 RGBA bytes")
                    continue
                crop = original.crop((x, y, x + 4, y + 4)).tobytes()
                channels = (1,) if role == "RoughnessMap" else (0, 1, 2, 3)
                if any(rgba[4 * pixel + channel] != crop[4 * pixel + (0 if role == "RoughnessMap" else channel)] for pixel in range(16) for channel in channels):
                    issues.append(f"{name}: sampled pixels differ at ({x},{y})")
                else:
                    pixels += 16
    for missing in sorted(expected.keys() - seen_names):
        issues.append(f"Missing texture {missing}")

    wanted = expected_bindings()
    bindings = audit.get("bindings")
    if not isinstance(bindings, list):
        bindings = []
        issues.append("bindings must be a list")
    seen_bindings: set[str] = set()
    for binding in bindings:
        if not isinstance(binding, dict):
            issues.append("Invalid binding entry")
            continue
        key = f"swatch/{binding['swatch']}" if "swatch" in binding else f"{binding.get('prototype')}/{binding.get('child')}"
        path = binding.get("path", key)
        maps = binding.get("maps")
        if key not in wanted and "COLLIDER_" in key:
            if maps not in (None, [], {}):
                issues.append(f"{path}: collider unexpectedly has appearance maps")
            continue
        if not isinstance(maps, dict):
            issues.append(f"{path}: maps must be an object")
            continue
        if key in seen_bindings:
            issues.append(f"Duplicate binding {key}")
            continue
        seen_bindings.add(key)
        if key not in wanted:
            issues.append(f"Unexpected binding {key}")
            continue
        for role, name in wanted[key].items():
            if maps.get(role) != ids.get(name):
                issues.append(f"{path}: {role} expected {name} ({ids.get(name)}) but got {maps.get(role)!r}")
        metalness = maps.get("MetalnessMap")
        if metalness:
            if phase == "normalized":
                issues.append(f"{path}: MetalnessMap must be empty after normalization")
            else:
                warnings.append(f"{path}: raw importer MetalnessMap requires clearing")
        if phase == "normalized":
            for color_field in ("meshColor", "surfaceColor"):
                color = binding.get(color_field)
                if color is not None and (not isinstance(color, list) or len(color) != 3 or any(abs(channel - 1) > 0.001 for channel in color)):
                    issues.append(f"{path}: {color_field} must be white after normalization")
    for missing in sorted(wanted.keys() - seen_bindings):
        issues.append(f"Missing binding {missing}")

    return {
        "status": "passed" if not issues else "failed",
        "method": "Four fixed 4x4 Studio RGBA windows per image; color/normal RGBA and packed roughness G vs source grayscale. Bounded sample proof, not a full-image hash.",
        "phase": phase,
        "sampledTextures": len(seen_names),
        "sampledPixelsMatched": pixels,
        "expectedBindings": len(wanted),
        "bindingsSeen": len(seen_bindings & wanted.keys()),
        "issues": issues,
        "warnings": warnings,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("audit", type=Path, help="Studio-generated V3 audit JSON")
    parser.add_argument("--output", type=Path, help="Write comparison JSON here")
    args = parser.parse_args()
    audit_path = args.audit.resolve()
    report = compare(load_json(audit_path))
    report["input"] = str(audit_path)
    report["inputSha256"] = hashlib.sha256(audit_path.read_bytes()).hexdigest()
    payload = json.dumps(report, indent=2) + "\n"
    if args.output:
        args.output.write_text(payload, encoding="utf-8")
    else:
        print(payload, end="")
    return 0 if report["status"] == "passed" else 1


if __name__ == "__main__":
    sys.exit(main())

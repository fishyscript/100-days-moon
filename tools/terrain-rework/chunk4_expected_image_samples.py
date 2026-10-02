"""Build/check bounded native-image pixel samples for the 57-prototype Chunk 4 GLB.

The package already has a full offline GLB-to-PNG pixel proof. This file
creates a small independent source-PNG oracle for Studio EditableImage reads.
Studio roughness is glTF-packed into G, so compare native G to source PNG R.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
BUNDLE = ROOT / "assets/models/lunar-rework/chunk4"
ORE = ROOT / "assets/models/lunar-ores/chunk4"
MAPS = ROOT / "assets/materials/lunar-terrain/bold-v3/rough-pass"
EVIDENCE = ROOT / ".superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk4-evidence"
DEFAULT_OUTPUT = EVIDENCE / "expected-image-samples.json"
RAW_BINDINGS = BUNDLE / "native/evidence/native-bindings.json"
WINDOWS = {
    1024: ((0, 0), (512, 512), (993, 993), (245, 747)),
    256: ((0, 0), (128, 128), (225, 225), (61, 187)),
}
ID_PATTERN = re.compile(r"^rbxassetid://[1-9][0-9]*$")


def read_json(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as stream:
        result = json.load(stream)
    assert isinstance(result, dict), path
    return result


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_path(name: str) -> Path:
    if name in {f"{family}_{channel}" for family in ("regolith", "bedrock", "basalt") for channel in ("color", "normal", "roughness")}:
        return MAPS / f"{name}.png"
    return ORE / f"{name}.png"


def expected_manifest() -> dict:
    bundle_manifest = read_json(BUNDLE / "manifest.json")
    pixel_proof = read_json(BUNDLE / "pixel-verification.json")
    ore_images = read_json(ORE / "image-verification.json")["results"]
    rough_contract = read_json(MAPS / "material-contract.json")
    raw_bindings = read_json(RAW_BINDINGS)
    glb = BUNDLE / "LunarChunk4All57.glb"
    bundle_sha = sha(glb)
    assert bundle_sha == bundle_manifest["outputGLBSha256"]
    assert pixel_proof["status"] == "PASS" and pixel_proof["imagesChecked"] == 18
    images = []
    names = set()
    for item in pixel_proof["images"]:
        name = item["image"]
        assert name not in names, name
        names.add(name)
        path = source_path(name)
        assert path.is_file(), path
        source_sha = sha(path)
        if name.endswith("_mineral_color"):
            assert source_sha == ore_images[name]["sourceSha256"], name
        else:
            family, channel = name.split("_")
            assert source_sha == rough_contract["families"][family]["maps"][channel]["sha256"], name
        assert item["maximumPixelError"] == 0 and item["differingSamples"] == 0, name
        with Image.open(path) as opened:
            rgba = opened.convert("RGBA")
            width, height = rgba.size
            assert [width, height] == item["dimensions"] and width == height and width in WINDOWS, name
            samples = []
            for x, y in WINDOWS[width]:
                pixels = list(rgba.crop((x, y, x + 4, y + 4)).tobytes())
                assert len(pixels) == 64
                samples.append({"x": x, "y": y, "expectedSourceRgba": pixels})
        role = "RoughnessMap" if name.endswith("roughness") else "NormalMap" if name.endswith("normal") else "ColorMap"
        if name.endswith("_mineral_color"):
            resource = name.split("_")[0].capitalize()
            raw_id = raw_bindings[f"mineral_{resource}"]["color"]
        else:
            family, channel = name.split("_")
            raw_id = raw_bindings[family][channel]
        assert ID_PATTERN.fullmatch(raw_id), (name, raw_id)
        images.append({
            "name": name,
            "role": role,
            "rawImportedId": raw_id,
            "source": path.relative_to(ROOT).as_posix(),
            "sourceSha256": source_sha,
            "dimensions": [width, height],
            "nativeReadFormat": "RGBA8",
            "studioCompare": "native G to source R" if role == "RoughnessMap" else "native RGBA to source RGBA",
            "samples": samples,
        })
    assert len(images) == len(names) == 18
    return {
        "schema": "chunk4-native-image-samples-v1",
        "placeId": 114300851838412,
        "creatorGroupId": 751477154,
        "bundle": glb.relative_to(ROOT).as_posix(),
        "bundleSha256": bundle_sha,
        "sampleWindowSize": [4, 4],
        "windowsPerImage": 4,
        "imageCount": len(images),
        "sampledPixelsPerImage": 64,
        "sampledPixelsTotal": len(images) * 64,
        "provenance": "Source PNG pixels plus preexisting full embedded-GLB pixel verification; native Studio reads remain to be checked.",
        "images": images,
    }


def compare_audit(expected: dict, audit: dict) -> dict:
    issues: list[str] = []
    if audit.get("placeId") != expected["placeId"]:
        issues.append("Wrong or missing Game placeId")
    entries = audit.get("textures")
    if not isinstance(entries, list):
        return {"status": "failed", "issues": issues + ["textures must be a list"]}
    wanted = {item["name"]: item for item in expected["images"]}
    seen: set[str] = set()
    seen_ids: set[str] = set()
    matched_pixels = 0
    for entry in entries:
        if not isinstance(entry, dict):
            issues.append("Invalid texture entry")
            continue
        name = entry.get("name")
        if name not in wanted or name in seen:
            issues.append(f"Unexpected or duplicate texture {name!r}")
            continue
        seen.add(name)
        oracle = wanted[name]
        native_id = entry.get("id")
        if not isinstance(native_id, str) or not ID_PATTERN.fullmatch(native_id) or native_id in seen_ids:
            issues.append(f"{name}: missing, invalid, or duplicate native image ID")
        else:
            seen_ids.add(native_id)
            if native_id != oracle["rawImportedId"]:
                issues.append(f"{name}: native ID differs from raw import binding")
        if entry.get("creatorGroupId") != expected["creatorGroupId"]:
            issues.append(f"{name}: wrong creator group")
        if entry.get("readOk") is not True or entry.get("dimensions") != oracle["dimensions"]:
            issues.append(f"{name}: unreadable or incorrect dimensions")
            continue
        samples = entry.get("samples")
        if not isinstance(samples, list) or len(samples) != 4:
            issues.append(f"{name}: need four RGBA8 sample windows")
            continue
        for index, oracle_sample in enumerate(oracle["samples"]):
            sample = samples[index]
            if not isinstance(sample, dict) or (sample.get("x"), sample.get("y")) != (oracle_sample["x"], oracle_sample["y"]):
                issues.append(f"{name}: wrong window {index} location")
                continue
            native = sample.get("rgba")
            source = oracle_sample["expectedSourceRgba"]
            if not isinstance(native, list) or len(native) != 64 or any(type(value) is not int or not 0 <= value <= 255 for value in native):
                issues.append(f"{name}: window {index} is not 64 RGBA8 bytes")
                continue
            channels = ((1, 0),) if oracle["role"] == "RoughnessMap" else ((0, 0), (1, 1), (2, 2), (3, 3))
            if any(native[4 * pixel + left] != source[4 * pixel + right] for pixel in range(16) for left, right in channels):
                issues.append(f"{name}: window {index} pixel mismatch")
            else:
                matched_pixels += 16
    issues.extend(f"Missing {name}" for name in sorted(wanted.keys() - seen))
    return {"status": "passed" if not issues else "failed", "imagesSeen": len(seen),
            "sampledPixelsMatched": matched_pixels, "issues": issues}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--audit", type=Path, help="Optional Studio native image audit JSON to compare")
    args = parser.parse_args()
    expected = expected_manifest()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(expected, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {args.output}: {expected['imageCount']} images, {expected['sampledPixelsTotal']} expected pixels")
    if args.audit:
        report = compare_audit(expected, read_json(args.audit))
        print(json.dumps(report, indent=2))
        return 0 if report["status"] == "passed" else 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

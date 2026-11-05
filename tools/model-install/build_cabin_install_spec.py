"""Build the Selene 12 cabin Studio commands from `assets/models/cabin-selene-12/`; no Studio access.

    python -B tools/model-install/build_cabin_install_spec.py [--chunk-bytes N]

Writes cabin-install-spec.json and out/install_cabin.generated.luau,
out/verify_cabin.generated.luau, out/restore_cabin.generated.luau.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
from typing import Any

from model_install_common import convert_axis, convert_bounds, generate_commands, luau_block, palette_material, vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
CABIN = REPO / "assets/models/cabin-selene-12"
SCRIPTS = ("install_cabin", "verify_cabin", "restore_cabin")
IMPORT_NAME = "Cabin_Selene12"
# RUN_INTRO.CABIN finds the template by name and PrimaryPart only, so these two are the installer's own.
ROOT_NAME = "Root"
PART_ATTRIBUTE = "CabinPart"
OBJECT_NAME = re.compile(r"^CAB_(Cabin|Window)_[A-Za-z]+$")
SEATS = (*(f"Seat_{index}" for index in range(1, 7)), "PilotSeat", "CopilotSeat")
# Lit strips and glass shouldn't throw shadows into the room; the opaque shell does.
UNSHADOWED = frozenset({"Neon", "Glass"})
MARKER_TOLERANCE = 1e-4


def read_contract(repo: Path) -> dict[str, Any]:
    text = (repo / "src/shared/Config/RunIntroConfig.luau").read_text(encoding="utf-8-sig")
    cabin = luau_block(text, "CABIN")

    def value(key: str, pattern: str) -> str:
        matches = re.findall(rf"\b{key}\s*=\s*{pattern}\s*,", cabin)
        if len(matches) != 1:
            raise ValueError(f"Missing/ambiguous RunIntroConfig.CABIN.{key}")
        return matches[0]

    path = re.findall(r"\bTEMPLATE_PATH\s*=\s*\{([^}]+)\}", text)
    if len(path) != 1:
        raise ValueError("Missing RunIntroConfig.TEMPLATE_PATH")
    transparency = float(value("GLASS_TRANSPARENCY", r"([0-9.]+)"))
    if not 0 <= transparency < 1:
        raise ValueError("CABIN.GLASS_TRANSPARENCY must be in [0, 1)")
    lights = re.findall(r'\bATTACHMENT\s*=\s*"([^"]+)"', luau_block(cabin, "MODEL_LIGHTS"))
    if not lights or len(set(lights)) != len(lights):
        raise ValueError("CABIN.MODEL_LIGHTS needs unique ATTACHMENT names")
    return {"templatePath": re.findall(r'"([^"]+)"', path[0]), "templateName": value("TEMPLATE_NAME", r'"([^"]+)"'),
            "windowPart": value("WINDOW_PART", r'"([^"]+)"'), "glassTransparency": transparency,
            "lightAttachments": lights, "rootName": ROOT_NAME, "partAttribute": PART_ATTRIBUTE}


def object_bounds(name: str, low: Any, high: Any) -> dict[str, list[float]]:
    """convert_bounds, except that a flat sheet (the window glass) may have zero extent on one axis."""
    low, high = vector(low), vector(high)
    flat = sum(a == b for a, b in zip(low, high))
    if any(a > b for a, b in zip(low, high)) or flat > 1:
        raise ValueError(f"Invalid bounds: {name}")
    if not flat:
        return convert_bounds(low, high)
    a, b = convert_axis(low), convert_axis(high)
    lo, hi = [min(x, y) for x, y in zip(a, b)], [max(x, y) for x, y in zip(a, b)]
    return {"center": [(x+y)/2 for x, y in zip(lo, hi)], "size": [y-x for x, y in zip(lo, hi)], "min": lo, "max": hi}


def close(a: list[float], b: list[float]) -> bool:
    return all(abs(x - y) <= MARKER_TOLERANCE for x, y in zip(a, b))


def attachment(entry: dict[str, Any], facing: bool) -> dict[str, Any]:
    """A marker in Roblox space, cross-checked against the `roblox` copy build.py wrote beside it."""
    name, roblox = entry["name"], entry["roblox"]
    item: dict[str, Any] = {"name": name, "position": convert_axis(entry["position"])}
    if not close(item["position"], vector(roblox["position"])):
        raise ValueError(f"Marker {name}: Blender and Roblox positions disagree")
    if facing != ("facing" in entry):
        raise ValueError(f"Marker {name}: facing {'missing' if facing else 'unexpected'}")
    if facing:
        direction = convert_axis(entry["facing"])
        if abs(math.sqrt(sum(v * v for v in direction)) - 1) > MARKER_TOLERANCE:
            raise ValueError(f"Marker {name}: facing must be a unit vector")
        if not close(direction, vector(roblox["facing"])):
            raise ValueError(f"Marker {name}: Blender and Roblox facings disagree")
        item["direction"] = direction
    return item


def build_spec(repo: Path = REPO, folder: Path = CABIN) -> dict[str, Any]:
    contract = read_contract(repo)
    paths = [folder / "mesh-report.json", folder / "markers.json", repo / "assets/models/shield-generator/palette.json",
             repo / "assets/models/poi-v4/palette.json"]
    snapshot = {p: p.read_bytes() for p in paths}
    report, markers = (json.loads(snapshot[p]) for p in paths[:2])
    if markers.get("schema") != "cabin-markers-1":
        raise ValueError("Unknown cabin markers schema")
    palette: dict[str, Any] = {}
    for p in paths[2:]:
        palette.update(json.loads(snapshot[p])["materials"])
    objects = []
    for entry in report["objects"]:
        match = OBJECT_NAME.match(entry["name"])
        if not match:
            raise ValueError(f"Unexpected object name: {entry['name']}")
        if len(entry["materials"]) != 1 or type(entry["triangles"]) is not int or entry["triangles"] <= 0:
            raise ValueError(f"Invalid materials/triangles: {entry['name']}")
        look = palette_material(entry["materials"][0], palette)
        window = match.group(1) == "Window"
        objects.append({"name": entry["name"], "part": match.group(1), "triangles": entry["triangles"], **look,
                        "castShadow": look["material"] not in UNSHADOWED,
                        "transparency": contract["glassTransparency"] if window else 0.0,
                        "bounds": object_bounds(entry["name"], entry["bounds_min"], entry["bounds_max"])})
    if len({o["name"] for o in objects}) != len(objects) or report["object_count"] != len(objects):
        raise ValueError("Duplicate or miscounted objects")
    if sum(o["triangles"] for o in objects) != report["triangles"]:
        raise ValueError("Object triangles don't add up to the report total")
    windows = [o for o in objects if o["part"] == "Window"]
    if [o["name"] for o in windows] != [contract["windowPart"]] or windows[0]["material"] != "Glass":
        raise ValueError(f"Expected one Glass window object named CABIN.WINDOW_PART ({contract['windowPart']})")
    seats = markers["seats"]
    if tuple(item["name"] for item in seats) != SEATS:
        raise ValueError(f"Seat markers must be {', '.join(SEATS)} in order")
    if markers["window"]["name"] != "Window":
        raise ValueError("The window marker must be named Window")
    attachments = [*(attachment(item, True) for item in seats), *(attachment(item, False) for item in markers["lights"]),
                   attachment(markers["window"], True)]
    names = [item["name"] for item in attachments]
    if len(set(names)) != len(names):
        raise ValueError("Duplicate marker names")
    missing = [name for name in contract["lightAttachments"] if name not in names]
    if missing:
        raise ValueError(f"CABIN.MODEL_LIGHTS names markers that don't exist: {', '.join(missing)}")
    fbx = folder / f"{IMPORT_NAME}.fbx"
    if fbx.exists():
        snapshot[fbx] = fbx.read_bytes()
    if any(p.read_bytes() != content for p, content in snapshot.items()):
        raise ValueError("Source changed during generation; rebuild")
    cabin = {"name": contract["templateName"], "importModelName": IMPORT_NAME,
             "sourceFBX": fbx.relative_to(repo).as_posix(), "fbxExists": fbx.exists(), "objects": objects,
             "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]), "triangles": report["triangles"],
             "attachments": attachments}
    cabin["cabinSpecId"] = hashlib.sha256(json.dumps(cabin, sort_keys=True).encode()).hexdigest()
    spec = {"schemaVersion": 1, "placeId": 114300851838412, "coordinateConversion": "(-Bx, Bz, By)",
            "contract": contract, "cabin": cabin,
            "sourceHashes": {p.relative_to(repo).as_posix(): hashlib.sha256(v).hexdigest() for p, v in snapshot.items()}}
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True, allow_nan=False).encode()).hexdigest()
    return spec


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = 150_000) -> list[str]:
    return generate_commands(spec, destination, chunk_bytes, target="cabin", scripts=SCRIPTS,
                             common_name="cabin_install_common.luau", spec_name="cabin-install-spec.json",
                             prefix="cabin_", loader_prefix="CabinInstallSpec_")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chunk-bytes", type=int, default=150_000)
    args = parser.parse_args()
    spec = build_spec()
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    cabin = spec["cabin"]
    print(f"{cabin['name']}: {len(cabin['objects'])} objects, {cabin['triangles']} triangles, "
          f"{len(cabin['attachments'])} attachments; FBX {'present' if cabin['fbxExists'] else 'MISSING'}")
    print(f"Wrote spec + {len(files)} files; see out/manifest.json commands.")


if __name__ == "__main__":
    main()

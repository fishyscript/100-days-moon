"""Build the supply-cache Studio commands from `assets/models/supply-cache/`; no Studio access.

    python -B tools/model-install/build_cache_install_spec.py [--chunk-bytes N]

Writes cache-install-spec.json and out/install_cache.generated.luau,
out/verify_cache.generated.luau, out/restore_cache.generated.luau.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
from typing import Any

from model_install_common import convert_axis, convert_bounds, generate_commands, palette_material, read_json

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
CACHE = REPO / "assets/models/supply-cache"
SCRIPTS = ("install_cache", "verify_cache", "restore_cache")


def read_contract(repo: Path) -> dict[str, Any]:
    text = (repo / "src/shared/Config/CacheCatalog.luau").read_text(encoding="utf-8-sig")

    def string_value(key: str) -> str:
        matches = re.findall(rf'\b{key}\s*=\s*"([^"]+)"', text)
        if len(matches) != 1:
            raise ValueError(f"Missing/ambiguous CacheCatalog.{key}")
        return matches[0]

    templates = sorted(set(re.findall(r'\btemplateName\s*=\s*"([^"]+)"', text)))
    if templates != ["SupplyCache"]:
        raise ValueError(f"Unexpected cache templates {templates}")
    colours = re.findall(r"\bSEALED_COLOR\s*=\s*Color3\.fromRGB\((\d+),\s*(\d+),\s*(\d+)\)", text)
    if len(colours) != 1:
        raise ValueError("Missing SEALED_COLOR")
    return {"templateFolder": string_value("TEMPLATE_FOLDER_NAME"), "templateName": "SupplyCache",
            "groupAttribute": string_value("GROUP_ATTRIBUTE"), "groupName": string_value("GROUP_NAME"),
            "pivotAttachment": string_value("PIVOT_ATTACHMENT_NAME"), "stripName": string_value("STRIP_NAME"),
            "lightName": string_value("LIGHT_NAME"), "sealedColorRGB": [int(v) for v in colours[0]]}


def build_spec(repo: Path = REPO) -> dict[str, Any]:
    contract = read_contract(repo)
    paths = [CACHE / "mesh-report.json", CACHE / "markers.json", repo / "assets/models/shield-generator/palette.json",
             repo / "assets/models/poi-v4/palette.json"]
    snapshot = {p: p.read_bytes() for p in paths}
    report, markers = (json.loads(snapshot[p]) for p in paths[:2])
    palette: dict[str, Any] = {}
    for p in paths[2:]:
        for key, entry in json.loads(snapshot[p])["materials"].items():
            palette[key] = entry
    if markers.get("schema") != "cache-markers-1":
        raise ValueError("Unknown cache markers schema")
    objects = []
    for entry in report["objects"]:
        if len(entry["materials"]) != 1 or type(entry["triangles"]) is not int or entry["triangles"] <= 0:
            raise ValueError(f"Invalid materials/triangles: {entry['name']}")
        objects.append({"name": entry["name"], "triangles": entry["triangles"],
                        **palette_material(entry["materials"][0], palette),
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"])})
    by_name = {o["name"]: o for o in objects}
    if len(by_name) != len(objects) or report["object_count"] != len(objects):
        raise ValueError("Duplicate or miscounted objects")
    lid = markers["Lid"]
    if any(m not in by_name for m in lid["members"]):
        raise ValueError("Lid member missing from the mesh report")
    if markers["StatusStrip"] not in by_name:
        raise ValueError("Status strip object missing")
    collisions = []
    for box in markers["Collision"]:
        c, s = box["center"], box["size"]
        collisions.append({"name": box["name"], **convert_bounds([c[i] - s[i] / 2 for i in range(3)], [c[i] + s[i] / 2 for i in range(3)])})
    fbx = CACHE / "SupplyCache.fbx"
    if fbx.exists():
        snapshot[fbx] = fbx.read_bytes()
    if any(p.read_bytes() != content for p, content in snapshot.items()):
        raise ValueError("Source changed during generation; rebuild")
    cache = {"name": contract["templateName"], "importModelName": "SupplyCache", "sourceFBX": fbx.relative_to(repo).as_posix(),
             "fbxExists": fbx.exists(), "objects": objects, "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
             "triangles": report["triangles"], "root": convert_axis(markers["Root"]["position"]),
             "collisions": collisions, "promptAnchor": convert_axis(markers["PromptAnchor"]["position"]),
             "statusLight": {"position": convert_axis(markers["StatusLight"]["position"]), "part": markers["StatusLight"]["part"]},
             "statusStrip": markers["StatusStrip"],
             "lid": {"members": lid["members"], "pivot": convert_axis(lid["pivot"]), "openDegrees": float(lid["open_degrees"])},
             "neon": list(markers.get("neon", []))}
    cache["cacheSpecId"] = hashlib.sha256(json.dumps(cache, sort_keys=True).encode()).hexdigest()
    spec = {"schemaVersion": 1, "placeId": 114300851838412, "coordinateConversion": "(-Bx, Bz, By)",
            "contract": contract, "cache": cache,
            "sourceHashes": {p.relative_to(repo).as_posix(): hashlib.sha256(v).hexdigest() for p, v in snapshot.items()}}
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True, allow_nan=False).encode()).hexdigest()
    return spec


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = 150_000) -> list[str]:
    return generate_commands(spec, destination, chunk_bytes, target="cache", scripts=SCRIPTS,
                             common_name="cache_install_common.luau", spec_name="cache-install-spec.json",
                             prefix="cache_", loader_prefix="CacheInstallSpec_")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chunk-bytes", type=int, default=150_000)
    args = parser.parse_args()
    spec = build_spec()
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    cache = spec["cache"]
    print(f"{cache['name']}: {len(cache['objects'])} objects, {cache['triangles']} triangles, "
          f"lid members {len(cache['lid']['members'])}; FBX {'present' if cache['fbxExists'] else 'MISSING'}")
    print(f"Wrote spec + {len(files)} files; see out/manifest.json commands.")


if __name__ == "__main__":
    main()

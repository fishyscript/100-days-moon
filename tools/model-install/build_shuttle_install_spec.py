"""Build the Selene 12 shuttle Studio commands from `assets/models/shuttle-selene-12/`; no Studio access.

    python -B tools/model-install/build_shuttle_install_spec.py [--chunk-bytes N]

Writes shuttle-install-spec.json and out/install_shuttle.generated.luau,
out/verify_shuttle.generated.luau, out/restore_shuttle.generated.luau.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
from typing import Any

from model_install_common import convert_axis, convert_bounds, generate_commands, luau_block, palette_material

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SHUTTLE = REPO / "assets/models/shuttle-selene-12"
SCRIPTS = ("install_shuttle", "verify_shuttle", "restore_shuttle")
IMPORT_NAME = "Shuttle_Selene12"
OBJECT_NAME = re.compile(r"^SEL_(Hull|Ramp|EnginePodL|Beacon)_[A-Za-z]+$")


def read_contract(repo: Path) -> dict[str, Any]:
    text = (repo / "src/shared/Config/RunIntroConfig.luau").read_text(encoding="utf-8-sig")
    # CABIN has a TEMPLATE_NAME too, so the shuttle's keys are read from its own table.
    shuttle = luau_block(text, "SHUTTLE")

    def string_value(key: str) -> str:
        matches = re.findall(rf'\b{key}\s*=\s*"([^"]+)"', shuttle)
        if len(matches) != 1:
            raise ValueError(f"Missing/ambiguous RunIntroConfig.{key}")
        return matches[0]

    path = re.findall(r"\bTEMPLATE_PATH\s*=\s*\{([^}]+)\}", text)
    if len(path) != 1:
        raise ValueError("Missing RunIntroConfig.TEMPLATE_PATH")
    return {"templatePath": re.findall(r'"([^"]+)"', path[0]), "templateName": string_value("TEMPLATE_NAME"),
            "partAttribute": string_value("PART_ATTRIBUTE"), "rootName": string_value("ROOT_NAME")}


def attachment(entry: dict[str, Any]) -> dict[str, Any]:
    item = {"name": entry["name"], "position": convert_axis(entry["position"])}
    if "direction" in entry:
        item["direction"] = convert_axis(entry["direction"])
    return item


def build_spec(repo: Path = REPO, folder: Path = SHUTTLE) -> dict[str, Any]:
    contract = read_contract(repo)
    paths = [folder / "mesh-report.json", folder / "markers.json", repo / "assets/models/shield-generator/palette.json",
             repo / "assets/models/poi-v4/palette.json"]
    snapshot = {p: p.read_bytes() for p in paths}
    report, markers = (json.loads(snapshot[p]) for p in paths[:2])
    if markers.get("schema") != "shuttle-markers-1":
        raise ValueError("Unknown shuttle markers schema")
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
        objects.append({"name": entry["name"], "part": match.group(1), "triangles": entry["triangles"],
                        **palette_material(entry["materials"][0], palette),
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"])})
    if len({o["name"] for o in objects}) != len(objects) or report["object_count"] != len(objects):
        raise ValueError("Duplicate or miscounted objects")
    for part in ("Hull", "Ramp", "EnginePodL", "Beacon"):
        if not any(o["part"] == part for o in objects):
            raise ValueError(f"No {part} objects")
    fbx = folder / f"{IMPORT_NAME}.fbx"
    if fbx.exists():
        snapshot[fbx] = fbx.read_bytes()
    if any(p.read_bytes() != content for p, content in snapshot.items()):
        raise ValueError("Source changed during generation; rebuild")
    shuttle = {"name": contract["templateName"], "importModelName": IMPORT_NAME,
               "sourceFBX": fbx.relative_to(repo).as_posix(), "fbxExists": fbx.exists(), "objects": objects,
               "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]), "triangles": report["triangles"],
               "hinge": convert_axis(markers["hinge"]),
               "attachments": [attachment(item) for item in [*markers["thrusters"], *markers["lights"]]]}
    shuttle["shuttleSpecId"] = hashlib.sha256(json.dumps(shuttle, sort_keys=True).encode()).hexdigest()
    spec = {"schemaVersion": 1, "placeId": 114300851838412, "coordinateConversion": "(-Bx, Bz, By)",
            "contract": contract, "shuttle": shuttle,
            "sourceHashes": {p.relative_to(repo).as_posix(): hashlib.sha256(v).hexdigest() for p, v in snapshot.items()}}
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True, allow_nan=False).encode()).hexdigest()
    return spec


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = 150_000) -> list[str]:
    return generate_commands(spec, destination, chunk_bytes, target="shuttle", scripts=SCRIPTS,
                             common_name="shuttle_install_common.luau", spec_name="shuttle-install-spec.json",
                             prefix="shuttle_", loader_prefix="ShuttleInstallSpec_")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chunk-bytes", type=int, default=150_000)
    args = parser.parse_args()
    spec = build_spec()
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    shuttle = spec["shuttle"]
    print(f"{shuttle['name']}: {len(shuttle['objects'])} objects, {shuttle['triangles']} triangles, "
          f"{len(shuttle['attachments'])} attachments; FBX {'present' if shuttle['fbxExists'] else 'MISSING'}")
    print(f"Wrote spec + {len(files)} files; see out/manifest.json commands.")


if __name__ == "__main__":
    main()

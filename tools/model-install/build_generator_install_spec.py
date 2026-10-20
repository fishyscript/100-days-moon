"""Build offline data and self-contained Studio commands; Python standard library only."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
from pathlib import Path
from typing import Any

from model_install_common import (vector, convert_axis, dot, cross, convert_pivot, convert_bounds,
                                  read_json, palette_material, luau_string, generate_commands)

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
CHUNK_BYTES = 150_000
SCRIPTS = ("install_shield_generators", "restore_shield_generators", "verify_shield_generators")


def read_contract(config: Path) -> dict[str, Any]:
    text = config.read_text(encoding="utf-8-sig")
    text = re.sub(r"--[^\n]*", "", text)
    generator = re.search(r"\bGENERATOR\s*=\s*\{", text)
    if not generator:
        raise ValueError("GameConfig.GENERATOR missing")
    tail = text[generator.end():]
    visuals = re.search(r"\bVISUALS\s*=\s*\{(.*?)\bTEMPLATE_NAMES_BY_LEVEL\s*=\s*\{([^}]+)\}", tail, re.S)
    if not visuals:
        raise ValueError("GENERATOR.VISUALS template table missing")
    pairs = re.findall(r'\[(\d+)\]\s*=\s*"([^"]+)"', visuals[2])
    names = {int(level): name for level, name in pairs}
    if len(pairs) != 5 or set(names) != set(range(1, 6)) or len(set(names.values())) != 5:
        raise ValueError("Expected exactly five unique configured template names, levels 1..5")
    keys = {
        "assetsFolder": "ASSETS_FOLDER_NAME", "libraryFolder": "TEMPLATE_FOLDER_NAME",
        "rootName": "ROOT_PART_NAME", "visualAnchorName": "VISUAL_ANCHOR_NAME",
        "shieldOriginName": "SHIELD_ORIGIN_NAME", "reactiveAttribute": "POWER_REACTIVE_ATTRIBUTE_NAME",
    }
    result: dict[str, Any] = {"templateNames": [names[n] for n in range(1, 6)]}
    for key, constant in keys.items():
        match = re.search(rf'\b{constant}\s*=\s*"([^"]+)"', visuals[1])
        if not match:
            raise ValueError(f"Missing VISUALS.{constant}")
        result[key] = match[1]
    return result


def build_level(level: int, directory: Path, base_palette: dict[str, Any],
                contract: dict[str, Any], repo: Path) -> dict[str, Any]:
    report, pivots = (read_json(directory / name) for name in ("mesh-report.json", "pivots.json"))
    convention = pivots["axis_convention"]
    if not all(token in convention for token in ("+X", "-Y", "+Z")):
        raise ValueError(f"MK{level}: unexpected axis convention {convention!r}")
    palette = dict(base_palette)
    if (directory / "palette.json").exists():
        palette.update(read_json(directory / "palette.json")["materials"])
    objects = []
    for entry in report["objects"]:
        if len(entry["materials"]) != 1:
            raise ValueError(f"Expected one material: {entry['name']}")
        triangles = entry["triangles"]
        if type(triangles) is not int or triangles <= 0:
            raise ValueError(f"Invalid triangles: {entry['name']}")
        objects.append({"name": entry["name"], "triangles": triangles,
                        "sourceMaterial": entry["materials"][0],
                        **palette_material(entry["materials"][0], palette),
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"])})
    by_name = {obj["name"]: obj for obj in objects}
    if len(by_name) != len(objects) or not objects:
        raise ValueError(f"MK{level}: duplicate/empty object list")
    if report["object_count"] != len(objects) or report["triangles"] != sum(o["triangles"] for o in objects):
        raise ValueError(f"MK{level}: report totals disagree")
    groups: dict[str, Any] = {}
    assigned: dict[str, str] = {}
    followers = pivots.get("followers", {})
    for entry in pivots["objects"]:
        name = entry["name"]
        group_name = entry.get("group") or name
        pivot = convert_pivot(entry)
        motion = entry["suggested_motion"]
        group = groups.setdefault(group_name, {"name": group_name, "members": [], "pivot": pivot, "motion": motion})
        if group["pivot"] != pivot:
            raise ValueError(f"Group {group_name} has conflicting pivots")
        # Members may describe their own motion ("follow Ring_1; pulse"); the group keeps the leader's.
        if group["motion"].startswith("follow") and not motion.startswith("follow"):
            group["motion"] = motion
        for member in [name, *followers.get(name, [])]:
            if member not in by_name or member in assigned:
                raise ValueError(f"Missing or multiply assigned animation member: {member}")
            assigned[member] = group_name
            group["members"].append({"name": member, "role": "follower" if member != name else "leader"})
    if set(followers) - {entry["name"] for entry in pivots["objects"]}:
        raise ValueError("Follower map references a missing animation leader")
    if any(name.startswith("GEN_Anim_") and name not in assigned for name in by_name):
        raise ValueError(f"MK{level}: GEN_Anim_* part lacks pivot metadata")
    cores = sorted(name for name in by_name if name.startswith("GEN_Anim_Core_"))
    if len(cores) != 1:
        raise ValueError(f"MK{level}: expected one GEN_Anim_Core_* light host, found {cores}")
    fbx = directory / f"Shield_Generator_MK{level}.fbx"
    sources = [directory / "mesh-report.json", directory / "pivots.json", directory / "README.md",
               repo / "assets/models/shield-generator/palette.json"]
    if (directory / "palette.json").exists():
        sources.append(directory / "palette.json")
    return {
        "level": level, "templateName": contract["templateNames"][level-1],
        "importModelName": f"Shield_Generator_MK{level}",
        "sourceFBX": fbx.relative_to(repo).as_posix(), "fbxExists": fbx.exists(),
        "axisConvention": convention, "objects": objects, "groups": list(groups.values()),
        "triangles": report["triangles"],
        "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
        "light": {"part": cores[0], "position": by_name[cores[0]]["bounds"]["center"]},
        "sourceHashes": {p.relative_to(repo).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                         for p in sources},
    }


def build_spec(repo: Path = REPO) -> dict[str, Any]:
    contract = read_contract(repo / "src/shared/Config/GameConfig.luau")
    base = repo / "assets/models/shield-generator"
    palette = read_json(base / "palette.json")["materials"]
    levels, missing = [], []
    for level in range(1, 6):
        directory = base if level == 1 else base / f"mk{level}"
        absent = [name for name in ("mesh-report.json", "pivots.json", "README.md")
                  if not (directory / name).is_file()]
        if absent:
            missing.append({"level": level, "reason": "Missing " + ", ".join(absent)})
            continue
        item = build_level(level, directory, palette, contract, repo)
        item["levelSpecId"] = hashlib.sha256(json.dumps(item, sort_keys=True).encode()).hexdigest()
        levels.append(item)
    spec = {"schemaVersion": 3, "placeId": 114300851838412, "contract": contract,
            "coordinateConversion": "(-Bx, Bz, By)", "levels": levels, "missingLevels": missing}
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True).encode()).hexdigest()
    return spec


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = CHUNK_BYTES) -> list[str]:
    return generate_commands(spec, destination, chunk_bytes, target="generators", scripts=SCRIPTS,
                             common_name="generator_install_common.luau",
                             spec_name="generator-install-spec.json", prefix="",
                             loader_prefix="ShieldGeneratorInstallSpec_")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chunk-bytes", type=int, default=CHUNK_BYTES)
    args = parser.parse_args()
    spec = build_spec()
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    for item in spec["levels"]:
        print(f"MK{item['level']}: {len(item['objects'])} objects, {item['triangles']} triangles; "
              f"FBX {'present' if item['fbxExists'] else 'MISSING (standin only until imported)'}")
    for item in spec["missingLevels"]:
        print(f"MK{item['level']}: SKIPPED: {item['reason']}")
    print(f"Wrote spec + {len(files)} commands; see out/manifest.json for execution order.")


if __name__ == "__main__":
    main()

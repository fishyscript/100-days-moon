"""Build the alien rig Studio commands from `assets/models/aliens/rig-*.json`; no Studio access.

    python -B tools/model-install/build_enemy_install_spec.py [--chunk-bytes N]

Writes enemy-install-spec.json and out/install_enemies.generated.luau,
out/verify_enemies.generated.luau, out/restore_enemies.generated.luau (see out/manifest.json).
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
ALIENS = REPO / "assets/models/aliens"
SCRIPTS = ("install_enemies", "verify_enemies", "restore_enemies")
STEMS = ("Scythe", "Brute", "Lancer")
ROBLOX_PARTS = ("Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg")
JOINTS = ("RootJoint", "Neck", "Left Shoulder", "Right Shoulder", "Left Hip", "Right Hip")


def read_contract(repo: Path) -> dict[str, Any]:
    text = (repo / "src/shared/Config/GameConfig.luau").read_text(encoding="utf-8-sig")
    enemies = re.search(r"\bENEMIES\s*=\s*\{(.*?)\n\t\},", text, re.S)
    if not enemies:
        raise ValueError("Missing ENEMIES config")
    body = enemies[1]

    def string_value(key: str) -> str:
        matches = re.findall(rf'\b{key}\s*=\s*"([^"]+)"', body)
        if len(matches) != 1:
            raise ValueError(f"Missing/ambiguous ENEMIES.{key}")
        return matches[0]

    muzzle = re.findall(r'\bMUZZLE_ATTACHMENT_NAME\s*=\s*"([^"]+)"', text)
    if len(muzzle) != 1:
        raise ValueError("Missing MUZZLE_ATTACHMENT_NAME")
    return {"templateFolder": string_value("TEMPLATE_FOLDER_NAME"), "muzzle": muzzle[0]}


def build_enemy(stem: str, palette: dict[str, Any], snapshot: dict[Path, bytes]) -> dict[str, Any]:
    rig_path, report_path = ALIENS / f"rig-{stem}.json", ALIENS / f"mesh-report-{stem}.json"
    for p in (rig_path, report_path):
        snapshot[p] = p.read_bytes()
    rig, report = json.loads(snapshot[rig_path]), json.loads(snapshot[report_path])
    if rig.get("schema") != "alien-rig-1":
        raise ValueError(f"{stem}: unknown rig schema")
    objects = []
    for entry in report["objects"]:
        if len(entry["materials"]) != 1 or type(entry["triangles"]) is not int or entry["triangles"] <= 0:
            raise ValueError(f"{stem}: invalid materials/triangles on {entry['name']}")
        objects.append({"name": entry["name"], "triangles": entry["triangles"],
                        **palette_material(entry["materials"][0], palette),
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"])})
    by_name = {o["name"]: o for o in objects}
    if len(by_name) != len(objects) or report["object_count"] != len(objects):
        raise ValueError(f"{stem}: duplicate or miscounted objects")
    parts = {}
    assigned: set[str] = set()
    for part in ROBLOX_PARTS:
        entry = rig["parts"][part]
        members = list(entry["members"])
        if entry["leader"] not in members or any(m not in by_name for m in members):
            raise ValueError(f"{stem}: bad members for {part}")
        if assigned.intersection(members):
            raise ValueError(f"{stem}: object assigned twice in {part}")
        assigned.update(members)
        parts[part] = {"leader": entry["leader"], "members": members, "collide": bool(entry["collide"])}
    equipment = rig["equipment"]
    members = list(equipment["members"])
    if equipment["leader"] not in members or any(m not in by_name for m in members) or assigned.intersection(members):
        raise ValueError(f"{stem}: bad equipment members")
    assigned.update(members)
    if equipment["limb"] not in ROBLOX_PARTS:
        raise ValueError(f"{stem}: equipment limb {equipment['limb']} is not a body part")
    if assigned != set(by_name):
        raise ValueError(f"{stem}: unassigned objects {sorted(set(by_name) - assigned)}")
    joints = {}
    for name in JOINTS:
        entry = rig["joints"][name]
        part0, part1 = entry["part0"], entry["part1"]
        if part0 not in ("HumanoidRootPart", *ROBLOX_PARTS) or part1 not in ROBLOX_PARTS:
            raise ValueError(f"{stem}: joint {name} references unknown parts")
        joints[name] = {"part0": part0, "part1": part1, "position": convert_axis(entry["position"])}
    root = rig["root"]
    rc, rs = root["center"], root["size"]
    root_bounds = convert_bounds([rc[i] - rs[i] / 2 for i in range(3)], [rc[i] + rs[i] / 2 for i in range(3)])
    attachments = []
    for att in rig.get("attachments", []):
        if att["part"] not in by_name:
            raise ValueError(f"{stem}: attachment on unknown part {att['part']}")
        look = convert_axis(att["look"])
        attachments.append({"name": att["name"], "part": att["part"], "position": convert_axis(att["position"]), "look": look})
    fbx = ALIENS / f"{rig['importModelName']}.fbx"
    if fbx.exists():
        snapshot[fbx] = fbx.read_bytes()
    enemy = {"name": rig["name"], "stem": stem, "importModelName": rig["importModelName"], "displayName": rig["displayName"],
             "sourceFBX": fbx.relative_to(REPO).as_posix(), "fbxExists": fbx.exists(), "height": float(rig["height"]),
             "objects": objects, "parts": parts, "joints": joints, "root": root_bounds, "equipment": {
                 "handleName": equipment["handleName"], "limb": equipment["limb"], "leader": equipment["leader"], "members": members},
             "attachments": attachments, "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
             "triangles": report["triangles"]}
    enemy["enemySpecId"] = hashlib.sha256(json.dumps(enemy, sort_keys=True).encode()).hexdigest()
    return enemy


def build_spec(repo: Path = REPO) -> dict[str, Any]:
    contract = read_contract(repo)
    snapshot: dict[Path, bytes] = {}
    palette: dict[str, Any] = {}
    for path in (repo / "assets/models/shield-generator/palette.json", ALIENS / "palette.json"):
        snapshot[path] = path.read_bytes()
        for key, entry in json.loads(snapshot[path])["materials"].items():
            palette[key] = entry
    enemies = [build_enemy(stem, palette, snapshot) for stem in STEMS]
    if any(p.read_bytes() != content for p, content in snapshot.items()):
        raise ValueError("Source changed during generation; rebuild")
    spec = {"schemaVersion": 1, "placeId": 114300851838412, "coordinateConversion": "(-Bx, Bz, By)",
            "contract": contract, "enemies": enemies,
            "sourceHashes": {p.relative_to(repo).as_posix(): hashlib.sha256(v).hexdigest() for p, v in snapshot.items()}}
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True, allow_nan=False).encode()).hexdigest()
    return spec


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = 150_000) -> list[str]:
    return generate_commands(spec, destination, chunk_bytes, target="enemies", scripts=SCRIPTS,
                             common_name="enemy_install_common.luau", spec_name="enemy-install-spec.json",
                             prefix="enemy_", loader_prefix="EnemyInstallSpec_")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chunk-bytes", type=int, default=150_000)
    args = parser.parse_args()
    spec = build_spec()
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    for enemy in spec["enemies"]:
        print(f"{enemy['name']}: {len(enemy['objects'])} objects, {enemy['triangles']} triangles, "
              f"height {enemy['height']:.2f}; FBX {'present' if enemy['fbxExists'] else 'MISSING'}")
    print(f"Wrote spec + {len(files)} files; see out/manifest.json commands.")


if __name__ == "__main__":
    main()

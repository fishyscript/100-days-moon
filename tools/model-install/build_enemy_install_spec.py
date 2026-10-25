"""Build alien rig Studio commands from v1/v2 metadata; no Studio access.

    python -B tools/model-install/build_enemy_install_spec.py [--rig-version auto|1|2] [--chunk-bytes N]

Writes enemy-install-spec.json and out/install_enemies.generated.luau,
out/verify_enemies.generated.luau, out/restore_enemies.generated.luau (see out/manifest.json).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
from typing import Any

from model_install_common import convert_axis, convert_bounds, generate_commands, palette_material, vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
ALIENS = REPO / "assets/models/aliens"
SCRIPTS = ("install_enemies", "verify_enemies", "restore_enemies")
STEMS = ("Scythe", "Brute", "Lancer")
ROBLOX_PARTS = ("Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg")
JOINTS = ("RootJoint", "Neck", "Left Shoulder", "Right Shoulder", "Left Hip", "Right Hip")
R15_JOINTS = {
    "Root": ("HumanoidRootPart", "LowerTorso"), "Waist": ("LowerTorso", "UpperTorso"),
    "Neck": ("UpperTorso", "Head"),
    **{side + joint: (parent if parent in ("UpperTorso", "LowerTorso") else side + parent, side + child)
       for side in ("Left", "Right") for joint, parent, child in (
           ("Shoulder", "UpperTorso", "UpperArm"), ("Elbow", "UpperArm", "LowerArm"),
           ("Wrist", "LowerArm", "Hand"), ("Hip", "LowerTorso", "UpperLeg"),
           ("Knee", "UpperLeg", "LowerLeg"), ("Ankle", "LowerLeg", "Foot"))},
}
# alien-remake budgets (docs/specs/alien-remake.md, raised 2026-10-24 for plated surfaces)
RIG2_MAX_OBJECTS = 64
RIG2_MAX_TRIANGLES = 7000
R15_PARTS = tuple(child for _, child in R15_JOINTS.values())
R15_COLLIDERS = {"UpperTorso", "LowerTorso", "Head", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"}
R15_EQUIPMENT = {"Scythe": ("SwordAlien", "SwordHandle", "RightLowerArm"),
                 "Brute": ("BruteAlien", "ClubHandle", "RightHand"),
                 "Lancer": ("RifleAlien", "CannonHandle", "RightLowerArm")}


def source_directory(repo: Path, stem: str, rig_version: str) -> tuple[Path, str]:
    if rig_version not in ("1", "2", "auto"):
        raise ValueError(f"Unknown rig version: {rig_version}")
    newer = repo / "assets/models/aliens-v2" / stem.lower()
    if rig_version != "1":
        if (newer / f"rig-{stem}.json").is_file():
            return newer, "alien-rig-2"
        if rig_version == "2":
            raise ValueError(f"{stem}: alien-rig-2 rig missing in {newer}")
        print(f"{stem}: alien-rig-2 rig missing; fallback to alien-rig-1")
    return repo / "assets/models/aliens", "alien-rig-1"


def positive_number(value: Any, label: str, *, allow_zero: bool = False) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        raise ValueError(f"{label}: expected finite number")
    if value < 0 or (value == 0 and not allow_zero):
        raise ValueError(f"{label}: invalid negative/zero value")
    return float(value)


def matching_vector(actual: Any, expected: list[float], label: str) -> None:
    if any(abs(a - b) > 0.0001 for a, b in zip(vector(actual), expected)):
        raise ValueError(f"{label}: differs from mesh bounds")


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


def build_enemy(stem: str, palette: dict[str, Any], snapshot: dict[Path, bytes],
                repo: Path = REPO, rig_version: str = "auto") -> dict[str, Any]:
    directory, schema = source_directory(repo, stem, rig_version)
    rig_path, report_path = directory / f"rig-{stem}.json", directory / f"mesh-report-{stem}.json"
    for p in (rig_path, report_path):
        snapshot[p] = p.read_bytes()
    rig, report = json.loads(snapshot[rig_path]), json.loads(snapshot[report_path])
    if rig.get("schema") != schema:
        raise ValueError(f"{stem}: expected {schema} in {directory}")
    is_v2 = schema == "alien-rig-2"
    part_names = R15_PARTS if is_v2 else ROBLOX_PARTS
    joint_names = tuple(R15_JOINTS) if is_v2 else JOINTS
    if set(rig["parts"]) != set(part_names) or set(rig["joints"]) != set(joint_names):
        raise ValueError(f"{stem}: wrong parts/joints for {schema}")
    if is_v2 and (rig.get("rigType") != "R15" or rig.get("body") != stem
                  or rig["name"] != R15_EQUIPMENT[stem][0] or rig["importModelName"] != f"Alien_{stem}"):
        raise ValueError(f"{stem}: wrong rig type/body/name")
    objects = []
    for entry in report["objects"]:
        # The kit's mesh reports carry one "colour" per object; older reports a "materials" list.
        materials = entry["materials"] if "materials" in entry else [entry.get("colour")]
        if len(materials) != 1 or not materials[0] or type(entry["triangles"]) is not int or entry["triangles"] <= 0:
            raise ValueError(f"{stem}: invalid materials/triangles on {entry['name']}")
        objects.append({"name": entry["name"], "triangles": entry["triangles"],
                        **palette_material(materials[0], palette),
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"])})
    by_name = {o["name"]: o for o in objects}
    if len(by_name) != len(objects) or report["object_count"] != len(objects):
        raise ValueError(f"{stem}: duplicate or miscounted objects")
    if type(report["triangles"]) is not int or report["triangles"] != sum(o["triangles"] for o in objects):
        raise ValueError(f"{stem}: incorrect triangle total")
    if is_v2 and (len(objects) > RIG2_MAX_OBJECTS or report["triangles"] > RIG2_MAX_TRIANGLES):
        raise ValueError(f"{stem}: exceeds rig-2 object/triangle budget")
    if is_v2:
        if set(rig["objectCenters"]) != set(by_name):
            raise ValueError(f"{stem}: objectCenters must cover every object exactly")
        for obj in objects:
            matching_vector(convert_axis(rig["objectCenters"][obj["name"]]), obj["bounds"]["center"],
                            f"{stem}: objectCenters {obj['name']}")
            # Use the authored centres for the same rigid-fit input as v1.
            obj["bounds"]["center"] = convert_axis(rig["objectCenters"][obj["name"]])
    parts = {}
    assigned: set[str] = set()
    for part in part_names:
        entry = rig["parts"][part]
        members = list(entry["members"])
        if len(set(members)) != len(members) or entry["leader"] not in members or any(m not in by_name for m in members):
            raise ValueError(f"{stem}: bad members for {part}")
        if assigned.intersection(members):
            raise ValueError(f"{stem}: object assigned twice in {part}")
        assigned.update(members)
        if type(entry["collide"]) is not bool or (is_v2 and entry["collide"] != (part in R15_COLLIDERS)):
            raise ValueError(f"{stem}: wrong collide flag for {part}")
        if is_v2:
            bounds = by_name[entry["leader"]]["bounds"]
            matching_vector(convert_axis(entry["center"]), bounds["center"], f"{stem}: {part} center")
            size = vector(entry["size"])
            matching_vector([size[0], size[2], size[1]], bounds["size"], f"{stem}: {part} size")
        parts[part] = {"leader": entry["leader"], "members": members, "collide": entry["collide"]}
    equipment = rig["equipment"]
    members = list(equipment["members"])
    if (len(set(members)) != len(members) or equipment["leader"] not in members
            or any(m not in by_name for m in members) or assigned.intersection(members)):
        raise ValueError(f"{stem}: bad equipment members")
    assigned.update(members)
    if equipment["limb"] not in part_names:
        raise ValueError(f"{stem}: equipment limb {equipment['limb']} is not a body part")
    if assigned != set(by_name):
        raise ValueError(f"{stem}: unassigned objects {sorted(set(by_name) - assigned)}")
    if is_v2 and (equipment["handleName"], equipment["limb"]) != R15_EQUIPMENT[stem][1:]:
        raise ValueError(f"{stem}: wrong rig-2 equipment handle/limb")
    final_names = [*part_names, "HumanoidRootPart", equipment["handleName"]]
    leaders = {entry["leader"] for entry in parts.values()} | {equipment["leader"]}
    final_names.extend(name for name in by_name if name not in leaders)
    if len(set(final_names)) != len(final_names):
        raise ValueError(f"{stem}: installed part names would collide")
    joints = {}
    for name in joint_names:
        entry = rig["joints"][name]
        part0, part1 = entry["part0"], entry["part1"]
        if part0 not in ("HumanoidRootPart", *part_names) or part1 not in part_names:
            raise ValueError(f"{stem}: joint {name} references unknown parts")
        if is_v2 and (part0, part1) != R15_JOINTS[name]:
            raise ValueError(f"{stem}: wrong rig-2 topology at {name}")
        joints[name] = {"part0": part0, "part1": part1, "position": convert_axis(entry["position"])}
    root = rig["root"]
    rc, rs = vector(root["center"]), vector(root["size"])
    root_bounds = convert_bounds([rc[i] - rs[i] / 2 for i in range(3)], [rc[i] + rs[i] / 2 for i in range(3)])
    hip_height = positive_number(rig["hipHeight"], f"{stem}: hipHeight", allow_zero=True) if is_v2 else 0
    if is_v2 and abs(hip_height - (rc[2] - rs[2] / 2)) > 0.01:
        raise ValueError(f"{stem}: hipHeight must equal root ground clearance")
    attachments = []
    for att in rig.get("attachments", []):
        if is_v2 and att.get("parent") != equipment["handleName"]:
            raise ValueError(f"{stem}: attachment parent must be equipment handle")
        part = equipment["leader"] if is_v2 else att["part"]
        if part not in members:
            raise ValueError(f"{stem}: attachment on unknown equipment part {part}")
        look = convert_axis(att["look"])
        if sum(v*v for v in look) < 1e-10:
            raise ValueError(f"{stem}: zero attachment look vector")
        attachments.append({"name": att["name"], "part": part, "position": convert_axis(att["position"]), "look": look})
    if is_v2 and [a["name"] for a in attachments] != (["Muzzle"] if stem == "Lancer" else []):
        raise ValueError(f"{stem}: expected exactly one Muzzle for Lancer only")
    fbx = directory / f"{rig['importModelName']}.fbx"
    if fbx.exists():
        snapshot[fbx] = fbx.read_bytes()
    enemy = {"schema": schema, "rigType": "R15" if is_v2 else "R6", "hipHeight": hip_height,
             "name": rig["name"], "stem": stem, "importModelName": rig["importModelName"], "displayName": rig["displayName"],
             "sourceFBX": fbx.relative_to(repo).as_posix(), "fbxExists": fbx.exists(),
             "height": positive_number(rig["height"], f"{stem}: height"),
             "objects": objects, "parts": parts, "joints": joints, "root": root_bounds, "equipment": {
                 "handleName": equipment["handleName"], "limb": equipment["limb"], "leader": equipment["leader"], "members": members},
             "attachments": attachments, "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
             "triangles": report["triangles"]}
    enemy["enemySpecId"] = hashlib.sha256(json.dumps(enemy, sort_keys=True).encode()).hexdigest()
    return enemy


def build_spec(repo: Path = REPO, rig_version: str = "auto") -> dict[str, Any]:
    contract = read_contract(repo)
    snapshot: dict[Path, bytes] = {}
    palette: dict[str, Any] = {}
    for path in (repo / "assets/models/shield-generator/palette.json", repo / "assets/models/aliens/palette.json"):
        snapshot[path] = path.read_bytes()
        for key, entry in json.loads(snapshot[path])["materials"].items():
            palette[key] = entry
    enemies = [build_enemy(stem, palette, snapshot, repo, rig_version) for stem in STEMS]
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
    parser.add_argument("--rig-version", choices=("1", "2", "auto"), default="auto",
                        help="auto prefers v2 per type and reports missing-rig fallbacks; 2 requires all v2 rigs")
    args = parser.parse_args()
    spec = build_spec(rig_version=args.rig_version)
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    for enemy in spec["enemies"]:
        print(f"{enemy['name']} ({enemy['schema']}): {len(enemy['objects'])} objects, {enemy['triangles']} triangles, "
              f"height {enemy['height']:.2f}; FBX {'present' if enemy['fbxExists'] else 'MISSING'}")
    print(f"Wrote spec + {len(files)} files; see out/manifest.json commands.")


if __name__ == "__main__":
    main()

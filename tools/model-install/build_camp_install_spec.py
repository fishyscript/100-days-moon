"""Build camp-machine Studio commands from current Blender metadata; no Studio access."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
from typing import Any

from model_install_common import (
    convert_axis, convert_bounds, convert_pivot, cross, dot, generate_commands,
    palette_material, read_json, vector,
)

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SCRIPTS = ("install_camp_machines", "restore_camp_machines", "verify_camp_machines",
           "preview_camp_standin_animation")
AXES = {"X": [1.0, 0.0, 0.0], "Y": [0.0, 1.0, 0.0], "Z": [0.0, 0.0, 1.0]}


def finite(value: Any) -> float:
    if isinstance(value, bool) or not isinstance(value, (float, int)) or not math.isfinite(value):
        raise ValueError(f"Expected finite number: {value!r}")
    return float(value)


def table_body(text: str, key: str) -> str:
    """Balanced Luau table extraction; ignore braces inside strings and line comments."""
    text = re.sub(r"--[^\n]*", "", text)
    match = re.search(rf"\b{key}\s*=\s*\{{", text)
    if not match:
        raise ValueError(f"Missing config table {key}")
    depth = 1
    for token in re.finditer(r'"(?:\\.|[^"\\])*"|[{}]', text[match.end():]):
        depth += (token[0] == "{") - (token[0] == "}")
        if depth == 0:
            return text[match.end():match.end()+token.start()]
    raise ValueError(f"Unclosed table {key}")


def string_value(text: str, key: str) -> str:
    matches = re.findall(rf'\b{key}\s*=\s*"([^"]+)"', text)
    if len(matches) != 1:
        raise ValueError(f"Missing/ambiguous config string {key}")
    return matches[0]


def read_contract(repo: Path) -> dict[str, Any]:
    text = table_body((repo / "src/shared/Config/GameConfig.luau").read_text(encoding="utf-8-sig"), "CRAFTING")
    arm, grinder = table_body(text, "ARM_ANIMATION"), table_body(text, "GRINDER")
    # Remove nested sections for keys shared by the outer CRAFTING and GRINDER tables.
    outer = text.replace(grinder, "").replace(arm, "")
    result = {dest: string_value(outer, key) for dest, key in {
        "map": "GAME_MAP_NAME", "area": "CRAFT_AREA_NAME", "fabricator": "FABRICATOR_NAME",
        "console": "CONSOLE_NAME", "collision": "COLLISION_CONTAINER_NAME",
        "buildPlate": "BUILD_PLATE_NAME", "cameras": "CAMERAS_FOLDER_NAME",
        "cameraMarker": "FABRICATOR_CAMERA_MARKER_NAME", "legacyCameraMarker": "CAMERA_MARKER_NAME",
        "playerMarker": "PLAYER_MARKER_NAME", "hover": "HOVER_PART_NAME",
    }.items()}
    result["grinder"] = {dest: string_value(grinder, key) for dest, key in {
        "model": "MODEL_NAME", "hitbox": "VISUAL_HITBOX_NAME", "collision": "COLLISION_CONTAINER_NAME",
        "hopper": "TRAY_CONTAINER_NAME", "floor": "TRAY_FLOOR_NAME", "sound": "SOUND_NAME",
    }.items()}
    result["arm"] = {key: string_value(arm, key) for key in (
        "GROUP_ATTRIBUTE", "PARENT_ATTRIBUTE", "KIND_ATTRIBUTE", "AXIS_ATTRIBUTE",
        "CRAFT_VALUE_ATTRIBUTE", "MIN_ATTRIBUTE", "MAX_ATTRIBUTE", "PIVOT_ATTACHMENT_NAME",
        "STARTED_AT_ATTRIBUTE", "SECONDS_ATTRIBUTE",
    )}
    map_text = (repo / "src/shared/Config/MapGenerationConfig.luau").read_text()
    reserve = re.search(r"\bCENTRAL_RESERVE_RADIUS_STUDS\s*=\s*([0-9.]+)", map_text)
    if not reserve:
        raise ValueError("Missing camp reserve")
    result["reserveRadius"] = finite(float(reserve[1]))
    if result["reserveRadius"] <= 0:
        raise ValueError("Invalid reserve")
    return result


def check_convention(data: dict[str, Any], warnings: list[str]) -> None:
    convention = data.get("axis_convention", "")
    if not all(token in convention.lower() for token in ("right +x", "front -y", "up +z")):
        raise ValueError(f"Unknown Blender axis convention: {convention!r}")
    if "=(Blender X,Blender Z,-Blender Y)" in convention:
        warning = ("Source's advertised Roblox mapping (Bx,Bz,-By) conflicts with front -Z. "
                   "Using Blender coordinates with (-Bx,Bz,By); preconverted Roblox matrix ignored (verify).")
        if warning not in warnings:
            warnings.append(warning)
    if data.get("units", "studs") != "studs" or finite(data.get("MODEL_SCALE", 1)) != 1:
        raise ValueError("Metadata must already be in studs, MODEL_SCALE=1")


def convert_box(entry: dict[str, Any]) -> dict[str, Any]:
    rotation = vector(entry.get("rotation_euler_radians", [0, 0, 0]))
    if any(abs(v) > 1e-7 for v in rotation):
        raise ValueError("Rotated marker box unsupported; provide axis-aligned Blender box")
    center = vector(next(entry[k] for k in ("position", "center", "center_studs") if k in entry))
    size = vector(next(entry[k] for k in ("size_blender", "size", "size_studs") if k in entry))
    return convert_bounds([a-b/2 for a, b in zip(center, size)], [a+b/2 for a, b in zip(center, size)])


def convert_camera(entry: dict[str, Any]) -> dict[str, Any]:
    right, up, look = (vector(entry[key]) for key in ("right", "up", "look_vector"))
    result = convert_pivot({"name": "CameraFront", "pivot_studs": entry["position"],
                            "local_axes_world": {"X": right, "Y": up, "Z": [-v for v in look]}})
    if "look_at" in entry:
        delta = [b-a for a, b in zip(vector(entry["position"]), vector(entry["look_at"]))]
        length = math.sqrt(dot(delta, delta))
        if length == 0 or dot([v/length for v in delta], look) < 1-1e-5:
            raise ValueError("CameraFront look_at disagrees with look_vector")
    return result


def local_axis(value: Any) -> list[float]:
    axis = AXES.get(value) if isinstance(value, str) else vector(value)
    if axis is None or abs(dot(axis, axis)-1) > 1e-5:
        raise ValueError(f"Non-unit/unknown LOCAL joint axis: {value!r}")
    return list(axis)


def fabricator_groups(pivots: dict[str, Any], warnings: list[str]) -> list[dict[str, Any]]:
    result = []
    for name, entry in pivots["groups"].items():
        source_kind = entry["joint_type"]
        if source_kind not in ("hinge", "yaw", "translation", "slide", "emission", "pulse", "endpoint_span"):
            raise ValueError(f"{name}: no clear supported kind {source_kind!r}")
        kind = {"translation": "slide", "emission": "pulse", "endpoint_span": "pulse"}.get(source_kind, source_kind)
        limits = entry["joint_limits"]
        if len(limits) != 2:
            raise ValueError(f"{name}: expected two limits")
        low, high = map(finite, limits)
        rest, craft = (finite(pivots["poses"][pose][name]) for pose in ("rest", "craft"))
        if low > high or not low <= craft <= high or not low <= rest <= high:
            raise ValueError(f"{name}: invalid limits or pose out of limits")
        if kind != "pulse" and rest != 0:
            raise ValueError(f"{name}: rigid rest must be zero relative to exported pose")
        axis = local_axis(entry["joint_axis_local"]) if entry["joint_axis_local"] is not None else list(AXES["X"])
        if entry["joint_axis_local"] is None and kind != "pulse":
            raise ValueError(f"{name}: missing motion axis")
        if source_kind == "endpoint_span":
            if craft != 0 or rest != 0:
                raise ValueError(f"{name}: unsupported endpoint_span with nonzero pose")
            low, high = 0, 0
            warnings.append(f"{name}: unsupported endpoint_span; inert pulse (0..0) follows parent rigidly; "
                            "endpoint orientation/stretch is not represented (verify).")
        elif kind == "pulse":
            warnings.append(f"{name}: source {source_kind} values kept as requested; runtime pulse clamps to "
                            "0..1 added transparency, not Blender emission intensity (verify).")
        result.append({"name": name, "parent": entry.get("parent_group") or "", "kind": kind,
                       "axis": axis, "craft": craft, "min": min(0, low), "max": max(0, high),
                       "pivot": convert_pivot(entry), "members": entry["members"], "sourceKind": source_kind})
    return result


def grinder_groups(pivots: dict[str, Any], warnings: list[str]) -> list[dict[str, Any]]:
    # Current grinder is a metadata-only rig: no authored craft/limits. Never invent a pose.
    entries = {e["name"]: e for e in pivots["objects"]}
    if len(entries) != len(pivots["objects"]):
        raise ValueError("Duplicate grinder pivots")
    result, assigned = [], set()
    for name, group in pivots["animation_groups"].items():
        members = group["objects"]
        leader = entries[members[0]]
        pivot = convert_pivot(leader)
        if any(convert_pivot(entries[n]) != pivot for n in members):
            raise ValueError(f"{name}: conflicting member pivots")
        if convert_axis(group["pivot_studs"]) != pivot["position"]:
            raise ValueError(f"{name}: group/leader pivot mismatch")
        direction = finite(group["direction"])
        if direction not in (-1, 1):
            raise ValueError(f"{name}: invalid spin direction")
        axis = [v*direction for v in local_axis(group["rotation_axis_local"])]
        result.append({"name": name, "parent": "", "kind": "hinge", "axis": axis,
                       "craft": 0, "min": 0, "max": 0, "pivot": pivot, "members": members,
                       "sourceKind": "continuous_spin"})
        assigned.update(members)
    for name, entry in entries.items():
        if name in assigned:
            continue
        motion = entry["suggested_motion"]
        if "emission" in motion.lower():
            kind, axis = "pulse", list(AXES["X"])
        else:
            axis_match = re.search(r"local ([XYZ])", motion)
            if not axis_match or "rotation" not in motion:
                raise ValueError(f"{name}: no clear kind: {motion}")
            kind, axis = "hinge", local_axis(axis_match[1])
        result.append({"name": name, "parent": "", "kind": kind, "axis": axis,
                       "craft": 0, "min": 0, "max": 0, "pivot": convert_pivot(entry),
                       "members": [name, *pivots.get("followers", {}).get(name, [])], "sourceKind": motion})
    warnings.append("Grinder has no authored craft poses/joint limits or runtime animator. All groups have "
                    "craft=0, limits=0..0; roller direction is retained in local axis sign (verify).")
    return result


def validate_groups(groups: list[dict[str, Any]], objects: dict[str, Any]) -> None:
    by_name, assigned = {}, set()
    for group in groups:
        name, members = group["name"], group["members"]
        if not isinstance(name, str) or not name or name in by_name or not members:
            raise ValueError("Empty/duplicate group or members")
        if any("finger" in n.lower() for n in members) and "finger" not in name.lower():
            raise ValueError(f"{name}: finger group name must contain finger")
        for member in members:
            if member not in objects or member in assigned:
                raise ValueError(f"{name}: missing or multiply assigned member {member}")
            assigned.add(member)
        by_name[name] = group
    resolved = set()
    while len(resolved) < len(groups):
        ready = {name for name, group in by_name.items()
                 if group["parent"] == "" or group["parent"] in resolved}
        if not ready - resolved:
            raise ValueError("Missing parent or rig cycle")
        resolved.update(ready)
    if any("_Anim_" in name and name not in assigned for name in objects):
        raise ValueError("Animated object missing from pivot groups")


def build_machine(repo: Path, slug: str, contract: dict[str, Any]) -> dict[str, Any]:
    directory = repo / "assets/models" / slug
    paths = [directory / f"{name}.json" for name in ("mesh-report", "pivots", "markers")]
    snapshot = {p: p.read_bytes() for p in paths}
    report, pivots, markers = [json.loads(snapshot[p].decode("utf-8-sig")) for p in paths]
    warnings: list[str] = []
    for data in (report, pivots, markers):
        if "axis_convention" in data or data is not report:
            check_convention(data, warnings)
    palette_path = repo / "assets/models/shield-generator/palette.json"
    snapshot[palette_path] = palette_path.read_bytes()
    palette = json.loads(snapshot[palette_path])["materials"]
    own_palette = directory / "palette.json"
    if own_palette.exists():
        snapshot[own_palette] = own_palette.read_bytes()
        for key, entry in json.loads(snapshot[own_palette])["materials"].items():
            if key in palette and palette_material(key, {key: palette[key]}) != palette_material(key, {key: entry}):
                raise ValueError(f"{slug}: palette may add colours, not override {key}")
            palette[key] = entry
    objects = []
    for entry in report["objects"]:
        if len(entry["materials"]) != 1 or type(entry["triangles"]) is not int or entry["triangles"] <= 0:
            raise ValueError(f"Invalid materials/triangles: {entry['name']}")
        objects.append({"name": entry["name"], "triangles": entry["triangles"],
                        **palette_material(entry["materials"][0], palette),
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"])})
    by_name = {o["name"]: o for o in objects}
    if not objects or len(by_name) != len(objects) or report["object_count"] != len(objects):
        raise ValueError("Empty/duplicate object names or wrong count")
    if report["triangles"] != sum(o["triangles"] for o in objects):
        raise ValueError("Wrong triangle total")
    fabricator = slug == "fabricator"
    required = contract["buildPlate"] if fabricator else contract["grinder"]["floor"]
    if required not in by_name:
        raise ValueError(f"Missing runtime art name {required}")
    groups = fabricator_groups(pivots, warnings) if fabricator else grinder_groups(pivots, warnings)
    validate_groups(groups, by_name)
    box_name = contract["hover"] if fabricator else contract["grinder"]["hitbox"]
    boxes = {box_name: convert_box(markers["HoverPart" if fabricator else "VisualHitbox"])}
    collisions = [{"name": box["name"], **convert_box(box)} for box in markers["Collision"]]
    if not collisions or len({b["name"] for b in collisions}) != len(collisions):
        raise ValueError("Empty/duplicate collision boxes")
    reserved = {"Root", contract["console"], contract["collision"], contract["grinder"]["hopper"], box_name}
    if reserved.intersection(by_name):
        raise ValueError(f"Art names conflict with marker/container names: {reserved.intersection(by_name)}")
    prompt = markers["ConsolePrompt" if fabricator else "Prompt"]
    point = convert_axis(prompt["position" if fabricator else "position_studs"])
    root = [0, 0, 0] if fabricator else convert_axis(markers["Root"]["position_studs"])
    fbx = directory / ("Fabricator.fbx" if fabricator else "Grinder.fbx")
    if fbx.exists():
        snapshot[fbx] = fbx.read_bytes()
    # Refuse metadata changes mid-read. These jobs may be revising JSON concurrently.
    if any(p.read_bytes() != content for p, content in snapshot.items()):
        raise ValueError("Source changed during generation; wait for asset job, then rebuild")
    machine = {"name": contract["fabricator"] if fabricator else contract["grinder"]["model"],
               "kind": slug, "importModelName": fbx.stem, "sourceFBX": fbx.relative_to(repo).as_posix(),
               "fbxExists": fbx.exists(), "objects": objects, "groups": groups,
               "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
               "triangles": report["triangles"], "requiredArt": required,
               "boxes": boxes, "collisions": collisions, "root": root, "prompt": point,
               "camera": convert_camera(markers["CameraFront"]) if fabricator else None,
               "warnings": warnings,
               "sourceHashes": {p.relative_to(repo).as_posix(): hashlib.sha256(v).hexdigest()
                                for p, v in snapshot.items()}}
    machine["machineSpecId"] = hashlib.sha256(json.dumps(machine, sort_keys=True).encode()).hexdigest()
    return machine


def build_spec(repo: Path = REPO) -> dict[str, Any]:
    contract = read_contract(repo)
    spec = {"schemaVersion": 3, "placeId": 114300851838412, "coordinateConversion": "(-Bx, Bz, By)",
            "contract": contract, "machines": [build_machine(repo, slug, contract)
                                              for slug in ("fabricator", "grinder")]}
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True, allow_nan=False).encode()).hexdigest()
    return spec


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = 150_000) -> list[str]:
    return generate_commands(spec, destination, chunk_bytes, target="camp", scripts=SCRIPTS,
                             common_name="camp_install_common.luau", spec_name="camp-install-spec.json",
                             prefix="camp_", loader_prefix="CampMachineInstallSpec_")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chunk-bytes", type=int, default=150_000)
    args = parser.parse_args()
    spec = build_spec()
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    for machine in spec["machines"]:
        print(f"{machine['name']}: {len(machine['objects'])} objects, {len(machine['groups'])} groups; "
              f"FBX {'present' if machine['fbxExists'] else 'MISSING'}")
        for warning in machine["warnings"]:
            print("  WARNING: " + warning)
    print(f"Wrote spec + {len(files)} files; see out/manifest.json commands.")


if __name__ == "__main__":
    main()

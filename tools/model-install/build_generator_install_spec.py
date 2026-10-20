"""Build offline data and self-contained Studio commands; Python standard library only."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
CHUNK_BYTES = 150_000
SCRIPTS = ("install_shield_generators", "restore_shield_generators", "verify_shield_generators")


def vector(value: Any) -> list[float]:
    if not isinstance(value, list) or len(value) != 3:
        raise ValueError(f"Expected XYZ vector: {value!r}")
    if any(isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v) for v in value):
        raise ValueError(f"Non-finite/non-numeric vector: {value!r}")
    return [float(v) for v in value]


def convert_axis(value: Any) -> list[float]:
    x, y, z = vector(value)
    return [-x, z, y]


def dot(a: list[float], b: list[float]) -> float:
    return sum(x * y for x, y in zip(a, b))


def cross(a: list[float], b: list[float]) -> list[float]:
    return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]


def convert_pivot(entry: dict[str, Any]) -> dict[str, list[float]]:
    axes = entry["local_axes_world"]
    x, y, z = (convert_axis(axes[k]) for k in ("X", "Y", "Z"))
    if any(abs(dot(a, a)-1) > 1e-5 for a in (x, y, z)):
        raise ValueError(f"Non-unit pivot axes: {entry['name']}")
    if any(abs(dot(a, b)) > 1e-5 for a, b in ((x, y), (x, z), (y, z))):
        raise ValueError(f"Non-orthogonal pivot: {entry['name']}")
    if dot(cross(x, y), z) < 1-1e-5:
        raise ValueError(f"Reflected pivot basis: {entry['name']}")
    # Preserve Blender's LOCAL X/Y/Z for the authored motion text.
    # CFrame's third column is back (+Z), while LookVector is -Z.
    return {"position": convert_axis(entry["pivot_studs"]), "right": x, "up": y,
            "look": [-v for v in z]}


def convert_bounds(low: Any, high: Any) -> dict[str, list[float]]:
    low, high = vector(low), vector(high)
    if any(a >= b for a, b in zip(low, high)):
        raise ValueError("Bounds must have positive extent on every axis")
    a, b = convert_axis(low), convert_axis(high)
    lo, hi = [min(x, y) for x, y in zip(a, b)], [max(x, y) for x, y in zip(a, b)]
    return {"center": [(x+y)/2 for x, y in zip(lo, hi)],
            "size": [y-x for x, y in zip(lo, hi)], "min": lo, "max": hi}


def read_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8-sig"))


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


def palette_material(name: str, materials: dict[str, Any]) -> dict[str, Any]:
    # Reports use e.g. SmoothPlastic_Sage; palette keys use Sage.
    matches = [entry for key, entry in materials.items()
               if name == key or name == f"{entry['RobloxMaterial']}_{key}"]
    if len(matches) != 1:
        raise ValueError(f"Material has no unique palette match: {name}")
    entry = matches[0]
    if not re.fullmatch(r"#[0-9A-Fa-f]{6}", entry["srgb_hex"]):
        raise ValueError(f"Invalid sRGB hex: {entry}")
    rgb = [int(entry["srgb_hex"][i:i+2], 16) for i in (1, 3, 5)]
    return {"material": entry["RobloxMaterial"], "colorRGB": rgb,
            "color3": [v/255 for v in rgb]}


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


def luau_string(value: str) -> str:
    equals = "="
    while f"]{equals}]" in value:
        equals += "="
    return f"[{equals}[{value}]{equals}]"


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = CHUNK_BYTES) -> list[str]:
    destination.mkdir(parents=True, exist_ok=True)
    out = destination / "out"
    out.mkdir(exist_ok=True)
    # Remove only prior builder-owned output files listed by its own manifest.
    manifest_path = out / "manifest.json"
    if manifest_path.exists():
        for name in read_json(manifest_path)["files"]:
            if Path(name).name != name:
                raise ValueError("Unsafe previous output manifest path")
            (out / name).unlink(missing_ok=True)
    (destination / "generator-install-spec.json").write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8")
    payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True)
    common = (HERE / "generator_install_common.luau").read_text(encoding="utf-8")
    common = common.removeprefix("--!strict\n").rstrip()
    rendered = {name: (HERE / f"{name}.luau").read_text(encoding="utf-8").replace("-- __INSTALL_COMMON__", common)
                for name in SCRIPTS}
    files: list[str] = []
    sequences: dict[str, list[str]] = {}

    def write(name: str, content: str) -> None:
        if len(content.encode("utf-8")) > chunk_bytes:
            raise ValueError(f"{name} exceeds {chunk_bytes} bytes; increase --chunk-bytes for code overhead")
        (out / name).write_text(content, encoding="utf-8", newline="\n")
        files.append(name)

    chunked = any(len(text.replace("__INSTALL_SPEC__", luau_string(payload)).encode()) > chunk_bytes
                  for text in rendered.values())
    load_files: list[str] = []
    loader_name = "ShieldGeneratorInstallSpec_" + spec["specId"][:16]
    if chunked:
        if chunk_bytes < 12000:
            raise ValueError("Chunk size must leave space for command code")
        pieces = [payload[i:i+chunk_bytes-4000] for i in range(0, len(payload), chunk_bytes-4000)]
        for index, piece in enumerate(pieces, 1):
            name = f"load_spec_{index:03}.generated.luau"
            content = f'''--!strict
assert(game.PlaceId == {spec["placeId"]} and not game:GetService("RunService"):IsRunning(), "Dev Edit mode only")
local storage = game:GetService("ServerStorage")
local folder = storage:FindFirstChild("{loader_name}")
if folder then
    assert(folder:IsA("Folder") and folder:GetAttribute("SpecId") == "{spec["specId"]}", "Foreign loader folder")
else
    local created = Instance.new("Folder")
    created.Name = "{loader_name}"
    created:SetAttribute("SpecId", "{spec["specId"]}")
    created.Parent = storage
    folder = created
end
assert(folder and folder:IsA("Folder"), "Spec loader Folder missing")
local prior = folder:FindFirstChild("{index:03}")
local value = {luau_string(piece)}
if prior then
    assert(prior:IsA("StringValue") and prior.Value == value, "Conflicting spec chunk")
else
    local item = Instance.new("StringValue")
    item.Name = "{index:03}"
    item.Value = value
    item.Parent = folder
end
return "Spec chunk {index}/{len(pieces)} loaded"
'''
            write(name, content)
            load_files.append(name)
        expression = f'''(function(): string
    local folder = game:GetService("ServerStorage"):FindFirstChild("{loader_name}")
    assert(folder and folder:GetAttribute("SpecId") == "{spec["specId"]}", "Load spec chunks first")
    assert(#folder:GetChildren() == {len(pieces)}, "Incomplete spec chunks")
    local pieces: {{string}} = {{}}
    for index = 1, {len(pieces)} do
        local item = folder:FindFirstChild(string.format("%03d", index))
        assert(item and item:IsA("StringValue"), "Missing spec chunk")
        table.insert(pieces, item.Value)
    end
    return table.concat(pieces)
end)()'''
        cleanup = f'''--!strict
assert(game.PlaceId == {spec["placeId"]} and not game:GetService("RunService"):IsRunning(), "Dev Edit mode only")
local folder = game:GetService("ServerStorage"):FindFirstChild("{loader_name}")
if folder then
    assert(folder:IsA("Folder") and folder:GetAttribute("SpecId") == "{spec["specId"]}", "Foreign loader")
    folder:Destroy()
end
return "Spec loader cleaned"
'''
        write("cleanup_spec.generated.luau", cleanup)
    else:
        expression = luau_string(payload)
    for name, text in rendered.items():
        output_name = f"{name}.generated.luau"
        write(output_name, text.replace("__INSTALL_SPEC__", expression))
        sequences[name] = [*load_files, output_name]
    manifest = {"specId": spec["specId"], "chunked": chunked, "files": files, "commands": sequences,
                "cleanupAfterAllCommands": ["cleanup_spec.generated.luau"] if chunked else []}
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return files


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

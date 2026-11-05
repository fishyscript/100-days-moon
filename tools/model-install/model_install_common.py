"""Shared geometry, palette and command transport for offline model installers."""
from __future__ import annotations
import json
import math
import re
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent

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


def luau_block(text: str, key: str) -> str:
    """Body of the one `KEY = { ... }` table in Luau source, so keys repeated in other tables don't collide."""
    starts = [m.end() for m in re.finditer(rf"\b{key}\s*=\s*\{{", text)]
    if len(starts) != 1:
        raise ValueError(f"Missing/ambiguous Luau table {key}")
    depth, index, quote = 1, starts[0], ""
    while index < len(text):
        char = text[index]
        if quote:
            if char == "\\":
                index += 1
            elif char == quote:
                quote = ""
        elif char in "\"'":
            quote = char
        elif char == "[" and re.match(r"\[=*\[", text[index:]):
            raise ValueError(f"Luau long strings in {key} aren't supported; use quoted strings")
        elif text.startswith("--", index):
            if re.match(r"--\[=*\[", text[index:]):
                raise ValueError(f"Luau block comments in {key} aren't supported; use -- comments")
            newline = text.find("\n", index)
            index = len(text) if newline < 0 else newline
            continue
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return text[starts[0]:index]
        index += 1
    raise ValueError(f"Unclosed Luau table {key}")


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


def luau_string(value: str) -> str:
    equals = "="
    while f"]{equals}]" in value:
        equals += "="
    return f"[{equals}[{value}]{equals}]"


def generate_commands(spec: dict[str, Any], destination: Path, chunk_bytes: int, *,
                      target: str, scripts: tuple[str, ...], common_name: str, spec_name: str,
                      prefix: str, loader_prefix: str) -> list[str]:
    """Render everything before replacing this target's outputs. Preserve other installers."""
    payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    shared = (HERE / "model_install_common.luau").read_text(encoding="utf-8").removeprefix("--!strict\n")
    common = (HERE / common_name).read_text(encoding="utf-8").removeprefix("--!strict\n")
    common = common.replace("-- __MODEL_COMMON__", shared.rstrip()).rstrip()
    rendered = {name: (HERE / f"{name}.luau").read_text(encoding="utf-8")
                .replace("-- __INSTALL_COMMON__", common) for name in scripts}
    files: dict[str, str] = {}

    def write(name: str, content: str) -> None:
        if len(content.encode("utf-8")) > chunk_bytes:
            raise ValueError(f"{name} exceeds {chunk_bytes} bytes; increase --chunk-bytes for code overhead")
        if "__INSTALL_COMMON__" in content or "__MODEL_COMMON__" in content or "__INSTALL_SPEC__" in content:
            raise ValueError(f"Unexpanded template: {name}")
        files[name] = content

    chunked = any(len(text.replace("__INSTALL_SPEC__", luau_string(payload)).encode()) > chunk_bytes
                  for text in rendered.values())
    loaders: list[str] = []
    cleanup_files: list[str] = []
    loader_name = loader_prefix + spec["specId"][:16]
    guard = (f'assert(game.PlaceId == {spec["placeId"]} and game:GetService("RunService"):IsStudio() '
             'and not game:GetService("RunService"):IsRunning(), "Dev Edit mode only")')
    if chunked:
        if chunk_bytes < 12000:
            raise ValueError("Chunk size must leave space for command code")
        pieces = [payload[i:i+chunk_bytes-4000] for i in range(0, len(payload), chunk_bytes-4000)]
        for index, piece in enumerate(pieces, 1):
            name = f"load_{prefix}spec_{index:03}.generated.luau"
            write(name, f'''--!strict
{guard}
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
''')
            loaders.append(name)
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
        cleanup = f"cleanup_{prefix}spec.generated.luau"
        write(cleanup, f'''--!strict
{guard}
local folder = game:GetService("ServerStorage"):FindFirstChild("{loader_name}")
if folder then
    assert(folder:IsA("Folder") and folder:GetAttribute("SpecId") == "{spec["specId"]}", "Foreign loader")
    folder:Destroy()
end
return "Spec loader cleaned"
''')
        cleanup_files.append(cleanup)
    else:
        expression = luau_string(payload)
    commands = {}
    for name, text in rendered.items():
        filename = f"{name}.generated.luau"
        # Play preview reads live attributes/modules and does not need the disk spec or Edit loaders.
        needs_spec = "__INSTALL_SPEC__" in text
        write(filename, text.replace("__INSTALL_SPEC__", expression))
        commands[name] = [*(loaders if needs_spec else []), filename]
    destination.mkdir(parents=True, exist_ok=True)
    out = destination / "out"
    out.mkdir(exist_ok=True)
    manifest_path = out / "manifest.json"
    prior = read_json(manifest_path) if manifest_path.exists() else {}
    targets = prior.get("targets", {})
    if prior and not targets:  # migrate generator-only manifests without touching their files
        targets = {"generators": {k: prior[k] for k in
                   ("specId", "chunked", "files", "commands", "cleanupAfterAllCommands")}}
    stale = targets.get(target, {}).get("files", [])
    for name in stale:
        if Path(name).name != name or "/" in name or "\\" in name or not name.endswith(".generated.luau"):
            raise ValueError("Unsafe previous output manifest path")
    foreign = {n for key, entry in targets.items() if key != target for n in entry["files"]}
    if foreign.intersection(files) or foreign.intersection(stale):
        raise ValueError("Output ownership collision")
    entry = {"specId": spec["specId"], "chunked": chunked, "files": list(files),
             "commands": commands, "cleanupAfterAllCommands": cleanup_files}
    targets[target] = entry
    manifest = {**entry, "targets": targets,
                "files": [n for t in targets.values() for n in t["files"]],
                "commands": {k: v for t in targets.values() for k, v in t["commands"].items()},
                "cleanupAfterAllCommands": [n for t in targets.values() for n in t["cleanupAfterAllCommands"]]}
    for name, content in files.items():
        (out / name).write_text(content, encoding="utf-8", newline="\n")
    for name in set(stale) - files.keys():
        (out / name).unlink(missing_ok=True)
    (destination / spec_name).write_text(json.dumps(spec, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return list(files)



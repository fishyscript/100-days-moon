"""Build the Signal Beacon mast's install spec and Studio command from its Blender outputs.

Reads assets/models/poi-v4/signal-beacon/{markers.json, mesh-report.json, beacon.json} and the
family palettes; writes tools/model-install/beacon-install-spec.json and
tools/model-install/out/install_signal_beacon.generated.luau (install_signal_beacon.luau with the
spec embedded). Template contract: docs/assets/signal-beacon.md section 1. No Studio access;
standard library only.

    python -B tools/model-install/build_beacon_install_spec.py
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
from typing import Any

from build_poi_install_spec import convert_box
from model_install_common import convert_bounds, convert_axis, luau_string, palette_material

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SOURCE = REPO / "assets/models/poi-v4/signal-beacon"
PALETTES = (REPO / "assets/models/shield-generator/palette.json", REPO / "assets/models/poi-v4/palette.json")
SPEC_PATH = HERE / "beacon-install-spec.json"
TEMPLATE = HERE / "install_signal_beacon.luau"
OUT = HERE / "out" / "install_signal_beacon.generated.luau"


def digest(value: Any) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, allow_nan=False).encode()).hexdigest()


def rgb(hex_colour: str) -> list[int]:
    return [int(hex_colour[i:i + 2], 16) for i in (1, 3, 5)]


def build_spec() -> dict[str, Any]:
    markers = json.loads((SOURCE / "markers.json").read_text(encoding="utf-8-sig"))
    report = json.loads((SOURCE / "mesh-report.json").read_text(encoding="utf-8-sig"))
    beacon = json.loads((SOURCE / "beacon.json").read_text(encoding="utf-8-sig"))
    palette: dict[str, Any] = {}
    for path in PALETTES:
        palette.update(json.loads(path.read_text(encoding="utf-8-sig"))["materials"])
    roles = beacon["roles"]
    charges = {name: index + 1 for index, name in enumerate(roles["charges"])}
    if len(charges) != 6:
        raise ValueError("expected six charge segments")
    dish = set(roles["dish"])
    objects = []
    for entry in report["objects"]:
        name = entry["name"]
        if len(entry["materials"]) != 1:
            raise ValueError(f"{name}: expected one material")
        colour = palette_material(entry["materials"][0], palette)
        install_name = name
        extra: dict[str, Any] = {}
        if name in charges:
            install_name = f"Charge_{charges[name]}"
            extra["chargeIndex"] = charges[name]
        elif name == roles["topLight"]:
            install_name = "TopLight"
            extra["topLight"] = True
        if name in dish:
            extra["animGroup"] = "Dish"
        objects.append({"name": name, "installName": install_name, "colorRGB": colour["colorRGB"],
                        "material": colour["material"],
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"]),
                        "triangles": entry["triangles"], **extra})
    missing = (set(charges) | {roles["topLight"]} | dish) - {o["name"] for o in objects}
    if missing:
        raise ValueError(f"roles name unknown objects: {sorted(missing)}")
    spec = {
        "schemaVersion": 1,
        "placeId": 114300851838412,
        "coordinateConversion": "(-Bx, Bz, By)",
        "name": "SignalBeacon",
        "importModelName": "SignalBeacon",
        "sourceFBX": "assets/models/poi-v4/signal-beacon/SignalBeacon.fbx",
        "footprint": beacon["footprint"],
        "objects": objects,
        "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
        "triangles": report["triangles"],
        "collision": [convert_box(box) for box in markers["collision"]],
        "attachments": {name: convert_axis(position) for name, position in beacon["attachments"].items()},
        "topLight": {"name": beacon["topLight"]["name"], "range": beacon["topLight"]["range"],
                     "colorRGB": rgb(palette[beacon["topLight"]["colour"]]["srgb_hex"])},
    }
    spec["specId"] = digest(spec)
    return spec


def main() -> None:
    spec = build_spec()
    SPEC_PATH.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8", newline="\n")
    payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    template = TEMPLATE.read_text(encoding="utf-8")
    if "__INSTALL_SPEC__" not in template:
        raise ValueError("install_signal_beacon.luau has no __INSTALL_SPEC__ marker")
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(template.replace("__INSTALL_SPEC__", luau_string(payload)), encoding="utf-8", newline="\n")
    print(f"{spec['name']}: {len(spec['objects'])} objects, {spec['triangles']} triangles, "
          f"{len(spec['collision'])} colliders; wrote {SPEC_PATH.name} and {OUT.relative_to(REPO).as_posix()}")


if __name__ == "__main__":
    main()

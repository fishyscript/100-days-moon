"""Build the intro shuttle wreck's install spec and Studio command from its Blender outputs.

Reads assets/models/intro-shuttle-wreck/{export-report.json, wreck-report.json} (from
build_wreck.py) and writes tools/model-install/shuttle-wreck-install-spec.json and
tools/model-install/out/install_shuttle_wreck.generated.luau (install_shuttle_wreck.luau with the
spec embedded). Brief: docs/assets/intro-shuttle-wreck.md. Standard library only.

    python -B tools/model-install/build_wreck_install_spec.py

The template goes next to the intro's Selene 12, in ReplicatedStorage.Shared plus
RUN_INTRO.TEMPLATE_PATH (Assets/Cinematics/RunIntro), where the client's intro code reads it.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
from typing import Any

from model_install_common import convert_bounds, luau_string

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SOURCE = REPO / "assets/models/intro-shuttle-wreck"
SPEC_PATH = HERE / "shuttle-wreck-install-spec.json"
TEMPLATE = HERE / "install_shuttle_wreck.luau"
OUT = HERE / "out" / "install_shuttle_wreck.generated.luau"

PLACE_ID = 114300851838412
NAME = "ShuttleWreck_Selene12"
FOLDER = ["Shared", "Assets", "Cinematics", "RunIntro"]  # under ReplicatedStorage
BUDGET_TRIANGLES = 5500
STAND_IN_DIAMETER = 5.0  # RUN_INTRO.SKY_STAGE.FIREBALL.DIAMETER


def digest(value: Any) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, allow_nan=False).encode()).hexdigest()


def build_spec() -> dict[str, Any]:
    export = json.loads((SOURCE / "export-report.json").read_text(encoding="utf-8-sig"))
    report = json.loads((SOURCE / "wreck-report.json").read_text(encoding="utf-8-sig"))
    if export["objects"] != 1:
        raise ValueError("expected one hull object")
    part = export["parts"][0]
    bounds = convert_bounds(part["bounds_min"], part["bounds_max"])
    problems = []
    if export["triangles"] > BUDGET_TRIANGLES:
        problems.append(f"{export['triangles']} triangles over {BUDGET_TRIANGLES}")
    if max(abs(c) for c in bounds["center"]) > 1e-3:
        problems.append(f"the hull isn't centred on its pivot: {bounds['center']}")
    length = bounds["size"][2]
    if abs(length - STAND_IN_DIAMETER) > 0.01:
        problems.append(f"length {length:.3f} isn't the stand-in's {STAND_IN_DIAMETER}")
    attachments = []
    for name, p in report["attachments"].items():
        position = p["roblox"]
        if any(abs(position[i]) > bounds["size"][i] / 2 + 1e-3 for i in range(3)):
            problems.append(f"{name} is outside the hull's box")
        attachments.append({"name": name, "position": position})
    if problems:
        raise ValueError("Shuttle wreck spec problems:\n  " + "\n  ".join(problems))
    spec: dict[str, Any] = {
        "schemaVersion": 1,
        "placeId": PLACE_ID,
        "coordinateConversion": "(-Bx, Bz, By)",
        "name": NAME,
        "importModelName": NAME,
        "sourceFBX": "assets/models/intro-shuttle-wreck/IntroShuttleWreck.fbx",
        "fbxSha256": export["fbxSha256"],
        "folder": FOLDER,
        "brief": "docs/assets/intro-shuttle-wreck.md",
        "mesh": {"name": part["name"], "installName": "Hull", "triangles": part["triangles"], "bounds": bounds},
        "attachments": attachments,
        # The intro places the wreck with PivotTo(stageFrame * ship.Rotation), so its pivot must be the
        # hull's own frame, facing -Z with +Y up like Shuttle_Selene12. The installer checks it.
        "pivot": {"lookVector": [0, 0, -1], "upVector": [0, 1, 0]},
        "triangles": export["triangles"],
    }
    spec["specId"] = digest(spec)
    return spec


def main() -> None:
    spec = build_spec()
    SPEC_PATH.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8", newline="\n")
    template = TEMPLATE.read_text(encoding="utf-8")
    if "__INSTALL_SPEC__" not in template:
        raise ValueError("install_shuttle_wreck.luau has no __INSTALL_SPEC__ marker")
    OUT.parent.mkdir(exist_ok=True)
    payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    OUT.write_text(template.replace("__INSTALL_SPEC__", luau_string(payload)), encoding="utf-8", newline="\n")
    size = spec["mesh"]["bounds"]["size"]
    print(f"{spec['name']}: {spec['triangles']} triangles, {size[0]:.2f} x {size[1]:.2f} x {size[2]:.2f} studs")
    for a in spec["attachments"]:
        print(f"  {a['name']:12s} {a['position']}")
    print(f"wrote {SPEC_PATH.name} and {OUT.relative_to(REPO).as_posix()}")


if __name__ == "__main__":
    main()

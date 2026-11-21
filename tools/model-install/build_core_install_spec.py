"""Build the Nest Core's install specs and Studio commands (stage 1 template, damage stages).

Reads assets/models/nest-core/{export-report*.json, core-report*.json} (from build_core.py and
build_core_stage.py); writes tools/model-install/nest-core-install-spec.json (every stage) and,
per stage, tools/model-install/out/install_nest_core[_stage<N>].generated.luau
(install_nest_core.luau with that stage's spec embedded). Layout: docs/assets/nest-core.md.
Standard library only.

    python -B tools/model-install/build_core_install_spec.py

- Stage 1 is the enemy template ServerStorage.Assets.Enemies.NestCore. It mirrors EnemyFactory's
  code stand-in (buildBallPlaceholder): an invisible 1-stud HumanoidRootPart at the orb's centre
  as PrimaryPart (the pivot), the crystal as `Head` (Neon, glow colour) and the cage as `Cage`
  (its textures), welded to the root, non-colliding and queryable; an R15 Humanoid with an
  Animator.
- Damage stages are swap sources, not enemies: ServerStorage.Assets.Enemies.NestCoreStages.
  Stage<N>, a Model with an invisible `Pivot` part (PrimaryPart) and the same part names
  (`Head`, `Cage`, plus `Heart` where the stage shows an inner heart) at the same scale. The
  `Pivot` marks where stage 1's pivot (its orb's centre) falls on this stage: the same height
  above the base, and moved sideways (`pivotOffset`) so the stage's cage centre sits where stage
  1's does. Code that places a stage's parts relative to its `Pivot` lines the cages up. A
  damaged crystal needn't be centred on it (stage 2's shell sits 0.75 studs lower). The human
  chose (2026-11-20) that the glow fades with damage: a damage stage's `Head` keeps its cracked
  texture (role "shell"), and only stage 3's `Heart` glows, a dim Neon red.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
from typing import Any

from model_install_common import convert_bounds, luau_string

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SOURCE = REPO / "assets/models/nest-core"
SPEC_PATH = HERE / "nest-core-install-spec.json"
TEMPLATE = HERE / "install_nest_core.luau"
PLACE_ID = 114300851838412
GLOW_RGB = [255, 42, 52]  # #FF2A34, the prompts' glow colour
HEART_RGB = [138, 21, 32]  # #8A1520, the dim heart
STAND_IN_CORE_PART = 4.0  # the placeholder mound's Core ball, which stage 1's orb must enclose
ALIGN_LIMIT = 0.05  # studs: a stage's base must sit where stage 1's does

STAGES: dict[int, dict[str, Any]] = {
    1: {"kind": "enemy", "name": "NestCore", "folder": ["Assets", "Enemies"], "importModelName": "NestCore",
        "fbx": "NestCore.fbx", "export": "export-report.json", "core": "core-report.json",
        "parts": {"NC_Head": ("Head", "crystal"), "NC_Cage": ("Cage", "cage")},
        "out": "install_nest_core.generated.luau"},
    2: {"kind": "stage", "name": "Stage2", "folder": ["Assets", "Enemies", "NestCoreStages"],
        "importModelName": "NestCoreStage2", "fbx": "NestCoreStage2.fbx", "export": "export-report-stage2.json",
        "core": "core-report-stage2.json", "parts": {"N2_Head": ("Head", "shell"), "N2_Cage": ("Cage", "cage")},
        "out": "install_nest_core_stage2.generated.luau"},
    3: {"kind": "stage", "name": "Stage3", "folder": ["Assets", "Enemies", "NestCoreStages"],
        "importModelName": "NestCoreStage3", "fbx": "NestCoreStage3.fbx", "export": "export-report-stage3.json",
        "core": "core-report-stage3.json",
        "parts": {"N3_Head": ("Head", "shell"), "N3_Heart": ("Heart", "heart"), "N3_Cage": ("Cage", "cage")},
        "out": "install_nest_core_stage3.generated.luau"},
}


def read(name: str) -> dict[str, Any]:
    return json.loads((SOURCE / name).read_text(encoding="utf-8-sig"))


def cage_centre(stage: int) -> list[float]:
    report = read(STAGES[stage]["export"])
    cage = next(p for p in report["parts"] if p["name"].endswith("_Cage"))
    return convert_bounds(cage["bounds_min"], cage["bounds_max"])["center"]


def build_stage(stage: int, base: dict[str, Any]) -> dict[str, Any]:
    cfg = STAGES[stage]
    report, core = read(cfg["export"]), read(cfg["core"])
    if {p["name"] for p in report["parts"]} != set(cfg["parts"]):
        raise ValueError(f"stage {stage}: expected the parts {sorted(cfg['parts'])}")
    if core["triangles"]["total"] > 3000:
        raise ValueError(f"stage {stage}: over the 3,000-triangle budget")
    if stage == 1 and core["orbInscribedRadius"] <= STAND_IN_CORE_PART / 2:
        raise ValueError("the orb must enclose the placeholder mound's 4-stud Core part")
    if abs(core["baseBelowPivot"] - base["baseBelowPivot"]) > ALIGN_LIMIT or core["scale"] != base["scale"]:
        raise ValueError(f"stage {stage} doesn't line up with stage 1 (scale or base height)")
    parts = [{"name": p["name"], "installName": cfg["parts"][p["name"]][0], "role": cfg["parts"][p["name"]][1],
              "triangles": p["triangles"], "bounds": convert_bounds(p["bounds_min"], p["bounds_max"])}
             for p in sorted(report["parts"], key=lambda p: p["name"])]
    spec = {
        "schemaVersion": 1,
        "placeId": PLACE_ID,
        "coordinateConversion": "(-Bx, Bz, By)",
        "kind": cfg["kind"],
        "stage": stage,
        "name": cfg["name"],
        "importModelName": cfg["importModelName"],
        "sourceFBX": f"assets/models/nest-core/{cfg['fbx']}",
        "fbxSha256": report["fbxSha256"],
        "folder": cfg["folder"],
        "brief": "docs/assets/nest-core.md",
        "glowRGB": GLOW_RGB,
        "heartRGB": HEART_RGB,
        "parts": parts,
        "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
        "triangles": report["triangles"],
        "baseBelowPivot": core["baseBelowPivot"],
        "topAbovePivot": core["topAbovePivot"],
        # where stage 1's pivot falls on this stage (Roblox studs from the stage's own origin): the cage
        # centre's sideways offset from stage 1's, at the same height
        "pivotOffset": [0.0, 0.0, 0.0] if stage == 1 else
        [round(cage_centre(stage)[0] - cage_centre(1)[0], 4), 0.0, round(cage_centre(stage)[2] - cage_centre(1)[2], 4)],
    }
    if stage == 1:
        spec["orbDiameter"] = core["orbDiameter"]
        spec["orbInscribedRadius"] = core["orbInscribedRadius"]
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True, allow_nan=False).encode()).hexdigest()
    return spec


def build_specs() -> dict[int, dict[str, Any]]:
    base = read(STAGES[1]["core"])
    return {stage: build_stage(stage, base) for stage in STAGES}


def main() -> None:
    specs = build_specs()
    SPEC_PATH.write_text(json.dumps({str(k): v for k, v in specs.items()}, indent=2) + "\n", encoding="utf-8",
                         newline="\n")
    template = TEMPLATE.read_text(encoding="utf-8")
    if "__INSTALL_SPEC__" not in template:
        raise ValueError("install_nest_core.luau has no __INSTALL_SPEC__ marker")
    (HERE / "out").mkdir(exist_ok=True)
    for stage, spec in specs.items():
        payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
        out = HERE / "out" / STAGES[stage]["out"]
        out.write_text(template.replace("__INSTALL_SPEC__", luau_string(payload)), encoding="utf-8", newline="\n")
        size = spec["bounds"]["size"]
        names = ", ".join(p["installName"] for p in spec["parts"])
        print(f"stage {stage} ({spec['kind']}) {'.'.join(spec['folder'])}.{spec['name']}: {names}; "
              f"{spec['triangles']} triangles, {' x '.join(f'{v:.2f}' for v in size)} studs, base "
              f"{spec['baseBelowPivot']} below the pivot -> {out.relative_to(REPO).as_posix()}")
    print(f"wrote {SPEC_PATH.name}")


if __name__ == "__main__":
    main()

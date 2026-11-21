"""Build the Alien Nest mound's POI prefab spec and Studio command from its Blender outputs.

Reads assets/models/alien-nest/{export-report.json, heightmap.json} (from build_nest.py) and
assets/models/nest-core/core-report.json (from build_core.py, the authored Nest Core); writes
tools/model-install/alien-nest-install-spec.json and
tools/model-install/out/install_alien_nest.generated.luau (install_alien_nest.luau with the spec
embedded). Prefab contract: docs/assets/alien-nest.md. Standard library only.

    python -B tools/model-install/build_nest_install_spec.py

- Sockets follow NEST.PLACEHOLDER (src/shared/Config/ExplorationPhase2Config.luau), except:
  `Core` sits where the authored Nest Core's pivot (its orb's centre) is when its cage base
  rests on the cup floor, and `Loot_01` moves
  6.5 studs left on the front pad, so the cache doesn't stand across the foot of the ramp.
  Guard and Drop sockets stay 0.5 studs above the ground like the placeholder's (the buried
  spawn is a NestSystem fix, docs/systems/NestSystem.md).
- Colliders, all invisible: stepped cylinders under the dome (each tier's top no higher than
  the visual surface at its edge, so nobody floats above the mound, and none above the cup
  floor, so the innermost tier is the floor the core rests on), two rings of boxes round the
  cup (the thin lip, then the shoulder), and pitched boxes up the smooth resin band on the
  front (-Z), the walkable way to the core; it ends on the shoulder, at the lip.
- Checks: footprint and apron, every socket clear of every collider and above the ground,
  the core ball clear of the colliders, the supply cache's box and the 4 studs in front of it
  clear of the mound and the colliders, budgets (12,000 triangles, 40 objects, 40 colliders).
"""
from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path
from typing import Any

from model_install_common import convert_bounds, luau_string

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SOURCE = REPO / "assets/models/alien-nest"
SPEC_PATH = HERE / "alien-nest-install-spec.json"
TEMPLATE = HERE / "install_alien_nest.luau"
OUT = HERE / "out" / "install_alien_nest.generated.luau"

PLACE_ID = 114300851838412
POI_ID = "AlienNest"
VARIANT_ID = "Mound"
FOOTPRINT = (30.0, 30.0)
APRON = 10.0  # MapGenerationConfig TERRAIN.POI_PAD_BLEND_STUDS
CORE_REPORT = REPO / "assets/models/nest-core/core-report.json"
STAND_IN_DIAMETER = 4.6  # GameConfig ENEMIES.NestCore placeholderBall, until the authored core is wired
# The supply cache is 6.0 x 4.5 studs (docs/assets/supply-cache.md); poi-v4.md keeps a 4.4 x 3.8 box and
# the 4 studs in front of it clear. The check uses the real, larger size.
CACHE_BOX = (6.0, 4.5)
CACHE_FRONT_CLEAR = 4.0
BUDGET = {"triangles": 12000, "objects": 40, "colliders": 40}

TIER_RADII = [10.6, 9.4, 8.2, 7.0, 5.8, 4.7]  # outer radius of each stepped cylinder
# Rings of boxes round the cup, from the core outward: the thin lip (up to about 6 studs), then the
# shoulder down to the top tier. The lip starts just outside the core's cage (core-report baseRadius,
# 2.91), so no part of the core is inside a collider and every hit on it lands on the enemy.
LIP_WIDTH = 0.5
SHOULDER_OUTER = 4.7
CAGE_CLEARANCE = 0.05
SEGMENTS = 8
FRONT_SEGMENT = SEGMENTS // 2 + 1  # the box facing -Z, which the ramp meets
RAMP = {"width": 4.0, "thickness": 1.0, "stations": [-12.0, -10.0, -8.0, -6.0, -4.5]}  # Roblox z along x = 0

REQUIRED_FOLDERS = ["Entrances", "EnemySpawns", "LootSpawns", "ConsumableSpawns", "AstronautSpawns", "OreRegions",
                    "GameplaySockets"]


def digest(value: Any) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, allow_nan=False).encode()).hexdigest()


class Heightmap:
    """Top-surface height (studs) on a grid, sampled in Roblox axes: x = -Bx, z = By."""

    def __init__(self, data: dict[str, Any]):
        self.step = data["step"]
        self.ox, self.oy = data["origin"]
        self.n = data["size"]
        self.rows = data["rows"]
        self.cup_floor = data["cupFloorZ"]

    def at(self, x: float, z: float) -> float:
        bx, by = -x, z
        fi, fj = (bx - self.ox) / self.step, (by - self.oy) / self.step
        i0, j0 = int(math.floor(fi)), int(math.floor(fj))
        if not (0 <= i0 < self.n - 1 and 0 <= j0 < self.n - 1):
            return 0.0
        u, v = fi - i0, fj - j0
        r = self.rows
        return ((1 - u) * (1 - v) * r[j0][i0] + u * (1 - v) * r[j0][i0 + 1] + (1 - u) * v * r[j0 + 1][i0]
                + u * v * r[j0 + 1][i0 + 1])

    def ring_min(self, radius: float, samples: int = 72) -> float:
        return min(self.at(radius * math.cos(2 * math.pi * k / samples), radius * math.sin(2 * math.pi * k / samples))
                   for k in range(samples))


def cframe(position: list[float], yaw: float = 0.0, pitch: float = 0.0, roll: float = 0.0) -> list[float]:
    """CFrame components: CFrame.new(p) * Angles(0, yaw, 0) * Angles(pitch, 0, 0) * Angles(0, 0, roll)."""
    cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    cp, sp = math.cos(math.radians(pitch)), math.sin(math.radians(pitch))
    cr, sr = math.cos(math.radians(roll)), math.sin(math.radians(roll))
    ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rx = [[1, 0, 0], [0, cp, -sp], [0, sp, cp]]
    rz = [[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]]

    def mul(a, b):
        return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

    m = mul(mul(ry, rx), rz)
    return [round(v, 6) for v in position] + [round(m[i][j], 6) for i in range(3) for j in range(3)]


def to_local(cf: list[float], point: list[float]) -> list[float]:
    p, m = cf[:3], cf[3:]
    d = [point[i] - p[i] for i in range(3)]
    return [sum(m[3 * k + i] * d[k] for k in range(3)) for i in range(3)]  # R^T d


def inside(collider: dict[str, Any], point: list[float], margin: float = 0.0) -> bool:
    local = to_local(collider["cframe"], point)
    sx, sy, sz = (s / 2 + margin for s in collider["size"])
    if collider["shape"] == "Cylinder":  # axis along local X
        return abs(local[0]) <= sx and math.hypot(local[1], local[2]) <= sy
    return abs(local[0]) <= sx and abs(local[1]) <= sy and abs(local[2]) <= sz


def corners(collider: dict[str, Any]) -> list[list[float]]:
    p, m = collider["cframe"][:3], collider["cframe"][3:]
    out = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                local = [sx * collider["size"][0] / 2, sy * collider["size"][1] / 2, sz * collider["size"][2] / 2]
                out.append([p[i] + sum(m[3 * i + k] * local[k] for k in range(3)) for i in range(3)])
    return out


def colliders(hm: Heightmap) -> list[dict[str, Any]]:
    out = []
    bottom = 0.0
    for index, radius in enumerate(TIER_RADII, start=1):
        top = round(min(hm.ring_min(radius), hm.cup_floor), 2)
        if top <= bottom + 0.05:
            continue
        out.append({"name": f"MoundTier{index}", "shape": "Cylinder",
                    "size": [round(top - bottom, 3), 2 * radius, 2 * radius],
                    "cframe": cframe([0.0, (top + bottom) / 2, 0.0], roll=90.0)})
        bottom = top
    shoulder = bottom  # the innermost tier's top: the cup floor
    lip_inner = core_report()["baseRadius"] + CAGE_CLEARANCE
    rings = [{"name": "Lip", "inner": lip_inner, "outer": lip_inner + LIP_WIDTH},
             {"name": "Shoulder", "inner": lip_inner + LIP_WIDTH, "outer": SHOULDER_OUTER}]
    # rings round the cup: each box as tall as the lowest surface point anywhere under it (a grid over
    # its whole footprint, corners included, so no corner stands above the visible surface)
    for ring in rings:
        width = 2 * ring["outer"] * math.tan(math.pi / SEGMENTS) * 1.02
        depth = ring["outer"] - ring["inner"]
        mid = (ring["outer"] + ring["inner"]) / 2
        for k in range(SEGMENTS):
            a = 2 * math.pi * k / SEGMENTS
            ca, sa = math.cos(a), math.sin(a)
            tops = []
            for fx in [i / 6 - 0.5 for i in range(7)]:
                for fz in [i / 4 - 0.5 for i in range(5)]:
                    lx, lz = fx * width, mid + fz * depth  # box-local: x across, z outward
                    tops.append(hm.at(lx * ca + lz * sa, -lx * sa + lz * ca))
            top = round(min(tops), 2)
            out.append({"name": f"{ring['name']}{k + 1}", "shape": "Block",
                        "size": [round(width, 3), round(top - shoulder + 0.4, 3), round(depth, 3)],
                        "cframe": cframe([mid * math.sin(a), (top + shoulder - 0.4) / 2, mid * math.cos(a)],
                                         yaw=math.degrees(a))})
    # ramp: pitched boxes whose tops follow the band's surface along x = 0, front to rim
    stations = RAMP["stations"]
    for k, (z0, z1) in enumerate(zip(stations, stations[1:]), start=1):
        y0, y1 = hm.at(0.0, z0), hm.at(0.0, z1)
        if k == 1:
            y0 = 0.0
        if k == len(stations) - 1:
            front = next(c for c in out if c["name"] == f"Shoulder{FRONT_SEGMENT}")  # the shoulder box facing -Z
            y1 = front["cframe"][1] + front["size"][1] / 2  # meet its top
        run, rise = z1 - z0, y1 - y0
        length = math.hypot(run, rise) + 0.2
        slope = math.degrees(math.atan2(rise, run))
        t = RAMP["thickness"]
        # top-surface midpoint, then down half the thickness along the box's up axis
        nx, ny, nz = 0.0, math.cos(math.radians(slope)), -math.sin(math.radians(slope))
        mx, my, mz = 0.0, (y0 + y1) / 2, (z0 + z1) / 2
        out.append({"name": f"Ramp{k}", "shape": "Block", "size": [RAMP["width"], t, round(length, 3)],
                    "cframe": cframe([mx - nx * t / 2, my - ny * t / 2, mz - nz * t / 2], pitch=-slope),
                    "slopeDegrees": round(slope, 1)})
    return out


def core_report() -> dict[str, Any]:
    return json.loads(CORE_REPORT.read_text(encoding="utf-8-sig"))


def sockets(hm: Heightmap) -> dict[str, list[dict[str, Any]]]:
    core_y = round(hm.cup_floor + core_report()["baseBelowPivot"], 2)
    gameplay = [{"name": "Core", "position": [0.0, core_y, 0.0], "yawDegrees": 0}]
    gameplay += [{"name": f"Guard_{i:02d}", "position": p, "yawDegrees": 0}
                 for i, p in enumerate([[13.0, 0.5, 0.0], [-13.0, 0.5, 0.0], [0.0, 0.5, 13.0]], start=1)]
    gameplay += [{"name": f"Drop_{i:02d}", "position": p, "yawDegrees": 0}
                 for i, p in enumerate([[10.5, 0.5, -10.5], [-10.5, 0.5, -10.5], [10.5, 0.5, 10.5],
                                        [-10.5, 0.5, 10.5]], start=1)]
    return {"Entrances": [{"name": "Entrance_01", "position": [0.0, 0.5, -14.5], "yawDegrees": 180}],
            "EnemySpawns": [], "LootSpawns": [{"name": "Loot_01", "position": [-6.5, 1.0, -13.5], "yawDegrees": 0}],
            "ConsumableSpawns": [], "AstronautSpawns": [], "OreRegions": [], "GameplaySockets": gameplay}


def check(spec: dict[str, Any], hm: Heightmap) -> list[str]:
    problems = []
    half = [f / 2 for f in FOOTPRINT]
    cols = spec["colliders"]
    if spec["triangles"] > BUDGET["triangles"]:
        problems.append(f"{spec['triangles']} triangles over {BUDGET['triangles']}")
    if 1 > BUDGET["objects"] or len(cols) > BUDGET["colliders"]:
        problems.append("over the object or collider budget")
    for c in cols:
        for p in corners(c):
            out = math.hypot(max(0.0, abs(p[0]) - half[0]), max(0.0, abs(p[2]) - half[1]))
            if out > APRON + 1e-3:
                problems.append(f"{c['name']} outside footprint + apron")
            if p[1] < -1.5:  # a ramp's foot may sink into the terrain, which covers it
                problems.append(f"{c['name']} more than 1.5 studs below the ground ({p[1]:.2f})")
    b = spec["mesh"]["bounds"]
    if max(abs(b["min"][0]), abs(b["max"][0])) > half[0] or max(abs(b["min"][2]), abs(b["max"][2])) > half[1]:
        problems.append("the mound mesh leaves the footprint")
    for folder, items in spec["sockets"].items():
        for s in items:
            p = s["position"]
            if s["name"] != "Core" and p[1] < hm.at(p[0], p[2]) - 1e-3:
                problems.append(f"{s['name']} is under the mound surface")
            for c in cols:
                if inside(c, p):
                    problems.append(f"{s['name']} is inside {c['name']}")
    # the authored core's orb and cage, and the code stand-in's ball (until it's retired) at the same pivot
    core = next(s for s in spec["sockets"]["GameplaySockets"] if s["name"] == "Core")["position"]
    report = core_report()
    cage = [[core[0] + report["baseRadius"] * f * math.cos(th), y, core[2] + report["baseRadius"] * f * math.sin(th)]
            for f in (0.5, 1.0) for th in [2 * math.pi * k / 24 for k in range(24)]
            for y in [core[1] - report["baseBelowPivot"] + 0.05 + 0.5 * i for i in range(9)]]
    for c in cols:
        if any(inside(c, q, -0.02) for q in cage):
            problems.append(f"the core's cage reaches into {c['name']}")
    for label, r in (("core orb", report["orbDiameter"] / 2), ("stand-in ball", STAND_IN_DIAMETER / 2)):
        ball = [[core[0] + r * math.sin(ph) * math.cos(th), core[1] + r * math.cos(ph), core[2] + r * math.sin(ph) * math.sin(th)]
                for ph in [math.pi * k / 8 for k in range(9)] for th in [2 * math.pi * k / 16 for k in range(16)]]
        for c in cols:
            if any(inside(c, q, -0.05) for q in ball):
                problems.append(f"the {label} reaches into {c['name']}")
    loot = spec["sockets"]["LootSpawns"][0]["position"]
    w, d = CACHE_BOX
    for gx in range(-4, 5):
        for gz in range(-4, 5):
            x = loot[0] + w / 2 * gx / 4
            z = loot[2] + d / 2 * gz / 4
            front = loot[2] - d / 2 - CACHE_FRONT_CLEAR * (gz + 4) / 8  # out from the cache's front face (-Z)
            for zz in (z, front):
                if hm.at(x, zz) > 0.05:
                    problems.append(f"the cache area at ({x:.1f}, {zz:.1f}) overlaps the mound")
                for c in cols:
                    if inside(c, [x, 1.0, zz]):
                        problems.append(f"the cache area overlaps {c['name']}")
    return sorted(set(problems))


def build_spec() -> dict[str, Any]:
    report = json.loads((SOURCE / "export-report.json").read_text(encoding="utf-8-sig"))
    hm = Heightmap(json.loads((SOURCE / "heightmap.json").read_text(encoding="utf-8-sig")))
    if report["objects"] != 1:
        raise ValueError("expected one mound object")
    part = report["parts"][0]
    spec = {
        "schemaVersion": 1,
        "placeId": PLACE_ID,
        "coordinateConversion": "(-Bx, Bz, By)",
        "poiId": POI_ID,
        "variantId": VARIANT_ID,
        "name": f"{POI_ID}_{VARIANT_ID}",
        "importModelName": f"{POI_ID}_{VARIANT_ID}",
        "sourceFBX": "assets/models/alien-nest/AlienNest_Mound.fbx",
        "fbxSha256": report["fbxSha256"],
        "folder": ["Assets", "POIs"],
        "brief": "docs/assets/alien-nest.md",
        "footprint": list(FOOTPRINT),
        "mesh": {"name": part["name"], "installName": "Mound", "triangles": part["triangles"],
                 "bounds": convert_bounds(part["bounds_min"], part["bounds_max"])},
        "maps": report["maps"],
        "triangles": report["triangles"],
        "cupFloorY": hm.cup_floor,
        "colliders": colliders(hm),
        "sockets": sockets(hm),
    }
    problems = check(spec, hm)
    if problems:
        raise ValueError("Alien Nest spec problems:\n  " + "\n  ".join(problems))
    spec["specId"] = digest(spec)
    return spec


def main() -> None:
    spec = build_spec()
    SPEC_PATH.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8", newline="\n")
    template = TEMPLATE.read_text(encoding="utf-8")
    if "__INSTALL_SPEC__" not in template:
        raise ValueError("install_alien_nest.luau has no __INSTALL_SPEC__ marker")
    OUT.parent.mkdir(exist_ok=True)
    payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    OUT.write_text(template.replace("__INSTALL_SPEC__", luau_string(payload)), encoding="utf-8", newline="\n")
    ramps = ", ".join(f"{c['name']} {c['slopeDegrees']} deg" for c in spec["colliders"] if c["name"].startswith("Ramp"))
    print(f"{spec['name']}: 1 object, {spec['triangles']} triangles, {len(spec['colliders'])} colliders "
          f"({ramps}); core at y {spec['sockets']['GameplaySockets'][0]['position'][1]}")
    for c in spec["colliders"]:
        print(f"  {c['name']:11s} {c['shape']:8s} size {c['size']} at {c['cframe'][:3]}")
    print(f"wrote {SPEC_PATH.name} and {OUT.relative_to(REPO).as_posix()}")


if __name__ == "__main__":
    main()

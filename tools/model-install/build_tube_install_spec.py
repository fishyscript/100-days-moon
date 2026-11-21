"""Build the Lava Tube's POI prefab spec and Studio command from its Blender outputs.

Reads assets/models/lava-tube/{export-report.json, tube-report.json} (from build_tube.py) and
writes tools/model-install/lava-tube-install-spec.json and
tools/model-install/out/install_lava_tube.generated.luau (install_lava_tube.luau with the spec
embedded). Prefab contract: docs/assets/lava-tube.md. Standard library only.

    python -B tools/model-install/build_tube_install_spec.py

- Visuals: three MeshParts from one upload: Shell (the generator's hill and mouth arch), Lining
  (the new inside, baked from the generator's inner surfaces) and VentGlow (the crack, made Neon
  cyan by the installer).
- Sockets follow LAVA_TUBE.PLACEHOLDER (src/shared/Config/ExplorationPhase2Config.luau), except
  Entrance_01, which moves to just outside the authored mouth.
- Colliders, all invisible boxes: the floors (top at 1, as the placeholder), the sill ramp, the
  mouth arch's jambs, ring, crown and rolled haunches, thick side walls from the lining to the
  hill's outside, yawed boxes for the flare and the rounded back corners, the end wall in parts,
  and rolled boxes along the roof arch (inner faces just outside the lining, outer faces just
  inside the hill). Players outside
  the shield jump about 12.5 studs (LOW_GRAVITY in GameConfig), so the outside matters too: every
  collider outside the tube stays inside the visible rock, with no ledge to stand on in mid-air.
- Checks: footprint, budgets (15,000 triangles, 40 objects, 40 colliders), no collider inside the
  lining's open space, every outer face inside the hill, sockets clear of colliders, the ore
  rocks' measured colliders clear of the walls (LavaTubeRulesTests' footprints), the supply
  cache's keep-out box and its drop ray, the roof over every point inside (the air pocket's
  and the spectator camera's 16-stud up-probes), and since the collider review: a floor under
  every point inside, a collider over the whole doorway, no drop from the hill into the tube, and
  a fan of spectator-camera rays that meet a collider before leaving the hill.
"""
from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path
from typing import Any, Callable

from model_install_common import convert_bounds, luau_string

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SOURCE = REPO / "assets/models/lava-tube"
SPEC_PATH = HERE / "lava-tube-install-spec.json"
TEMPLATE = HERE / "install_lava_tube.luau"
OUT = HERE / "out" / "install_lava_tube.generated.luau"

PLACE_ID = 114300851838412
POI_ID = "LavaTube"
VARIANT_ID = "Main"
FOOTPRINT = (26.0, 64.0)
BUDGET = {"triangles": 15000, "objects": 40, "colliders": 40}
VENT_RGB = [91, 242, 250]  # the placeholder's Vent palette entry
SKIN_MARGIN = 0.2          # outer collider faces stay this far inside the visible hill
LINING_CLEAR = 0.05        # and this far outside the lining's open space
ROOF_PROBE = 16.0          # LavaTubeConfig AIR_POCKET.ROOF_PROBE_STUDS and CAMERA.ROOF_PROBE_STUDS
# LavaTubeRulesTests' measured rock colliders (X x Z studs) and LavaTubeConfig ORE_POCKET
ROCKS = {"Ore_01": (4.91, 4.24), "Ore_02": (4.91, 4.24), "Ore_03": (4.91, 4.24),
         "Ore_04": (5.69, 3.91), "Ore_05": (5.69, 3.91), "Ore_06": (5.69, 3.91)}
ROCK_HEIGHT = 4.0
CACHE_KEEP_OUT = {"width": 4.4, "depth": 3.8, "front": 4.0, "height": 5.0}  # ExplorationPhase2Config
CACHE_RAY_START = 8.0      # CacheCatalog.PLACEMENT: the drop ray starts this far above Loot_01
REQUIRED_FOLDERS = ["Entrances", "EnemySpawns", "LootSpawns", "ConsumableSpawns", "AstronautSpawns", "OreRegions",
                    "GameplaySockets"]
PARTS = {"LT_Shell": {"installName": "Shell", "role": "textured"},
         "LT_Lining": {"installName": "Lining", "role": "textured"},
         "LT_VentGlow": {"installName": "VentGlow", "role": "neon"}}


def digest(value: Any) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, allow_nan=False).encode()).hexdigest()


# ---------------------------------------------------------------- geometry from the Blender report
class Tube:
    """The lining (analytic, from LINING) and the hill's outside (sampled), in Roblox axes:
    X = -Blender x (the tube is symmetric), Y up = Blender z, Z along = Blender y."""

    def __init__(self, report: dict[str, Any]):
        self.L = report["lining"]
        o = report["outer"]
        self.ys, self.zs, self.xs = o["ys"], o["zs"], o["xs"]
        self.half_grid, self.top_grid = o["half"], o["top"]
        self.opening = o["opening"]

    # lining ------------------------------------------------------------------------------
    def section(self, z: float) -> tuple[float, float, float]:
        L = self.L
        f0, f1 = L["flare"]
        t = min(1.0, max(0.0, (z - f0) / (f1 - f0)))
        t = t * t * (3 - 2 * t)
        half = L["run_half"] + (L["chamber_half"] - L["run_half"]) * t
        wall = L["run_wall"] + (L["chamber_wall"] - L["run_wall"]) * t
        crown = L["run_crown"] + (L["chamber_crown"] - L["run_crown"]) * t
        r, e = L["corner_radius"], L["end_y"]
        if z > e - r:
            d = min(r, z - (e - r))
            half = half - r + math.sqrt(max(0.0, r * r - d * d))
        return half, wall, crown

    def in_lining(self, p: list[float], clear: float = 0.0) -> bool:
        """Inside the tube's open space (shrunk by `clear`), above the floor top."""
        x, y, z = p
        L = self.L
        if z <= L["start_y"] + clear or z >= L["end_y"] - clear or y <= L["floor"] + clear:
            return False
        half, wall, crown = self.section(z)
        if abs(x) >= half - clear:
            return False
        top = wall + (crown - wall) * math.sqrt(max(0.0, 1 - (x / half) ** 2))
        return y < top - clear

    # outside -----------------------------------------------------------------------------
    @staticmethod
    def _interp(axis: list[float], value: float) -> tuple[int, float] | None:
        if value < axis[0] or value > axis[-1]:
            return None
        step = axis[1] - axis[0]
        i = min(len(axis) - 2, int((value - axis[0]) / step))
        return i, (value - axis[i]) / step

    def skin_half(self, z: float, y: float) -> float:
        # the side rays at y = 0 graze the base and miss, so the lowest usable row is y = 0.5
        a, b = self._interp(self.ys, z), self._interp(self.zs, max(self.zs[1], y))
        if a is None or b is None:
            return 0.0
        (i, u), (j, v) = a, b
        g = self.half_grid
        corners = [g[i][j], g[i + 1][j], g[i][j + 1], g[i + 1][j + 1]]
        if min(corners) < 0:
            return 0.0
        return (1 - u) * (1 - v) * corners[0] + u * (1 - v) * corners[1] + (1 - u) * v * corners[2] + u * v * corners[3]

    def skin_top(self, z: float, x: float) -> float:
        a, b = self._interp(self.ys, z), self._interp(self.xs, -x)
        if a is None or b is None:
            return 0.0
        (i, u), (j, v) = a, b
        g = self.top_grid
        corners = [g[i][j], g[i + 1][j], g[i][j + 1], g[i + 1][j + 1]]
        if min(corners) < 0:
            return 0.0
        return (1 - u) * (1 - v) * corners[0] + u * (1 - v) * corners[1] + (1 - u) * v * corners[2] + u * v * corners[3]

    def in_skin(self, p: list[float], margin: float = SKIN_MARGIN) -> bool:
        x, y, z = p
        if y < 0.3:
            return True  # at or under the ground (the side rays at y = 0 graze the base and miss)
        return abs(x) <= self.skin_half(z, y) - margin and y <= self.skin_top(z, x) - margin

    def opening_half(self, z_range: tuple[float, float], heights: tuple[float, float]) -> float:
        best = 99.0
        for row in self.opening:
            if z_range[0] - 1e-6 <= row["y"] <= z_range[1] + 1e-6:
                for h, v in row["half"]:
                    if heights[0] <= h <= heights[1]:
                        best = min(best, v)
        return best

    def opening_top(self, z_range: tuple[float, float], x_max: float) -> float:
        best = 99.0
        for row in self.opening:
            if z_range[0] - 1e-6 <= row["y"] <= z_range[1] + 1e-6:
                for x, v in row["top"]:
                    if x <= x_max + 1e-6:
                        best = min(best, v)
        return best


# ---------------------------------------------------------------- boxes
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


def box(name: str, lo: list[float], hi: list[float], kind: str) -> dict[str, Any]:
    centre = [(a + b) / 2 for a, b in zip(lo, hi)]
    return {"name": name, "shape": "Block", "size": [round(b - a, 4) for a, b in zip(lo, hi)],
            "cframe": cframe(centre), "kind": kind}


def oriented(name: str, centre: list[float], size: list[float], kind: str, yaw: float = 0.0, pitch: float = 0.0,
             roll: float = 0.0) -> dict[str, Any]:
    return {"name": name, "shape": "Block", "size": [round(s, 4) for s in size],
            "cframe": cframe(centre, yaw, pitch, roll), "kind": kind}


def to_world(c: dict[str, Any], local: list[float]) -> list[float]:
    p, m = c["cframe"][:3], c["cframe"][3:]
    return [p[i] + sum(m[3 * i + k] * local[k] for k in range(3)) for i in range(3)]


def to_local(c: dict[str, Any], point: list[float]) -> list[float]:
    p, m = c["cframe"][:3], c["cframe"][3:]
    d = [point[i] - p[i] for i in range(3)]
    return [sum(m[3 * k + i] * d[k] for k in range(3)) for i in range(3)]


def inside(c: dict[str, Any], point: list[float], margin: float = 0.0) -> bool:
    local = to_local(c, point)
    return all(abs(local[i]) <= c["size"][i] / 2 + margin for i in range(3))


def surface_points(c: dict[str, Any], step: float = 0.5) -> list[list[float]]:
    """A grid over the box's six faces, in world space."""
    s = c["size"]
    pts = []
    n = [max(1, int(math.ceil(v / step))) for v in s]
    for axis in range(3):
        a, b = [k for k in range(3) if k != axis]
        for sign in (-1, 1):
            for i in range(n[a] + 1):
                for j in range(n[b] + 1):
                    local = [0.0, 0.0, 0.0]
                    local[axis] = sign * s[axis] / 2
                    local[a] = -s[a] / 2 + s[a] * i / n[a]
                    local[b] = -s[b] / 2 + s[b] * j / n[b]
                    pts.append(to_world(c, local))
    return pts


def ray_hit(c: dict[str, Any], origin: list[float], direction: list[float]) -> float | None:
    """Slab test in the box's frame; the entry distance (or None)."""
    o = to_local(c, origin)
    m = c["cframe"][3:]
    d = [sum(m[3 * k + i] * direction[k] for k in range(3)) for i in range(3)]
    t0, t1 = -math.inf, math.inf
    for i in range(3):
        h = c["size"][i] / 2
        if abs(d[i]) < 1e-12:
            if abs(o[i]) > h:
                return None
            continue
        a, b = (-h - o[i]) / d[i], (h - o[i]) / d[i]
        t0, t1 = max(t0, min(a, b)), min(t1, max(a, b))
    if t1 < max(t0, 0.0):
        return None
    return max(t0, 0.0)


def fit(make: Callable[[float], dict[str, Any]], lo: float, hi: float, ok: Callable[[dict[str, Any]], bool]) -> dict[str, Any]:
    """The largest value in [lo, hi] whose box passes `ok` (binary search; `ok` must hold at lo)."""
    if not ok(make(lo)):
        raise ValueError(f"{make(lo)['name']} doesn't fit even at its smallest ({lo:.2f})")
    for _ in range(30):
        mid = (lo + hi) / 2
        if ok(make(mid)):
            lo = mid
        else:
            hi = mid
    return make(lo)


# ---------------------------------------------------------------- colliders
def colliders(tube: Tube) -> list[dict[str, Any]]:
    L = tube.L
    F = L["floor"]
    out: list[dict[str, Any]] = []

    def outer_ok(c: dict[str, Any]) -> bool:
        return all(tube.in_skin(p) for p in surface_points(c)) and not any(
            tube.in_lining(p, LINING_CLEAR) for p in surface_points(c))

    def clear_ok(c: dict[str, Any]) -> bool:
        return not any(tube.in_lining(p, LINING_CLEAR) for p in surface_points(c))

    # floors and the sill ramp
    out.append(box("FloorRun", [-L["run_half"] - 1.0, -0.5, L["start_y"]], [L["run_half"] + 1.0, F, L["flare"][0]], "floor"))
    out.append(box("FloorChamber", [-L["chamber_half"] - 1.0, -0.5, L["flare"][0]],
                   [L["chamber_half"] + 1.0, F, L["end_y"] + 0.6], "floor"))
    z0, z1 = L["ramp_front_y"], L["start_y"]
    y0 = 0.1
    length = math.hypot(z1 - z0, F - y0)
    slope = math.degrees(math.atan2(F - y0, z1 - z0))
    thick = 1.0
    # top face along the ramp line: centre is the line's middle, pushed down half the thickness along the box's up
    up = [0.0, math.cos(math.radians(slope)), -math.sin(math.radians(slope))]
    along = [0.0, math.sin(math.radians(slope)), math.cos(math.radians(slope))]
    extra = 0.4  # past the foot, into the ground; none past the top, which meets the floor's edge
    mid = [0.0, (y0 + F) / 2, (z0 + z1) / 2]
    centre = [mid[i] - up[i] * thick / 2 - along[i] * extra / 2 for i in range(3)]
    ramp = oriented("SillRamp", centre, [2 * L["ramp_half"], thick, length + extra], "ramp", pitch=-slope)
    ramp["slopeDegrees"] = round(slope, 1)
    out.append(ramp)

    # the mouth arch: jambs front (narrow, the base stones) and back
    def skin_ok(c: dict[str, Any]) -> bool:
        return all(tube.in_skin(p) for p in surface_points(c))

    for side, sx in (("Left", -1), ("Right", 1)):
        for part, zr in (("Front", (L["ramp_front_y"] - 1.0, -20.0)), ("Back", (-20.0, L["start_y"]))):
            # from 3 studs up: one low block at the back corner (2.5 up, 0.9 further in) stays visual only
            inner = tube.opening_half(zr, (3.0, 9.0)) - 0.05

            def make(x_out: float, top: float, inner=inner, zr=zr, sx=sx, side=side, part=part) -> dict[str, Any]:
                lo, hi = sorted([sx * inner, sx * x_out])
                return box(f"Jamb{part}{side}", [lo, -0.5, zr[0]], [hi, top, zr[1]], "outer")

            # the inner face is the arch's opening (the sill under it has no rock), so test the rest
            def jamb_ok(c: dict[str, Any], inner=inner) -> bool:
                return all(tube.in_skin(p) for p in surface_points(c) if abs(p[0]) >= inner + 0.6)

            tall = fit(lambda top: make(inner + 1.2, top), 1.0, 12.0, jamb_ok)
            top = tall["cframe"][1] + tall["size"][1] / 2 - 0.3
            out.append(fit(lambda x_out: make(x_out, top), inner + 1.2, 13.0, jamb_ok))
    # the arch's front ring above the base stones, from its opening out to the hill
    # The ring's opening above the base stones is 5.5-6.9 wide by height; the box starts at its widest
    # (no invisible wall in open air), leaving up to 1.4 studs of stone visual only.
    widest = max(v for row in tube.opening if -22.0 - 1e-6 <= row["y"] <= -20.0 + 1e-6
                 for h, v in row["half"] if 3.5 <= h <= 9.0 and v < 90)
    for side, sx in (("Left", -1), ("Right", 1)):
        zr = (-22.0, -20.0)
        inner = widest + 0.05
        base = next(c for c in out if c["name"] == f"JambFront{side}")
        y_lo = base["cframe"][1] + base["size"][1] / 2 - 0.05

        def make_ring(x_out: float, top: float, inner=inner, zr=zr, sx=sx, side=side, y_lo=y_lo) -> dict[str, Any]:
            lo, hi = sorted([sx * inner, sx * x_out])
            return box(f"JambFrontUpper{side}", [lo, y_lo, zr[0]], [hi, top, zr[1]], "outer")

        def ring_ok(c: dict[str, Any], inner=inner) -> bool:
            return all(tube.in_skin(p) for p in surface_points(c) if abs(p[0]) >= inner + 0.6)

        # tall first (the ring's outer stones are low at the hill's front edge), then as wide as that allows
        tall = fit(lambda top: make_ring(inner + 1.2, top), y_lo + 1.0, 14.0, ring_ok)
        top = tall["cframe"][1] + tall["size"][1] / 2 - 0.2
        out.append(fit(lambda x_out: make_ring(x_out, top), inner + 1.2, 13.0, ring_ok))

    def soffit(x: float, zr: tuple[float, float]) -> float:
        """The opening's highest top at |x| over the z range (the underside a box above it needs)."""
        best = 0.0
        for row in tube.opening:
            if zr[0] - 1e-6 <= row["y"] <= zr[1] + 1e-6:
                for xx, v in row["top"]:
                    if abs(xx - x) < 1e-6 and v < 90:
                        best = max(best, v)
        return best

    # over the doorway: a box at the crown, and per side a rolled box along the arch's underside
    zr = (-20.0, L["start_y"])  # the hill's top is too low for the box over the arch's front half-stud
    # the arch only: the row at start_y is past it, where the up-ray meets the hill top from inside
    arch_zr = (zr[0], L["start_y"] - 0.4)
    crown_half = 2.5  # past the haunches' inner ends (2.45), so the two meet
    under = max(soffit(x, arch_zr) for x in (0.0, 0.5, 1.0, 1.5, 2.0, 2.5)) + 0.05

    def make_crown(top: float) -> dict[str, Any]:
        return box("ArchCrown", [-crown_half, under, zr[0]], [crown_half, top, zr[1]], "outer")

    def crown_ok(c: dict[str, Any]) -> bool:
        # under the hill's top surface everywhere (the side-ray grid is empty along the arch's front edge)
        return all(p[1] <= tube.skin_top(p[2], p[0]) - SKIN_MARGIN for p in surface_points(c))

    out.append(fit(make_crown, under + 0.15, 18.0, crown_ok))
    zr = (-20.5, L["start_y"])
    xs = [2.0 + 0.5 * k for k in range(8)]  # 2.0 .. 5.5
    pts = [(x, soffit(x, (zr[0], L["start_y"] - 0.4))) for x in xs]
    p_out, p_in = pts[-1], pts[0]
    ux, uy = p_in[0] - p_out[0], p_in[1] - p_out[1]
    length = math.hypot(ux, uy)
    ux, uy = ux / length, uy / length
    nx, ny = uy, -ux  # up and out, for the right side
    off = max((x - p_out[0]) * nx + (y - p_out[1]) * ny for x, y in pts) + 0.05
    roll = math.degrees(math.atan2(uy, ux))
    zr = (-20.5, L["start_y"])
    for side, sx in (("Left", -1), ("Right", 1)):
        def make_haunch(thick: float, sx=sx, side=side) -> dict[str, Any]:
            # 0.4 past the outer end, over the back jamb; none past the inner end, which meets the crown box
            cx = (p_out[0] + p_in[0]) / 2 - ux * 0.2 + nx * (off + thick / 2)
            cy = (p_out[1] + p_in[1]) / 2 - uy * 0.2 + ny * (off + thick / 2)
            return oriented(f"ArchHaunch{side}", [cx * sx, cy, (zr[0] + zr[1]) / 2], [length + 0.4, thick, zr[1] - zr[0]],
                            "outer", roll=roll if sx > 0 else 180 - roll)

        out.append(fit(make_haunch, 0.4, 6.0, skin_ok))

    # the hill's front face beside the arch, outside the back jambs
    for side, sx in (("Left", -1), ("Right", 1)):
        jamb = next(c for c in out if c["name"] == f"JambBack{side}")
        x_in = abs(jamb["cframe"][0]) + jamb["size"][0] / 2 - 0.1
        zr = (-21.5, L["start_y"])

        def make_face(x_out: float, top: float, x_in=x_in, sx=sx, side=side, zr=zr) -> dict[str, Any]:
            lo, hi = sorted([sx * x_in, sx * x_out])
            return box(f"FrontFace{side}", [lo, -0.5, zr[0]], [hi, top, zr[1]], "outer")

        wide = fit(lambda x_out: make_face(x_out, 6.0), x_in + 1.0, 13.0, skin_ok)
        x_out = abs(wide["cframe"][0]) + wide["size"][0] / 2 - 0.05
        out.append(fit(lambda top: make_face(x_out, top), 6.0, 14.0, skin_ok))

    # side walls: thick boxes from the lining out to the hill, floor to just above the wall top
    def walls(prefix: str, segments: list[tuple[float, float]], half: float, wall_top: float) -> None:
        for i, (za, zb) in enumerate(segments, 1):
            for side, sx in (("Left", -1), ("Right", 1)):
                def make(x_out: float, za=za, zb=zb, sx=sx, side=side, i=i) -> dict[str, Any]:
                    lo, hi = sorted([sx * (half + LINING_CLEAR), sx * x_out])
                    return box(f"{prefix}{side}{i}", [lo, -0.5, za], [hi, wall_top + 0.3, zb], "outer")

                out.append(fit(make, half + 0.6, 14.0, outer_ok))

    walls("WallRun", [(L["start_y"], L["flare"][0])], L["run_half"], L["run_wall"])
    # the second runs a stud into the rounded corner (the lining is inside 9.25 there), under the corner box
    walls("WallChamber", [(L["flare"][0] + 1.0, 17.0), (17.0, L["end_y"] - L["corner_radius"] + 1.0)], L["chamber_half"],
          L["chamber_wall"])

    # yawed boxes: the flare (run to chamber) and the rounded back corners, inner face on each chord + sagitta
    def chord_box(name: str, a: tuple[float, float], b: tuple[float, float], curve: Callable[[float], tuple[float, float]],
                  wall_top: float, sx: int, ext_a: float, ext_b: float) -> dict[str, Any]:
        (xa, za), (xb, zb) = a, b
        ux, uz = xb - xa, zb - za
        length = math.hypot(ux, uz)
        ux, uz = ux / length, uz / length
        nx, nz = (uz, -ux) if sx > 0 else (-uz, ux)  # outward (away from the axis)
        if nx * sx < 0:
            nx, nz = -nx, -nz
        sag = max(0.0, max((curve(t)[0] - xa) * nx + (curve(t)[1] - za) * nz for t in [k / 20 for k in range(21)]))
        off = sag + LINING_CLEAR
        yaw = math.degrees(math.atan2(-uz, ux))  # local X along the chord in the XZ plane

        s0, s1 = -ext_a, length + ext_b  # along the chord, past each end to overlap the neighbours

        def make(thick: float, top: float) -> dict[str, Any]:
            s = (s0 + s1) / 2
            cx = xa + ux * s + nx * (off + thick / 2)
            cz = za + uz * s + nz * (off + thick / 2)
            return oriented(name, [cx, (top - 0.5) / 2, cz], [s1 - s0, top + 0.5, thick], "outer", yaw=yaw)

        # as tall as the hill allows (the lining narrows above its wall top, so a vertical face stays clear)
        tall = fit(lambda top: make(0.6, top), wall_top + 0.3, 12.5, outer_ok)
        top = tall["cframe"][1] + tall["size"][1] / 2 - 0.2
        return fit(lambda thick: make(thick, top), 0.4, 6.0, outer_ok)

    f0, f1 = L["flare"]
    for side, sx in (("Left", -1), ("Right", 1)):
        out.append(chord_box(f"Flare{side}", (sx * L["run_half"], f0), (sx * L["chamber_half"], f1),
                             lambda t, sx=sx: (sx * tube.section(f0 + (f1 - f0) * t)[0], f0 + (f1 - f0) * t),
                             L["chamber_wall"], sx, 0.05, 1.0))
        e, r = L["end_y"], L["corner_radius"]
        out.append(chord_box(f"Corner{side}", (sx * L["chamber_half"], e - r), (sx * (L["chamber_half"] - r), e),
                             lambda t, sx=sx: (sx * tube.section(e - r + r * math.sin(t * math.pi / 2))[0],
                                               e - r + r * math.sin(t * math.pi / 2)), L["chamber_wall"], sx, 0.8, 1.2))

    # end wall in bands that follow the end of the lining's arch, each as deep as the hill allows
    e = L["end_y"]
    h_end, w_end, c_end = tube.section(e)

    def end_half(y: float) -> float:
        if y <= w_end:
            return h_end
        return h_end * math.sqrt(max(0.0, 1 - ((y - w_end) / (c_end - w_end)) ** 2))

    z0 = e + LINING_CLEAR
    lower_half = end_half(0.0) + 1.0  # reaches under the corner boxes' ends

    def make_lower(depth: float, half: float = lower_half) -> dict[str, Any]:
        return box("EndWallLower", [-half, -0.5, z0], [half, w_end + 3.0, z0 + depth], "outer")

    # as deep as the hill allows, then as wide (the back cap's sides)
    deep = fit(make_lower, 0.3, 4.0, outer_ok)
    depth = deep["size"][2] - 0.05
    out.append(fit(lambda half: make_lower(depth, half), lower_half, 13.0, outer_ok))
    # above it, behind the top of the end wall: a middle box as tall as the back cap allows, then a box
    # per side for the back cap's upper corners (the spectator camera's rays leave there otherwise)
    y_from = w_end + 3.0
    mid_half = 5.3

    def make_top(top: float, depth: float) -> dict[str, Any]:
        return box("EndWallTop", [-mid_half, y_from, z0], [mid_half, top, z0 + depth], "outer")

    tall = fit(lambda top: make_top(top, 0.6), y_from + 0.5, 18.0, outer_ok)
    top = tall["cframe"][1] + tall["size"][1] / 2 - 0.2
    out.append(fit(lambda depth: make_top(top, depth), 0.6, 4.0, outer_ok))
    corner_top = max(c["cframe"][1] + c["size"][1] / 2 for c in out if c["name"].startswith("Corner"))
    for side, sx in (("Left", -1), ("Right", 1)):
        def make_upper(x_out: float, top: float, depth: float, sx=sx, side=side) -> dict[str, Any]:
            lo, hi = sorted([sx * (mid_half - 0.1), sx * x_out])
            return box(f"EndCorner{side}", [lo, corner_top - 0.3, z0], [hi, top, z0 + depth], "outer")

        # wide first (the camera's rays leave at |x| 6-9), then deep, then tall
        wide = fit(lambda x_out: make_upper(x_out, corner_top + 2.5, 0.6), mid_half + 1.0, 13.0, outer_ok)
        x_out = abs(wide["cframe"][0]) + wide["size"][0] / 2 - 0.05
        deep = fit(lambda depth: make_upper(x_out, corner_top + 2.5, depth), 0.6, 4.0, outer_ok)
        depth = deep["size"][2] - 0.05
        out.append(fit(lambda top: make_upper(x_out, top, depth), corner_top + 2.5, 16.0, outer_ok))

    # the roof: per region and side, two rolled boxes along the arch (wall top to 45 degrees, 45 to the crown)
    def roof(prefix: str, segments: list[tuple[float, float]], half: float, wall: float, crown: float) -> None:
        b = crown - wall

        def arch(t: float) -> tuple[float, float]:
            return half * math.cos(t), wall + b * math.sin(t)

        for i, (za, zb) in enumerate(segments, 1):
            for side, sx in (("Left", -1), ("Right", 1)):
                for part, (t0, t1) in (("Low", (0.0, math.pi / 4)), ("High", (math.pi / 4, math.pi / 2))):
                    p0, p1 = arch(t0), arch(t1)
                    ux, uy = p1[0] - p0[0], p1[1] - p0[1]
                    length = math.hypot(ux, uy)
                    ux, uy = ux / length, uy / length
                    nx, ny = uy, -ux  # outward for the right side (+X)
                    sag = max((arch(t0 + (t1 - t0) * k / 20)[0] - p0[0]) * nx + (arch(t0 + (t1 - t0) * k / 20)[1] - p0[1]) * ny
                              for k in range(21))
                    off = sag + LINING_CLEAR
                    ext = 0.4 if part == "Low" else 0.6  # overlap the wall below and the other side at the crown
                    roll = math.degrees(math.atan2(uy, ux))

                    def make(thick: float, p0=p0, p1=p1, nx=nx, ny=ny, off=off, ext=ext, roll=roll, part=part, side=side,
                             sx=sx, za=za, zb=zb, length=length, i=i) -> dict[str, Any]:
                        cx = (p0[0] + p1[0]) / 2 + nx * (off + thick / 2)
                        cy = (p0[1] + p1[1]) / 2 + ny * (off + thick / 2)
                        c = oriented(f"{prefix}{part}{side}{i}", [cx * sx, cy, (za + zb) / 2],
                                     [length + 2 * ext, thick, zb - za], "outer", roll=roll if sx > 0 else 180 - roll)
                        return c

                    out.append(fit(make, 0.4, 6.0, outer_ok))

    roof("RoofRun", [(L["start_y"], L["flare"][0])], L["run_half"], L["run_wall"], L["run_crown"])
    roof("RoofChamber", [(L["flare"][0], 17.0), (17.0, 29.0)], L["chamber_half"], L["chamber_wall"],
         L["chamber_crown"])
    return out


# ---------------------------------------------------------------- sockets
def sockets() -> dict[str, list[dict[str, Any]]]:
    ore = [[6.2, 2, 10.6], [6.2, 2, 15.3], [6.2, 2, 20], [-5.9, 2, 10.3], [-5.9, 2, 14.4], [-5.9, 2, 18.5]]
    gameplay = [{"name": f"Ore_{i:02d}", "position": p, "yawDegrees": 0} for i, p in enumerate(ore, 1)]
    gameplay.append({"name": "AirPocket", "position": [3, 2, 24.5], "yawDegrees": 0})
    return {"Entrances": [{"name": "Entrance_01", "position": [0, 1, -24], "yawDegrees": 180}],
            "EnemySpawns": [], "LootSpawns": [{"name": "Loot_01", "position": [-6, 2, 23], "yawDegrees": -90}],
            "ConsumableSpawns": [], "AstronautSpawns": [], "OreRegions": [], "GameplaySockets": gameplay}


# ---------------------------------------------------------------- checks
def check(spec: dict[str, Any], tube: Tube) -> list[str]:
    L = tube.L
    problems = []
    cols = spec["colliders"]
    half = [f / 2 for f in FOOTPRINT]
    if spec["triangles"] > BUDGET["triangles"]:
        problems.append(f"{spec['triangles']} triangles over {BUDGET['triangles']}")
    markers = sum(len(v) for v in spec["sockets"].values())
    objects = len(spec["meshes"]) + 2 + markers
    if objects > BUDGET["objects"]:
        problems.append(f"{objects} objects over {BUDGET['objects']}")
    if len(cols) > BUDGET["colliders"]:
        problems.append(f"{len(cols)} colliders over {BUDGET['colliders']}")
    for m in spec["meshes"]:
        b = m["bounds"]
        if max(abs(b["min"][0]), abs(b["max"][0])) > half[0] or max(abs(b["min"][2]), abs(b["max"][2])) > half[1]:
            problems.append(f"{m['installName']} leaves the footprint")
    for c in cols:
        pts = surface_points(c)
        for p in pts:
            if abs(p[0]) > half[0] + 1e-3 or abs(p[2]) > half[1] + 1e-3:
                problems.append(f"{c['name']} leaves the footprint")
                break
        if c["kind"] in ("outer",) and any(tube.in_lining(p, LINING_CLEAR / 2) for p in pts):
            problems.append(f"{c['name']} reaches into the tube's open space")
        if min(p[1] for p in pts) < -1.6:
            problems.append(f"{c['name']} more than 1.5 studs below the ground")
    # sockets
    for folder, items in spec["sockets"].items():
        for s in items:
            for c in cols:
                if inside(c, s["position"]):
                    problems.append(f"{s['name']} is inside {c['name']}")
    gp = {s["name"]: s["position"] for s in spec["sockets"]["GameplaySockets"]}
    # rocks: the measured colliders on the floor under each socket, clear of every collider and the lining's walls
    rects = []
    for name, (sx, sz) in ROCKS.items():
        x, _, z = gp[name]
        lo, hi = [x - sx / 2, L["floor"] + 0.05, z - sz / 2], [x + sx / 2, L["floor"] + ROCK_HEIGHT, z + sz / 2]
        rock = box(name, lo, hi, "rock")
        for c in cols:
            if any(inside(c, p) for p in surface_points(rock, 0.25)):
                problems.append(f"{name}'s rock overlaps {c['name']}")
        for zz in [lo[2] + (hi[2] - lo[2]) * k / 8 for k in range(9)]:
            if max(abs(lo[0]), abs(hi[0])) >= tube.section(zz)[0] - 0.1:
                problems.append(f"{name}'s rock reaches the lining's wall at z {zz:.2f}")
                break
        rects.append((name, lo, hi))
    clearances = {}
    for name, lo, hi in rects:
        wall = min(tube.section(lo[2])[0], tube.section(hi[2])[0])
        clearances[name] = round(wall - max(abs(lo[0]), abs(hi[0])), 3)
    spec["rockWallClearance"] = clearances
    # the cache: keep-out box (and the strip in front) from the floor up, and the drop ray
    loot = spec["sockets"]["LootSpawns"][0]
    lx, _, lz = loot["position"]
    yaw = math.radians(loot["yawDegrees"])
    look = [-math.sin(yaw), 0.0, -math.cos(yaw)]  # CFrame.Angles(0, yaw, 0).LookVector
    k = CACHE_KEEP_OUT
    centre_depth = (k["depth"] + k["front"]) / 2 - k["depth"] / 2
    centre = [lx + look[0] * centre_depth, L["floor"] + k["height"] / 2, lz + look[2] * centre_depth]
    keep = oriented("CacheKeepOut", centre, [k["width"], k["height"] - 0.1, k["depth"] + k["front"]], "check",
                    yaw=loot["yawDegrees"])
    for c in cols:
        if any(inside(c, p) for p in surface_points(keep, 0.25)):
            problems.append(f"the cache's keep-out box meets {c['name']}")
    for p in surface_points(keep, 0.5):
        if p[1] > L["floor"] + 0.2 and not (tube.in_lining(p) or abs(p[0]) < tube.section(p[2])[0]):
            problems.append("the cache's keep-out box leaves the lining")
            break
    origin = [lx, loot["position"][1] + CACHE_RAY_START, lz]
    hits = sorted((d, c["name"]) for c in cols if (d := ray_hit(c, origin, [0, -1, 0])) is not None)
    if not hits or not hits[0][1].startswith("Floor") or abs(origin[1] - hits[0][0] - L["floor"]) > 1e-3:
        problems.append(f"the cache's drop ray meets {hits[0] if hits else None} first, not the floor at {L['floor']}")
    # the roof over every point inside: up-probes from a standing player's root
    misses = []
    z = L["start_y"] + 0.5
    while z < L["end_y"] - 0.2:
        h = tube.section(z)[0]
        x = -h + 0.3
        while x <= h - 0.3:
            o = [x, L["floor"] + 2.0, z]
            if not any((d := ray_hit(c, o, [0, 1, 0])) is not None and d <= ROOF_PROBE for c in cols):
                misses.append((round(x, 1), round(z, 1)))
            x += 0.5
        z += 0.5
    if misses:
        problems.append(f"{len(misses)} points inside have no roof collider within {ROOF_PROBE} studs: {misses[:6]}")
    ap = gp["AirPocket"]
    if not any((d := ray_hit(c, [ap[0], ap[1] + 1.5, ap[2]], [0, 1, 0])) is not None and d <= ROOF_PROBE for c in cols):
        problems.append("no roof over the air pocket")

    def first_hit(origin: list[float], direction: list[float]) -> tuple[float, str] | None:
        return min(((d, c["name"]) for c in cols if (d := ray_hit(c, origin, direction)) is not None), default=None)

    # the floor: a collider top at the floor's height under every point inside (found in review: holes at the flare)
    holes = []
    z = L["start_y"] + 0.05
    while z < L["end_y"]:
        h = tube.section(z)[0]
        x = -h + 0.05
        while x < h:
            hit = first_hit([x, L["floor"] + 0.5, z], [0, -1, 0])
            if hit is None or abs(hit[0] - 0.5) > 1e-3:
                holes.append((round(x, 2), round(z, 2)))
            x += 0.25
        z += 0.25
    if holes:
        problems.append(f"{len(holes)} points inside have no floor collider at the floor: {holes[:6]}")
    # the doorway: rising from its floor, a player meets a collider before leaving the arch (found in review)
    open_up = []
    # Under the arch from z -20, where the crown box starts: its front half-stud is thin stone over
    # the soffit (14.4-14.9), too thin for a box under the hill's top (docs/assets/lava-tube.md).
    for zz in [-19.875 + 0.25 * k for k in range(8)]:
        for x in [-3.5 + 0.25 * k for k in range(29)]:
            if first_hit([x, 2.0, zz], [0, 1, 0]) is None:
                open_up.append((x, zz))
    if open_up:
        problems.append(f"{len(open_up)} points in the doorway have nothing overhead: {open_up[:6]}")
    # from the hill's top, nobody drops into the tube's open space through the rock (found in review)
    into = []
    z = -23.0
    while z < 30.5:
        for x in [-12 + 0.5 * k for k in range(49)]:
            t = tube.skin_top(z, x)
            if t <= 0.5 or tube.in_lining([x, t, z]):
                continue
            hit = first_hit([x, t, z], [0, -1, 0])
            if hit is not None and hit[1].startswith(("Floor", "Sill")) and hit[0] > 2.0:
                into.append((x, round(z, 2), round(t, 2)))
        z += 0.5
    # A lone sample is a slit under half a stud (the crown box's front corner, 0.5 behind the haunches'): too
    # narrow for a player. Two neighbouring samples are a hole one could fall through.
    found = {(x, z) for x, z, _ in into}
    holes_top = [(x, z) for x, z in found if any((x + dx, z + dz) in found for dx, dz in ((0.5, 0), (-0.5, 0), (0, 0.5), (0, -0.5)))]
    spec["hillTopSlits"] = sorted(found)
    if holes_top:
        problems.append(f"{len(holes_top)} points on the hill drop into the tube: {holes_top[:6]}")
    # the spectator camera: rays from a focus inside, up to its 16-stud zoom, must meet a collider before they
    # leave the visible rock (ignoring the mouth); found in review at the back corners
    n = 300
    golden = math.pi * (3 - math.sqrt(5))
    dirs = []
    for i in range(n):
        yy = 1 - 2 * (i + 0.5) / n
        rr = math.sqrt(1 - yy * yy)
        dirs.append([rr * math.cos(golden * i), yy, rr * math.sin(golden * i)])
    rays = escapes = 0
    z = L["start_y"] + 2.0
    while z <= L["end_y"] - 0.5:
        h = tube.section(z)[0]
        for x in (-h + 1.0, -h / 2, 0.0, h / 2, h - 1.0):
            o = [x, 4.5, z]
            if not tube.in_lining(o, 0.5):
                continue
            for d in dirs:
                rays += 1
                hit = first_hit(o, d)
                limit = ROOF_PROBE if hit is None else min(ROOF_PROBE, hit[0])
                s = 0.0
                left = False
                while s < limit:
                    q = [o[i] + d[i] * s for i in range(3)]
                    if not left and not tube.in_lining(q):
                        if q[2] <= L["start_y"] + 0.05:
                            break  # out through the mouth
                        left = True
                    if left and q[1] > 0.35 and not tube.in_skin(q, 0.0) and not tube.in_lining(q):
                        escapes += 1
                        break
                    s += 0.1
        z += 2.0
    spec["cameraRays"] = {"rays": rays, "escape": escapes}
    if escapes > rays * 0.0005:
        problems.append(f"{escapes} of {rays} camera rays leave the hill before meeting a collider")
    return problems


def gaps(spec: dict[str, Any], tube: Tube) -> dict[str, Any]:
    """How far a player outside can push into the visible rock before a collider stops them: from
    points on the hill's sides (straight in) and top (straight down), the distance to the first
    collider, by stretch of the tube. Sides from 0.5 to 12.5 studs up (a lunar jump's reach)."""
    cols = spec["colliders"]
    L = tube.L
    regions = {"mouth": (-23.0, L["start_y"]), "run": (L["start_y"], L["flare"][1]),
               "chamber": (L["flare"][1], L["end_y"]), "back": (L["end_y"], 30.5)}
    out: dict[str, Any] = {}
    for name, (za, zb) in regions.items():
        side, top = [], []
        z = za + 0.25
        while z < zb:
            for y in [0.5 + i for i in range(13)]:
                h = tube.skin_half(z, y)
                if h <= 0:
                    continue
                d = min((t for c in cols if (t := ray_hit(c, [h, y, z], [-1, 0, 0])) is not None), default=h)
                side.append(d)
            for x in [-12 + 0.5 * i for i in range(49)]:
                t_top = tube.skin_top(z, x)
                if t_top <= 0.5:
                    continue
                d = min((t for c in cols if (t := ray_hit(c, [x, t_top, z], [0, -1, 0])) is not None), default=t_top)
                top.append(d)
            z += 0.5

        def stats(v: list[float]) -> dict[str, float]:
            if not v:
                return {}
            v = sorted(v)
            return {"median": round(v[len(v) // 2], 2), "p90": round(v[int(len(v) * 0.9)], 2), "max": round(v[-1], 2)}

        out[name] = {"side": stats(side), "top": stats(top)}
    return out


# ---------------------------------------------------------------- output
def build_spec() -> dict[str, Any]:
    export = json.loads((SOURCE / "export-report.json").read_text(encoding="utf-8-sig"))
    report = json.loads((SOURCE / "tube-report.json").read_text(encoding="utf-8-sig"))
    tube = Tube(report)
    meshes = []
    for part in export["parts"]:
        info = PARTS[part["name"]]
        meshes.append({"name": part["name"], "installName": info["installName"], "role": info["role"],
                       "triangles": part["triangles"], "bounds": convert_bounds(part["bounds_min"], part["bounds_max"])})
    spec: dict[str, Any] = {
        "schemaVersion": 1,
        "placeId": PLACE_ID,
        "coordinateConversion": "(-Bx, Bz, By)",
        "poiId": POI_ID,
        "variantId": VARIANT_ID,
        "name": f"{POI_ID}_{VARIANT_ID}",
        "importModelName": f"{POI_ID}_{VARIANT_ID}",
        "sourceFBX": "assets/models/lava-tube/LavaTube_Main.fbx",
        "fbxSha256": export["fbxSha256"],
        "folder": ["Assets", "POIs"],
        "brief": "docs/assets/lava-tube.md",
        "footprint": list(FOOTPRINT),
        "meshes": meshes,
        "ventRGB": VENT_RGB,
        "triangles": export["triangles"],
        "colliders": colliders(tube),
        "sockets": sockets(),
    }
    problems = check(spec, tube)
    if problems:
        raise ValueError("Lava Tube spec problems:\n  " + "\n  ".join(problems))
    spec["gapsStuds"] = gaps(spec, tube)
    for c in spec["colliders"]:
        c.pop("kind", None)
    spec["specId"] = digest(spec)
    return spec


def main() -> None:
    spec = build_spec()
    SPEC_PATH.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8", newline="\n")
    template = TEMPLATE.read_text(encoding="utf-8")
    if "__INSTALL_SPEC__" not in template:
        raise ValueError("install_lava_tube.luau has no __INSTALL_SPEC__ marker")
    OUT.parent.mkdir(exist_ok=True)
    payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    OUT.write_text(template.replace("__INSTALL_SPEC__", luau_string(payload)), encoding="utf-8", newline="\n")
    print(f"{spec['name']}: {len(spec['meshes'])} objects, {spec['triangles']} triangles, {len(spec['colliders'])} colliders")
    print("rock clearance to the lining's walls:", spec["rockWallClearance"])
    print("push-in from outside (studs):", json.dumps(spec["gapsStuds"]))
    print("camera rays that leave the hill first:", spec["cameraRays"])
    for c in spec["colliders"]:
        print(f"  {c['name']:22s} size {c['size']} at {c['cframe'][:3]}")
    print(f"wrote {SPEC_PATH.name} and {OUT.relative_to(REPO).as_posix()}")


if __name__ == "__main__":
    main()

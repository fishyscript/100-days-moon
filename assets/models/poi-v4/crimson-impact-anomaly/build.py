"""Crimson impact V4: fractured meteor, open ore court and optional cave arch.

Blender X right, front -Y, Z up; one unit is one stud. Baseline sockets are fixed.
"""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = HERE.parent.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import build_common as bc  # noqa: E402
import poi_kit as pk  # noqa: E402

F = pk.Frame
POI_ID = "CrimsonImpactAnomaly"
FOOTPRINT = (112, 92)


def crystal(site, mesh, frame, **kwargs):
    """Use the kit crystal, collapsing its repeated apex before triangulation."""
    first = len(mesh.f)
    pk.crystal(site, mesh, frame, **kwargs)
    faces, smoothing = [], []
    for face, smooth in zip(mesh.f[first:], mesh.smooth[first:]):
        unique = {}
        for index in face:
            unique.setdefault(tuple(mesh.v[index]), index)
        if len(unique) >= 3:
            faces.append(tuple(unique.values()))
            smoothing.append(smooth)
    mesh.f[first:] = faces
    mesh.smooth[first:] = smoothing


def center_vein_mesh(site):
    """Preserve the assignment's literal pulse-target name, without a prefix."""
    mesh = site.mesh("CenterVein_Crimson", "Crimson")
    prefixed = mesh.name
    mesh.name = "CenterVein_Crimson"
    site.meshes[mesh.name] = site.meshes.pop(prefixed)
    site.order[site.order.index(prefixed)] = mesh.name
    site.neon[site.neon.index(prefixed)] = mesh.name
    return mesh


def survey_tripod(site, frame):
    sand = site.mesh("Survey_Sand", "Sand")
    sage = site.mesh("Survey_Sage", "Sage")
    dark = site.mesh("Survey_Charcoal", "Charcoal")
    yellow = site.mesh("Survey_Yellow", "Yellow")
    cyan = site.mesh("Survey_Cyan", "Cyan")
    steel = site.mesh("Survey_Steel", "Steel")
    bolts = site.mesh("Survey_Fasteners", "PanelFasteners")
    for angle in (30, 150, 270):
        leg = frame.child(yaw=angle)
        leg.hose(dark, [(2.2, 0, .25), (.5, 0, 4.3)], .16, 6)
        leg.hose(sand, [(1.9, 0, 1.0), (.8, 0, 3.5)], .2, 6)
        leg.box(dark, (2.2, 0, .14), (.8, .75, .28), .09)
        leg.cylinder(yellow, (1.5, 0, 1.9), .25, .38,
                     axis=(-.38, 0, .92), sides=8, bevel=.03)
    frame.cylinder(steel, (0, 0, 4.5), .45, .8, sides=12, bevel=.06)
    frame.box(dark, (0, 0, 4.95), (2.5, 1.85, .4), .14, segments=2)
    frame.box(sand, (0, 0, 5.9), (2.3, 1.7, 1.8), .2, segments=2)
    frame.box(sage, (0, .88, 5.85), (1.85, .12, 1.2), .06)
    frame.box(dark, (0, -.88, 5.95), (1.45, .12, 1.25), .12)
    frame.cylinder(cyan, (0, -.98, 5.95), .4, .12, (0, -1, 0), 12, .04)
    frame.box(cyan, (.81, -.92, 6.28), (.12, .06, .5), .02)
    pk.bolt_row(bolts, frame, (-.87, -.9, 5.2), (.87, -.9, 5.2), 2,
                (0, -1, 0), .085, .06)
    site.collider("SurveyTripod", frame.p(0, 0, 3.4), (4.9, 4.9, 6.8), frame.yaw)


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, POI_ID + "_V3")
    site.socket("LootSpawns", "Loot_01", (12, 24, 3), 0)

    basalt = site.mesh("Meteor_Basalt", "Basalt")
    dark = site.mesh("Fractures_Charcoal", "Charcoal")
    red_dark = site.mesh("CrystalRoots_CrimsonDark", "CrimsonDark")
    crown = site.mesh("Crown_Crimson", "Crimson")
    vein = center_vein_mesh(site)
    ridges = site.mesh("ImpactRidges_Basalt", "Basalt")
    shards = site.mesh("RidgeShards_Crimson", "Crimson")
    fragments = site.mesh("Fragments_Basalt", "Basalt")

    # A broken horseshoe leaves the central 10 x 10 ore court open to -X.
    # Large collision prisms follow individual fractured lobes, not the whole core.
    core = ((-5, 10, -18, (7, 6, 12)), (4, 11, 12, (7, 7, 15)),
            (11, 4, 72, (7, 6, 12.5)), (10, -5, -20, (7, 6, 10)),
            (2, -11, 14, (8, 6, 11)), (-7, -10, -25, (6, 6, 8.5)))
    for i, (x, y, yaw, size) in enumerate(core):
        f = F((x, y, .22), yaw=yaw)
        pk.basalt_slab(site, basalt, f, size=size, seed=100 + i)
        w, d, h = size
        pk.basalt_slab(site, dark, f.child((w * .32, .1, .1)),
                       size=(w * .35, d * .8, h * .67), seed=200 + i)
        site.collider(f"MeteorLobe_{i + 1:02}", f.p(0, 0, h * .43),
                      (w * .85, d * .85, h * .86), yaw)

    # One connected hero crystal is the sole pulse target. Its foot is above the
    # rear core, away from OreRegion_01 and NarrativeProp_01 on the origin axis.
    crystal(site, vein, F((4.7, 10, 8)), height=21, radius=2.4,
               lean=(.14, .035), sides=6, seed=90)
    crystals = ((-5, 9, 6, 12, 1.2, -.20, .08), (10, 5, 6, 13, 1.6, .20, .02),
                (8, -6, 4, 10, 1.3, .18, -.13), (0, -10, 5, 8, 1.05, -.13, -.16),
                (-7, -10, 3, 7.5, 1.0, -.22, -.08), (9, 12, 3, 9, 1.2, .2, .13),
                (-9, 12, 1, 5.5, .8, -.25, .05), (15, -3, .3, 5, .75, .15, -.12))
    for i, (x, y, z, h, r, lx, ly) in enumerate(crystals):
        f = F((x, y, z), yaw=i * 29)
        crystal(site, crown, f, height=h, radius=r, lean=(lx, ly), seed=i)
        crystal(site, red_dark, f.child((.4, .35, -.5)), height=h * .68,
                   radius=r * 1.2, lean=(lx, ly), seed=50 + i)

    # Discontinuous impact ring: no slabs across the west cave approach, the
    # northeast rescue/cache court or the southeast enemy / ore approach.
    ridge_specs = ((0, 36, 0, 10, 8), (25, 33, 13, 10, 7),
                   (85, 3, 32, 12, 8), (108, -11, 30, 10, 10),
                   (149, -34, 17, 9, 9), (207, -34, -16, 10, 10),
                   (232, -23, -27, 11, 8), (257, -8, -32, 12, 7),
                   (281, 9, -31, 11, 7.5), (338, 36, -13, 9, 6))
    for i, (angle, x, y, w, h) in enumerate(ridge_specs):
        f = F((x, y, .2), yaw=angle + 90)
        pk.basalt_slab(site, ridges, f, size=(w, 5.6, h), seed=300 + i)
        pk.basalt_slab(site, fragments, f.child((w * .4, .4, -.1)),
                       size=(3.5, 4.3, h * .5), seed=340 + i)
        site.collider(f"ImpactRidge_{i + 1:02}", f.p(0, 0, h * .42),
                      (w * .95, 5.3, h * .84), f.yaw)
        for j in range(3):
            cf = f.child((-w * .3 + j * w * .26, -2.8, .35), yaw=37 * j)
            crystal(site, shards, cf, height=2.2 + (i + j) % 3 * .6,
                       radius=.4 + j * .11, lean=(.12, -.16), seed=i * 10 + j)

    # Small impact spall remains decorative; no standing-height scatter on paths.
    rnd = pk.seeded("CRM-scatter")
    protected = [(0, 0, 9), (12, 22, 7), (20, 20, 5), (-18, 23, 5),
                 (-24, 17, 5), (22, -19, 6), (30, -22, 6), (25, 4, 5)]
    placed = 0
    for i in range(100):
        x, y = rnd(-42, 43), rnd(-36, 36)
        if any(math.hypot(x - px, y - py) < r for px, py, r in protected):
            continue
        if x < 0 and abs(y) < 7:
            continue
        pk.basalt_slab(site, fragments, F((x, y, .08), yaw=rnd(0, 360)),
                       size=(rnd(.6, 1.8), rnd(.5, 1.6), rnd(.25, .6)), seed=500 + i)
        placed += 1
        if placed == 45:
            break

    # Optional cave: passage follows Entrance_01 (-43, 0), clear 12 x 11 mouth.
    portal = F((-43, 0, 0), yaw=90)
    cave = site.mesh("CavePortal_Charcoal", "Charcoal", cave=True)
    cave_stone = site.mesh("CavePortal_Basalt", "Basalt", cave=True)
    for sx in (-1, 1):
        portal.box(cave, (sx * 8, 0, 6), (4, 8, 12), .65, segments=2)
        pk.basalt_slab(site, cave_stone, portal.child((sx * 10, 1, .2)),
                       size=(4.5, 7.5, 13.8), seed=701 + sx)
        portal.box(cave, (sx * 7.5, 0, 12.2), (4.8, 8.4, 2.8), .5)
        site.collider(f"CavePier_{sx:+}", portal.p(sx * 8.5, .3, 6.5),
                      (5, 8.3, 13), portal.yaw, cave=True)
    portal.box(cave, (0, 0, 14), (13, 8, 3), .65, segments=2)
    portal.box(cave_stone, (-.5, 1, 15.7), (8, 7.4, 1.1), .35)
    site.collider("CaveLintel", portal.p(0, 0, 14), (13, 8, 3), portal.yaw, cave=True)

    survey_tripod(site, F((25, 4, 0), yaw=-28))
    case = F((27, 11, 0), yaw=-12)
    pk.crate(site, "SampleCase", case, size=(4.4, 2.5, 1.9))
    site.collider("SampleCase", case.p(0, 0, 1), (4.6, 2.7, 2), case.yaw)
    pk.hose(site, "SurveyCable", F(), [(25, 4, .4), (23.5, 6, .18),
            (24, 9, .18), (26, 10, .5)], radius=.11, sides=8)
    beacon = F((30, 5, 0))
    pk.beacon(site, "WarningBeacon", beacon, height=8.2, light="Crimson")
    beacon.box(site.mesh("Survey_Yellow", "Yellow"), (0, 0, 3.9), (.7, .7, .6), .06)
    beacon.box(site.mesh("Survey_Sand", "Sand"), (0, 0, .55), (1.5, 1.5, .8), .15)
    site.collider("WarningBeacon", beacon.p(0, 0, 4.3), (1.5, 1.5, 8.6))
    return base


DIFFERENCES = """
## Differences from the concept

- Rock surfaces use large flat basalt facets; photographic erosion, dust and texture maps are omitted.
- The meteor is fractured into an open horseshoe around the fixed central ore socket, instead of sealing the center with one solid boulder.
- The cave arch faces the baseline west entrance; the northeast rescue/cache court and southeast ore approach stay open.
- Survey hardware uses the camp family's sage/sand panels, charcoal feet, yellow fittings, orange stripes and cyan optics.
- Small scatter and crystal clusters are reduced and grouped by material for the mobile mesh budget.
- The arch is optional cave geometry; the main impact ring and core remain when that arch is omitted.
"""


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="CRM", stem=POI_ID, poi_id=POI_ID,
           variant_id="V3", footprint=FOOTPRINT, title="Crimson impact anomaly (V4)",
           notes=("Six fractured basalt core lobes surround the open central ore court. A single Neon "
                  "mesh named exactly CenterVein_Crimson forms the largest crown spike; other shards are separate. "
                  "Ten broken impact ridges, spall, a survey tripod, sample case, warning beacon and optional "
                  "west cave arch complete the site. All baseline sockets, including Loot_01, are preserved. "
                  "Loot_01 has clear ground and four studs of approach in front. Sources: build.py; "
                  "../socket-baseline-2026-10-21.json; ../../../concepts/poi-expansion-2026-09-20/"
                  "crimson-impact-09-reference.png; docs/specs/poi-remodel.md. Native Studio acceptance is pending."),
           budget_tris=18000, run_script="run.py", active_name="CRM_Meteor_Basalt",
           render_extent=89, render_target=(-2, 0, 8))
    readme = HERE / "README.md"
    readme.write_text(readme.read_text(encoding="utf8") + DIFFERENCES, encoding="utf8")

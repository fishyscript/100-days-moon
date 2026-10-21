"""CrashedCargoLander V4: broken-backed cargo lander in the camp-machine family.

Blender coords: X right, -Y front (toward the site's approach), +Z up, one unit = one stud.
Gameplay sockets come from the V3 baseline and are not moved.
"""
import sys
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = HERE.parent.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import build_common as bc  # noqa: E402
import poi_kit as pk  # noqa: E402
from mathutils import Vector  # noqa: E402

k = pk.k
F = pk.Frame

POI_ID = "CrashedCargoLander"
FOOTPRINT = (82, 62)
HULL_Y = -18.0          # hull centreline
HULL_W = 11.0           # hull width (y)
HULL_H = 8.6            # hull height above the keel top
KEEL_TOP = 1.2          # interior floor height


def hull_outline(w, h, c):
    """Chamfered hull cross-section in the (y, z) plane, z from KEEL_TOP."""
    return k.chamfer_outline(-w / 2, w / 2, KEEL_TOP, KEEL_TOP + h, c)


def tube(mesh, frame, x0, x1, w, h, chamfer, thickness=.35, close_start=True, close_end=True, taper_end=1.0):
    """Closed hollow fuselage segment along local X with an inner skin."""
    outer = hull_outline(w, h, chamfer)
    inner = k.chamfer_outline(-w / 2 + thickness, w / 2 - thickness, KEEL_TOP + thickness, KEEL_TOP + h - thickness, max(chamfer - thickness, .2))
    end_outer = [(y * taper_end, KEEL_TOP + (z - KEEL_TOP) * taper_end + (1 - taper_end) * h * .5) for y, z in outer]
    end_inner = [(y * taper_end, KEEL_TOP + (z - KEEL_TOP) * taper_end + (1 - taper_end) * h * .5) for y, z in inner]
    ro = [[(x0, y, z) for y, z in outer], [(x1, y, z) for y, z in end_outer]]
    ri = [[(x1, y, z) for y, z in end_inner], [(x0, y, z) for y, z in inner]]
    # outer skin, then inner skin reversed, bridged at both ends into one closed loop
    rings = ro + ri + [ro[0]]
    frame.loft(mesh, rings, cap=False)


def ribs(mesh, frame, x, w, h, c, depth=.5, thick=.45):
    """A charcoal frame ring around the hull section at local x."""
    outer = hull_outline(w + depth, h + depth, c)
    inner = hull_outline(w - .1, h - .1, c)
    o = [(x - thick / 2, y, z - depth / 2 + .0) for y, z in outer]
    o2 = [(x + thick / 2, y, z - depth / 2) for y, z in outer]
    i = [(x + thick / 2, y, z) for y, z in inner]
    i2 = [(x - thick / 2, y, z) for y, z in inner]
    frame.loft(mesh, [o, o2, i, i2, o], cap=False)


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, f"{POI_ID}_V3")
    site.socket("LootSpawns", "Loot_01", (8, 10, 2), 0)

    sand = site.mesh("Hull_Sand", "Sand")
    sage = site.mesh("HullPanels_Sage", "Sage")
    charcoal = site.mesh("Frames_Charcoal", "Charcoal")
    recess = site.mesh("Seams_Recess", "Recess")
    orange = site.mesh("Stripe_Orange", "Orange")
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    steel = site.mesh("Hardware_Steel", "Steel")
    bolts = site.mesh("Fasteners_Metal", "PanelFasteners")
    glass = site.mesh("Cockpit_Glass", "Glass")
    cyan = site.mesh("Lights_Cyan", "Cyan")
    floor = site.mesh("Deck_Sand", "Sand")

    # --- aft section (rear ramp), yawed and sunk by the crash ------------
    aft = F((-22, HULL_Y, -.5), yaw=-7)
    tube(sand, aft, -14, 13.5, HULL_W, HULL_H, 1.7, close_end=False)
    for x in (-13.0, -6.5, 0, 6.5, 12.8):
        ribs(charcoal, aft, x, HULL_W, HULL_H, 1.7)
    # keel / skid
    aft.box(charcoal, (0, 0, KEEL_TOP / 2 + .25), (26, HULL_W * .7, KEEL_TOP + .5), .25, segments=2)
    aft.box(floor, (0, 0, KEEL_TOP + .05), (27, HULL_W - .8, .1), .0)
    # lower sage skirt panels with recessed seams and an orange stripe
    for sy in (-1, 1):
        aft.box(sage, (-.5, sy * (HULL_W / 2 + .02), KEEL_TOP + 2.3), (24.5, .16, 3.0), .06)
        aft.box(orange, (-.5, sy * (HULL_W / 2 + .12), KEEL_TOP + 5.2), (25, .03, .55), .0)
        for x in (-9, -3, 3, 9):
            aft.box(recess, (x, sy * (HULL_W / 2 + .11), KEEL_TOP + 2.3), (.08, .04, 2.6), .0)
        pk.bolt_row(bolts, aft, (-11, sy * (HULL_W / 2 + .12), KEEL_TOP + 4.0), (11, sy * (HULL_W / 2 + .12), KEEL_TOP + 4.0), 7, (0, sy, 0), .08, .06)
    # rear ramp (hinged at the open end, dropped to the ground)
    ramp = aft.child((13.5, 0, KEEL_TOP), rotation=pk.rot_axis((0, 1, 0), 7.0))
    ramp.box(charcoal, (5.2, 0, -.2), (10.6, HULL_W - 1.6, .4), .06)
    ramp.box(floor, (5.2, 0, .02), (10.0, HULL_W - 2.2, .08), .0)
    for sy in (-1, 1):
        ramp.box(yellow, (5.2, sy * (HULL_W / 2 - 1.0), .03), (10.0, .25, .1), .0)
    # ramp mouth frame + two amber lamps
    for sy in (-1, 1):
        aft.box(charcoal, (13.6, sy * (HULL_W / 2 - .3), KEEL_TOP + HULL_H / 2), (.7, .7, HULL_H - .4), .08)
    aft.box(charcoal, (13.6, 0, KEEL_TOP + HULL_H - .3), (.7, HULL_W - .2, .7), .08)
    aft.box(cyan, (13.95, 0, KEEL_TOP + HULL_H - .32), (.06, 3.0, .18), .0)
    # engine pods on the aft flanks
    for sy in (-1, 1):
        pod = aft.child((-6, sy * (HULL_W / 2 + 2.3), KEEL_TOP + 4.2))
        pod.cylinder(charcoal, (0, 0, 0), 2.2, 9.0, (1, 0, 0), 16, .3, smooth=True)
        pod.cylinder(sand, (-.5, 0, 0), 2.45, 3.0, (1, 0, 0), 16, .25, smooth=True)
        pod.cylinder(steel, (-5.3, 0, 0), 1.6, 1.4, (1, 0, 0), 16, .2, smooth=True)
        pod.cylinder(recess, (-6.0, 0, 0), 1.25, .3, (1, 0, 0), 16, 0)
        pod.box(charcoal, (0, -sy * 1.6, -1.6), (3.2, 1.4, 2.2), .1)
        pod.box(orange, (2.3, 0, 2.2), (2.2, 2.4, .05), .0)
        pk.bolt_row(bolts, pod, (3.2, 0, 2.25), (-3.2, 0, 2.25), 4, (0, 0, 1), .08, .06)
    site.collider("AftFloor", aft.p(0, 0, KEEL_TOP - .2), (27, HULL_W - .6, .4), aft.yaw)
    for sy in (-1, 1):
        site.collider(f"AftWall{'P' if sy < 0 else 'S'}", aft.p(0, sy * (HULL_W / 2 - .25), KEEL_TOP + HULL_H / 2), (27, .7, HULL_H), aft.yaw)
    site.collider("AftRoof", aft.p(0, 0, KEEL_TOP + HULL_H - .2), (27, HULL_W, .6), aft.yaw)
    site.collider("AftBulkhead", aft.p(-14, 0, KEEL_TOP + HULL_H / 2), (.8, HULL_W, HULL_H), aft.yaw)
    site.collider("RearRamp", ramp.p(5.2, 0, -.2), (10.6, HULL_W - 1.6, .4), aft.yaw, pitch=-7.0)
    for sy in (-1, 1):
        site.collider(f"EnginePod{'P' if sy < 0 else 'S'}", aft.p(-6, sy * (HULL_W / 2 + 2.3), KEEL_TOP + 4.2), (9, 4.6, 4.6), aft.yaw)
    site.collider("AftKeel", aft.p(0, 0, KEEL_TOP / 2), (26, HULL_W * .7, KEEL_TOP), aft.yaw)

    # --- crumple zone: exposed ribs, torn skin ----------------------------
    gap = F((-7.3, HULL_Y, 0), yaw=-3)
    for x in (-.9, .3):
        ribs(charcoal, gap, x, HULL_W * .96, HULL_H * .96, 1.6, depth=.3, thick=.35)
    gap.box(sand, (0, -HULL_W / 2 + .2, KEEL_TOP + 1.4), (2.4, .3, 2.2), .05)
    torn = gap.child((.4, HULL_W / 2 - .3, KEEL_TOP + 6.0), rotation=pk.rot_axis((1, 0, 0), 28))
    torn.box(sand, (0, 0, 0), (2.6, .25, 2.4), .05)
    site.collider("GapBulkhead", gap.p(-.3, 0, KEEL_TOP + HULL_H / 2), (1.2, HULL_W, HULL_H), gap.yaw)

    # --- fore section (side hatch) and nose --------------------------------
    fore = F((2, HULL_Y, 0), yaw=2)
    tube(sand, fore, -8, 9, HULL_W, HULL_H, 1.7)
    for x in (-7.7, -2.5, 2.5, 8.2):
        ribs(charcoal, fore, x, HULL_W, HULL_H, 1.7)
    fore.box(charcoal, (0, 0, KEEL_TOP / 2 + .25), (17, HULL_W * .7, KEEL_TOP + .5), .25, segments=2)
    fore.box(floor, (0, 0, KEEL_TOP + .05), (16, HULL_W - .8, .1), .0)
    for sy in (-1, 1):
        fore.box(orange, (0, sy * (HULL_W / 2 + .12), KEEL_TOP + 5.2), (16.5, .03, .55), .0)
    fore.box(sage, (0, -(HULL_W / 2 + .02), KEEL_TOP + 2.3), (15.5, .16, 3.0), .06)
    for x in (-5, 0, 5):
        fore.box(recess, (x, -(HULL_W / 2 + .11), KEEL_TOP + 2.3), (.08, .04, 2.6), .0)
    # side hatch on the +Y face (toward the court): frame, doorway and a step deck
    hatch = fore.child((-1.5, HULL_W / 2, 0), yaw=180)
    pk.hatch_frame(site, "SideHatch", hatch, width=4.0, height=5.6, depth=.8)
    fore.box(sage, (5.5, HULL_W / 2 + .02, KEEL_TOP + 2.3), (5.5, .16, 3.0), .06)
    fore.box(sage, (-6.0, HULL_W / 2 + .02, KEEL_TOP + 2.3), (3.0, .16, 3.0), .06)
    step = F(fore.p(-1.5, HULL_W / 2 + 1.6, 0), yaw=fore.yaw)
    pk.grate_deck(site, "Deck", step, size=(5.6, 2.6), height=.55)
    site.collider("HatchStep", step.p(0, 0, .3), (5.6, 2.6, .6), fore.yaw)
    site.collider("ForeFloor", fore.p(.5, 0, KEEL_TOP - .2), (17, HULL_W - .6, .4), fore.yaw)
    site.collider("ForeWallP", fore.p(.5, -(HULL_W / 2 - .25), KEEL_TOP + HULL_H / 2), (17, .7, HULL_H), fore.yaw)
    site.collider("ForeWallS_A", fore.p(5.6, HULL_W / 2 - .25, KEEL_TOP + HULL_H / 2), (6.8, .7, HULL_H), fore.yaw)
    site.collider("ForeWallS_B", fore.p(-6.0, HULL_W / 2 - .25, KEEL_TOP + HULL_H / 2), (3.9, .7, HULL_H), fore.yaw)
    site.collider("ForeLintel", fore.p(-1.5, HULL_W / 2 - .25, KEEL_TOP + 7.3), (4.6, .7, 2.6), fore.yaw)
    site.collider("ForeRoof", fore.p(.5, 0, KEEL_TOP + HULL_H - .2), (17, HULL_W, .6), fore.yaw)
    site.collider("ForeKeel", fore.p(0, 0, KEEL_TOP / 2), (17, HULL_W * .7, KEEL_TOP), fore.yaw)
    # nose cone: tapered tube with a glass band, a charcoal cap and a bent antenna
    nose = fore.child((9, 0, 0))
    tube(sand, nose, 0, 9.5, HULL_W, HULL_H, 1.7, close_start=False, taper_end=.42)
    ribs(charcoal, nose, .3, HULL_W, HULL_H, 1.7)
    nose.box(glass, (3.8, 0, KEEL_TOP + HULL_H * .68), (3.2, HULL_W * .86, 1.1), .0)
    nose.cylinder(charcoal, (9.6, 0, KEEL_TOP + HULL_H / 2), 1.6, .8, (1, 0, 0), 12, .15)
    nose.hose(steel, [(9.9, 0, KEEL_TOP + HULL_H / 2), (12.5, .6, KEEL_TOP + HULL_H / 2 + 2.6)], .09, 6)
    site.collider("Nose", nose.p(4.8, 0, KEEL_TOP + HULL_H / 2), (10, HULL_W * .8, HULL_H * .8), fore.yaw)
    site.collider("ForeBulkhead", fore.p(9, 0, KEEL_TOP + HULL_H / 2), (.8, HULL_W, HULL_H), fore.yaw)

    # --- landing legs: two standing, one sheared off -----------------------
    legs = site.mesh("LandingLegs_Charcoal", "Charcoal")
    for (x, y, yaw) in ((-30, HULL_Y - 7.5, -7), (-30, HULL_Y + 7.5, -7)):
        lf = F((x, y, 0), yaw=yaw)
        lf.box(legs, (0, 0, .25), (2.4, 2.4, .5), .12)
        lf.hose(legs, [(0, 0, .4), (0, -math.copysign(2.2, y - HULL_Y), 4.8)], .28, 8)
        lf.cylinder(yellow, (0, 0, .62), .5, .25, sides=6, bevel=.04)
        site.collider(f"Leg{'P' if y < HULL_Y else 'S'}", (x, y, .3), (2.4, 2.4, .6), yaw)
    broken = F((17, -29, 0), yaw=40)
    broken.hose(legs, [(0, 0, .5), (5.0, 0, .9)], .28, 8)
    broken.box(legs, (5.6, 0, .55), (2.4, 2.4, .5), .12)
    site.collider("BrokenLeg", broken.p(3, 0, .5), (7.5, 2.6, 1.0), broken.yaw)

    # --- cargo and dressing in the court (+Y side) -------------------------
    pk.crate(site, "Crates", F((14, 11.5, 0), yaw=12))
    pk.crate(site, "Crates", F((18.5, 7.5, 0), yaw=-30), size=(2.6, 2.2, 2.0))
    pk.crate(site, "Crates", F((-1, 15, 0), yaw=70), size=(3.4, 2.4, 2.0))
    site.collider("CrateA", (14, 11.5, 1.1), (3.4, 2.6, 2.2), 12)
    site.collider("CrateB", (18.5, 7.5, 1.0), (2.8, 2.4, 2.0), -30)
    site.collider("CrateC", (-1, 15, 1.0), (3.6, 2.6, 2.0), 70)
    pk.tank(site, "Dressing", F((-6, 13, 0), yaw=90), radius=1.25, length=5.0)
    site.collider("FuelTank", (-6, 13, 1.9), (3.0, 5.4, 3.8), 90)
    pk.pipe_rack(site, "Dressing", F((-12, 13.5, 0), yaw=90), count=4, length=3)
    site.collider("PipeRack", (-12, 13.5, .9), (2.0, 3.2, 1.8), 90)
    pk.hose(site, "Dressing", F((0, 0, 0)), [(-6, 10.4, 1.4), (-6, 6.5, .35), (-9, 2.0, .3), (-12, -5.5, .35), (-13.5, -10.8, 1.3)], .16)
    pk.lattice_mast(site, "Mast", F((-24, 4, 0), yaw=25), height=13, base=2.0, top=.8, lean=-14)
    site.collider("CommsMastBase", (-24, 4, .4), (2.4, 2.4, .8), 25)
    pk.beacon(site, "Mast", F((24, -4, 0)), height=4.2)
    pk.floodlight(site, "Mast", F((-8, 20, 0), yaw=200), height=6.5, aim_yaw=0, aim_pitch=-35)
    site.collider("FloodBase", (-8, 20, .2), (1.4, 1.4, .4), 0)
    # torn hull plates along the skid from +X
    plates = site.mesh("TornPlates_Sand", "Sand")
    rnd = pk.seeded("cargo-plates")
    for i, (x, y, yaw) in enumerate(((26, -13, 20), (31, -20, -35), (36, -9, 60), (22, -26, 110), (33, -27, 15))):
        pf = F((x, y, 0), yaw=yaw).tilted((1, 0, 0), rnd(-9, 9))
        pf.box(plates, (0, 0, .18), (3.2 + rnd(0, 1.5), 2.2 + rnd(0, 1.2), .25), .05)
        site.collider(f"Plate{i}", (x, y, .18), (4.4, 3.2, .4), yaw)
    for i, (x, y) in enumerate(((28, -16), (34, -14), (24, -22))):
        pf = F((x, y, 0), yaw=rnd(0, 180))
        pf.box(charcoal, (0, 0, .25), (1.2, 1.0, .5), .08)
    # skid groove: a long recessed strip in the ground direction of travel
    skid = F((22, -16, 0), yaw=-8)
    skid.box(recess, (0, 0, -.02), (26, 2.6, .06), .0)

    # fuselage title stripe and status lights near the hatch
    fore.box(cyan, (-1.5, HULL_W / 2 + .62, KEEL_TOP + 6.2), (3.0, .05, .14), .0)
    aft.box(cyan, (-9, -(HULL_W / 2 + .2), KEEL_TOP + 6.4), (1.8, .05, .14), .0)
    return base


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="CGO", stem=POI_ID, poi_id=POI_ID, variant_id="V3", footprint=FOOTPRINT,
           title="Crashed cargo lander (V4)",
           notes=("Broken-backed sand hull with sage skirt panels, charcoal frame rings, two flank engine pods, "
                  "a dropped rear ramp, a side hatch facing the court, two landing legs plus one sheared off, "
                  "cargo crates, a fuel tank with hose, a leaning comms mast, a beacon and a floodlight. "
                  "The skid trail of torn plates runs in from +X. Gameplay sockets are the V3 baseline; "
                  "Loot_01 (supply cache) sits in the court behind the side hatch."),
           budget_tris=18000, run_script="run.py", active_name="CGO_Hull_Sand")

"""Crashed Probe (V4 family): a small unmanned survey probe, nose-down in its scorch mark.

Brief: docs/assets/crashed-probe.md. 1 Blender unit = 1 stud, Z up, front -Y, origin at the
PlacementRoot on the ground (Roblox conversion (-Bx, Bz, By)). Built in the camp-machine / POI V4
family with assets/models/poi-kit (one material per object).

Layout (Blender): the supply cache stands front-right at Loot_01 (3.4, -2.2), its 4.4 x 3.8 box
and the 4 studs in front of it clear of colliders. The wreck lies in the back-left half, nose dug
in toward (-X, +Y) and engine raised toward the cache; a solar wing still on its arm bends down
to the ground on the -Y side, the other wing lies snapped and folded behind, the dish is torn off
and tipped against its mount front-left, and torn plates trail back toward the impact.

Sample in the live Blender MCP (no factory reset there):
    see docs/assets/crashed-probe.md "Rebuild"; the full build with markers, report and export:
    python -B assets/models/poi-v4/crashed-probe/run.py [--quick] [--geometry-only] [--no-export]
"""
import math
import sys
from pathlib import Path

from mathutils import Vector

try:
    HERE = Path(__file__).resolve().parent
except NameError:  # exec() through the MCP
    HERE = Path(r"C:\Users\sreek\100-days-moon\.claude\worktrees\phase1-assets-34ae1f\assets\models\poi-v4\crashed-probe")
KIT = HERE.parent.parent / "poi-kit"
if str(KIT) not in sys.path:
    sys.path.insert(0, str(KIT))
import poi_kit as pk  # noqa: E402

PREFIX = "PRB"
STEM = "CrashedProbe"
FOOTPRINT = (10, 10)

# Body frame: local +X runs from the engine to the nose. Yaw 135 points the nose to (-X, +Y);
# a 13-degree pitch digs it in. Centre chosen so the raised engine end stays clear of the cache.
BODY_ORIGIN = (-2.0, 2.1, 1.0)
BODY_YAW = 135
BODY_PITCH = 13
HULL_R = 1.26
ROUND = 28   # sides for the hull and its bands; radial meshes are smooth-shaded


def lathe(frame, mesh, profile, sides=ROUND, cap=True):
    """Rings around local +X: profile is [(x, radius)]."""
    rings = []
    for x, r in profile:
        rings.append([(x, r * math.cos(i * math.tau / sides), r * math.sin(i * math.tau / sides))
                      for i in range(sides)])
    frame.loft(mesh, rings, cap=cap)


def build_body(site, body):
    hull = site.mesh("Hull_Sand", "Sand", smooth_radial=True)
    lathe(body, hull, [(-2.55, HULL_R - .1), (-2.47, HULL_R), (1.85, HULL_R), (1.93, HULL_R - .08)])
    bands = site.mesh("Bands_Charcoal", "Charcoal", smooth_radial=True)
    for x in (-1.9, 1.2):
        lathe(body, bands, [(x - .17, HULL_R + .02), (x - .13, HULL_R + .1), (x + .13, HULL_R + .1),
                            (x + .17, HULL_R + .02)])
    stripe = site.mesh("Stripe_Orange", "Orange", smooth_radial=True)
    lathe(body, stripe, [(.42, HULL_R + .015), (.72, HULL_R + .015)], cap=False)
    # Sensor head: a sage dome on a short collar, with a dark glass eye.
    head = site.mesh("Head_Sage", "Sage", smooth_radial=True)
    lathe(body, head, [(1.9, HULL_R - .05), (2.1, HULL_R - .05)])
    body.dome(head, (2.1, 0, 0), HULL_R - .08, 1.0, axis=(1, 0, 0), sides=ROUND, rings=6)
    eye = site.mesh("Eye_Glass", "Glass", smooth_radial=True)
    lathe(body, eye, [(2.93, .4), (3.06, .28), (3.1, .0)], sides=16, cap=False)
    # Engine module and bell at the raised rear.
    engine = site.mesh("Engine_Charcoal", "Charcoal", smooth_radial=True)
    lathe(body, engine, [(-3.1, .74), (-3.0, .9), (-2.55, .9), (-2.5, .8)])
    bell = site.mesh("Bell_Steel", "Steel", smooth_radial=True)
    lathe(body, bell, [(-3.1, .45), (-3.7, .68), (-3.77, .62), (-3.2, .38)], sides=20, cap=False)
    inner = site.mesh("BellInner_Recess", "Recess")
    body.cylinder(inner, (-3.15, 0, 0), .42, .05, axis=(1, 0, 0), sides=16)
    # Four attitude thrusters on the rear band: small charcoal blocks with steel nozzles.
    rcs = site.mesh("Thrusters_Charcoal", "Charcoal")
    nozzles = site.mesh("Nozzles_Steel", "Steel")
    for k in range(4):
        a = math.radians(45 + 90 * k)
        quad = body.child((-1.9, (HULL_R + .14) * math.cos(a), (HULL_R + .14) * math.sin(a)))
        quad.box(rcs, (0, 0, 0), (.42, .3, .3), .03)
        normal = (0, math.cos(a), math.sin(a))
        quad.cylinder(nozzles, (0, .2 * math.cos(a), .2 * math.sin(a)), .07, .14, axis=normal, sides=8)
    # Top hatch with two yellow grab handles and a row of bolts; a dented panel beside it.
    top = body.child((-.55, 0, HULL_R - .04))
    hatch = site.mesh("Hatch_Sage", "Sage")
    top.box(hatch, (0, 0, .03), (1.5, 1.1, .1), .03)
    handles = site.mesh("Handles_Yellow", "Yellow")
    for y in (-.36, .36):
        top.box(handles, (0, y, .19), (.8, .1, .08), .02)
        for x in (-.36, .36):
            top.box(handles, (x, y, .12), (.08, .1, .14), .015)
    bolts = site.mesh("Bolts_Bolts", "Bolts")
    for x in (-.65, -.22, .22, .65):
        for y in (-.48, .48):
            pk.bolt(bolts, top.p(x, y, .09), top.d(0, 0, 1), radius=.05, depth=.04)
    dent = body.child((.95, .5, HULL_R - .02)).tilted((1, 0, 0), 9).tilted((0, 1, 0), -5)
    dented = site.mesh("Dent_Sand", "Sand")
    dent.box(dented, (0, 0, 0), (1.1, .9, .12), .03)
    # Beacon (the site's one Neon light) and a bent whip antenna.
    beacon = site.mesh("Beacon_Cyan", "Cyan")
    body.dome(beacon, (-1.25, -.45, HULL_R + .02), .2, .2, axis=(0, 0, 1), sides=10, rings=3)
    base = site.mesh("BeaconBase_Charcoal", "Charcoal")
    body.cylinder(base, (-1.25, -.45, HULL_R - .02), .26, .1, axis=(0, 0, 1), sides=10)
    antenna = site.mesh("Antenna_Steel", "Steel")
    body.hose(antenna, [(-1.35, .55, HULL_R), (-1.4, .62, HULL_R + .9), (-1.2, .9, HULL_R + 1.6),
                        (-.6, 1.25, HULL_R + 1.95)], .045, sides=6)
    tip = site.mesh("AntennaTip_Orange", "Orange")
    body.cylinder(tip, (-.6, 1.25, HULL_R + 1.95), .09, .16, axis=(.8, .5, .3), sides=8)


def build_wings(site, body):
    # Wing 1: still on its arm, bent down from the hull's back side to the ground behind it
    # (kept out of the cache's space in front).
    arm = site.mesh("WingArm_Charcoal", "Charcoal")
    root = body.p(-.4, -HULL_R + .05, .2)
    elbow = Vector((root.x + 1.2, root.y + .2, .9))
    foot = Vector((elbow.x + 1.0, elbow.y - .3, .35))
    pk.Frame().hose(arm, [root, elbow, foot], .09, sides=8)
    wing = pk.Frame((foot.x + 1.0, foot.y - .6, .3), yaw=20).tilted((1, 0, 0), 14)
    frame = site.mesh("WingFrame_Charcoal", "Charcoal")
    cells = site.mesh("WingCells_Solar", "Solar")
    wing.box(frame, (0, 0, 0), (3.2, 1.6, .1), .02)
    for i in range(3):
        for j in range(2):
            wing.box(cells, (-1.05 + i * 1.05, -.38 + j * .76, .065), (.95, .66, .04), .0)
    # Wing 2: snapped off and folded in two behind the wreck.
    back = pk.Frame((.3, 4.75, .12), yaw=12)
    back.box(frame, (0, 0, 0), (3.0, 1.5, .1), .02)
    for i in range(3):
        if i == 1:
            continue
        for j in range(2):
            back.box(cells, (-1.0 + i * 1.0, -.36 + j * .72, .065), (.9, .62, .04), .0)
    folded = back.child((1.55, 0, .05)).tilted((0, 1, 0), -58)
    folded.box(frame, (.8, 0, 0), (1.6, 1.5, .1), .02)
    folded.box(cells, (.8, 0, -.065), (1.4, 1.3, .04), .0)


def build_dish(site):
    # Torn off and tipped against its broken mount, front-left.
    mount = pk.Frame((-3.3, -2.4, 0), yaw=25)
    post = site.mesh("DishMount_Charcoal", "Charcoal")
    mount.box(post, (0, 0, .35), (.9, .9, .7), .05)
    mount.box(post, (0, 0, .8), (.35, .35, .5), .03)
    dish = mount.child((.15, -.85, .78)).tilted((1, 0, 0), -62)
    steel = site.mesh("Dish_Steel", "Steel", smooth_radial=True)
    dish.ring(steel, (0, 0, 0), [(.18, .0), (.6, .1), (1.05, .32), (1.12, .38), (1.08, .44), (.62, .2),
                                 (.2, .08)], axis=(0, 0, 1), sides=20)
    feed = site.mesh("DishFeed_Charcoal", "Charcoal")
    dish.cylinder(feed, (0, 0, .45), .05, .8, axis=(0, 0, 1), sides=6)
    dish.cylinder(feed, (0, 0, .88), .12, .12, axis=(0, 0, 1), sides=8)


def build_ground(site):
    # Scorch: an irregular dark patch on the ground, and a low regolith mound round the buried nose.
    rnd = pk.seeded("PRB_Scorch")
    scorch = site.mesh("Scorch_Basalt", "Basalt")
    outline = []
    for i in range(48):
        a = i * math.tau / 48
        r = 4.5 + rnd(-.3, .4) + .35 * math.sin(3 * a + 1.1)
        outline.append((-.9 + r * math.cos(a), 1.1 + r * math.sin(a) * .92))
    pk.Frame().prism_z(scorch, outline, .0, .04)
    mound = site.mesh("Mound_Basalt", "Basalt")
    nose = Vector(BODY_ORIGIN) + Vector((math.cos(math.radians(BODY_YAW)), math.sin(math.radians(BODY_YAW)), 0)) * 2.5
    rings = []
    for radius, z in ((2.1, -.05), (1.75, .35), (1.15, .6)):
        ring = []
        for i in range(14):
            a = i * math.tau / 14
            wobble = 1 + rnd(-.08, .08)
            ring.append((nose.x + radius * wobble * math.cos(a), nose.y + radius * wobble * math.sin(a), z))
        rings.append(ring)
    pk.Frame().loft(mound, rings, cap=True)
    # Torn plates trailing back toward the impact.
    plates = site.mesh("Plates_Sand", "Sand")
    sage = site.mesh("Plates_Sage", "Sage")
    for idx, (x, y, yaw, tilt, w, d, mesh) in enumerate((
        (.9, 1.2, 40, 9, .9, .6, plates),
        (2.6, .3, -15, 14, .7, .5, sage),
        (-.6, 4.1, 70, 6, .8, .45, plates),
        (-4.0, .6, 15, 20, .6, .5, sage),
    )):
        pk.Frame((x, y, .1), yaw=yaw).tilted((1, 0, 0), tilt).box(mesh, (0, 0, 0), (w, d, .06), .01)


def build(site):
    body = pk.Frame(BODY_ORIGIN, yaw=BODY_YAW).tilted((0, 1, 0), BODY_PITCH)
    build_body(site, body)
    build_wings(site, body)
    build_dish(site)
    build_ground(site)
    # Collision: the hull (an upright box along its axis) and the dish mount. The cache box at
    # Loot_01 and the 4 studs in front of it stay clear.
    site.collider("Collision_Hull", (BODY_ORIGIN[0] + .35, BODY_ORIGIN[1] - .35, 1.1), (2.6, 6.4, 2.4),
                  yaw=BODY_YAW - 90)
    site.collider("Collision_DishMount", (-3.3, -2.4, .5), (1.4, 1.4, 1.0), yaw=25)
    # Sockets (docs/assets/crashed-probe.md): Entrance_01 and the cache spot; no guards, food,
    # astronaut or ore.
    site.socket("Entrances", "Entrance_01", (0, -6, .5), 180)
    site.socket("LootSpawns", "Loot_01", (3.4, -2.2, 1), 0)
    problems = cache_keepout_problems(site)
    assert not problems, problems


# The supply cache's 4.4 x 3.8 box at Loot_01 and the 4 studs in front of it (toward -Y) hold no
# collider (docs/assets/crashed-probe.md); checked in plan view with separating axes.
CACHE_KEEPOUT = ((3.4 - 2.2, 3.4 + 2.2), (-2.2 - 1.9 - 4.0, -2.2 + 1.9))


def cache_keepout_problems(site):
    (x0, x1), (y0, y1) = CACHE_KEEPOUT
    keep = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    problems = []
    for box in site.collision:
        cx, cy = box["center"][0], box["center"][1]
        hx, hy = box["size"][0] / 2, box["size"][1] / 2
        a = math.radians(box["yaw_degrees"])
        ux, uy = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        corners = [(cx + sx * hx * ux[0] + sy * hy * uy[0], cy + sx * hx * ux[1] + sy * hy * uy[1])
                   for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        separated = False
        for axis in ((1, 0), (0, 1), ux, uy):
            pa = [p[0] * axis[0] + p[1] * axis[1] for p in corners]
            pb = [p[0] * axis[0] + p[1] * axis[1] for p in keep]
            if max(pa) <= min(pb) or max(pb) <= min(pa):
                separated = True
                break
        if not separated:
            problems.append(f"{box['name']} overlaps the cache keep-out")
    return problems


if __name__ == "__main__":
    import build_common as bc

    bc.run(build, folder=HERE, prefix=PREFIX, stem=STEM, poi_id="CrashedProbe", variant_id="V3",
           footprint=FOOTPRINT, title="Crashed probe (V4)",
           notes="A small sand survey probe lies nose-down in a scorch mark: sage sensor head with a glass eye "
                 "dug into a regolith mound, charcoal frame bands and an orange stripe, an engine bell raised "
                 "toward the cache, a sage hatch with yellow handles, the cyan beacon and a bent whip antenna. "
                 "One solar wing is still on its arm, bent to the ground; the other lies snapped and folded "
                 "behind. The dish is torn off and tipped against its mount front-left. Loot_01 (the supply "
                 "cache) is front-right with its space clear.",
           budget_tris=6000, budget_objects=40, budget_colliders=8)

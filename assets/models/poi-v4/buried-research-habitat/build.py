"""Buried research habitat V4. Blender studs, front -Y, up Z.

Layout source: late-game-expedition-2026-09-30/buried-research-habitat/colliders.json.
Old walls: living (-20,-12), lab (0,8), stores (20,-12), cardinal walls
12 studs from each centre, diagonal walls at (+/-8.5,+/-8.5).
"""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent.parent / "poi-kit"))
import build_common as bc
import poi_kit as pk
from mathutils import Vector

F = pk.Frame
POI_ID = "BuriedResearchHabitat"
FOOTPRINT = (80, 72)
OUTLINE = [(-5, -12), (5, -12), (12, -5), (12, 5),
           (5, 12), (-5, 12), (-12, 5), (-12, -5)]
DIFFERENCES = """
- Flat family palette replaces photographed wear, dust textures and fine cracks.
- The three original module centres and all baseline sockets, including all three loot sockets, are retained. Living and lab have split-level rear platforms so the high loot and low enemy sockets both have floors.
- The kit's hab roof vents and portholes are retained; a local geometry helper replaces its closed shell and solid ring caps with open wall sections. The shared kit and its socket checker are unchanged.
- Front entries, court hatches and connector mouths are open; short internal ramps link the platforms. Door leaves are stowed instead of sealing the openings.
- Berms are low non-colliding basalt dressing along the outer bases, leaving the approach and court routes open. Thin mast hardware, solar wings and floor perimeter trim are also non-colliding dressing. Inscribed floor boxes cover circulation; entrance ramps bridge the outer floor trim without invisible ledges outside the octagon.
- Furnishings are a small bunk, lab bench and storage racks, rather than the concept's densely stocked interiors. These are consolidated with their wall-side collision envelopes.
- Studio traversal and mobile acceptance remain unverified; this delivery is Blender/export validation only.
"""


def deck(site, name, f, size, top):
    pk.grate_deck(site, "Deck", f.child((0, 0, top - .35)), size, height=.25, plate="Steel")
    m = site.mesh("DeckSlots_Recess", "Recess")
    for y in range(-int(size[1] / 2) + 1, int(size[1] / 2)):
        f.box(m, (0, y, top + .006), (size[0] - .9, .07, .014), 0)
    site.collider(name, f.p(0, 0, top - .18), (*size, .36), f.yaw)


def open_hab(site, label, origin, openings):
    f = F(origin)
    # Reuse the kit's vents and ports, replacing only newly generated sealed
    # body/ring/stripe geometry. No site-local collision validation is used.
    replaced = ("Modules_Sand", "ModulesRibs_Charcoal", "ModulesStripe_Orange")
    starts = {}
    for name in replaced:
        mesh = site.mesh(name, name.rsplit("_", 1)[1])
        starts[name] = (len(mesh.v), len(mesh.f))
    pk.hab_module(site, "Modules", f.child((0, 0, .8)), radius=12.99,
                  height=11.6, portholes=2, hatch_yaw=None)
    for name, (nv, nf) in starts.items():
        mesh = site.meshes["HAB_" + name]
        del mesh.v[nv:]
        del mesh.f[nf:]
        del mesh.smooth[nf:]
    sand = site.mesh("Modules_Sand", "Sand")
    ribs = site.mesh("ModulesRibs_Charcoal", "Charcoal")
    stripe = site.mesh("ModulesStripe_Orange", "Orange")
    sage = site.mesh("ModulesRoof_Sage", "Sage")
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    cyan = site.mesh("Lights_Cyan", "Cyan")
    bolts = site.mesh("Fasteners_Metal", "PanelFasteners")
    # A low octagonal base, with a central collision floor covering all routes.
    f.prism_z(ribs, OUTLINE, .05, .65)
    f.prism_z(sage, [(x * .98, y * .98) for x, y in OUTLINE], .65, .8)
    site.collider(label + "Floor", f.p(0, 0, .4), (17, 17, .8))
    for i, (a, b) in enumerate(zip(OUTLINE, OUTLINE[1:] + OUTLINE[:1])):
        a, b = Vector((*a, 0)), Vector((*b, 0))
        mid, length = (a + b) / 2, (b - a).length
        yaw = math.degrees(math.atan2(b.y - a.y, b.x - a.x))
        wall = f.child(mid, yaw=yaw)
        if i in openings:
            # Whole octagon face is an open mouth (>=9.8 studs wide).
            lintel = 11.2 if label == "Living" and i == 4 else 9.7
            wall.box(sand, (0, 0, (lintel + 11.6) / 2), (length, .65, 11.6 - lintel), .08)
            wall.box(ribs, (0, -.12, lintel), (length + .2, .9, .45), .08)
            wall.box(cyan, (0, -.59, lintel), (3.4, .06, .16), 0)
            for side in (-1, 1):
                wall.box(yellow, (side * (length / 2 - .25), -.5, 4.9), (.28, .3, 7.8), .04)
            # Roof collider begins above every 7-stud-clear opening.
        else:
            wall.box(sand, (0, 0, 6.1), (length + .16, .65, 10.6), .14, 2)
            wall.box(sage, (0, -.36, 2.4), (length - .7, .16, 2.6), .07)
            wall.box(stripe, (0, -.46, 4.25), (length - .5, .035, .45), 0)
            for x in (-length * .25, length * .25):
                wall.box(ribs, (x, -.45, 6.7), (.08, .08, 3.4), 0)
            pk.bolt_row(bolts, wall, (-length * .38, -.4, 9.9), (length * .38, -.4, 9.9), 2, (0, -1, 0), .09)
            furnished = (label, i) in (("Living", 6), ("Lab", 6), ("Stores", 2))
            site.collider(label + f"Wall{i}", wall.p(0, 1.65 if furnished else 0, 6.1),
                          (length, 4.0 if furnished else .75, 10.6), wall.yaw)
        # Corner ribs and continuous upper ring, never across interior volume.
        wall.box(ribs, (length / 2, 0, 6.0), (.5, .85, 10.8), .07)
        wall.box(ribs, (0, 0, 11.4), (length + .2, .9, .65), .09)
    f.loft(sand, [[(x, y, z) for x, y in [(u * scale, v * scale) for u, v in OUTLINE]]
                 for z, scale in ((11.5, 1.0), (12.1, .92), (12.4, .55))])
    site.collider(label + "Roof", f.p(0, 0, 11.95), (23.5, 23.5, .9))
    # Roof access panels, a serial dash and chamfered service covers.
    for x in (-6, 6):
        f.box(sage, (x, -2, 12.45), (3.3, 3.4, .35), .12)
        for y in (-2.8, -2, -1.2):
            f.box(ribs, (x, y, 12.64), (2.4, .16, .04), 0)
    return f


def ramp(site, name, start, end, width):
    a, b = Vector(start), Vector(end)
    diff = b - a
    yaw = math.degrees(math.atan2(-diff.x, diff.y))
    pitch = math.degrees(math.atan2(diff.z, math.hypot(diff.x, diff.y)))
    f = F((a + b) / 2, yaw=yaw).tilted((1, 0, 0), pitch)
    mesh = site.mesh("DeckFrame_Charcoal", "Charcoal")
    f.box(mesh, (0, 0, -.12), (width, diff.length, .24), .03)
    for x in (-width / 2 + .16, width / 2 - .16):
        f.box(site.mesh("Hardware_Yellow", "Yellow"), (x, 0, .015), (.16, diff.length, .03), 0)
    site.collider(name, f.p(0, 0, -.12), (width, diff.length, .24), yaw, pitch=pitch)


def passage(site, name, a, b):
    a, b = Vector(a), Vector(b)
    delta = b - a
    yaw = math.degrees(math.atan2(-delta.x, delta.y))
    f = F((a + b) / 2, yaw=yaw)
    length = delta.length + .4
    deck(site, name + "Floor", f, (8.4, length), .8)
    shell = site.mesh("ModulesRibs_Charcoal", "Charcoal")
    for x in (-4.45, 4.45):
        f.box(shell, (x, 0, 5.2), (.55, length, 8.8), .1)
        site.collider(name + ("L" if x < 0 else "R"), f.p(x, 0, 5.2), (.6, length, 8.8), yaw)
    f.box(shell, (0, 0, 9.7), (9.4, length, .55), .1)
    for y in (-length * .4, 0, length * .4):
        for x in (-4.7, 4.7):
            f.box(site.mesh("Hardware_Yellow", "Yellow"), (x, y, 5.5), (.14, .25, 7.5), .025)
        f.box(site.mesh("Modules_Sand", "Sand"), (0, y, 10.02), (8.8, .55, .25), .04)


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, POI_ID + "_V3")
    for entry in base["sockets"]["LootSpawns"]:
        x, z, y = entry["pos"]
        site.socket("LootSpawns", entry["name"], (-x, y, z), entry["yawDeg"])
    living = open_hab(site, "Living", (-20, -12, 0), {0, 3, 4})
    lab = open_hab(site, "Lab", (0, 8, 0), {0, 1, 7})
    stores = open_hab(site, "Stores", (20, -12, 0), {0, 4, 5})
    # Raised platforms stop before enemy sockets. Loot_01 has an open +Y
    # hatch and exterior landing so its full 4-stud front approach is clear.
    deck(site, "LivingLootPlatform", F((-20, -3.75, 0)), (9, 11.5), 3.95)
    ramp(site, "LivingInternalRamp", (-20, -15, .8), (-20, -9.5, 3.95), 5.6)
    ramp(site, "LivingCourtRamp", (-20, 2, 3.95), (-20, 8.5, .1), 6)
    deck(site, "LabLootPlatform", F((3, 12, 0)), (12, 8), 3.35)
    ramp(site, "LabInternalRamp", (3, 4, .8), (3, 8, 3.35), 5.6)
    ramp(site, "LabCourtRamp", (0, -6, .1), (0, -.5, .8), 8)
    # Store landing at Loot_03; enemy is safely farther forward.
    deck(site, "StoresLootPlatform", F((20, -4.5, 0)), (9, 9), 1.0)
    passage(site, "LivingLabPassage", (-11.5, -3.5, 0), (-8.5, -.5, 0))
    passage(site, "StoresLabPassage", (11.5, -3.5, 0), (8.5, -.5, 0))
    for x in (-20, 20):
        ramp(site, f"EntranceRamp{x}", (x, -30, .3), (x, -20.5, .8), 8.0)
    # Stowed door panels sit alongside the court, not across openings.
    for x, yaw in ((-27, 18), (27, -18)):
        f = F((x, 1, .2), yaw=yaw).tilted((1, 0, 0), 78)
        f.box(site.mesh("ModulesRoof_Sage", "Sage"), (0, 0, 2.7), (3.8, .35, 5.4), .16)
    # Berms hug the outboard wall, with fore and court openings clear.
    basalt = site.mesh("Berms_Basalt", "Basalt")
    for i, (x, y, w, d, h, yaw) in enumerate([
        (-33, -17, 7, 10, 3.8, -10), (-32, -7, 6, 7, 4.8, 12),
        (-28, -25, 6, 5, 2.1, 25), (33, -17, 7, 10, 3.6, 10),
        (33, -6, 6, 7, 4.5, -10), (28, -25, 6, 5, 2.4, -20),
        (-9, 21, 8, 6, 4.2, 20), (0, 22, 10, 6, 3.0, 0), (10, 20, 6, 8, 4, -25)]):
        pk.basalt_slab(site, basalt, F((x, y, -.15), yaw=yaw), size=(w, d, h), seed=i)
    pk.solar_panel(site, "Solar", F((-23, 15, 0), yaw=-12), size=(15, 8), post_height=4.5)
    pk.solar_panel(site, "Solar", F((24, 15, 0), yaw=16), size=(15, 8), post_height=3.2, tilt=12, broken=.42)
    pk.lattice_mast(site, "Mast", F((15, 26, 0), yaw=-12), height=23, base=2.4, top=.8, segments=5, lean=5)
    f = F((15, 26, 0), yaw=-12).tilted((1, 0, 0), 5)
    f.box(site.mesh("Hardware_Yellow", "Yellow"), (0, 0, 20), (4.2, .35, .3), .04)
    for x in (-1.7, 0, 1.7):
        f.cylinder(site.mesh("Modules_Sand", "Sand"), (x, 0, 21.6), .12, 3.2, sides=8)
    pk.crate(site, "Crates", F((-6, -17, 0), yaw=12), bolts=False)
    pk.crate(site, "Crates", F((6, -15, 0), yaw=-18), size=(2.8, 2.2, 2), bolts=False)
    site.collider("CourtCrateA", (-6, -17, 1.1), (3.4, 2.6, 2.2), 12)
    site.collider("CourtCrateB", (6, -15, 1), (3, 2.4, 2), -18)
    pk.cabinet(site, "Utilities", F((0, -23, 0)), size=(3.6, 2.3, 5))
    site.collider("CourtCabinet", (0, -23, 2.75), (3.9, 2.6, 5.5))
    # Wall-side furnishings remain out of the circulation and socket zones.
    trim = site.mesh("ModulesRibs_Charcoal", "Charcoal")
    sage = site.mesh("ModulesRoof_Sage", "Sage")
    living.box(trim, (-9.6, 1, 1.6), (2.6, 6, 1.6), .12)
    living.box(sage, (-9.6, 1, 2.5), (2.5, 5.8, .3), .1)
    lab.box(trim, (-9.8, 1, 2), (2.4, 5.5, 2.4), .1)
    lab.box(sage, (-9.8, 1, 3.3), (2.6, 5.8, .2), .06)
    for z in (1.4, 3.4, 5.4):
        stores.box(trim, (9.6, 0, z), (2.6, 6, .3), .04)
        for y in (-2, 0, 2):
            stores.box(site.mesh("Crates_Sand", "Sand"), (9.6, y, z + .6), (1.8, 1.5, 1.0), .07)
    return base


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="HAB", stem=POI_ID, poi_id=POI_ID,
           variant_id="V3", footprint=FOOTPRINT, title="Buried research habitat (V4)",
           notes="Three open octagonal pressure modules, two charcoal passages, split-level floors, regolith berms, intact and broken solar wings, comms mast and court supplies. All baseline sockets are retained. Layout source: assets/models/late-game-expedition-2026-09-30/buried-research-habitat/colliders.json; fixed sockets: assets/models/poi-v4/socket-baseline-2026-10-21.json. The original Loot_01 is the cache location.",
           active_name="HAB_Modules_Sand", render_extent=69)
    with (HERE / "README.md").open("a", encoding="utf8") as handle:
        handle.write("\n## Differences from the concept\n" + DIFFERENCES)

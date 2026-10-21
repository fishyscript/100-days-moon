"""Broken ridge relay V4: tilted open lattice dish and service compound.

Old collider layout in late-game-expedition-2026-09-30/broken-ridge-relay/
markers-and-collision.json: pedestal (5,20,3.5), size15x15x7;
shelter (0,-10), floor2.1; main(0,-30.5), landing(0,-20.95),
west approach(-34,-22.5), service(-33,-4), connector(-24,-15), rear(-16.5,7).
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
POI_ID = "BrokenRidgeRelay"
FOOTPRINT = (80, 82)
DIFFERENCES = """
- Flat sand and sage panels, broad chamfers and selected bolts replace photoreal surface wear. Dish damage is expressed by missing panel sectors and exposed lattice.
- The original 15 x 15 x 7 pedestal, shelter and six named route locations are preserved. Walkway edges extend slightly to close the old one-stud junction gaps and support the original west exit socket.
- A rear service hatch and cache landing provide the required four-stud approach in front of the unchanged Loot_01 position/yaw. The shelter floor stays at 2.1; the small cache landing is at 2.3.
- One fallen mast and one broken solar wing replace the concept's larger peripheral equipment spread. The dish uses four structural rings and sixteen ribs to stay inside the mesh budget.
- All baseline socket positions and yaws, including the three loot sockets, are retained. Only Loot_01 is designated for the supply cache.
- Dish skin, railings, cables and small rock dressing are non-colliding details; the pedestal, gimbal, shelter, decks, cabinets, fallen mast and solar panel have collision boxes.
- Studio traversal and mobile acceptance remain unverified; this delivery is Blender/export validation only.
"""


def deck(site, name, center, size, yaw=0, pitch=0):
    """Centre is the walkable surface centre; pitch is shared by art and box."""
    f = F(center, yaw=yaw).tilted((1, 0, 0), pitch)
    pk.grate_deck(site, "Deck", f.child((0, 0, -.35)), size, height=.25, plate="Steel")
    slots = site.mesh("DeckSlots_Recess", "Recess")
    count = max(3, round(size[1] / .9))
    for i in range(count):
        y = -size[1] / 2 + .5 + i * (size[1] - 1) / (count - 1)
        f.box(slots, (0, y, .008), (size[0] - 1.1, .09, .016), 0)
    site.collider(name, f.p(0, 0, -.175), (*size, .35), yaw, pitch=pitch)
    if not pitch and name not in ("CacheLanding", "DoorLanding"):
        supports = site.mesh("DeckFrame_Charcoal", "Charcoal")
        for x in (-size[0] / 2 + .65, size[0] / 2 - .65):
            for y in (-size[1] / 2 + .65, size[1] / 2 - .65):
                height = center[2] - .35
                f.box(supports, (x, y, -.35 - height / 2), (.55, .55, height), 0)
    return f


def railing(site, f, start, end, spacing=5):
    """Cylinder rails avoid the hose helper's degenerate world-Y tangent."""
    a, b = Vector(start), Vector(end)
    delta = b - a
    count = max(2, round(delta.length / spacing) + 1)
    posts = site.mesh("RailsPosts_Yellow", "Yellow")
    rails = site.mesh("RailsRails_Charcoal", "Charcoal")
    for i in range(count):
        p = a.lerp(b, i / (count - 1))
        f.box(posts, p + Vector((0, 0, 1.2)), (.18, .18, 2.4), .02)
    for z in (1.32, 2.4):
        f.cylinder(rails, (a + b) / 2 + Vector((0, 0, z)), .07, delta.length,
                   axis=delta, sides=6)


def shelter(site):
    f = F((0, -10, 0))
    sand = site.mesh("Shelter_Sand", "Sand")
    sage = site.mesh("Shelter_Sage", "Sage")
    trim = site.mesh("Shelter_Charcoal", "Charcoal")
    orange = site.mesh("Shelter_Orange", "Orange")
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    cyan = site.mesh("Lights_Cyan", "Cyan")
    bolts = site.mesh("Fasteners_Metal", "PanelFasteners")
    pk.plinth(site, "ShelterBase", f, (26, 18), height=1.8, feet_size=2)
    f.box(sage, (0, 0, 1.95), (25, 17, .3), .06)
    site.collider("ShelterFloor", f.p(0, 0, 1.05), (25, 17, 2.1))
    for x in (-12.5, 12.5):
        f.box(sage, (x, 0, 7.2), (.65, 17, 10.2), .13, 2)
        f.box(orange, (x + math.copysign(.34, x), 0, 4.7), (.025, 16.4, .45), 0)
        for y in (-7.8, 0, 7.8):
            f.box(trim, (x, y, 7.1), (.85, .5, 10.4), .06)
            f.box(yellow, (x, y, 2.8), (1.1, .8, 1), .08)
        site.collider("ShelterSide" + str(x), f.p(x, 0, 7.2), (.8, 17, 10.2))
    # Open front and rear. Rear access keeps Loot_01's +Y front clear.
    for y in (-8.5, 8.5):
        for x in (-8.5, 8.5):
            f.box(sand, (x, y, 7.2), (7.8, .65, 10.2), .14, 2)
            f.box(orange, (x, y + math.copysign(.34, y), 4.7), (7.2, .025, .45), 0)
            pk.bolt_row(bolts, f, (x - 2.8, y - .36, 10.9), (x + 2.8, y - .36, 10.9), 2, (0, -1, 0), .1)
            site.collider(f"ShelterCheek{x}_{y}", f.p(x, y, 7.2), (7.8, .8, 10.2))
        f.box(trim, (0, y, 11.6), (9.3, .95, 1.4), .12)
        f.box(cyan, (0, y + math.copysign(.49, y), 11.5), (5.2, .04, .18), 0)
        site.collider("ShelterLintel" + str(y), f.p(0, y, 11.6), (9.3, .95, 1.4))
        for x in (-4.5, 4.5):
            f.box(yellow, (x, y, 6.4), (.28, .8, 8.7), .05)
    f.box(trim, (0, 0, 12.5), (26.2, 18.8, .55), .15)
    f.box(sand, (0, 0, 12.85), (25.8, 18.4, .45), .18, 2)
    site.collider("ShelterRoof", f.p(0, 0, 12.7), (26.2, 18.8, .9))
    for x in (-7, 7):
        f.box(sage, (x, 0, 13.2), (5.5, 7.5, .3), .12)
        for y in (-2, -1, 0, 1, 2):
            f.box(trim, (x, y, 13.37), (4, .18, .05), 0)
    pk.console(site, "Console", F((-8, -5, 2.1)))
    site.collider("Console", (-8, -5, 3.9), (2.9, 2.5, 3.6))
    # Wall-side relay indicators, kept off the cache landing.
    for z in (5.3, 6.3, 7.3):
        f.box(trim, (10.8, 3.6, z), (.6, 4.2, .6), .05)
        f.box(cyan, (10.47, 3.6, z), (.04, 2.8, .12), 0)
    deck(site, "CacheLanding", (0, -3, 2.3), (8.8, 10))
    deck(site, "RearDoorLanding", (0, 4.6, 2.4), (9, 5.2))


def dish(site):
    sand = site.mesh("Dish_Sand", "Sand")
    steel = site.mesh("Dish_Steel", "Steel")
    frame = site.mesh("Dish_Charcoal", "Charcoal")
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    orange = site.mesh("Shelter_Orange", "Orange")
    bolts = site.mesh("Fasteners_Metal", "PanelFasteners")
    base = F((5, 20, 0))
    pk.plinth(site, "DishBase", base, (15, 15), height=7, chamfer=2, feet_size=2.2)
    site.collider("Pedestal", (5, 20, 3.5), (15, 15, 7))
    for yaw in (0, 90, 180, 270):
        panel = base.child(yaw=yaw)
        panel.box(sand, (0, -7.52, 3.6), (7.5, .2, 4.6), .1)
        panel.box(orange, (0, -7.64, 4.7), (6.7, .03, .4), 0)
        for x in (-4.3, 4.3):
            panel.box(yellow, (x, -7.55, 3.4), (.6, .4, 5.1), .05)
        pk.bolt_row(bolts, panel, (-2.8, -7.68, 1.7), (2.8, -7.68, 1.7), 2, (0, -1, 0), .12)
    for x in (-5.4, 5.4):
        for y in (-4.5, 4.5):
            a, b = Vector((x, y, 7)), Vector((x * .5, y * .6, 24))
            base.hose(frame, [a, b], .65, 8)
            base.hose(steel, [(x, y, 9), (-x * .5, y * .6, 22)], .23, 6)
            base.box(yellow, (x, y, 7.5), (1.8, 1.8, 1.3), .14)
    site.collider("GimbalSupport", (5, 20, 15.5), (10.8, 9, 17))
    base.cylinder(frame, (0, 0, 23.7), 4.1, 1.5, sides=24, bevel=.15)
    base.cylinder(yellow, (0, 0, 24.5), 4.2, .35, sides=24, bevel=.05)
    base.cylinder(steel, (0, 0, 26), .9, 11.2, axis=(1, 0, 0), sides=16, bevel=.1)
    for x in (-5.5, 5.5):
        base.cylinder(frame, (x, 0, 26), 2.8, 1.3, axis=(1, 0, 0), sides=20, bevel=.15)
        base.cylinder(yellow, (x + math.copysign(.7, x), 0, 26), 1.5, .15, axis=(1, 0, 0), sides=12, bevel=.03)
    base.hose(frame, [(0, 0, 26), (0, -4, 29)], 1.2, 8)
    f = F((5, 16, 29)).tilted((1, 0, 0), 65)
    def point(r, a, offset=0):
        return (r * math.cos(a), r * math.sin(a), .0105 * r * r + offset)
    # Ring hoses plus radial ribs create actual openings behind missing panels.
    for r in (6, 12, 18, 23):
        f.hose(frame, [point(r, i * math.tau / 32, -.35) for i in range(33)], .23 if r == 23 else .15, 6)
    missing = {2, 3, 4, 9, 12}
    for i in range(16):
        a = i * math.tau / 16
        f.hose(steel, [point(r, a, -.55) for r in (2, 6, 12, 18, 23)], .16, 6)
        f.hose(frame, [point(12, a, -1.0), point(18, a + math.tau / 16, -.55)], .1, 5)
        if i in missing:
            continue
        a0, a1 = a + .018, a + math.tau / 16 - .018
        for r0, r1 in ((2.8, 11.8), (12.2, 17.8), (18.2, 22.7)):
            # Closed four-sided panel wedges; seams and missing sectors visible.
            ring = [point(r0, a0), point(r1, a0), point(r1, a1), point(r0, a1)]
            f.loft(sand, [ring, [(x, y, z + .18) for x, y, z in ring]])
        if i % 2 == 0:
            pk.bolt(bolts, f.p(point(20.8, (a0 + a1) / 2, .24)), f.d(0, 0, 1), .13, .08)
        # Short faded stripe segments on surviving outside panels.
        f.hose(orange, [point(21, a0, .22), point(21, a1, .22)], .18, 4)
    f.cylinder(frame, (0, 0, .4), 2.8, 1.2, sides=20, bevel=.12)
    f.cylinder(yellow, (0, 0, 1.05), 2.25, .25, sides=16, bevel=.05)
    f.cylinder(steel, (0, 0, 7.2), .55, 12.0, sides=12, bevel=.08)
    for a in (math.radians(25), math.radians(145), math.radians(265)):
        f.hose(frame, [point(17, a, .25), (0, 0, 13.2)], .17, 6)
    f.cylinder(frame, (0, 0, 13.4), 1.0, 1.5, sides=12, bevel=.15)
    f.cylinder(yellow, (0, 0, 14.2), .7, .2, sides=12, bevel=.03)


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, POI_ID + "_V3")
    for entry in base["sockets"]["LootSpawns"]:
        x, z, y = entry["pos"]
        site.socket("LootSpawns", entry["name"], (-x, y, z), entry["yawDeg"])
    shelter(site)
    dish(site)
    main = deck(site, "MainApproach", (0, -30.5, 1.25), (9, 15.14), pitch=7.67)
    deck(site, "DoorLanding", (0, -20.75, 2.26), (9, 4.5))
    west = deck(site, "WestApproach", (-34, -22.5, 1.32), (8, 15.28), yaw=-7.595, pitch=7.9)
    deck(site, "WestServiceWalk", (-33, -4, 2.4), (8, 22))
    deck(site, "WestExitLanding", (-33, 9, 2.4), (8, 4))
    deck(site, "WestConnector", (-22, -15, 2.4), (8, 14), yaw=-90)
    deck(site, "RearServiceLink", (-16.75, 7, 2.4), (7, 24.5), yaw=-90)
    for f, width, length in ((main, 9, 15.14), (west, 8, 15.28)):
        for x in (-width / 2 + .15, width / 2 - .15):
            railing(site, f, (x, -length / 2 + .25, 0), (x, length / 2 - .25, 0))
    for a, b in (((-36.8, -14, 2.4), (-36.8, 10.5, 2.4)),
                 ((-36.8, 10.5, 2.4), (-3, 10.5, 2.4)),
                 ((-28.9, -10, 2.4), (-28.9, 2.5, 2.4))):
        railing(site, F(), a, b)
    pk.cabinet(site, "Utilities", F((-16, 0, .8)), size=(4, 3, 6))
    pk.cabinet(site, "Utilities", F((21, 9, .8)), size=(4.8, 3, 6.8))
    F().box(site.mesh("UtilitiesBase_Charcoal", "Charcoal"), (-16, 0, .4), (4.3, 3.3, .8), .12)
    F().box(site.mesh("UtilitiesBase_Charcoal", "Charcoal"), (21, 9, .4), (5.1, 3.3, .8), .12)
    site.collider("RelayCabinet", (-16, 0, 3.75), (4.3, 3.3, 7.5))
    site.collider("PowerConverter", (21, 9, 4.15), (5.1, 3.3, 8.3))
    pk.solar_panel(site, "Solar", F((26, -23, 0), yaw=-14), size=(15, 9), tilt=22, post_height=3.7, broken=.4)
    site.collider("BrokenSolar", (26, -23, 3.7), (15, 9, .35), -14, pitch=-22)
    mast = F((31, 23, 1.25), yaw=10)
    pk.lattice_mast(site, "FallenMast", mast, height=20, base=2, top=.7, lean=80, segments=6)
    tilted = mast.tilted((1, 0, 0), 80)
    tilted.box(site.mesh("Hardware_Yellow", "Yellow"), (0, 0, 19), (3.2, .3, .3), .04)
    # Box long local-Y axis follows the fallen shaft; its slope is -10 degrees.
    site.collider("FallenMast", tilted.p(0, 0, 10), (2, 20, 2), 190, pitch=10)
    pk.hose(site, "Cables", F(), [(21, 7.4, 2), (26, 5, .25), (30, -6, .25), (28, -18, .3), (26, -23, 1.5)], .16)
    pk.hose(site, "Cables", F(), [(-16, 1.7, 2), (-11, 3, .3), (-5, 4, .3), (0, 12, .3), (5, 12.4, 3)], .18)
    pk.crate(site, "Crates", F((17, -5, 0), yaw=-10), bolts=False)
    site.collider("ServiceCrate", (17, -5, 1.1), (3.4, 2.6, 2.2), -10)
    rock = site.mesh("Ridge_Basalt", "Basalt")
    for i, (x, y, yaw) in enumerate(((17, 29, 15), (-8, 27, -10), (33, 28, 30), (29, -5, 25))):
        pk.basalt_slab(site, rock, F((x, y, -.1), yaw=yaw), size=(5, 4, 2.6), seed=i)
    return base


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="RLY", stem=POI_ID, poi_id=POI_ID,
           variant_id="V3", footprint=FOOTPRINT, title="Broken ridge relay (V4)",
           notes="Large tilted lattice dish with missing sand panels on a charcoal gimbal and 15 x 15 x 7 plinth; open control shelter, console, two cabinets, fallen mast, six baseline service routes and a broken solar array. Layout source: assets/models/late-game-expedition-2026-09-30/broken-ridge-relay/markers-and-collision.json. Socket source: assets/models/poi-v4/socket-baseline-2026-10-21.json. All positions/yaws retained; Loot_01 is the supply cache.",
           active_name="RLY_Dish_Sand", render_extent=76, render_target=(0, -2, 20))
    with (HERE / "README.md").open("a", encoding="utf8") as handle:
        handle.write("\n## Differences from the concept\n" + DIFFERENCES)

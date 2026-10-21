"""Broken mass driver V4: five coil arches, rail sled and service trench.

Layout source: late-game-expedition-2026-09-30/broken-mass-driver/
collision-proxies.json. Coils at X=-34,-16,2,20,38; service deck Y=-17;
trench walls Y=-10.3,-14.4; loading(-48,5), tower(-48,22), ramps X=+/-52.
All coordinates below are Blender studs (front -Y, up Z).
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
POI_ID = "BrokenMassDriver"
FOOTPRINT = (120, 60)
COILS = (-34, -16, 2, 20, 38)
DIFFERENCES = """
- Flat camp-machine colours, broad chamfers, orange bands and selected bolts replace the concept's surface wear and fine damage. Five arches retain the original X positions; the last leans nine degrees and has a fractured crown.
- All baseline socket positions and yaws, including three loot sockets, are retained. Loot_01 remains the cache location on a 1.5-stud inspection landing with a clear +Y approach.
- The sled is parked in the next bay at X=-25 rather than over the cache approach. Rail tops are lowered to 1.3 studs so the inspection landing crosses them without a raised obstruction. The two rails remain continuous beneath that landing.
- Service deck, inner/outer trench walls, loading slab and both entrance ramps follow the old collider layout. Two end bridges and a cache bridge connect the deck across the service trench.
- Power cabinets move rearward to Y=24.5 to preserve clearance around Loot_03. The leaning tower uses a sealed cabin with an exterior service panel and stairs, rather than a fully furnished interior.
- Coil feet and uprights share conservative collision boxes. The fractured overhead crown, thin railings/cables, ground-level trench liner and scattered rocks are non-colliding dressing. Stairs use one pitched collision ramp plus a flat landing; both entrance ramps also use pitch.
- Studio traversal and mobile acceptance remain unverified; this delivery is Blender/export validation only.
"""


def beam(mesh, f, a, b, width, depth, bevel=.06):
    a, b = Vector(a), Vector(b)
    delta = b - a
    part = f.child((a + b) / 2, rotation=delta.to_track_quat("Z", "Y").to_matrix())
    part.box(mesh, (0, 0, 0), (width, depth, delta.length), bevel)


def deck(site, name, center, size, yaw=0):
    f = F(center, yaw=yaw)
    pk.grate_deck(site, "Deck", f.child((0, 0, -.35)), size, height=.25, plate="Steel")
    slots = site.mesh("DeckSlots_Recess", "Recess")
    count = max(3, round(size[1] / 1.2))
    for i in range(count):
        y = -size[1] / 2 + .5 + i * (size[1] - 1) / (count - 1)
        f.box(slots, (0, y, .006), (size[0] - 1, .085, .012), 0)
    site.collider(name, f.p(0, 0, -.175), (*size, .35), yaw)
    return f


def ramp(site, name, start, end, width, visible=True):
    a, b = Vector(start), Vector(end)
    delta = b - a
    yaw = math.degrees(math.atan2(-delta.x, delta.y))
    pitch = math.degrees(math.atan2(delta.z, math.hypot(delta.x, delta.y)))
    f = F((a + b) / 2, yaw=yaw).tilted((1, 0, 0), pitch)
    if visible:
        f.box(site.mesh("DeckFrame_Charcoal", "Charcoal"), (0, 0, -.14), (width, delta.length, .28), .04)
        for x in (-width / 2 + .15, width / 2 - .15):
            f.box(site.mesh("Hardware_Yellow", "Yellow"), (x, 0, .02), (.16, delta.length, .04), 0)
        for i in range(1, int(delta.length / .7)):
            f.box(site.mesh("DeckPlate_Steel", "Steel"), (0, -delta.length / 2 + i * .7, .02), (width - .5, .12, .04), 0)
    site.collider(name, f.p(0, 0, -.14), (width, delta.length, .28), yaw, pitch=pitch)
    return f


def railing(site, start, end, spacing=8):
    a, b = Vector(start), Vector(end)
    delta = b - a
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    trim = site.mesh("DeckFrame_Charcoal", "Charcoal")
    count = max(2, round(delta.length / spacing) + 1)
    for i in range(count):
        p = a.lerp(b, i / (count - 1))
        F().box(yellow, p + Vector((0, 0, 1.1)), (.22, .22, 2.2), 0)
    for z in (1.1, 2.2):
        F().cylinder(trim, (a + b) / 2 + Vector((0, 0, z)), .08, delta.length, axis=delta, sides=6)


def coil(site, x, damaged=False, hero=False):
    f = F((x, 0, 0)).tilted((0, 1, 0), -9 if damaged else 0)
    sand = site.mesh("Coils_Sand", "Sand")
    trim = site.mesh("Coils_Charcoal", "Charcoal")
    sage = site.mesh("Coils_Sage", "Sage")
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    orange = site.mesh("Stripe_Orange", "Orange")
    bolts = site.mesh("Fasteners_Metal", "PanelFasteners")
    for sy in (-1, 1):
        y = sy * 8.1
        f.box(trim, (0, y, .45), (5.2, 5.1, .9), .18)
        outline = pk.rect(4.8, 4.5, .5)
        f.loft(sand, [[(u * scale, y + v * scale, z) for u, v in outline]
                      for z, scale in ((.8, 1), (1.3, 1), (4.6, .6))])
        f.box(sage, (0, sy * 9.6, 2.5), (2.8, .22, 2.1), .08)
        f.box(sand, (0, sy * 7.5, 9.2), (2.45, 2.2, 10), .16)
        beam(sand, f, (0, sy * 7.5, 13.7), (0, sy * 4.6, 17.5), 2.45, 2.2, .12)
        for side in (-1, 1):
            f.box(trim, (side * 1.3, sy * 7.5, 9.1), (.25, 1.45, 9.6), .06)
            beam(trim, f, (side * 1.3, sy * 7.5, 13.5), (side * 1.3, sy * 4.5, 17.3), .3, 1.4)
            f.box(yellow, (side * 1.5, sy * 7.5, 5.1), (.25, 1.9, .7), .05)
        f.box(orange, (0, sy * 8.63, 9.3), (1.85, .03, .55), 0)
        if hero:
            for side in (-1, 1):
                pk.bolt(bolts, f.p(side * 1.65, y, 1.35), f.d(0, 0, 1), .17, .12)
                pk.bolt(bolts, f.p(side * 1.5, sy * 7.5, 13), f.d(side, 0, 0), .12, .09)
        cx = x - 1.2 if damaged else x
        site.collider(f"Coil{x}Leg{sy}", (cx, y, 8.8), (6.6 if damaged else 5.2, 5.1, 17.6))
    if damaged:
        for sy in (-1, 1):
            c = f.child((0, sy * 2.65, 17.5)).tilted((1, 0, 0), sy * 6)
            c.box(sand, (0, 0, 0), (2.45, 3.9, 2.2), .14)
            for side in (-1, 1):
                c.box(trim, (side * 1.3, 0, 0), (.25, 3.8, 1.4), .06)
        # Exposed coupling rods bridge part of the fracture without closing it.
        for z in (17, 17.8):
            f.cylinder(site.mesh("Track_Steel", "Steel"), (0, 0, z), .11, 1.4, axis=(0, 1, 0), sides=8)
    else:
        f.box(sand, (0, 0, 17.5), (2.45, 9.2, 2.2), .16)
        for side in (-1, 1):
            f.box(trim, (side * 1.3, 0, 17.5), (.25, 9, 1.4), .06)
        site.collider(f"Coil{x}Crown", (x, 0, 17), (2.8, 13.4, 3.4))
    f.box(site.mesh("Lights_Cyan", "Cyan"), (1.45, -1.8, 17.5), (.05, 1.5, .18), 0)


def track_and_sled(site):
    trim = site.mesh("Track_Charcoal", "Charcoal")
    steel = site.mesh("Track_Steel", "Steel")
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    f = F()
    for x in range(-44, 45, 4):
        f.box(trim, (x, 0, .15), (1.25, 10.3, .3), .05)
        for y in (-4.1, 4.1):
            f.box(site.mesh("Coils_Sand", "Sand"), (x, y, .4), (1.1, 1.4, .3), 0)
            f.box(yellow, (x, y, .58), (.65, 1.2, .1), 0)
    for y in (-4.1, 4.1):
        f.box(trim, (0, y, .65), (90, .85, .8), .07)
        f.box(steel, (0, y, 1.175), (90, 1.1, .25), .035)
        site.collider("Rail" + str(y), (0, y, .65), (90, 1.1, 1.3))
    # Parked one bay left of the cache's fixed +Y interaction approach.
    sled = F((-25, 0, 0))
    body = site.mesh("Sled_Sand", "Sand")
    chassis = site.mesh("Sled_Charcoal", "Charcoal")
    sage = site.mesh("Sled_Sage", "Sage")
    sled.box(chassis, (0, 0, 1.85), (10.5, 8.8, .65), .16, 2)
    for x in (-3.7, 3.7):
        for y in (-4.1, 4.1):
            sled.box(chassis, (x, y, 1.55), (1.8, 1.25, .5), .07)
            sled.box(yellow, (x, y, 1.87), (.75, 1.4, .18), .04)
    sled.box(body, (0, 0, 4.2), (9.2, 6.2, 4.0), .35, 2)
    for x in (-4.65, 4.65):
        sled.box(sage, (x, 0, 4.2), (.24, 5.8, 3.6), .12)
        for y in (-2.65, 2.65):
            sled.box(site.mesh("Stripe_Orange", "Orange"), (x, y, 4.1), (.35, .45, 3.5), .06)
    for x in (-2.8, 2.8):
        sled.box(chassis, (x, 0, 6.22), (.35, 6.1, .25), .05)
        for y in (-3.15, 3.15):
            sled.box(chassis, (x, y, 4.2), (.35, .18, 3.8), .04)
            sled.box(yellow, (x, y, 4), (.75, .25, .8), .05)
    sled.box(sage, (0, 0, 6.35), (3.3, 3, .25), .12)
    sled.box(site.mesh("Lights_Cyan", "Cyan"), (4.8, 0, 4.7), (.04, 2.1, .17), 0)
    site.collider("CargoSled", (-25, 0, 3.75), (10.5, 8.8, 5))


def loading_and_tower(site):
    sand = site.mesh("Loading_Sand", "Sand")
    trim = site.mesh("Loading_Charcoal", "Charcoal")
    sage = site.mesh("Coils_Sage", "Sage")
    yellow = site.mesh("Hardware_Yellow", "Yellow")
    orange = site.mesh("Stripe_Orange", "Orange")
    f = F()
    f.box(trim, (-48, 5, .275), (15, 20, .55), .15)
    site.collider("LoadingSlab", (-48, 5, .275), (15, 20, .55))
    for x in (-54, -42):
        for y in (1, 13):
            f.box(trim, (x, y, 5.9), (.65, .65, 10.7), .07)
            f.box(yellow, (x, y, 1.2), (1, 1, 1.3), .1)
            site.collider(f"CanopyPillar{x}_{y}", (x, y, 5.9), (.75, .75, 10.7))
    f.box(trim, (-48, 7, 11.35), (15.5, 15.5, .55), .14)
    f.box(sand, (-48, 7, 11.7), (15.3, 15.3, .3), .12)
    for x in (-53, -48, -43):
        for y in (2, 7, 12):
            f.box(sage, (x, y, 11.9), (4.8, 4.8, .13), .045)
    for x in (-55.55, -40.45):
        f.box(yellow, (x, 7, 11.78), (.18, 14.8, .15), .025)
    f.box(orange, (-48, -.78, 11.35), (13.5, .035, .3), 0)
    site.collider("CanopyRoof", (-48, 7, 11.6), (15.5, 15.5, .9))
    # Tower base supports the stair landing; the leaning sealed cabin sits back
    # far enough to leave the exterior service panel accessible from the steps.
    tower = F((-48, 23, 0)).tilted((1, 0, 0), -7)
    f.prism_z(trim, [(x - 48, y + 23) for x, y in pk.rect(8.5, 8.5, 1.1)], 0, 2.9)
    site.collider("TowerBase", (-48, 23, 1.45), (8.5, 8.5, 2.9))
    tower.prism_z(sand, pk.rect(8, 7, 1.1), 3.1, 12)
    tower.prism_z(trim, pk.rect(8.6, 7.6, 1.1), 11.9, 12.5)
    tower.box(sage, (0, 0, 12.65), (6.6, 5.6, .3), .12)
    site.collider("TowerCabin", tower.p(0, 0, 7.55), (8, 7, 8.9), pitch=-7)
    windows = site.mesh("Tower_Glass", "Glass")
    for x in (-2.3, 0, 2.3):
        tower.box(trim, (x, -3.56, 9.7), (2.05, .15, 2.3), .09)
        tower.box(windows, (x, -3.66, 9.7), (1.7, .04, 1.9), 0)
    tower.box(orange, (0, -3.56, 7.8), (6.6, .035, .6), 0)
    tower.box(trim, (0, -3.6, 5.1), (2.7, .35, 2.4), .1)
    tower.box(site.mesh("Lights_Cyan", "Cyan"), (0, -3.8, 5.5), (2, .04, .8), 0)
    for x in (-2.7, 2.7):
        tower.cylinder(trim, (x, 0, 14.6), .13, 4, sides=8)
        tower.box(yellow, (x, 0, 16.2), (1.7, .22, .22), .025)
    pk.stairs(site, "Access", F((-48, 14.8, .55)), steps=7, width=4.4, rise=.4, run=.6)
    ramp(site, "TowerStairRamp", (-48, 14.8, .63), (-48, 19, 3.43), 4.4, visible=False)
    deck(site, "TowerLanding", (-48, 19.35, 3.43), (4.4, .7))
    for x in (-50.1, -45.9):
        railing(site, (x, 14.9, .63), (x, 19.6, 3.43), spacing=2)
    for x in (-34, -27):
        pk.cabinet(site, "Power", F((x, 24.5, 0)), size=(4, 4.5, 6.8))
        site.collider("PowerCabinet" + str(x), (x, 24.5, 3.6), (4.3, 4.8, 7.2))


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, POI_ID + "_V3")
    for entry in base["sockets"]["LootSpawns"]:
        x, z, y = entry["pos"]
        site.socket("LootSpawns", entry["name"], (-x, y, z), entry["yawDeg"])
    for x in COILS:
        coil(site, x, damaged=x == 38, hero=x in (-34, 20))
    track_and_sled(site)
    loading_and_tower(site)
    deck(site, "ServiceDeck", (0, -17, 1.3), (5, 92), yaw=-90)
    for x in range(-44, 45, 8):
        for y in (-19, -15):
            F().box(site.mesh("DeckFrame_Charcoal", "Charcoal"), (x, y, .475), (.6, .6, .95), 0)
    # Shallow service trench at the original inner/outer wall positions.
    F().box(site.mesh("Track_Charcoal", "Charcoal"), (0, -12.35, -.03), (91, 3.8, .06), 0)
    for y in (-10.3, -14.4):
        F().box(site.mesh("Coils_Sage", "Sage"), (0, y, .79), (91, .28, 1.58), .04)
        site.collider("TrenchWall" + str(y), (0, y, .79), (91, .28, 1.58))
        for x in range(-43, 44, 6):
            F().box(site.mesh("Track_Steel", "Steel"), (x, y, .79), (.18, .42, 1.58), 0)
    for y in (-12.9, -12.1, -11.4):
        F().cylinder(site.mesh("Track_Charcoal", "Charcoal"), (0, y, .2), .1, 89, axis=(1, 0, 0), sides=8)
    for a, b in (((-40, -19.4, 1.3), (40, -19.4, 1.3)),
                 ((-39, -14.65, 1.3), (-10, -14.65, 1.3)),
                 ((0, -14.65, 1.3), (40, -14.65, 1.3))):
        railing(site, a, b)
    for x in (-42, 44):
        deck(site, "Crossover" + str(x), (x, -12, 1.7), (4.5, 7))
        ramp(site, "CrossoverGrade" + str(x), (x, -8.5, 1.7), (x, -5.3, .08), 4.5)
        for side in (-1, 1):
            railing(site, (x + side * 2.15, -15.2, 1.7), (x + side * 2.15, -8.8, 1.7), spacing=3)
    deck(site, "CacheBridge", (-5, -13.25, 1.7), (8, 7.5))
    deck(site, "CacheInspectionLanding", (-5, -4.5, 1.5), (8, 10))
    for side in (-1, 1):
        ramp(site, "EntranceRamp" + str(side), (side * 52, -17, .03), (side * 46, -17, 1.3), 5)
    rocks = site.mesh("Rubble_Basalt", "Basalt")
    for i, (x, y, size) in enumerate(((49, 0, (5, 5, 2.2)), (51, 12, (5, 4, 2.7)),
                                      (32, 18, (5, 4, 2.1)), (-17, 24, (5, 4, 1.8)))):
        pk.basalt_slab(site, rocks, F((x, y, -.05), yaw=i * 19), size=size, seed=i)
    # One fallen sand crown fragment beside the broken terminal bay.
    shard = F((45, 13, .2), yaw=-20).tilted((1, 0, 0), 12)
    shard.box(site.mesh("Coils_Sand", "Sand"), (0, 0, .45), (2.8, 4, .9), .15)
    return base


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="MDR", stem=POI_ID, poi_id=POI_ID,
           variant_id="V3", footprint=FOOTPRINT, title="Broken mass driver (V4)",
           notes="Five coil arches with one fractured and leaning, twin steel rails on charcoal sleepers, a parked cargo sled, service trench and grate deck, loading slab with a four-pillar canopy, leaning control tower with stairs, two power cabinets, and pitched ramps at both original entrances. Layout source: assets/models/late-game-expedition-2026-09-30/broken-mass-driver/collision-proxies.json. Fixed sockets: assets/models/poi-v4/socket-baseline-2026-10-21.json. All positions and yaws are retained; Loot_01 is the cache.",
           active_name="MDR_Coils_Sand", render_extent=108, render_target=(0, 1, 7))
    with (HERE / "README.md").open("a", encoding="utf8") as handle:
        handle.write("\n## Differences from the concept\n" + DIFFERENCES)

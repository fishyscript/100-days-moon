"""AbandonedDrillSite V4; fixed V3 sockets, optional cave portal, flat family palette."""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = HERE.parent.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import build_common as bc
import poi_kit as pk
from mathutils import Vector

F = pk.Frame
POI_ID = "AbandonedDrillSite"
FOOTPRINT = (88, 68)


def beam(site, mesh, name, a, b, width, depth, collide=False, cave=False):
    """Local Y follows the beam, allowing the same yaw/pitch for art and collision."""
    a, b = Vector(a), Vector(b)
    delta = b - a
    yaw = math.degrees(math.atan2(-delta.x, delta.y))
    pitch = math.degrees(math.asin(max(-1.0, min(1.0, delta.z / delta.length))))
    frame = F((a + b) * .5, yaw).tilted((1, 0, 0), pitch)
    frame.box(mesh, (0, 0, 0), (width, delta.length, depth), min(.16, width * .15))
    if collide:
        site.collider(name, frame.origin, (width, delta.length, depth), yaw, cave=cave, pitch=pitch)
    return frame


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, POI_ID + "_V3")
    site.socket("LootSpawns", "Loot_01", (0, -17, 2), 0)
    drill = {c: site.mesh("Drill_" + c, c) for c in
             ("Sand", "Sage", "Charcoal", "Yellow", "Orange", "Steel", "PanelFasteners")}
    shelter = {c: site.mesh("Shelter_" + c, c) for c in
               ("Sand", "Sage", "Charcoal", "Orange", "Yellow", "Cyan", "Recess")}
    props = {c: site.mesh("Dressing_" + c, c) for c in
             ("Sand", "Sage", "Charcoal", "Yellow", "Orange", "Steel", "Recess", "Cyan", "Basalt")}

    # Old source shaft (4,2) at scale two and Blender offset +8 X: (16,4).
    # Source: assets/models/stage-approved-pois.luau and borealis-drill-03/collider-manifest.json.
    tower = F((16, 4, 0))
    tower.cylinder(drill["Charcoal"], (0, 0, .5), 3.6, 1, sides=16, bevel=.15)
    tower.cylinder(drill["Steel"], (0, 0, 1.1), 2.8, .35, sides=16, bevel=.06)
    tower.cylinder(drill["Charcoal"], (0, 0, 17), .8, 33, sides=16, bevel=.1)
    tower.cylinder(drill["Steel"], (0, 0, 21), .61, 31, sides=16, bevel=.08)
    site.collider("DrillDrive", tower.p(0, 0, 18), (3.4, 3.4, 36))
    site.collider("DrillBase", tower.p(0, 0, .55), (6.4, 6.4, 1.1))

    for z, radius, length in ((13, 2.6, 5), (30.5, 2.35, 7), (38, 1.9, 4)):
        tower.cylinder(drill["Sand"], (0, 0, z), radius, length, sides=16, bevel=.3, smooth=True)
        for dz in (-length * .42, length * .42):
            tower.cylinder(drill["Charcoal"], (0, 0, z + dz), radius + .17, .55, sides=16, bevel=.08)
        tower.cylinder(drill["Orange"], (0, 0, z - length * .26), radius + .035, .7, sides=16)
        for angle in (0, 90, 180, 270):
            pf = tower.child((0, 0, z), yaw=angle)
            pf.box(drill["Sage"], (0, -radius - .01, .4), (.85, .12, length * .4), .09)
            pk.bolt(drill["PanelFasteners"], pf.p(0, -radius - .1, length * .3), pf.d(0, -1, 0), .15, .1)
        site.collider("DriveHousing" + str(int(z)), tower.p(0, 0, z), (radius * 2, radius * 2, length))

    # Thick spiral flight around the exposed drill head, with no zero-radius tips.
    rings = []
    for i in range(57):
        t = i / 56
        a = t * math.tau * 3
        z = 1.4 + t * 8
        rings.append([(r * math.cos(a), r * math.sin(a), z + dz)
                      for r, dz in ((.8, -.1), (1.85, -.1), (1.85, .1), (.8, .1))])
    tower.loft(drill["Steel"], rings)

    feet, tops = [], []
    for i, angle in enumerate((-35, 85, 205)):
        a = math.radians(angle)
        foot = Vector((math.cos(a) * 11, math.sin(a) * 11, 1.1))
        top = Vector((math.cos(a) * 3.0, math.sin(a) * 3.0, 36.3))
        feet.append(foot)
        tops.append(top)
        ff = tower.child((foot.x, foot.y, 0), yaw=angle)
        ff.loft(drill["Charcoal"], [[(x, y, z) for x, y in pk.rect(w, d, .55)]
                                  for z, w, d in ((0, 5, 4.4), (1.2, 4.1, 3.4), (1.8, 3.2, 2.8))])
        ff.box(drill["Sand"], (0, 0, 1.5), (2.7, 2.7, .65), .2)
        site.collider("TowerFoot" + str(i), ff.p(0, 0, .8), (4.6, 4, 1.6), angle)
        for sx in (-1, 1):
            ff.cylinder(drill["Yellow"], (sx * 1.55, 0, 1.05), .27, .24, sides=6, bevel=.04)
        leg = beam(site, drill["Charcoal"], "TowerLeg" + str(i), tower.p(foot), tower.p(top), 1.5, 1.3, True)
        for t in (.22, .52, .81):
            leg.box(drill["Sage"], (0, (t - .5) * (top - foot).length, -.72), (1.15, 6, .22), .1)
            leg.box(drill["Orange"], (0, (t - .5) * (top - foot).length - 1.7, -.85), (1.12, .55, .05), 0)
    for t in (.32, .84):
        points = [a.lerp(b, t) for a, b in zip(feet, tops)]
        for i in range(3):
            beam(site, drill["Orange"], "Brace", tower.p(points[i]), tower.p(points[(i + 1) % 3]), .7, .9)
    tower.hose(drill["Charcoal"], [(2, 0, 35), (4, 0, 32), (4.5, 0, 20), (3.5, 0, 14)], .3, 10)
    for z in (19, 29):
        tower.cylinder(drill["Steel"], (4.3, 0, z), .39, .6, sides=10, bevel=.04)

    # Open-front shelter: an actual walk-in room, with a low threshold and consoles.
    sh = F((-15, -17, 0))
    for name, center, size, colour, bevel in (
        ("ShelterFloor", (0, 0, .3), (18, 12, .6), "Charcoal", .22),
        ("ShelterBack", (0, 5.65, 5.1), (18, .7, 9), "Sand", .18),
        ("ShelterLeft", (-8.65, 0, 5.1), (.7, 12, 9), "Sand", .18),
        ("ShelterRight", (8.65, 0, 5.1), (.7, 12, 9), "Sand", .18),
        ("ShelterRoof", (0, 0, 9.9), (18.8, 12.8, .8), "Sand", .28)):
        sh.box(shelter[colour], center, size, bevel, segments=2)
        site.collider(name, sh.p(center), size)
    sh.box(shelter["Sage"], (0, 0, .66), (16.5, 10.7, .12), .03)
    for sx in (-1, 1):
        sh.box(shelter["Charcoal"], (sx * 8.6, -5.7, 4.95), (.95, .95, 8.7), .12)
        sh.box(shelter["Orange"], (sx * 9.025, 0, 3), (.05, 10.7, .6), 0)
        sh.box(shelter["Sage"], (sx * 9.02, 0, 1.6), (.06, 10.6, 1.65), 0)
        sh.box(shelter["Recess"], (sx * 9.04, -1, 6), (.08, 4, 1.8), .12)
        sh.box(shelter["Yellow"], (sx * 7.8, -3, .76), (.2, 5, .1), 0)
    sh.box(shelter["Charcoal"], (0, -6.1, 9.45), (17.7, .5, .7), .12)
    sh.box(shelter["Cyan"], (0, -6.38, 9.4), (5, .06, .2), 0)
    for x in (-2.8, 0, 2.8):
        pk.console(site, "Shelter", sh.child((x, 3.5, .72)))
    site.collider("ConsoleBank", sh.p(0, 3.1, 2.5), (8.3, 2.2, 3.6))
    # Lip is only .6 studs; shallow pitched bridge removes the vertical step.
    ramp = sh.child((0, -7.8, .3)).tilted((1, 0, 0), 9.6)
    ramp.box(shelter["Charcoal"], (0, 0, 0), (9, 3.7, .18), .04)
    for x in (-4, 4):
        ramp.box(shelter["Yellow"], (x, 0, .1), (.25, 3.7, .06), 0)
    site.collider("ShelterRamp", ramp.origin, (9, 3.7, .18), pitch=9.6)

    gen = F((-31, -22, 0), yaw=-10)
    gen.box(props["Charcoal"], (0, 0, .4), (6.7, 5.1, .8), .25, segments=2)
    gen.box(props["Sage"], (0, 0, 2.7), (5.7, 4.3, 4.4), .35, segments=2)
    gen.box(props["Sand"], (0, 0, 5), (5.6, 4.2, .5), .2)
    gen.box(props["Orange"], (0, -2.18, 1.7), (5.1, .06, .55), 0)
    for z in (2.4, 3, 3.6, 4.2):
        gen.box(props["Recess"], (0, -2.19, z), (3.6, .08, .22), 0)
    gen.box(props["Cyan"], (2.1, -2.24, 4.4), (.45, .07, .17), 0)
    for x in (-2.5, 2.5):
        gen.box(props["Yellow"], (x, -2.22, 2.4), (.25, .3, 1.1), .05)
    site.collider("Generator", gen.p(0, 0, 2.55), (6.7, 5.1, 5.1), gen.yaw)
    F().hose(props["Charcoal"], [(-28, -21, 1.8), (-26, -25, .25), (-21, -26, .25),
                               (-4, -27, .25), (8, -27, .25), (12, -10, .25), (15, 0, 1.2)], .23, 10)

    # Two racks of capped core samples, kept off the spawn court.
    for i, (x, y, yaw) in enumerate(((5, -30, -12), (13, -25, 12))):
        rack = F((x, y, 0), yaw)
        rack.box(props["Charcoal"], (0, 0, .25), (5.6, 2.3, .5), .12)
        for sx in (-1, 1):
            rack.box(props["Charcoal"], (sx * 2.5, 0, 1.8), (.35, 2, 3.4), .05)
        for z in (.7, 2.6):
            rack.box(props["Yellow"], (0, -.82, z), (5.4, .2, .25), .03)
        for j in range(5):
            xx = (j - 2) * .9
            rack.cylinder(props["Steel"], (xx, 0, 1.9), .32, 2.8, sides=10, bevel=.08)
            for z in (.65, 3.1):
                rack.cylinder(props["Orange"], (xx, 0, z), .37, .3, sides=10, bevel=.03)
        site.collider("Samples" + str(i), rack.p(0, 0, 1.8), (5.6, 2.3, 3.6), yaw)

    hopper = F((31, -16, 3.4), yaw=-18).tilted((1, 0, 0), 65)
    for name, center, size, colour in (
        ("HopperFloor", (0, 0, -2), (8, 6, .5), "Charcoal"),
        ("HopperLeft", (-3.8, 0, 0), (.5, 6, 4.5), "Sand"),
        ("HopperRight", (3.8, 0, 0), (.5, 6, 4.5), "Sand"),
        ("HopperBack", (0, 2.8, 0), (8, .5, 4.5), "Sage")):
        hopper.box(props[colour], center, size, .16)
        site.collider(name, hopper.p(center), size, -18, pitch=65)
    for sx in (-1, 1):
        hopper.box(props["Orange"], (sx * 3.85, 0, 2.3), (.65, 6.3, .4), .08)
    for i, (x, y, s) in enumerate(((27, -21, 1.2), (30, -22, 1.5), (33, -23, 1.0), (26, -24, .7))):
        pk.basalt_slab(site, props["Basalt"], F((x, y, .15), yaw=i * 43), (s * 2, s * 1.5, s), seed=i)

    # Crate instances merge by material.
    for i, (x, y, yaw) in enumerate(((-4, 17, 15), (2, 19, -16), (-29, -12, 20))):
        pk.crate(site, "Crates", F((x, y, 0), yaw), size=(3.8, 3, 2.8), bolts=False)
        site.collider("Crate" + str(i), (x, y, 1.4), (4, 3.2, 2.8), yaw)
    flood = F((30, 17, 0), yaw=10)
    flood.box(props["Charcoal"], (0, 0, .3), (3, 3, .6), .15)
    flood.cylinder(props["Sand"], (0, 0, 7.5), .3, 15, sides=10, bevel=.04)
    head = flood.child((0, 0, 15)).tilted((1, 0, 0), -25)
    head.box(props["Charcoal"], (0, 0, 0), (3.6, 1.1, 2.4), .18)
    for x in (-1, 0, 1):
        head.box(props["Cyan"], (x, -.58, 0), (.65, .05, 1.65), .03)
    site.collider("FloodlightPole", flood.p(0, 0, 7.5), (.6, .6, 15))
    site.collider("FloodlightFoot", flood.p(0, 0, .3), (3, 3, .6))

    # Cave runs through Entrance_01 along -X to ChamberCenter, kept unchanged.
    # Named after the old Portal structural segment pieces; no back wall or fill.
    ep = site.socket_position("Entrances", "Entrance_01")
    portal = F((ep.x, ep.y, 0), yaw=90)
    cave = site.mesh("CavePortal_Charcoal", "Charcoal", cave=True)
    safety = site.mesh("CavePortal_Orange", "Orange", cave=True)
    lights = site.mesh("CavePortal_Cyan", "Cyan", cave=True)
    arch = [(-6, 0, .1), (-6, 0, 9), (-3.7, 0, 12.1), (3.7, 0, 12.1), (6, 0, 9), (6, 0, .1)]
    for i, (a, b) in enumerate(zip(arch, arch[1:])):
        seg = beam(site, cave, "CavePortalSegment" + str(i), portal.p(a), portal.p(b), 1.5, 1.7, True, True)
        seg.box(safety, (0, 0, -.9), (.5, (Vector(b) - Vector(a)).length * .74, .12), .03)
    portal.box(lights, (0, -.91, 12.1), (3.8, .07, .2), 0)
    return base


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="DRL", stem=POI_ID, poi_id=POI_ID,
           variant_id="V3", footprint=FOOTPRINT, title="Abandoned drill site (V4)",
           notes=("Forty-stud tripod drilling rig at the old shaft position (16,4), spiral bit, "
                  "sand drive housings, sage leg panels and orange cross-braces. Open control shelter, "
                  "console bank, generator and hose, tipped hopper, two sample racks, floodlight and "
                  "three crates. The charcoal cave arch and its five colliders are optionalCave. "
                  "All baseline sockets, including ChamberCenter and OreRegion_01, are unchanged. "
                  "Loot_01 is in the clear court at (0,-17,2). Sources: build.py, ../socket-baseline-2026-10-21.json, "
                  "../../../concepts/poi-expansion-2026-09-20/borealis-drill-03-reference.png."),
           budget_tris=18000, run_script="run.py", active_name="DRL_Drill_Charcoal",
           render_extent=65, render_target=(-1, -3, 14))
    with (HERE / "README.md").open("a", encoding="utf8") as readme:
        readme.write("\n## Differences from the concept\n\n"
           "- Flat sage/sand family palette replaces painted wear and texture maps.\n"
           "- Three solid splayed legs replace the reference's denser rail structure.\n"
           "- The shelter has a fully open front and three simplified consoles.\n"
           "- The portal follows the fixed west-side cave socket, separate from the main tower.\n"
           "- Ground geology is supplied by the game; only the hopper's small ore spill is modeled.\n")

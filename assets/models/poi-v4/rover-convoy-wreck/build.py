"""RoverConvoyWreck V4: hollow rescue cabin, dropped side ramp, toppled trailer."""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = HERE.parent.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import build_common as bc
import poi_kit as pk

F = pk.Frame
POI_ID = "RoverConvoyWreck"
FOOTPRINT = (108, 72)
FLOOR = 8.4


def treaded_wheel(site, frame, center, radius=4.1, width=2.8, treads=True, ground=False):
    # The shared wheel fixes its tessellation and chamfers every lug. Eleven wheels
    # need a lower-cost local variant, preserving the separate tire/hub/hardware materials.
    tire = site.mesh("WheelsTire_Rubber", "Rubber", smooth_radial=True)
    hub = site.mesh("WheelsHub_Charcoal", "Charcoal", smooth_radial=True)
    hardware = site.mesh("WheelsBolts_Steel", "Steel", smooth_radial=True)
    starts = [(mesh, len(mesh.v)) for mesh in (tire, hub, hardware)]
    frame.cylinder(tire, center, radius, width, (0, 1, 0), 16, radius * .18, smooth=True)
    frame.cylinder(hub, center, radius * .56, width * 1.07, (0, 1, 0), 12, .05, smooth=True)
    frame.cylinder(hardware, center, radius * .2, width * 1.18, (0, 1, 0), 8)
    for i in range(6):
        a = i * math.tau / 6
        lug = (center[0] + math.cos(a) * radius * .36, center[1], center[2] + math.sin(a) * radius * .36)
        frame.cylinder(hardware, lug, .12, width * 1.14, (0, 1, 0), 6)
    if treads:
        rubber = site.mesh("WheelsTire_Rubber", "Rubber", smooth_radial=True)
        for i in range(16):
            tf = frame.child(center).tilted((0, 1, 0), i * 22.5)
            tf.box(rubber, (0, 0, radius - .035), (.85, width * .8, .17), 0)
    if ground:
        # Translate only this wheel's appended vertices; earlier wheels share these meshes.
        low = min(v[2] for mesh, start in starts for v in mesh.v[start:])
        for mesh, start in starts:
            mesh.v[start:] = [(x, y, z - low) for x, y, z in mesh.v[start:]]
        frame.origin.z -= low
        assert abs(min(v[2] for mesh, start in starts for v in mesh.v[start:])) < 1e-6
        print("DETACHED WHEEL GROUNDED", {"lowered_by": round(low, 6), "minimum_z": 0}, flush=True)


def build(site):
    base = site.sockets_from_baseline(bc.BASELINE, POI_ID + "_V3")
    site.socket("LootSpawns", "Loot_01", (-30, -8, 2), 0)
    body = {c: site.mesh("Rover_" + c, c) for c in
            ("Sand", "Sage", "Charcoal", "Orange", "Yellow", "Glass", "Cyan", "Steel", "Recess", "PanelFasteners")}
    interior = {c: site.mesh("Interior_" + c, c) for c in ("Charcoal", "Sage", "Sand", "Orange", "Cyan")}
    rv = F((0, -5, 0))

    # Six wheels. The long gap between the middle and front axle leaves the hatch clear.
    for axle, x in enumerate((-15, -5, 14)):
        rv.cylinder(body["Steel"], (x, 0, 4.25), .48, 18.5, (0, 1, 0), 12, .06)
        for side in (-1, 1):
            center = (x, side * 9, 4.25)
            treaded_wheel(site, rv, center)
            site.collider("RoverWheel" + str(axle) + ("L" if side < 0 else "R"), rv.p(center), (8.2, 2.8, 8.2))
            rv.hose(body["Charcoal"], [(x - 1.8, side * 5.6, 6.8), (x, side * 8.2, 4.25)], .5, 8)
            rv.cylinder(body["Orange"], (x, side * 7.4, 6), .58, 2.7, sides=10, bevel=.08)
            for z in (5, 5.6, 6.2, 6.8):
                rv.cylinder(body["Steel"], (x, side * 7.4, z), .67, .18, sides=12)
            rv.box(body["Sage"], (x, side * 8.5, 8.8), (8.8, 3.5, .55), .25, segments=2)

    rv.box(body["Charcoal"], (-1, 0, 6.7), (35.5, 12.4, 2.2), .55, segments=2)
    site.collider("Chassis", rv.p(-1, 0, 6.7), (35.5, 12.4, 2.2))
    rv.box(interior["Charcoal"], (-1, 0, FLOOR - .3), (34, 14, .6), .12)
    rv.box(interior["Sage"], (-1, 0, FLOOR - .03), (33.3, 13.2, .06), 0)
    site.collider("CabinInteriorFloor", rv.p(-1, 0, FLOOR - .3), (34, 14, .6))

    # Full back side, two front-side sections and a lintel: the hatch has no hidden wall.
    walls = (("CabinBackSide", (-1, 6.7, 13), (34, .65, 9.2)),
             ("CabinSideRear", (-9, -6.7, 13), (18, .65, 9.2)),
             ("CabinSideFore", (12, -6.7, 13), (8, .65, 9.2)),
             ("CabinRear", (-17.7, 0, 13), (.65, 14, 9.2)),
             ("CabinRoof", (-1, 0, 18), (35.2, 14.8, 1.2)))
    for name, center, size in walls:
        rv.box(body["Sand"], center, size, .28, segments=2)
        site.collider(name, rv.p(center), size)
    # Family skirt and stripe; all openings remain cut out in every material.
    for x, w, sy in ((-1, 33.8, 1), (-9, 17.8, -1), (12, 7.8, -1)):
        rv.box(body["Sage"], (x, sy * 7.06, 9.8), (w, .18, 2.65), .11)
        rv.box(body["Orange"], (x, sy * 7.17, 11.45), (w, .07, .62), 0)
        for xx in (x - w * .33, x, x + w * .33):
            rv.box(body["Recess"], (xx, sy * 7.17, 9.9), (.08, .04, 2.15), 0)
            pk.bolt(body["PanelFasteners"], rv.p(xx, sy * 7.12, 16.5), rv.d(0, sy, 0), .12, .1)
    for sy in (-1, 1):
        for x in (-17, -11, 15.4):
            rv.box(body["Charcoal"], (x, sy * 7.09, 13.25), (.4, .25, 7.6), .08)
        rv.box(body["Glass"], (11.5, sy * 7.04, 14.4), (6, .16, 3.4), .2)
        rv.box(body["Charcoal"], (-13.5, sy * 7.13, 14.1), (4.5, .15, 3), .18)
        for z in (13.2, 13.8, 14.4, 15):
            rv.box(body["Recess"], (-13.5, sy * 7.24, z), (3.9, .06, .24), 0)

    # Slanted chamfered nose and its broad continuous dark windshield band.
    nose_outline = [(15.5, 8.4), (21.5, 8.4), (22, 10.2), (17.5, 18), (15.5, 18)]
    rv.prism(body["Sand"], nose_outline, -6.7, 6.7, axis="Y")
    wind = F(rv.p(19.75, 0, 14.1)).tilted((0, 1, 0), -30)
    wind.box(body["Charcoal"], (0, 0, 0), (.28, 13.6, 6.1), .17)
    wind.box(body["Glass"], (.17, 0, 0), (.12, 12.8, 5.25), .06)
    for y in (-4.5, 0, 4.5):
        wind.box(body["Sand"], (.28, y, 0), (.22, .24, 5.6), .04)
    rv.box(body["Sage"], (21.6, 0, 9.4), (.3, 13.2, 1.4), .15)
    rv.box(body["Orange"], (21.76, 0, 10.2), (.1, 12.8, .45), 0)
    rv.box(body["Charcoal"], (21.5, 0, 7.5), (1.5, 15.5, 1), .3)
    for sy in (-1, 1):
        rv.box(body["Charcoal"], (21.9, sy * 5.6, 10.3), (.7, 2.15, 1.4), .18)
        rv.box(body["Cyan"], (22.27, sy * 5.6, 10.3), (.06, 1.5, .7), .08)
        rv.box(body["Yellow"], (21.55, sy * 4.7, 7.4), (.85, .65, 1.1), .12)
    site.collider("Nose", rv.p(18.7, 0, 12.9), (5.2, 13.4, 9))

    # Reinforced open side hatch, with its lower leaf dropped as a usable ramp.
    for x in (-.25, 8.25):
        rv.box(body["Charcoal"], (x, -7.12, 12.7), (.5, .8, 8.6), .1)
        rv.box(body["Yellow"], (x, -7.55, 12.5), (.2, .08, 5.4), 0)
    rv.box(body["Charcoal"], (4, -7.12, 17.25), (8.9, .85, .7), .15)
    rv.box(body["Cyan"], (4, -7.58, 17.23), (3.8, .06, .2), 0)
    site.collider("HatchLintel", rv.p(4, -7.12, 17.25), (8.9, .85, .7))
    ramp = F((4, -12.15, 8.15)).tilted((1, 0, 0), 22)
    ramp.box(body["Charcoal"], (0, -11, 0), (7.2, 22, .5), .12)
    ramp.box(body["Sage"], (0, -11, .26), (6.55, 21.7, .06), 0)
    for x in (-3.15, 3.15):
        ramp.box(body["Yellow"], (x, -11, .32), (.25, 21.7, .08), 0)
    for y in range(-2, -22, -2):
        ramp.box(body["Steel"], (0, y, .33), (5.6, .14, .12), .02)
    site.collider("HatchRamp", ramp.p(0, -11, 0), (7.2, 22, .5), pitch=22)
    upper = rv.child((4, -7.2, 17.5)).tilted((1, 0, 0), -12)
    upper.box(body["Sand"], (0, -2.2, .2), (7.6, 4.5, .4), .18)
    upper.box(body["Charcoal"], (0, -2.2, -.04), (6.9, 3.8, .1), .06)
    site.collider("OpenHatchUpperLeaf", upper.p(0, -2.2, .2), (7.6, 4.5, .4), pitch=-12)

    # Simple readable interior. Rescue socket (0,-2.8,10) has an unobstructed floor.
    for y in (-3.5, 3.5):
        rv.box(interior["Charcoal"], (10, y, 9.35), (3, 2.9, 1.9), .22)
        rv.box(interior["Orange"], (10.2, y, 10.4), (2.7, 2.7, .5), .2)
        rv.box(interior["Charcoal"], (8.75, y, 11.8), (.6, 2.9, 3.3), .22)
        rv.box(interior["Sand"], (8.95, y, 12), (.4, 2.6, 2.7), .15)
        site.collider("PilotSeat" + ("L" if y < 0 else "R"), rv.p(10, y, 10.9), (3, 2.9, 5))
    dash = rv.child((14.4, 0, 11.2)).tilted((0, 1, 0), -22)
    dash.box(interior["Charcoal"], (0, 0, 0), (1.7, 11, 2.6), .2)
    for y in (-3.4, 0, 3.4):
        dash.box(interior["Cyan"], (-.88, y, .3), (.05, 2.6, 1.2), .06)
    site.collider("Dashboard", rv.p(14.4, 0, 11.2), (2.6, 11, 3.1))
    rv.box(interior["Charcoal"], (-11, 4.7, 9.2), (7.4, 2.8, 1.6), .18)
    rv.box(interior["Orange"], (-11, 4.7, 10.1), (7.1, 2.55, .45), .16)
    site.collider("RearBench", rv.p(-11, 4.7, 9.25), (7.4, 2.8, 1.7))
    for y in (-4.5, 4.5):
        rv.box(body["Yellow"], (-3, y, FLOOR + .025), (12, .16, .05), 0)
    for x in (-13, -4, 6):
        rv.box(body["Charcoal"], (x, 0, 18.75), (.7, 12.2, .5), .12)
    rv.box(body["Sage"], (-7, 0, 18.9), (5.5, 5, .8), .25)
    rv.hose(body["Steel"], [(-15, 3, 18.6), (-15.4, 3, 21), (-18, 3.2, 23)], .14, 8)

    # Seventh wheel torn off nearby, tilted onto its side on the regolith.
    detached = F((28, -22, 3), yaw=-20).tilted((1, 0, 0), 70)
    treaded_wheel(site, detached, (0, 0, 0), ground=True)
    site.collider("DetachedWheel", detached.origin, (8.2, 2.8, 8.2), -20, pitch=70)

    trailer = {c: site.mesh("Trailer_" + c, c) for c in ("Sand", "Sage", "Charcoal", "Orange", "Yellow")}
    tr = F((26, 22, 7.5), yaw=-12).tilted((1, 0, 0), 90)
    # A 90-degree roll puts one flank on the ground and exposes the underside and wheels.
    for name, center, size, colour in (
        ("TrailerFloor", (0, 0, 2.6), (18, 10, .8), "Charcoal"),
        ("TrailerSideL", (0, -4.8, 6), (18, .5, 6.4), "Sand"),
        ("TrailerSideR", (0, 4.8, 6), (18, .5, 6.4), "Sand"),
        ("TrailerRoof", (0, 0, 9.35), (18.5, 10.5, .6), "Sand"),
        ("TrailerBack", (-8.7, 0, 6), (.6, 10, 6.4), "Sage")):
        tr.box(trailer[colour], center, size, .2)
        site.collider(name, tr.p(center), size, -12, pitch=90)
    for sy in (-1, 1):
        tr.box(trailer["Orange"], (0, sy * 5.08, 5), (17, .06, .7), 0)
        tr.box(trailer["Charcoal"], (0, sy * 5.07, 3.4), (18, .15, .7), .08)
        for x in (-8, 0, 8):
            tr.box(trailer["Charcoal"], (x, sy * 5.08, 6.1), (.45, .17, 6), .08)
    for x in (-5.5, 5.5):
        tr.cylinder(trailer["Charcoal"], (x, 0, 1.25), .35, 13.2, (0, 1, 0), 10, .03)
        for sy in (-1, 1):
            treaded_wheel(site, tr, (x, sy * 6.4, 1.25), radius=2.8, width=1.8, treads=False)
            site.collider("TrailerWheel" + str(x) + str(sy), tr.p(x, sy * 6.4, 1.25), (5.6, 1.8, 5.6), -12, pitch=90)
    tr.hose(trailer["Charcoal"], [(8, -3, 2), (13, 0, 2), (8, 3, 2)], .28, 8)
    tr.cylinder(trailer["Yellow"], (13, 0, 2), .65, .8, sides=8, bevel=.1)
    for i, (x, y, yaw) in enumerate(((25, 6, 16), (33, 8, -12), (39, 15, 28))):
        pk.crate(site, "SpilledCrates", F((x, y, 0), yaw), size=(4.6, 3.6, 3.5), bolts=False)
        site.collider("SpilledCrate" + str(i), (x, y, 1.75), (4.8, 3.8, 3.5), yaw)

    # Route marker and skid grooves stay outside the fixed entry and spawn lanes.
    marker = F((43, 10, 0), yaw=-15)
    pk.beacon(site, "RouteMarker", marker, height=7, light="Cyan")
    marker.box(body["Charcoal"], (0, 0, 5.2), (3.4, .45, 1.9), .15)
    marker.box(body["Yellow"], (0, -.26, 5.2), (2.8, .08, 1.2), .08)
    marker.poly(body["Charcoal"], [(-.8, -.31, 4.9), (.6, -.31, 4.9), (.6, -.31, 4.7),
                                  (1.2, -.31, 5.2), (.6, -.31, 5.7), (.6, -.31, 5.5), (-.8, -.31, 5.5)])
    site.collider("RouteMarker", marker.p(0, 0, 3.7), (.9, .9, 7.4), -15)
    skid = site.mesh("SkidMarks_Recess", "Recess")
    for sy in (-1, 1):
        sf = F((-25, -5 + sy * 9, .015), yaw=7 * sy)
        sf.box(skid, (0, 0, 0), (20, 2.1, .03), 0)
        for i in range(5):
            sf.box(skid, (-8 + i * 3.5, sy * 1.3, 0), (1.6, .22, .025), 0)
    return base


if __name__ == "__main__":
    bc.run(build, folder=HERE, prefix="RVR", stem=POI_ID, poi_id=POI_ID,
           variant_id="V3", footprint=FOOTPRINT, title="Rover convoy wreck (V4)",
           notes=("Six-wheel sand rover with sage skirts, charcoal chassis, orange stripe and dark windshield band. "
                  "The hollow cabin floor is at 8.4 studs below Astronaut_01 at (0,-2.8,10), with a 22-degree "
                  "dropped side-hatch ramp and raised upper leaf. One detached wheel, a trailer rolled onto its "
                  "side, three spilled crates, a route beacon and skid marks. Every non-loot V3 socket is unchanged. "
                  "Loot_01 is on clear ground at (-30,-8,2). Sources: build.py, ../socket-baseline-2026-10-21.json, "
                  "../../../concepts/poi-expansion-2026-09-20/wayfarer-convoy-06-reference.png."),
           budget_tris=18000, run_script="run.py", active_name="RVR_Rover_Sand",
           render_extent=75, render_target=(5, -2, 7))
    with (HERE / "README.md").open("a", encoding="utf8") as readme:
        readme.write("\n## Differences from the concept\n\n"
                     "- Flat sage/sand family panels replace the reference's painted wear and cracked texture.\n"
                     "- Six wheels remain on the rover; a seventh detached wheel provides the requested wreck dressing.\n"
                     "- The cabin is taller and its ramp longer to preserve the elevated rescue socket and a 22-degree slope.\n"
                     "- The trailer sits in the rear-right court to preserve the fixed enemy and consumable spawns.\n"
                     "- Interior seating and dashboard controls are simplified for the mobile mesh budget.\n"
                     "- The ground is supplied by terrain; skid marks are thin geometry rather than a baked ground texture.\n")

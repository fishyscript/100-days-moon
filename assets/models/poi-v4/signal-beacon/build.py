"""Signal Beacon mast (V4 family): a deployable relay mast set up beside each Crashed Cargo Lander.

Brief: docs/assets/signal-beacon.md. 1 Blender unit = 1 stud, Z up, front (the prompt face) -Y,
origin at the base centre on the ground (Roblox conversion (-Bx, Bz, By); front -Z). Built on
assets/models/poi-kit, one material per object.

Upright, clean and working, unlike the lander's leaning comms mast: three splayed charcoal legs
with buried pads, a sage control box with a yellow handle on the front, a straight steel mast
with charcoal collars and a sand sleeve, six charge segments up its front (shipped unlit; the
game lights them), a sand emitter housing with the top light, and a small dish on an arm that the
client turns about the mast axis.

Besides the kit's markers.json this writes beacon.json: which object plays which role (charge
order, top light, dish group) and the attachment points, for build_beacon_install_spec.py.

    python -B assets/models/poi-v4/signal-beacon/run.py [--quick] [--geometry-only] [--no-export]
"""
import json
import math
import sys
from pathlib import Path

try:
    HERE = Path(__file__).resolve().parent
except NameError:  # exec() through the MCP
    HERE = Path(r"C:\Users\sreek\100-days-moon\.claude\worktrees\phase1-assets-34ae1f\assets\models\poi-v4\signal-beacon")
KIT = HERE.parent.parent / "poi-kit"
if str(KIT) not in sys.path:
    sys.path.insert(0, str(KIT))
import poi_kit as pk  # noqa: E402

PREFIX = "SBN"
STEM = "SignalBeacon"
FOOTPRINT = (6, 6)

MAST_R = .28
MAST_TOP = 15.6
HUB_Z = 1.9
LEG_ANGLES = (90, 210, 330)   # one leg behind, two to the front corners; the front stays open
FOOT_R = 2.45
CHARGE_Z0, CHARGE_STEP, CHARGE_H = 5.6, 1.3, 1.02
DISH_AXIS_Z = 14.8
BOX = {"center": (0, -.56, 3.0), "size": (1.3, .66, 1.6)}
ROUND = 16


def lathe(frame, mesh, profile, sides=ROUND, cap=True):
    rings = [[(r * math.cos(i * math.tau / sides), r * math.sin(i * math.tau / sides), z) for i in range(sides)]
             for z, r in profile]
    frame.loft(mesh, rings, cap=cap)


def build(site):
    world = pk.Frame()
    roles = {"charges": [], "topLight": None, "dish": [], "neonWhenLit": []}

    # Legs, pads, hub and collars: one charcoal frame object.
    frame = site.mesh("Frame_Charcoal", "Charcoal", smooth_radial=True)
    lathe(world, frame, [(HUB_Z - .35, .4), (HUB_Z - .3, .48), (HUB_Z + .3, .48), (HUB_Z + .35, .4)])
    for a in LEG_ANGLES:
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        top = (c * .4, s * .4, HUB_Z)
        foot = (c * FOOT_R, s * FOOT_R, .22)
        knee = (c * FOOT_R * .55, s * FOOT_R * .55, HUB_Z * .62)
        world.hose(frame, [top, knee, foot], .14, sides=6)
        # Buried pad: a short disc sunk below the ground so a tilted foot doesn't float.
        world.cylinder(frame, (foot[0], foot[1], -.04), .36, .3, axis=(0, 0, 1), sides=10)
        world.cylinder(frame, (foot[0], foot[1], .14), .2, .12, axis=(0, 0, 1), sides=10)
    for z in (4.45, 9.05, 13.65):
        lathe(world, frame, [(z - .12, MAST_R + .03), (z - .08, MAST_R + .1), (z + .08, MAST_R + .1),
                             (z + .12, MAST_R + .03)])
    # The charge column's back rail on the mast front.
    world.box(frame, (0, -MAST_R - .06, CHARGE_Z0 + 2.5 * CHARGE_STEP), (.46, .12, 6 * CHARGE_STEP + .2), .03)

    # Mast: steel tube with bolts on the collars.
    steel = site.mesh("Mast_Steel", "Steel", smooth_radial=True)
    lathe(world, steel, [(0.0, MAST_R), (MAST_TOP, MAST_R)], sides=14)
    for z in (4.45, 9.05, 13.65):
        for a in (45, 135, 225, 315):
            c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
            pk.bolt(steel, world.p(c * (MAST_R + .1), s * (MAST_R + .1), z), (c, s, 0), radius=.05, depth=.04, sides=4)

    # Sand: the lower sleeve and the emitter housing.
    sand = site.mesh("Sleeve_Sand", "Sand", smooth_radial=True)
    lathe(world, sand, [(HUB_Z + .35, MAST_R + .1), (HUB_Z + .4, MAST_R + .14), (4.3, MAST_R + .14),
                        (4.33, MAST_R + .08)])
    lathe(world, sand, [(9.2, MAST_R + .04), (9.24, MAST_R + .1), (13.48, MAST_R + .1), (13.52, MAST_R + .04)])
    lathe(world, sand, [(MAST_TOP - .1, .36), (MAST_TOP, .5), (MAST_TOP + .72, .5), (MAST_TOP + .8, .44)])

    # Orange stripes: a band on the sleeve and one under the housing.
    orange = site.mesh("Stripes_Orange", "Orange", smooth_radial=True)
    lathe(world, orange, [(3.5, MAST_R + .145), (3.75, MAST_R + .145)], cap=False)
    lathe(world, orange, [(MAST_TOP - .55, MAST_R + .02), (MAST_TOP - .3, MAST_R + .02)], sides=16, cap=False)

    # Control box (the prompt face, -Y) with a yellow handle and corner bolts.
    box = site.mesh("Box_Sage", "Sage")
    cx, cy, cz = BOX["center"]
    sx, sy, sz = BOX["size"]
    world.box(box, (cx, cy, cz), (sx, sy, sz), .08)
    world.box(box, (cx, cy + sy / 2 - .02, cz + .2), (.3, .3, .5), .03)   # bracket to the mast
    yellow = site.mesh("Handle_Yellow", "Yellow")
    front = cy - sy / 2
    world.box(yellow, (cx, front - .18, cz + .05), (.8, .08, .08), .02)
    for x in (-.36, .36):
        world.box(yellow, (cx + x, front - .1, cz + .05), (.08, .16, .08), .015)
    for x in (-.5, .5):
        for z in (-.6, .6):
            pk.bolt(yellow, world.p(cx + x, front - .005, cz + z), (0, -1, 0), radius=.05, depth=.04)
    # A dark vent grille under the handle.
    recess = site.mesh("Vents_Recess", "Recess")
    for k in range(4):
        world.box(recess, (cx, front - .005, cz - .25 - k * .12), (.7, .02, .05), .0)

    # Charge segments, bottom to top: one object each, unlit charcoal (the game lights them).
    for i in range(6):
        seg = site.mesh(f"Charge{i + 1}_Charcoal", "Charcoal")
        z = CHARGE_Z0 + i * CHARGE_STEP
        world.box(seg, (0, -MAST_R - .17, z), (.34, .12, CHARGE_H), .04)

    # Emitter: a charcoal cap ring on the housing and the top light dome (unlit charcoal).
    lathe(world, frame, [(MAST_TOP + .8, .46), (MAST_TOP + .9, .46), (MAST_TOP + .9, .26)], cap=True)
    light = site.mesh("TopLight_Charcoal", "Charcoal", smooth_radial=True)
    world.dome(light, (0, 0, MAST_TOP + .9), .32, .4, axis=(0, 0, 1), sides=ROUND, rings=4)
    roles["topLight"] = f"{PREFIX}_TopLight_Charcoal"

    # Dish on an arm, turning about the mast axis: arm and feed charcoal, dish steel.
    arm = site.mesh("DishArm_Charcoal", "Charcoal")
    lathe(world, arm, [(DISH_AXIS_Z - .18, MAST_R + .06), (DISH_AXIS_Z + .18, MAST_R + .06)], sides=16)
    world.box(arm, (.55, 0, DISH_AXIS_Z), (.9, .14, .14), .03)
    tilt = math.radians(25)
    axis = (math.cos(tilt), 0, math.sin(tilt))
    hub = (1.05, 0, DISH_AXIS_Z + .05)
    dish_frame = pk.Frame(hub, rotation=pk.rot_axis((0, 1, 0), -25) @ pk.rot_axis((0, 1, 0), 90))
    dish = site.mesh("Dish_Steel", "Steel", smooth_radial=True)
    dish_frame.ring(dish, (0, 0, 0), [(.12, .0), (.4, .07), (.7, .22), (.75, .26), (.72, .3), (.42, .14),
                                      (.14, .06)], axis=(0, 0, 1), sides=ROUND)
    dish_frame.cylinder(arm, (0, 0, .3), .03, .56, axis=(0, 0, 1), sides=6)
    dish_frame.cylinder(arm, (0, 0, .6), .08, .1, axis=(0, 0, 1), sides=8)
    roles["dish"] = [f"{PREFIX}_Dish_Steel", f"{PREFIX}_DishArm_Charcoal"]
    roles["charges"] = [f"{PREFIX}_Charge{i + 1}_Charcoal" for i in range(6)]
    roles["neonWhenLit"] = roles["charges"] + [roles["topLight"]]

    # Collision: the base (box and hub) and the mast column. Aliens attack these.
    site.collider("Collision_Base", (0, -.2, 1.9), (1.6, 1.8, 3.8))
    site.collider("Collision_Mast", (0, 0, 10.0), (.8, .8, 12.4))

    beacon = {
        "schema": "signal-beacon-1",
        "axis_convention": pk.AXIS_CONVENTION,
        "roles": roles,
        "attachments": {
            # Blender coordinates; build_beacon_install_spec.py converts them.
            "PromptAnchor": [cx, front - .05, 3.0],
            "HealthAnchor": [0, 0, MAST_TOP + 2.2],
            "BeamOrigin": [0, 0, MAST_TOP + 1.3],
            "DishPivot": [0, 0, DISH_AXIS_Z],
        },
        "topLight": {"name": "BeaconLight", "range": 16, "colour": "Cyan"},
        "footprint": list(FOOTPRINT),
    }
    (HERE / "beacon.json").write_text(json.dumps(beacon, indent=2) + "\n", encoding="utf8", newline="\n")


if __name__ == "__main__":
    import build_common as bc

    bc.run(build, folder=HERE, prefix=PREFIX, stem=STEM, poi_id="SignalBeacon", variant_id="Prop",
           footprint=FOOTPRINT, title="Signal Beacon mast (V4)",
           notes="An upright relay mast: three splayed charcoal legs with buried pads, a sage control box "
                 "with a yellow handle on the prompt face (-Y), a steel mast with charcoal collars, a sand "
                 "sleeve and orange stripes, six charge segments up the front (shipped unlit), a sand emitter "
                 "housing with the top light, and a small steel dish on an arm that turns about the mast axis.",
           budget_tris=3000, budget_objects=16, budget_colliders=4)

"""Scythe: the SwordAlien body. Lean, hunched, long arms, a bone blade grown from the right forearm."""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import alien_kit as ak  # noqa: E402

F = ak.F
LEG_H, TORSO_H, HEAD_H = 2.6, 2.7, 1.3
TORSO_Z0 = LEG_H
TORSO_TOP = TORSO_Z0 + TORSO_H
TORSO_C = (0, 0, TORSO_Z0 + TORSO_H / 2)


def build(site, rig):
    root = F((0, 0, 0))
    rig.set_root((0, 0, TORSO_C[2]), (2.6, 1.3, 2.6))

    # torso: hunched chitin chest over a maroon under-body, crimson core
    chest = rig.part("Torso", "Chitin")
    ak.segment(chest, root, [(TORSO_Z0 + .05, 1.7, 1.15, .45), (TORSO_Z0 + .9, 2.2, 1.45, .5),
                             (TORSO_Z0 + 1.8, 2.9, 1.9, .6, 0, -.25), (TORSO_TOP, 2.4, 1.6, .55, 0, -.4)])
    flesh = rig.part("Torso", "Flesh", "Under")
    ak.segment(flesh, root, [(TORSO_Z0 - .1, 1.5, 1.0, .4), (TORSO_Z0 + .6, 1.55, 1.05, .4)])
    plates = rig.part("Torso", "ChitinLight", "Plates")
    for sx in (-1, 1):
        pf = root.child((sx * 1.15, -.35, TORSO_TOP - .15), yaw=0).tilted((0, 1, 0), sx * -28)
        pf.box(plates, (0, 0, 0), (1.1, 1.5, .55), .14)
    plates.box(root.p(0, .9, TORSO_Z0 + 1.6), (1.4, .35, 1.6), .1)
    core = rig.part("Torso", "Crimson", "Core")
    core.box(root.p(0, -1.0, TORSO_Z0 + 1.75), (.7, .14, .9), .03)
    ring = rig.part("Torso", "CrimsonDark", "CoreRing")
    ring.box(root.p(0, -.98, TORSO_Z0 + 1.75), (1.0, .12, 1.2), .04)
    # spines down the back
    spines = rig.part("Torso", "Bone", "Spines")
    for z in (TORSO_Z0 + .6, TORSO_Z0 + 1.3, TORSO_Z0 + 2.0):
        ak.taper(spines, root, (0, .95, z), (0, 1.7, z + .35), .16, .03, 6)

    # head: a long smooth wedge sweeping back, crimson eye slit
    head_c = (0, -.1, TORSO_TOP + HEAD_H / 2)
    head = rig.part("Head", "Chitin")
    hz = head_c[2]
    rings = []
    for y, w, h, zc in ((-1.15, .55, .4, hz - .1), (-.75, 1.05, .8, hz - .05), (-.1, 1.5, 1.2, hz), (.6, 1.45, 1.15, hz + .05), (1.55, .8, .7, hz + .25), (2.1, .3, .25, hz + .4)):
        rings.append([(x, y, z) for x, z in ak.k.chamfer_outline(-w / 2, w / 2, zc - h / 2, zc + h / 2, min(w, h) * .4)])
    root.loft(head, rings, cap=True, smooth=True)
    eye = rig.part("Head", "Crimson", "Eye")
    eye.box(root.p(0, -1.0, hz - .02), (.95, .12, .14), .0)
    jaw = rig.part("Head", "Bone", "Jaw")
    for sx in (-1, 1):
        ak.taper(jaw, root, (sx * .45, -.6, hz - .5), (sx * .25, -1.3, hz - .75), .11, .03, 6)

    # arms: long, with elbows bent forward; the right forearm carries the blade
    arm_c_z = TORSO_C[2]
    for side, name in ((-1, "LeftArm"), (1, "RightArm")):
        arm = rig.part(name, "Chitin")
        x = side * (1.2 + .45)
        ak.limb(arm, root, (x, 0, arm_c_z + 1.6), (x, -.35, arm_c_z - 1.6), .95, .7, .95, .7, knee=(x, .3, arm_c_z - .1))
        pads = rig.part(name, "ChitinLight", "Pads")
        pads.box(root.p(x + side * .25, -.1, arm_c_z + 1.1), (.55, .9, 1.0), .12)
        claws = rig.part(name, "Bone", "Claws")
        if side < 0:
            for i, dx in enumerate((-.22, 0, .22)):
                ak.taper(claws, root, (x + dx, -.4, arm_c_z - 1.55), (x + dx * 1.6, -1.0, arm_c_z - 2.2), .09, .02, 5)
        else:
            ak.taper(claws, root, (x + .1, -.3, arm_c_z - 1.5), (x + .2, -.7, arm_c_z - 2.0), .1, .03, 5)
    rig.joint("RootJoint", "HumanoidRootPart", "Torso", TORSO_C)
    rig.joint("Neck", "Torso", "Head", (0, 0, TORSO_TOP))
    rig.joint("Right Shoulder", "Torso", "Right Arm", (1.2, 0, arm_c_z + 1.1))
    rig.joint("Left Shoulder", "Torso", "Left Arm", (-1.2, 0, arm_c_z + 1.1))

    # blade: bone scythe from the right forearm, curving down and forward
    blade = rig.equip("SwordHandle", "Right Arm", "Bone")
    bf = F((1.95, -.5, arm_c_z - .55)).tilted((1, 0, 0), 24)
    rings = []
    for z, w, d, ox in ((0.0, .55, .9, 0), (-1.0, .42, 1.5, -.1), (-2.0, .3, 1.2, -.15), (-2.75, .14, .5, -.1), (-3.15, .05, .08, 0)):
        rings.append([(x, y, z) for x, y in ak.k.chamfer_outline(-w / 2 + ox, w / 2 + ox, -d / 2 - .3, d / 2 - .3, min(w, d) * .3)])
    bf.loft(blade, rings, cap=True, smooth=True)
    guard = rig.equip_detail("Chitin", "Guard")
    bf.box(guard, (0, -.2, .1), (.8, 1.3, .5), .12)
    vein = rig.equip_detail("Crimson", "Vein")
    bf.box(vein, (0, -.95, -1.35), (.08, .06, 1.3), .0)

    # legs: digitigrade read within a single part, two bone toes each
    for side, name in ((-1, "LeftLeg"), (1, "RightLeg")):
        leg = rig.part(name, "Chitin")
        x = side * .7
        ak.limb(leg, root, (x, 0, LEG_H), (x, -.2, 0), .95, .85, .9, 1.25, knee=(x, .45, LEG_H * .5))
        toes = rig.part(name, "Bone", "Toes")
        for dx in (-.22, .22):
            ak.taper(toes, root, (x + dx, -.6, .25), (x + dx * 1.5, -1.25, .05), .1, .03, 5)
        rig.joint(("Left" if side < 0 else "Right") + " Hip", "Torso", "Left Leg" if side < 0 else "Right Leg", (x, 0, LEG_H))


if __name__ == "__main__":
    ak.run(build, folder=HERE, prefix="ALN", stem="Scythe", name="SwordAlien", import_name="Alien_Scythe",
           display_name="SWORD ALIEN", title="Scythe (SwordAlien body)",
           notes=("Lean hunched chitin body over a maroon under-body, a long swept-back head with a crimson eye slit, "
                  "bone spines and jaw tusks, long arms with forward elbows, and a bone scythe blade grown from the "
                  "right forearm (the SwordHandle). Legs read digitigrade inside one R6 leg part with bone toes."),
           budget_tris=9000)

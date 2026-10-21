"""Brute: the BruteAlien body. Broad, armoured, short legs, a huge right fist that drags the ground."""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import alien_kit as ak  # noqa: E402

F = ak.F
LEG_H, TORSO_H = 2.6, 4.0
TORSO_Z0 = LEG_H
TORSO_TOP = TORSO_Z0 + TORSO_H
TORSO_C = (0, 0, TORSO_Z0 + TORSO_H / 2)


def build(site, rig):
    root = F((0, 0, 0))
    rig.set_root((0, 0, TORSO_C[2]), (3.0, 1.5, 4.0))

    chest = rig.part("Torso", "Chitin")
    ak.segment(chest, root, [(TORSO_Z0 + .05, 2.6, 1.8, .6), (TORSO_Z0 + 1.2, 3.6, 2.4, .8),
                             (TORSO_Z0 + 2.6, 4.6, 3.0, .9, 0, -.3), (TORSO_TOP, 3.4, 2.6, .8, 0, -.5)])
    flesh = rig.part("Torso", "Flesh", "Under")
    ak.segment(flesh, root, [(TORSO_Z0 - .15, 2.3, 1.55, .5), (TORSO_Z0 + .8, 2.5, 1.65, .5)])
    plates = rig.part("Torso", "ChitinLight", "Plates")
    for sx in (-1, 1):
        pf = root.child((sx * 2.25, -.3, TORSO_TOP - .3)).tilted((0, 1, 0), sx * -24)
        pf.box(plates, (0, 0, .2), (1.9, 2.4, .9), .22, segments=2)
    plates.box(root.p(0, 1.35, TORSO_Z0 + 2.2), (2.6, .5, 2.4), .16)
    for sx in (-1, 1):
        plates.box(root.p(sx * 1.5, -1.25, TORSO_Z0 + 1.4), (1.1, .4, 1.3), .12)
    core = rig.part("Torso", "Crimson", "Core")
    core.box(root.p(0, -1.62, TORSO_Z0 + 2.4), (.9, .14, 1.4), .03)
    ring = rig.part("Torso", "CrimsonDark", "CoreRing")
    ring.box(root.p(0, -1.58, TORSO_Z0 + 2.4), (1.3, .12, 1.8), .05)
    spines = rig.part("Torso", "Bone", "Spines")
    for i, z in enumerate((TORSO_Z0 + 1.0, TORSO_Z0 + 2.0, TORSO_Z0 + 3.0)):
        ak.taper(spines, root, (0, 1.45, z), (0, 2.4 + i * .1, z + .5), .22, .04, 6)
    bolts = rig.part("Torso", "Bone", "Studs")
    for sx in (-1, 1):
        for z in (TORSO_Z0 + 1.6, TORSO_Z0 + 2.6):
            ak.taper(bolts, root, (sx * 2.1, -.9, z), (sx * 2.5, -1.4, z + .2), .14, .03, 5)

    # head: small, sunk into the chest, heavy brow
    hz = TORSO_TOP + .35
    head = rig.part("Head", "Chitin")
    rings = []
    for y, w, h, zc in ((-1.45, .8, .55, hz - .2), (-1.0, 1.45, 1.0, hz - .1), (-.3, 1.7, 1.3, hz), (.5, 1.5, 1.15, hz + .05), (1.1, .7, .6, hz + .15)):
        rings.append([(x, y, z) for x, z in ak.k.chamfer_outline(-w / 2, w / 2, zc - h / 2, zc + h / 2, min(w, h) * .4)])
    hf = root.child((0, -.7, 0))
    hf.loft(head, rings, cap=True, smooth=True)
    brow = rig.part("Head", "ChitinLight", "Brow")
    brow.box(hf.p(0, -.9, hz + .35), (1.8, 1.0, .4), .12)
    eyes = rig.part("Head", "Crimson", "Eyes")
    for sx in (-1, 1):
        eyes.box(hf.p(sx * .45, -1.38, hz - .05), (.3, .1, .14), .0)
    tusks = rig.part("Head", "Bone", "Tusks")
    for sx in (-1, 1):
        ak.taper(tusks, hf, (sx * .55, -1.1, hz - .5), (sx * .7, -1.7, hz - .1), .14, .03, 6)

    arm_c_z = TORSO_C[2]
    # left arm: heavy but ordinary; right arm: enormous, ends in the club fist
    for side, name in ((-1, "LeftArm"), (1, "RightArm")):
        arm = rig.part(name, "Chitin")
        x = side * (2.0 + .7)
        if side < 0:
            ak.limb(arm, root, (x, 0, arm_c_z + 1.9), (x, -.3, arm_c_z - 1.7), 1.3, .95, 1.3, .95, knee=(x, .35, arm_c_z))
            claws = rig.part(name, "Bone", "Claws")
            for dx in (-.3, 0, .3):
                ak.taper(claws, root, (x + dx, -.4, arm_c_z - 1.65), (x + dx * 1.6, -1.1, arm_c_z - 2.3), .11, .03, 5)
        else:
            ak.limb(arm, root, (x, 0, arm_c_z + 2.0), (x + .1, -.2, arm_c_z - 2.3), 1.5, 1.25, 1.5, 1.25, knee=(x + .15, .4, arm_c_z - .2))
        pads = rig.part(name, "ChitinLight", "Pads")
        pads.box(root.p(x + side * .35, -.1, arm_c_z + 1.2), (.8, 1.3, 1.5), .16)
    rig.joint("RootJoint", "HumanoidRootPart", "Torso", TORSO_C)
    rig.joint("Neck", "Torso", "Head", (0, -.4, TORSO_TOP))
    rig.joint("Right Shoulder", "Torso", "Right Arm", (2.0, 0, arm_c_z + 1.5))
    rig.joint("Left Shoulder", "Torso", "Left Arm", (-2.0, 0, arm_c_z + 1.5))

    # club fist: a bone knuckle mass below the right forearm
    club = rig.equip("ClubHandle", "Right Arm", "Bone")
    cf = F((2.9, -.3, arm_c_z - 3.0))
    ak.segment(club, cf, [(-.9, 1.4, 1.4, .4), (-.2, 2.1, 2.0, .6), (.6, 2.0, 1.9, .6), (1.1, 1.4, 1.3, .4)])
    knuckles = rig.equip_detail("Chitin", "Knuckles")
    for i, dy in enumerate((-.6, -.2, .2, .6)):
        ak.taper(knuckles, cf, (-.9 + .05 * i, dy, .5), (-1.5, dy * 1.2, .35), .22, .06, 6)
    veins = rig.equip_detail("Crimson", "Veins")
    veins.box(cf.p(.0, -1.0, .15), (.9, .08, .1), .0)
    veins.box(cf.p(.0, -1.0, -.25), (.7, .08, .1), .0)

    for side, name in ((-1, "LeftLeg"), (1, "RightLeg")):
        leg = rig.part(name, "Chitin")
        x = side * 1.1
        ak.limb(leg, root, (x, 0, LEG_H), (x, -.15, 0), 1.35, 1.2, 1.25, 1.6, knee=(x, .3, LEG_H * .5))
        toes = rig.part(name, "Bone", "Toes")
        for dx in (-.35, 0, .35):
            ak.taper(toes, root, (x + dx, -.75, .3), (x + dx * 1.4, -1.45, .05), .13, .03, 5)
        rig.joint(("Left" if side < 0 else "Right") + " Hip", "Torso", "Left Leg" if side < 0 else "Right Leg", (x, 0, LEG_H))


if __name__ == "__main__":
    ak.run(build, folder=HERE, prefix="ALN", stem="Brute", name="BruteAlien", import_name="Alien_Brute",
           display_name="BRUTE ALIEN", title="Brute (BruteAlien body)",
           notes=("Broad armoured chitin body with big shoulder plates, back spines and bone studs, a small sunken "
                  "head with tusks and twin crimson eyes, a heavy left arm with claws and an enormous right arm that "
                  "ends in a bone club fist (the ClubHandle) hanging near the ground. Short thick legs with three toes."),
           budget_tris=10000)

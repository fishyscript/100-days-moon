"""Lancer: the RifleAlien body. Mid build, a bone crest, a chitin cannon fused to the right forearm."""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import alien_kit as ak  # noqa: E402

F = ak.F
LEG_H, TORSO_H, HEAD_H = 2.5, 2.5, 1.2
TORSO_Z0 = LEG_H
TORSO_TOP = TORSO_Z0 + TORSO_H
TORSO_C = (0, 0, TORSO_Z0 + TORSO_H / 2)


def build(site, rig):
    root = F((0, 0, 0))
    rig.set_root((0, 0, TORSO_C[2]), (2.4, 1.2, 2.5))

    chest = rig.part("Torso", "Chitin")
    ak.segment(chest, root, [(TORSO_Z0 + .05, 1.7, 1.15, .45), (TORSO_Z0 + 1.1, 2.2, 1.5, .5),
                             (TORSO_Z0 + 2.0, 2.5, 1.7, .55, 0, -.15), (TORSO_TOP, 2.2, 1.5, .5, 0, -.25)])
    flesh = rig.part("Torso", "Flesh", "Under")
    ak.segment(flesh, root, [(TORSO_Z0 - .1, 1.5, 1.0, .4), (TORSO_Z0 + .7, 1.6, 1.1, .4)])
    plates = rig.part("Torso", "ChitinLight", "Plates")
    for sx in (-1, 1):
        pf = root.child((sx * 1.1, -.25, TORSO_TOP - .1)).tilted((0, 1, 0), sx * -22)
        pf.box(plates, (0, 0, .05), (1.0, 1.4, .5), .14)
    # back sac: a crimson-dark bulge with glowing pores
    sac = rig.part("Torso", "CrimsonDark", "Sac")
    ak.segment(sac, root.child((0, 1.0, 0)), [(TORSO_Z0 + .5, 1.2, .7, .3), (TORSO_Z0 + 1.3, 1.7, 1.1, .4), (TORSO_Z0 + 2.3, 1.1, .7, .3)])
    pores = rig.part("Torso", "Crimson", "Pores")
    for (x, z) in ((-.4, TORSO_Z0 + 1.0), (.35, TORSO_Z0 + 1.4), (-.1, TORSO_Z0 + 1.9)):
        pores.box(root.p(x, 1.6, z), (.22, .1, .22), .03)
    core = rig.part("Torso", "Crimson", "Core")
    core.box(root.p(0, -.92, TORSO_Z0 + 1.6), (.5, .12, .7), .03)

    # head: wedge with a tall bone crest and a single wide visor slit
    hz = TORSO_TOP + HEAD_H / 2
    head = rig.part("Head", "Chitin")
    rings = []
    for y, w, h, zc in ((-1.0, .5, .4, hz - .15), (-.6, 1.1, .85, hz - .05), (0, 1.4, 1.15, hz), (.7, 1.1, .95, hz + .05), (1.2, .4, .4, hz + .1)):
        rings.append([(x, y, z) for x, z in ak.k.chamfer_outline(-w / 2, w / 2, zc - h / 2, zc + h / 2, min(w, h) * .4)])
    root.loft(head, rings, cap=True, smooth=True)
    crest = rig.part("Head", "Bone", "Crest")
    crest_rings = []
    for y, h, zc in ((-.5, .3, hz + .5), (.0, 1.3, hz + .9), (.6, 1.1, hz + .95), (1.1, .4, hz + .6)):
        crest_rings.append([(x, y, z) for x, z in ak.k.chamfer_outline(-.1, .1, zc - h / 2, zc + h / 2, .05)])
    root.loft(crest, crest_rings, cap=True, smooth=True)
    visor = rig.part("Head", "Crimson", "Visor")
    visor.box(root.p(0, -.88, hz + .02), (1.0, .12, .16), .0)

    arm_c_z = TORSO_C[2]
    for side, name in ((-1, "LeftArm"), (1, "RightArm")):
        arm = rig.part(name, "Chitin")
        x = side * (1.1 + .45)
        ak.limb(arm, root, (x, 0, arm_c_z + 1.35), (x, -.3, arm_c_z - 1.35), .9, .7, .9, .7, knee=(x, .25, arm_c_z - .05))
        pads = rig.part(name, "ChitinLight", "Pads")
        pads.box(root.p(x + side * .22, -.1, arm_c_z + .95), (.5, .85, .9), .12)
        if side < 0:
            claws = rig.part(name, "Bone", "Claws")
            for dx in (-.2, 0, .2):
                ak.taper(claws, root, (x + dx, -.35, arm_c_z - 1.3), (x + dx * 1.6, -.9, arm_c_z - 1.9), .08, .02, 5)
    rig.joint("RootJoint", "HumanoidRootPart", "Torso", TORSO_C)
    rig.joint("Neck", "Torso", "Head", (0, 0, TORSO_TOP))
    rig.joint("Right Shoulder", "Torso", "Right Arm", (1.1, 0, arm_c_z + .95))
    rig.joint("Left Shoulder", "Torso", "Left Arm", (-1.1, 0, arm_c_z + .95))

    # cannon fused to the right forearm: chitin tube pointing down at rest (forward when the arm is raised)
    x = 1.1 + .45
    tip = (x + .15, -.55, arm_c_z - 2.55)
    cannon = rig.equip("CannonHandle", "Right Arm", "Chitin", muzzle=(tip, (0, 0, -1)))
    cf = F((x + .15, -.55, arm_c_z - .9))
    cf.cylinder(cannon, (0, 0, -.3), .5, 2.3, (0, 0, 1), 12, .08, smooth=True)
    cf.cylinder(cannon, (0, 0, -1.55), .62, .5, (0, 0, 1), 12, .08, smooth=True)
    cf.cylinder(cannon, (0, 0, .75), .62, .4, (0, 0, 1), 12, .08, smooth=True)
    bands = rig.equip_detail("Crimson", "Bands")
    for z in (-1.05, -.45, .15):
        cf.cylinder(bands, (0, 0, z), .54, .12, (0, 0, 1), 12, 0, smooth=True)
    bore = rig.equip_detail("CrimsonDark", "Bore")
    cf.cylinder(bore, (0, 0, -1.72), .42, .2, (0, 0, 1), 12, 0, smooth=True)
    prongs = rig.equip_detail("Bone", "Prongs")
    for sx in (-1, 1):
        ak.taper(prongs, cf, (sx * .45, -.1, -1.3), (sx * .7, -.2, -2.1), .12, .03, 5)

    for side, name in ((-1, "LeftLeg"), (1, "RightLeg")):
        leg = rig.part(name, "Chitin")
        x = side * .65
        ak.limb(leg, root, (x, 0, LEG_H), (x, -.2, 0), .9, .8, .85, 1.2, knee=(x, .4, LEG_H * .5))
        toes = rig.part(name, "Bone", "Toes")
        for dx in (-.2, .2):
            ak.taper(toes, root, (x + dx, -.55, .25), (x + dx * 1.5, -1.15, .05), .09, .03, 5)
        rig.joint(("Left" if side < 0 else "Right") + " Hip", "Torso", "Left Leg" if side < 0 else "Right Leg", (x, 0, LEG_H))


if __name__ == "__main__":
    ak.run(build, folder=HERE, prefix="ALN", stem="Lancer", name="RifleAlien", import_name="Alien_Lancer",
           display_name="RIFLE ALIEN", title="Lancer (RifleAlien body)",
           notes=("Mid-build chitin body with a crimson-dark back sac and glowing pores, a wedge head with a tall bone "
                  "crest and a wide crimson visor, a clawed left arm and a chitin cannon fused to the right forearm "
                  "(the CannonHandle; its Muzzle attachment sits at the bore). The cannon points down at rest and forward "
                  "when the R6 tool-hold clip raises the arm."),
           budget_tris=9000)

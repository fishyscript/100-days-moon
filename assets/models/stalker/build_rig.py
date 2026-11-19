"""Joint hierarchy for the Stalker's rigid segments (run after build_segments.py).

Run in Blender with stalker.blend open:
    exec(open(r"<repo>/assets/models/stalker/build_rig.py").read(), {"__name__": "__main__"})

Writes rig-Stalker.json. Pivots sit at the centre of each cut, except the
shoulders and hips, which rotate about their maroon joint-band centres (the
ball of the joint) rather than the cut, which is off to one side.
"""
import importlib
import os
import sys

import bpy

HERE = r"C:\Users\sreek\100-days-moon\assets\models\stalker"
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
if KIT not in sys.path:
    sys.path.insert(0, KIT)
import rig_lib  # noqa: E402

importlib.reload(rig_lib)

JOINTS = {
    "Root": ("RootPart", "LowerTorso"),
    "Waist": ("LowerTorso", "UpperTorso"),
    "Neck": ("UpperTorso", "Neck"),
    "HeadTilt": ("Neck", "Head"),
}
for _s in ("R", "L"):
    JOINTS.update({
        f"Shoulder_{_s}": ("UpperTorso", f"ArmUpper_{_s}"),
        f"Elbow_{_s}": (f"ArmUpper_{_s}", f"ArmLower_{_s}"),
        f"Wrist_{_s}": (f"ArmLower_{_s}", f"Hand_{_s}"),
        f"Finger1_{_s}": (f"Hand_{_s}", f"Finger1_{_s}"),
        f"Finger2_{_s}": (f"Hand_{_s}", f"Finger2_{_s}"),
        f"Thumb_{_s}": (f"Hand_{_s}", f"Thumb_{_s}"),
        f"Hip_{_s}": ("LowerTorso", f"Thigh_{_s}"),
        f"Knee_{_s}": (f"Thigh_{_s}", f"Shin_{_s}"),
        f"Ankle_{_s}": (f"Shin_{_s}", f"Shank_{_s}"),
        f"Toe_{_s}": (f"Shank_{_s}", f"Foot_{_s}"),
    })

# Maroon band centres (build_segments.py comments) for the ball joints.
OVERRIDES = {
    "Shoulder_R": (1.08, -0.46, 7.99), "Shoulder_L": (-1.09, -0.47, 7.99),
    "Hip_R": (0.47, 0.68, 5.5), "Hip_L": (-0.47, 0.73, 5.48),
}
ROOT_PIVOT = (0.0, 0.55, 5.9)  # middle of the pelvis, between the hips and the waist


def build():
    if "STK_Body" in bpy.data.objects:  # the mesh left after all cuts is the pelvis
        bpy.data.objects["STK_Body"].name = "STK_LowerTorso"
    return rig_lib.build("Stalker", "STK_", "SRIG_", JOINTS, ROOT_PIVOT, OVERRIDES,
                         os.path.join(HERE, "rig-Stalker.json"))


if __name__ == "__main__":
    build()

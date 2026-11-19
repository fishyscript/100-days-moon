"""Rebuild the Stalker's rigid segments from the imported source mesh.

Run in Blender with stalker.blend open:
    exec(open(r"<repo>/assets/models/stalker/build_segments.py").read(), {"__name__": "__main__"})

Source: the image-to-3D mesh `output_source` (kept hidden, never edited).
Steps: weld UV-split vertices, scale to HEIGHT_STUDS tall with the feet on the
ground and the body centred, decimate, then cut along CUTS in order. The mesh
already reads as armour segments with maroon joint bands, so cuts sit in the
bands. Tools are in ../creature-kit.
"""
import importlib
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

HERE = r"C:\Users\sreek\100-days-moon\assets\models\stalker"
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
if KIT not in sys.path:
    sys.path.insert(0, KIT)
import segment_lib as S  # noqa: E402

importlib.reload(S)

PREFIX = "STK_"
HEIGHT_STUDS = 10.0  # twice a player; concept prompt "very tall and thin, about 10 units"
DECIMATE_RATIO = 0.62
JOINT_RGB = (0.386, 0.238, 0.314)  # median colour of the maroon joint bands; every cut sits in one

def _n(v):
    v = np.array(v, float)
    return tuple(float(x) for x in v / np.linalg.norm(v))


def _at(p, d, t):
    """Point t studs along bone direction d from joint band centre p."""
    return tuple(float(x) for x in np.array(p, float) + t * np.array(_n(d)))


# Joint band centres were found on 2026-11-18 by grouping maroon-textured
# vertices; bone directions run from each band to the next. Planes sit just past
# the band where a section scan (S.section_loops) gave one closed loop. The mesh
# isn't symmetric, so left and right are measured separately.
_HIP_R, _HIP_L = (0.39, -0.3, -0.87), (-0.4, -0.32, -0.86)
_NECK = (0, -0.82, 0.58)
_ELBOW_R, _ELBOW_L = (0.22, -0.53, -0.82), (-0.23, -0.52, -0.82)
_WRIST_R, _WRIST_L = (0.15, -0.27, -0.95), (-0.12, -0.27, -0.96)
_THUMB_R, _THUMB_L = (0.15, -0.27, -0.95), (-0.15, -0.27, -0.95)
_KNEE_R, _KNEE_L = (-0.03, 0.82, -0.56), (0.02, 0.8, -0.59)
_ANKLE_R, _ANKLE_L = (0.24, -0.23, -0.94), (-0.23, -0.22, -0.95)
_HEAD = (0, -0.36, 0.93)  # along the head's sloping underside, so only the neck tube is cut

# (source, new part, plane point, plane normal, seed in the new part, cut box, keep box)
CUTS = [
    # Arms off at the armpit: a vertical plane clear of the shoulder plate.
    ("STK_Body", "STK_ArmUpper_R", (1.15, 0, 0), (1, 0, 0), (2.4, -0.8, 4.3),
     ((1.0, 1.6), (-0.95, 0.15), (6.8, 8.3)), ((1.05, 3.4), (-2.4, 0.6), (-0.1, 8.4))),
    ("STK_Body", "STK_ArmUpper_L", (-1.15, 0, 0), (-1, 0, 0), (-2.4, -0.8, 4.3),
     ((-1.6, -1.0), (-0.95, 0.15), (6.8, 8.3)), ((-3.4, -1.05), (-2.4, 0.6), (-0.1, 8.4))),
    # Legs off at the hip (the box must reach the back of the thigh at x 1.05-1.3).
    ("STK_Body", "STK_Thigh_R", _at((0.47, 0.68, 5.5), _HIP_R, 0.25), _n(_HIP_R), (0.9, 0.4, 4.6),
     ((0.15, 1.5), (0.0, 1.4), (4.6, 5.9)), ((0.15, 2.4), (-0.4, 2.4), (-0.1, 5.9))),
    ("STK_Body", "STK_Thigh_L", _at((-0.47, 0.73, 5.48), _HIP_L, 0.25), _n(_HIP_L), (-0.9, 0.4, 4.6),
     ((-1.5, -0.15), (0.0, 1.4), (4.6, 5.9)), ((-2.4, -0.15), (-0.4, 2.4), (-0.1, 5.9))),
    # Neck (with the head for now) off the chest, then chest off the pelvis at the waist.
    ("STK_Body", "STK_Neck", _at((0, -0.75, 8.3), _NECK, 0.25), _n(_NECK), (0, -1.8, 9.5),
     ((-0.45, 0.45), (-1.25, -0.6), (8.15, 8.95)), ((-1.3, 1.3), (-2.6, 0.1), (8.0, 10.1))),
    ("STK_Body", "STK_UpperTorso", (0, 0.4, 6.45), (0, 0, 1), (0, 0, 7.5),
     ((-0.9, 0.9), (-0.3, 1.4), (6.2, 6.7)), ((-1.6, 1.6), (-1.3, 1.4), (6.3, 9.0))),
    ("STK_Neck", "STK_Head", (0, -1.1, 8.7), _n(_HEAD), (0, -1.5, 9.6), None, ((-0.7, 0.7), (-2.4, 0.1), (8.3, 10.1))),
    # Elbows and wrists.
    ("STK_ArmUpper_R", "STK_ArmLower_R", _at((2.02, 0.02, 5.65), _ELBOW_R, 0.1), _n(_ELBOW_R), (2.4, -0.9, 4.3), None, None),
    ("STK_ArmUpper_L", "STK_ArmLower_L", _at((-2.03, 0.01, 5.67), _ELBOW_L, 0.1), _n(_ELBOW_L), (-2.4, -0.9, 4.3), None, None),
    ("STK_ArmLower_R", "STK_Hand_R", (2.7, -1.65, 3.07), _n(_WRIST_R), (2.8, -1.9, 2.2), None, None),
    ("STK_ArmLower_L", "STK_Hand_L", (-2.75, -1.65, 3.07), _n(_WRIST_L), (-2.85, -1.9, 2.2), None, None),
    # Fingers first (their tips hook back towards the palm), then the thumbs.
    ("STK_Hand_R", "STK_Finger1_R", (2.8, -1.9, 1.42), _n(_WRIST_R), (2.7, -2.08, 1.0),
     ((2.55, 2.885), (-2.3, -1.85), (1.25, 1.6)), ((2.3, 3.0), (-2.4, -1.1), (-0.1, 1.65))),
    ("STK_Hand_R", "STK_Finger2_R", (2.8, -1.9, 1.42), _n(_WRIST_R), (3.07, -1.98, 1.0),
     ((2.885, 3.25), (-2.2, -1.75), (1.25, 1.6)), ((2.75, 3.35), (-2.3, -1.1), (-0.1, 1.65))),
    ("STK_Hand_R", "STK_Thumb_R", (2.4, -1.85, 1.6), _n(_THUMB_R), (2.35, -1.85, 1.2),
     ((2.2, 2.56), (-2.05, -1.7), (1.4, 1.75)), ((2.15, 2.7), (-2.1, -1.1), (-0.1, 1.95))),
    ("STK_Hand_L", "STK_Finger1_L", (-2.85, -1.9, 1.45), _n(_WRIST_L), (-2.72, -2.08, 1.0),
     ((-2.88, -2.55), (-2.3, -1.85), (1.25, 1.65)), ((-3.0, -2.3), (-2.4, -1.1), (-0.1, 1.7))),
    ("STK_Hand_L", "STK_Finger2_L", (-2.85, -1.9, 1.45), _n(_WRIST_L), (-3.06, -1.98, 1.0),
     ((-3.25, -2.88), (-2.2, -1.75), (1.25, 1.65)), ((-3.35, -2.75), (-2.3, -1.1), (-0.1, 1.7))),
    ("STK_Hand_L", "STK_Thumb_L", (-2.4, -1.85, 1.6), _n(_THUMB_L), (-2.36, -1.85, 1.2),
     ((-2.56, -2.2), (-2.05, -1.7), (1.4, 1.75)), ((-2.7, -2.15), (-2.1, -1.1), (-0.1, 1.95))),
    # Knees, the high ankle between shin and long foot bone, and the foot.
    ("STK_Thigh_R", "STK_Shin_R", _at((1.27, 0.07, 3.74), _KNEE_R, 0.25), _n(_KNEE_R), (1.2, 1.4, 2.9), None, None),
    ("STK_Thigh_L", "STK_Shin_L", _at((-1.28, 0.09, 3.76), _KNEE_L, 0.25), _n(_KNEE_L), (-1.2, 1.4, 2.9), None, None),
    ("STK_Shin_R", "STK_Shank_R", _at((1.21, 1.91, 2.48), _ANKLE_R, 0.25), _n(_ANKLE_R), (1.5, 1.6, 1.2), None, None),
    ("STK_Shin_L", "STK_Shank_L", _at((-1.24, 1.88, 2.44), _ANKLE_L, 0.25), _n(_ANKLE_L), (-1.5, 1.6, 1.2), None, None),
    ("STK_Shank_R", "STK_Foot_R", (0, 0, 0.62), (0, 0, -1), (1.75, 0.6, 0.1), None, ((1.2, 2.4), (0.1, 2.4), (-0.1, 0.7))),
    ("STK_Shank_L", "STK_Foot_L", (0, 0, 0.62), (0, 0, -1), (-1.75, 0.6, 0.1), None, ((-2.4, -1.2), (0.1, 2.4), (-0.1, 0.7))),
]


def reset_body():
    for o in list(bpy.data.objects):
        if o.name.startswith(PREFIX):
            bpy.data.objects.remove(o)
    for me in list(bpy.data.meshes):
        if me.name.startswith(PREFIX) and me.users == 0:
            bpy.data.meshes.remove(me)
    S._cap_uv = {}
    src = bpy.data.objects["output_source"]
    src.hide_set(True)
    src.hide_render = True
    me = src.data.copy()
    me.name = PREFIX + "Body"
    body = bpy.data.objects.new(PREFIX + "Body", me)
    bpy.context.scene.collection.objects.link(body)

    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()

    co = np.array([v.co[:] for v in me.vertices])
    scale = HEIGHT_STUDS / (co[:, 2].max() - co[:, 2].min())
    centre = ((co[:, 0].max() + co[:, 0].min()) / 2, (co[:, 1].max() + co[:, 1].min()) / 2, co[:, 2].min())
    me.transform(Matrix.Translation([-c for c in centre]))
    me.transform(Matrix.Scale(scale, 4))

    mod = body.modifiers.new("dec", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = DECIMATE_RATIO
    mod.use_collapse_triangulate = True
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.modifier_apply(modifier="dec")
    return body


def run(cuts=None):
    reset_body()
    failed = []
    for cut in cuts if cuts is not None else CUTS:
        try:
            S.cut(*cut[:7], **{"cap_rgb": JOINT_RGB, **(cut[7] if len(cut) > 7 else {})})
        except RuntimeError as err:
            failed.append(str(err))
            print("CUT FAILED:", err)
    S.report(PREFIX)
    return failed


if __name__ == "__main__":
    run()

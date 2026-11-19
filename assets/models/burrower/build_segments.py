"""Rebuild the Burrower's rigid segments from the imported source mesh.

Run in Blender with burrower.blend open:
    exec(open(r"<repo>/assets/models/burrower/build_segments.py").read(), {"__name__": "__main__"})

Source: the image-to-3D mesh `output_unwrapped` (kept hidden, never edited).
Steps: weld UV-split vertices, scale to 8 studs long with feet on the ground,
decimate by half, then cut along CUTS in order (tools in ../creature-kit).
"""
import importlib
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

HERE = r"C:\Users\sreek\100-days-moon\assets\models\burrower"
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
if KIT not in sys.path:
    sys.path.insert(0, KIT)
import segment_lib as S  # noqa: E402

importlib.reload(S)

LENGTH_STUDS = 8.0
DECIMATE_RATIO = 0.5  # about 3,700 triangles before caps; caps add roughly 2,000

# (source, new part, plane point, plane normal, seed inside the new part, cut box, keep box[, options])
# The cut box limits which faces the plane may cut; the keep box is where the
# new part must stay. Boxes are ((xmin,xmax),(ymin,ymax),(zmin,zmax)) or None.
# Positions were measured on 2026-11-18 from ortho renders and section scans
# (S.section_loops); the mesh isn't symmetric, so left and right differ.
_HIP = (0.7071, 0.0, -0.7071)  # 45 degrees, outward and down: legs hang below the body
_WRIST = (0.0, -0.8822, -0.4709)  # along the forearm, which points forward and down
_MOUTH = {"cap_rgb": S.MOUTH_RGB, "cap_matte": False}  # the jaw cut shows inside the mouth

CUTS = [
    # Front arms off at the shoulder (only the shoulder faces are cut).
    ("BUR_Body", "BUR_ArmUpper_R", (1.15, 0, 0), (1, 0, 0), (1.8, -2.6, 0.8),
     ((0.95, 3.0), (-2.25, -0.85), (0.85, 1.75)), ((0.9, 3.0), (-4.2, -0.8), (-0.1, 1.8))),
    ("BUR_Body", "BUR_ArmUpper_L", (-1.15, 0, 0), (-1, 0, 0), (-1.8, -2.6, 0.8),
     ((-3.0, -0.95), (-2.25, -0.85), (0.85, 1.75)), ((-3.0, -0.9), (-4.2, -0.8), (-0.1, 1.8))),
    # Legs off at the hip with a 45-degree plane.
    ("BUR_Body", "BUR_MidThigh_R", (1.1, 0.25, 0.9), _HIP, (1.3, 0.25, 0.2),
     ((0.8, 1.4), (-0.15, 0.75), (0.55, 1.2)), ((0.75, 1.7), (-0.2, 0.8), (-0.1, 1.25))),
    ("BUR_Body", "BUR_MidThigh_L", (-1.1, 0.25, 0.9), (-_HIP[0], 0, _HIP[2]), (-1.3, 0.25, 0.2),
     ((-1.4, -0.8), (-0.1, 0.75), (0.6, 1.2)), ((-1.7, -0.75), (-0.2, 0.8), (-0.1, 1.25))),
    ("BUR_Body", "BUR_RearThigh_R", (0.95, 2.0, 0.85), _HIP, (1.15, 2.0, 0.2),
     ((0.6, 1.2), (1.5, 2.25), (0.5, 1.1)), ((0.6, 1.6), (1.45, 2.5), (-0.1, 1.15))),
    ("BUR_Body", "BUR_RearThigh_L", (-0.95, 2.0, 0.85), (-_HIP[0], 0, _HIP[2]), (-1.15, 2.0, 0.2),
     ((-1.2, -0.7), (1.6, 2.2), (0.6, 1.1)), ((-1.6, -0.65), (1.45, 2.5), (-0.1, 1.15))),
    # Body along the gaps between back plates (low points of the dorsal profile).
    ("BUR_Body", "BUR_Head", (0, -2.02, 0), (0, -1, 0), (0, -3.0, 2.3), None, ((-3, 3), (-4.3, -1.8), (-0.5, 3.5))),
    ("BUR_Body", "BUR_Chest", (0, -0.75, 0), (0, -1, 0), (0, -1.4, 2.5), None, ((-3, 3), (-2.2, -0.55), (-0.5, 3.5))),
    ("BUR_Body", "BUR_Tail2", (0, 3.10, 0), (0, 1, 0), (0, 3.5, 0.9), None, ((-3, 3), (2.9, 4.3), (-0.5, 3.5))),
    ("BUR_Body", "BUR_Tail1", (0, 2.55, 0), (0, 1, 0), (0, 2.8, 1.2), None, ((-3, 3), (2.35, 3.3), (-0.5, 3.5))),
    ("BUR_Body", "BUR_Abdomen3", (0, 1.85, 0), (0, 1, 0), (0, 2.2, 1.5), None, ((-3, 3), (1.65, 2.75), (-0.5, 3.5))),
    ("BUR_Body", "BUR_Abdomen2", (0, 1.20, 0), (0, 1, 0), (0, 1.5, 1.8), None, ((-3, 3), (1.0, 2.05), (-0.5, 3.5))),
    ("BUR_Body", "BUR_Abdomen1", (0, 0.30, 0), (0, 1, 0), (0, 0.75, 2.2), None, ((-3, 3), (0.1, 1.4), (-0.5, 3.5))),
    # Lower jaw: plane through the hinge and the open mouth.
    ("BUR_Head", "BUR_Jaw", (0, -2.1, 1.71), (0, 0.21, -1.5), (0, -3.3, 1.15), None,
     ((-1, 1), (-4.1, -1.9), (0.9, 1.95)), _MOUTH),
    # Elbows and wrists (the left elbow sits slightly forward to miss a forearm corner).
    ("BUR_ArmUpper_R", "BUR_ArmFore_R", (0, -1.9, 0), (0, -1, 0), (1.7, -2.6, 0.8), None, None),
    ("BUR_ArmFore_R", "BUR_Claws_R", (1.75, -3.15, 0.5), _WRIST, (1.8, -3.7, 0.15), None, None),
    ("BUR_ArmUpper_L", "BUR_ArmFore_L", (0, -1.85, 0), (0, -1, 0), (-1.7, -2.6, 0.8), None, None),
    ("BUR_ArmFore_L", "BUR_Claws_L", (-1.75, -3.15, 0.5), _WRIST, (-1.8, -3.7, 0.15), None, None),
]
# Knees at z 0.52 and ankles at z 0.22 on all four legs.
for _leg, _y in (("Mid", 0.3), ("Rear", 2.15)):
    for _side, _s in (("R", 1), ("L", -1)):
        CUTS.append((f"BUR_{_leg}Thigh_{_side}", f"BUR_{_leg}Shin_{_side}", (0, 0, 0.52), (0, 0, -1), (_s * 1.2, _y, 0.1), None, None))
        CUTS.append((f"BUR_{_leg}Shin_{_side}", f"BUR_{_leg}Foot_{_side}", (0, 0, 0.22), (0, 0, -1), (_s * 1.2, _y, 0.05), None, None))


def mirror_x(cut):
    src, new, co, no, seed, box, keep = cut[:7]
    flip = lambda name: name[:-2] + "_L" if name.endswith("_R") else name
    flip_box = lambda b: None if b is None else ((-b[0][1], -b[0][0]), b[1], b[2])
    return (flip(src), flip(new), (-co[0], co[1], co[2]), (-no[0], no[1], no[2]),
            (-seed[0], seed[1], seed[2]), flip_box(box), flip_box(keep))


def reset_body():
    for o in list(bpy.data.objects):
        if o.name.startswith("BUR_"):
            bpy.data.objects.remove(o)
    for me in list(bpy.data.meshes):
        if me.name.startswith("BUR_") and me.users == 0:
            bpy.data.meshes.remove(me)
    S._cap_uv = {}
    src = bpy.data.objects["output_unwrapped"]
    src.hide_set(True)
    src.hide_render = True
    me = src.data.copy()
    me.name = "BUR_Body"
    body = bpy.data.objects.new("BUR_Body", me)
    bpy.context.scene.collection.objects.link(body)

    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()

    co = np.array([v.co[:] for v in me.vertices])
    scale = LENGTH_STUDS / (co[:, 1].max() - co[:, 1].min())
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
            S.cut(*cut[:7], **(cut[7] if len(cut) > 7 else {}))
        except RuntimeError as err:
            failed.append(str(err))
            print("CUT FAILED:", err)
    S.report("BUR_")
    return failed


if __name__ == "__main__":
    run()

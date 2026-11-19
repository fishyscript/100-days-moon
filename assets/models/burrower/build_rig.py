"""Joint hierarchy for the Burrower's rigid segments (run after build_segments.py).

Run in Blender with burrower.blend open:
    exec(open(r"<repo>/assets/models/burrower/build_rig.py").read(), {"__name__": "__main__"})

Each part hangs from an empty at its joint pivot, world-aligned like the alien
kit (rig.create_empties), so animation channels are plain local rotations. A
pivot defaults to the centroid of the cap where the child was cut from its
parent; PIVOT_OVERRIDES moves hinges that shouldn't sit at a cap centre.
Writes rig-Burrower.json beside this file (Blender axes: +X right, -Y front,
+Z up, 1 BU = 1 stud).
"""
import json
import os

import bpy
import numpy as np
from mathutils import Vector

HERE = r"C:\Users\sreek\100-days-moon\assets\models\burrower"

# joint name: (parent part, child part). Parts are the BUR_<name> meshes.
JOINTS = {
    "Root": ("RootPart", "Torso"),
    "Spine1": ("Torso", "Chest"),
    "Neck": ("Chest", "Head"),
    "JawHinge": ("Head", "Jaw"),
    "Spine2": ("Torso", "Abdomen1"),
    "Spine3": ("Abdomen1", "Abdomen2"),
    "Spine4": ("Abdomen2", "Abdomen3"),
    "Tail1": ("Abdomen3", "Tail1"),
    "Tail2": ("Tail1", "Tail2"),
}
for _side in ("R", "L"):
    JOINTS.update({
        f"Shoulder_{_side}": ("Chest", f"ArmUpper_{_side}"),
        f"Elbow_{_side}": (f"ArmUpper_{_side}", f"ArmFore_{_side}"),
        f"Wrist_{_side}": (f"ArmFore_{_side}", f"Claws_{_side}"),
        f"MidHip_{_side}": ("Torso", f"MidThigh_{_side}"),
        f"MidKnee_{_side}": (f"MidThigh_{_side}", f"MidShin_{_side}"),
        f"MidAnkle_{_side}": (f"MidShin_{_side}", f"MidFoot_{_side}"),
        f"RearHip_{_side}": ("Abdomen3", f"RearThigh_{_side}"),
        f"RearKnee_{_side}": (f"RearThigh_{_side}", f"RearShin_{_side}"),
        f"RearAnkle_{_side}": (f"RearShin_{_side}", f"RearFoot_{_side}"),
    })

# The jaw swings from the back of the mouth, not the middle of its cut.
PIVOT_OVERRIDES = {"JawHinge": (0.0, -2.15, 1.70)}
ROOT_PIVOT_FROM = "Spine1"  # the root sits on the spine line, under the torso


def _mesh(part):
    return bpy.data.objects[f"BUR_{part}"]


def _shared_cap_centroid(parent, child, eps=2e-3):
    """Area-weighted centroid of the child's faces that touch the parent's surface.

    Caps on both sides of a cut are coplanar and coincident, so a child face
    whose centre lies on one of the parent's faces is part of that cut.
    """
    pc = _mesh(parent)
    cc = _mesh(child)
    pm, cm = pc.data, cc.data
    planes = [(Vector(p.normal), Vector(p.center)) for p in pm.polygons]
    normals = np.array([n[:] for n, _ in planes])
    centres = np.array([c[:] for _, c in planes])
    total, acc = 0.0, np.zeros(3)
    for f in cm.polygons:
        c = np.array(f.center[:])
        n = np.array(f.normal[:])
        # parent cap faces point the opposite way and share the plane
        facing = normals @ n < -0.999
        if not facing.any():
            continue
        dist = np.abs(((c - centres[facing]) * normals[facing]).sum(axis=1))
        if dist.min() < eps:
            total += f.area
            acc += c * f.area
    if total == 0:
        raise RuntimeError(f"no shared cap between {parent} and {child}")
    return acc / total


def pivots():
    out = {}
    for joint, (parent, child) in JOINTS.items():
        if joint in PIVOT_OVERRIDES:
            out[joint] = np.array(PIVOT_OVERRIDES[joint], float)
        elif parent == "RootPart":
            continue
        else:
            out[joint] = _shared_cap_centroid(parent, child)
    spine = out[ROOT_PIVOT_FROM]
    torso_co = np.array([v.co[:] for v in _mesh("Torso").data.vertices])
    out["Root"] = np.array([0.0, torso_co[:, 1].mean(), spine[2]])
    return out


def build():
    for o in list(bpy.data.objects):
        if o.name.startswith("RIG_"):
            bpy.data.objects.remove(o)
    # Torso is the mesh left after all cuts; rename once so names match parts.
    if "BUR_Body" in bpy.data.objects:
        bpy.data.objects["BUR_Body"].name = "BUR_Torso"
    for o in bpy.data.objects:
        if o.name.startswith("BUR_"):
            o.parent = None
            o.location = (0, 0, 0)
            o.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()

    piv = pivots()
    empties = {}
    root = bpy.data.objects.new("RIG_RootPart", None)
    bpy.context.scene.collection.objects.link(root)
    root.empty_display_type = "CUBE"
    root.empty_display_size = 0.3
    root.location = piv["Root"]
    empties["RootPart"] = (root, piv["Root"])

    pending = dict(JOINTS)
    while pending:
        for joint, (parent, child) in list(pending.items()):
            if parent not in empties:
                continue
            p_obj, p_piv = empties[parent]
            e = bpy.data.objects.new(f"RIG_{child}", None)
            bpy.context.scene.collection.objects.link(e)
            e.empty_display_type = "PLAIN_AXES"
            e.empty_display_size = 0.25
            e.rotation_mode = "XYZ"
            e["joint"] = joint
            e.parent = p_obj
            e.location = piv[joint] - p_piv  # world-aligned frames: local = pivot difference
            e["rest_location"] = list(e.location)
            empties[child] = (e, piv[joint])
            del pending[joint]
    bpy.context.view_layer.update()
    for part, (e, _) in empties.items():
        if part == "RootPart":
            continue
        mesh = _mesh(part)
        world = mesh.matrix_world.copy()
        mesh.parent = e
        mesh.matrix_world = world
    bpy.context.view_layer.update()

    rig = {
        "schema": "creature-rig-1",
        "body": "Burrower",
        "axis_convention": "Right +X; front -Y; up +Z. One Blender unit = one stud.",
        "rootPart": {"position": piv["Root"].round(4).tolist()},
        "joints": {j: {"part0": p, "part1": c, "position": piv[j].round(4).tolist()} for j, (p, c) in JOINTS.items()},
        "parts": {},
    }
    for part in [c for _, c in JOINTS.values()]:
        me = _mesh(part).data
        co = np.array([v.co[:] for v in me.vertices])
        rig["parts"][part] = {"mesh": f"BUR_{part}", "triangles": len(me.polygons),
                              "min": co.min(0).round(3).tolist(), "max": co.max(0).round(3).tolist()}
    with open(os.path.join(HERE, "rig-Burrower.json"), "w", encoding="utf-8") as fh:
        json.dump(rig, fh, indent=1)
    for j in JOINTS:
        print(f"{j:14s} {np.round(piv[j], 3)}")
    print("parts", len(rig["parts"]), "triangles", sum(p["triangles"] for p in rig["parts"].values()))
    return empties


if __name__ == "__main__":
    build()

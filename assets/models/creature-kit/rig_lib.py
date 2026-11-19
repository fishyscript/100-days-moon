"""Empties-based joint rig for rigid creature segments (shared kit).

Each part mesh hangs from a world-aligned empty at its joint pivot, as in the
alien kit's rig.create_empties, so animation channels are plain local
rotations. A pivot defaults to the area-weighted centroid of the cap the child
shares with its parent; overrides move hinges that shouldn't sit at a cap centre.
Writes a creature-rig-1 JSON (Blender axes: +X right, -Y front, +Z up,
1 BU = 1 stud). The Burrower's build_rig.py predates this module.
"""
import json

import bpy
import numpy as np
from mathutils import Vector


def shared_cap_centroid(parent_obj, child_obj, eps=2e-3):
    """Centroid of the child's faces that lie on (and face away from) a parent face."""
    pm, cm = parent_obj.data, child_obj.data
    normals = np.array([p.normal[:] for p in pm.polygons])
    centres = np.array([p.center[:] for p in pm.polygons])
    total, acc = 0.0, np.zeros(3)
    for f in cm.polygons:
        c = np.array(f.center[:])
        n = np.array(f.normal[:])
        facing = normals @ n < -0.999
        if not facing.any():
            continue
        dist = np.abs(((c - centres[facing]) * normals[facing]).sum(axis=1))
        if dist.min() < eps:
            total += f.area
            acc += c * f.area
    if total == 0:
        raise RuntimeError(f"no shared cap between {parent_obj.name} and {child_obj.name}")
    return acc / total


def build(body, mesh_prefix, rig_prefix, joints, root_pivot, overrides=None, out_json=None):
    """joints: {name: (parent part, child part)}; the root joint's parent is 'RootPart'."""
    overrides = overrides or {}
    for o in list(bpy.data.objects):
        if o.name.startswith(rig_prefix):
            bpy.data.objects.remove(o)
    mesh = lambda part: bpy.data.objects[mesh_prefix + part]
    for o in bpy.data.objects:
        if o.name.startswith(mesh_prefix) and o.type == "MESH":
            o.parent = None
            o.location = (0, 0, 0)
            o.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()

    piv = {}
    for joint, (parent, child) in joints.items():
        if joint in overrides:
            piv[joint] = np.array(overrides[joint], float)
        elif parent == "RootPart":
            piv[joint] = np.array(root_pivot, float)
        else:
            piv[joint] = shared_cap_centroid(mesh(parent), mesh(child))

    empties = {}
    root_joint = next(j for j, (p, _) in joints.items() if p == "RootPart")
    root = bpy.data.objects.new(rig_prefix + "RootPart", None)
    bpy.context.scene.collection.objects.link(root)
    root.empty_display_type = "CUBE"
    root.empty_display_size = 0.3
    root.location = piv[root_joint]
    empties["RootPart"] = (root, piv[root_joint])
    pending = dict(joints)
    while pending:
        progressed = False
        for joint, (parent, child) in list(pending.items()):
            if parent not in empties:
                continue
            p_obj, p_piv = empties[parent]
            e = bpy.data.objects.new(rig_prefix + child, None)
            bpy.context.scene.collection.objects.link(e)
            e.empty_display_type = "PLAIN_AXES"
            e.empty_display_size = 0.25
            e.rotation_mode = "XYZ"
            e["joint"] = joint
            e.parent = p_obj
            e.location = Vector(piv[joint] - p_piv)  # world-aligned frames: local = pivot difference
            e["rest_location"] = list(e.location)
            empties[child] = (e, piv[joint])
            del pending[joint]
            progressed = True
        if not progressed:
            raise RuntimeError(f"disconnected joints {sorted(pending)}")
    bpy.context.view_layer.update()
    for part, (e, _) in empties.items():
        if part == "RootPart":
            continue
        m = mesh(part)
        world = m.matrix_world.copy()
        m.parent = e
        m.matrix_world = world
    bpy.context.view_layer.update()

    rig = {
        "schema": "creature-rig-1",
        "body": body,
        "axis_convention": "Right +X; front -Y; up +Z. One Blender unit = one stud.",
        "rootPart": {"position": piv[root_joint].round(4).tolist()},
        "joints": {j: {"part0": p, "part1": c, "position": piv[j].round(4).tolist()} for j, (p, c) in joints.items()},
        "parts": {},
    }
    for _, child in joints.values():
        me = mesh(child).data
        co = np.array([v.co[:] for v in me.vertices])
        rig["parts"][child] = {"mesh": mesh_prefix + child, "triangles": len(me.polygons),
                               "min": co.min(0).round(3).tolist(), "max": co.max(0).round(3).tolist()}
    if out_json:
        with open(out_json, "w", encoding="utf-8") as fh:
            json.dump(rig, fh, indent=1)
    for j in joints:
        print(f"{j:12s} {np.round(piv[j], 3)}")
    print("parts", len(rig["parts"]), "triangles", sum(p["triangles"] for p in rig["parts"].values()))
    return empties

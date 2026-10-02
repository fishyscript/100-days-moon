"""Build the approved Wayfarer Convoy 06 lunar rover in Blender 4.4.

Run: blender --background --threads 4 --python build_rover.py
Geometry uses Z up, front -Y, and an origin at ground level.
"""

import bpy
import math
import random
import json
import sys
from pathlib import Path
from mathutils import Vector, Quaternion

OUT = Path(__file__).resolve().parent
sys.path.insert(0, str(OUT))
random.seed(707)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for collection in list(bpy.data.collections):
    bpy.data.collections.remove(collection)

COLORS = {
    "ivory": (0.64, 0.69, 0.67),
    "metal": (0.25, 0.32, 0.36),
    "dark": (0.065, 0.095, 0.12),
    "orange": (0.88, 0.27, 0.075),
    "navy": (0.025, 0.09, 0.19),
    "cyan": (0.07, 0.74, 0.85),
    "amber": (1.0, 0.39, 0.055),
    "rubber": (0.026, 0.035, 0.043),
    "silver": (0.46, 0.56, 0.60),
    "dust": (0.25, 0.28, 0.31),
    "rock": (0.16, 0.19, 0.23),
    "rust": (0.24, 0.095, 0.048),
}
MATS = {}
for name, rgb in COLORS.items():
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = 0.65
    bsdf.inputs["Metallic"].default_value = 0.45 if name in ("metal", "dark", "silver", "navy") else 0.1
    if name in ("cyan", "amber"):
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = 2.2
    MATS[name] = mat

CURRENT = None
def group(name):
    global CURRENT
    CURRENT = bpy.data.collections.get(name)
    if CURRENT is None:
        CURRENT = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(CURRENT)
    return CURRENT

def finish(obj, name, mat):
    obj.name = name
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    CURRENT.objects.link(obj)
    if mat:
        obj.data.materials.append(MATS[mat])
    return obj

def bevel_obj(obj, width):
    if width > 0:
        mod = obj.modifiers.new("Small machined edge", "BEVEL")
        mod.width = width
        mod.segments = 1
        mod.affect = "EDGES"
        mod = obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
    return obj

def box(name, loc, size, mat, bevel=0.05):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    finish(obj, name, mat)
    return bevel_obj(obj, bevel)

def cyl(name, loc, radius, depth, mat, vertices=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    obj = finish(bpy.context.object, name, mat)
    return bevel_obj(obj, min(0.04, radius * 0.1))

def beam(name, a, b, width, mat):
    a, b = Vector(a), Vector(b)
    obj = box(name, (a+b)/2, (width, width, (b-a).length), mat, min(width/6, 0.035))
    obj.rotation_euler = (b-a).to_track_quat("Z", "Y").to_euler()
    return obj

def tube(name, points, radius, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = 1
    cu.bevel_depth = radius
    cu.bevel_resolution = 0
    cu.resolution_u = 2
    spline = cu.splines.new("POLY")
    spline.points.add(len(points)-1)
    for p, co in zip(spline.points, points):
        p.co = (*co, 1)
    obj = bpy.data.objects.new(name, cu)
    CURRENT.objects.link(obj)
    obj.data.materials.append(MATS[mat])
    return obj

def text(name, body, loc, size, mat, rotation=(math.pi/2, 0, 0)):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = body
    cu.size = size
    cu.extrude = 0.003
    cu.resolution_u = 2
    cu.space_character = 1.15
    obj = bpy.data.objects.new(name, cu)
    CURRENT.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = rotation
    obj.data.materials.append(MATS[mat])
    return obj

def mesh(name, verts, faces, mat):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    CURRENT.objects.link(obj)
    obj.data.materials.append(MATS[mat])
    return obj

def prism(name, xz, yfront, yback, mat):
    n = len(xz)
    verts = [(x, yfront, z) for x,z in xz] + [(x,yback,z) for x,z in xz]
    faces = [tuple(reversed(range(n))), tuple(range(n,n*2))]
    faces += [(i, (i+1)%n, (i+1)%n+n, i+n) for i in range(n)]
    return bevel_obj(mesh(name, verts, [tuple(reversed(f)) for f in faces], mat), 0.045)


exec(compile((OUT / 'geometry.py').read_text(encoding='utf-8'), 'geometry.py', 'exec'))
exec(compile((OUT / 'presentation_export.py').read_text(encoding='utf-8'), 'presentation_export.py', 'exec'))

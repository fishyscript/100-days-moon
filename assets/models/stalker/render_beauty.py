"""Renders a front three-quarter beauty still of the segmented Stalker for reference use.

Run headless from the repo root:
    blender -b assets/models/stalker/stalker.blend --python assets/models/stalker/render_beauty.py

Writes assets/models/stalker/beauty-three-quarter.png (transparent background, rest pose).
Adds a camera and lights to the in-memory scene only; the .blend is not saved.
tools/forgegui/prep_refs.ps1 flattens it onto grey for the ForgeGUI reference set.
"""

import math
import os

import bpy
from mathutils import Vector

OUT = os.path.join(os.path.dirname(bpy.data.filepath), "beauty-three-quarter.png")
RES_X, RES_Y = 1024, 1280
LENS_MM, SENSOR_H_MM = 50.0, 24.0
MARGIN = 1.12
# The Stalker faces -Y; this looks at its face and right side, slightly from above.
VIEW_DIR = Vector((-0.55, -1.0, 0.12)).normalized()

scene = bpy.context.scene
meshes = [o for o in scene.objects if o.type == "MESH" and o.name.startswith("STK_") and not o.hide_render]
points = [o.matrix_world @ Vector(corner) for o in meshes for corner in o.bound_box]
lo = Vector(tuple(min(p[i] for p in points) for i in range(3)))
hi = Vector(tuple(max(p[i] for p in points) for i in range(3)))
center, size = (lo + hi) / 2, hi - lo
print("STALKER_BOUNDS", tuple(round(v, 2) for v in lo), tuple(round(v, 2) for v in hi))

for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        continue
if scene.render.engine == "CYCLES":
    scene.cycles.samples = 64
scene.render.resolution_x, scene.render.resolution_y = RES_X, RES_Y
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.filepath = OUT

world = scene.world or bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
background = world.node_tree.nodes.get("Background")
if background:
    background.inputs[0].default_value = (0.5, 0.5, 0.52, 1.0)
    background.inputs[1].default_value = 0.6


def aim(ob):
    constraint = ob.constraints.new("TRACK_TO")
    target = bpy.data.objects.new("RefTarget_" + ob.name, None)
    scene.collection.objects.link(target)
    target.location = center
    constraint.target = target
    constraint.track_axis = "TRACK_NEGATIVE_Z"
    constraint.up_axis = "UP_Y"


def add_area(name, energy, offset, area_size):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = energy
    data.size = area_size
    ob = bpy.data.objects.new(name, data)
    scene.collection.objects.link(ob)
    ob.location = center + offset
    aim(ob)


add_area("RefKey", 4000.0, Vector((-8.0, -10.0, 8.0)), 6.0)
add_area("RefFill", 1500.0, Vector((10.0, -6.0, 3.0)), 8.0)
add_area("RefRim", 3000.0, Vector((4.0, 10.0, 9.0)), 5.0)

cam_data = bpy.data.cameras.new("RefCam")
cam_data.lens = LENS_MM
cam_data.sensor_fit = "VERTICAL"
cam_data.sensor_height = SENSOR_H_MM
cam = bpy.data.objects.new("RefCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
tan_v = math.tan(math.atan(SENSOR_H_MM / 2 / LENS_MM))
tan_h = tan_v * RES_X / RES_Y
half_h = size.z / 2 * MARGIN
half_w = max(size.x, size.y) / 2 * MARGIN
distance = max(half_h / tan_v, half_w / tan_h) + max(size.x, size.y) / 2
cam.location = center + VIEW_DIR * distance
aim(cam)

bpy.ops.render.render(write_still=True)
print("STALKER_RENDER", scene.render.engine, OUT)

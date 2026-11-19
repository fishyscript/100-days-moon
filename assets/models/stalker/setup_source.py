"""One-time: make stalker.blend a normal scene holding the untouched import.

    blender.exe --background --factory-startup --python assets/models/stalker/setup_source.py

stalker.blend was first written with bpy.data.libraries.write from the live
session (the import `Mesh_0`), so it has no scene. This appends that object
into a clean scene, renames it `output_source`, and saves it back.
"""
import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "stalker.blend")

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
with bpy.data.libraries.load(PATH, link=False) as (src, dst):
    dst.objects = [n for n in src.objects if n == "Mesh_0"]
obj = dst.objects[0]
bpy.context.scene.collection.objects.link(obj)
obj.name = "output_source"
obj.data.name = "output_source"
for img in bpy.data.images:
    if img.packed_file is None and img.type == "IMAGE" and img.size[0] > 0:
        img.pack()
TMP = PATH.replace(".blend", "_tmp.blend")  # the source file is in use as a library; swap after
bpy.ops.wm.save_as_mainfile(filepath=TMP)
print("saved", TMP, [o.name for o in bpy.data.objects])

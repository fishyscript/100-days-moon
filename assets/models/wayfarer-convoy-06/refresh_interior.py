"""Refresh the reviewed cockpit-facing cutaway without rebuilding geometry.

The main build uses the same camera. This helper exists for targeted render QA.
The native scene remains fully roofed, with its hero camera selected on opening.
"""

from pathlib import Path
import bpy
from mathutils import Vector

OUT=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(OUT/'Wayfarer_Convoy_06.blend'))
scene=bpy.context.scene
interior=bpy.data.objects['03 INTERIOR']
interior.location=(11,22,34)
interior.rotation_euler=(Vector((1,-1,4.8))-interior.location).to_track_quat('-Z','Y').to_euler()
interior.data.ortho_scale=28
scene.camera=bpy.data.objects['01 HERO']
scene.render.filepath=str(OUT/'preview-hero.png')
scene.render.threads_mode='FIXED';scene.render.threads=4
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Wayfarer_Convoy_06.blend'))
scene.camera=interior
scene.render.resolution_x=1500;scene.render.resolution_y=1100
scene.cycles.samples=24
scene.render.filepath=str(OUT/'preview-interior.png')
for obj in bpy.data.collections['Rover_Roof'].objects:obj.hide_render=True
bpy.ops.render.render(write_still=True)
print('REVIEWED_INTERIOR_REFRESHED',flush=True)

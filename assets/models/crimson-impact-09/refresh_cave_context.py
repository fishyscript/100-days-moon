"""Remove the non-exported cave shadow card and show the actual open portal."""
from pathlib import Path
import bpy
OUT=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(OUT/'Crimson_Impact_09.blend'))
obj=bpy.data.objects.get('Cave shadow context - not exported')
if obj:bpy.data.objects.remove(obj,do_unlink=True)
bpy.context.view_layer.update()
scene=bpy.context.scene;scene.frame_set(37)
scene.camera=bpy.data.objects['01 HERO'];scene.render.filepath=str(OUT/'preview-hero.png')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Crimson_Impact_09.blend'))
for camera,file in [('01 HERO','preview-hero.png'),('02 CAVE APPROACH','preview-cave.png')]:
    scene.camera=bpy.data.objects[camera];scene.render.filepath=str(OUT/file)
    bpy.ops.render.render(write_still=True)
print('CAVE_CONTEXT_REFRESHED',flush=True)

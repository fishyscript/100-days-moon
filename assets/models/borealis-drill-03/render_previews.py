"""Refresh source previews without rebuilding or changing the saved blend."""
import bpy
import sys
from pathlib import Path
OUT=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(OUT/"Borealis_Drill_03.blend"))
scene=bpy.context.scene
scene.render.threads_mode="FIXED";scene.render.threads=4
scene.cycles.samples=24
for name,camera,width,height in (("hero","01 HERO",1800,1400),("rear","02 REAR",1800,1400),("interior","03 INTERIOR",1500,1400)):
    if "--views" in sys.argv and name not in sys.argv[sys.argv.index("--views")+1].split(","):continue
    scene.camera=bpy.data.objects[camera]
    scene.render.resolution_x=width;scene.render.resolution_y=height
    for obj in bpy.data.collections["Shelter_07_RemovableRoof"].objects:obj.hide_render=name=="interior"
    scene.render.filepath=str(OUT/("preview-"+name+".png"))
    bpy.ops.render.render(write_still=True)
    print(name+"_RENDERED",flush=True)

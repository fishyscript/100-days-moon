"""Light camera-only diagnostic; never deform geometry or overwrite exports."""
import sys
sys.dont_write_bytecode=True
from pathlib import Path
import math
import bpy
import numpy as np
from mathutils import Vector
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/"shield-generator"))
sys.path.insert(0,str(HERE))
import gen_kit as k
import kit_grinder as g
bpy.ops.wm.open_mainfile(filepath=str(HERE/"iteration.blend"))
scene=bpy.context.scene
scene.cycles.samples=1
scene.render.resolution_x=224
scene.render.resolution_y=224
scene.render.filepath=str(HERE/".runtime/camera-check.png")
camera=scene.camera
ref=k.load_image(HERE.parent.parent/"concepts/grinder-2026-10-19/view-three-quarter.png")
_,rm,_=k.aligned(ref,g.reference_mask_grinder(ref),320)
target=Vector((0,-.1,2.55))
results=[]
objects=[o for o in bpy.data.collections["Grinder"].objects if o.type=="MESH"]
for obj in scene.objects:
    if obj.type=="MESH" and obj.name not in {item.name for item in objects}:
        obj.hide_render=True
for az in (18,24):
    for el in (8,12,16):
        for distance in (16,30,50):
            a,e=math.radians(az),math.radians(el)
            camera.location=target+Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)))*distance
            k.aim(camera,target)
            camera.data.type="PERSP"
            camera.data.lens=distance*2.6
            bpy.ops.render.render(write_still=True)
            im=k.load_image(HERE/".runtime/camera-check.png")
            mask=im[:,:,3]>127
            _,mm,_=k.aligned(im,mask,320)
            score=float((mm&rm).sum()/(mm|rm).sum())
            results.append({"azimuth":az,"elevation":el,"distance":distance,
                            "lens_mm":distance*2.6,"iou":score,
                            "not_clipped":not(mask[0].any() or mask[-1].any() or mask[:,0].any() or mask[:,-1].any())})
results.sort(key=lambda r:r["iou"],reverse=True)
k.write_json(HERE/".runtime/camera-check.json",results)
print("BEST CAMERAS",results[:8],flush=True)

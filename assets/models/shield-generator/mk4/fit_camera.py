"""Read-only mesh/camera diagnostic. Outputs confined to mk4/camera-fit/."""
import sys
sys.dont_write_bytecode=True
from pathlib import Path
import math
import json
import bpy
import numpy as np
from mathutils import Vector

HERE=Path(__file__).resolve().parent
sys.path[:0]=[str(HERE),str(HERE.parent)]
import gen_kit as k
from kit_mk4 import reference_mask_mk4,on_gray

bpy.ops.wm.open_mainfile(filepath=str(HERE/"Shield_Generator_MK4.blend"))
scene=bpy.context.scene
scene.cycles.samples=1
scene.cycles.use_denoising=False
scene.render.resolution_x=256
scene.render.resolution_y=256
out=HERE/"camera-fit"
out.mkdir(exist_ok=True)
ref=k.load_image(HERE.parents[2]/"concepts/shield-generator-2026-10-19/mk4/view-three-quarter.png")
_,rm,_=k.aligned(ref,reference_mask_mk4(ref),256)
camera=bpy.data.objects["GEN_Camera_three-quarter"]
scene.camera=camera
points=[o.matrix_world@v.co for o in bpy.data.collections["MK4"].objects if o.type=="MESH" for v in o.data.vertices]
target=Vector((0,0,6.075))
rows=[]
for az in (10,20,30):
    for el in (10,20,30,40):
        for distance in (10,12,16):
            a,e=math.radians(az),math.radians(el)
            camera.location=target+Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)))*distance
            k.aim(camera,target)
            bpy.context.view_layer.update()
            inv=camera.matrix_world.inverted()
            local=[inv@v for v in points]
            extent=max(max(abs(p.x),abs(p.y))/-p.z for p in local)
            camera.data.lens=camera.data.sensor_width*.88/(2*extent)
            name=f"a{az}-e{el}-d{distance}.png"
            scene.render.filepath=str(out/name)
            bpy.ops.render.render(write_still=True)
            im=k.load_image(out/name)
            _,mm,_=k.aligned(im,im[:,:,3]>127,256)
            iou=float((rm&mm).sum()/(rm|mm).sum())
            rows.append({"azimuth":az,"elevation":el,"distance":distance,"lens":camera.data.lens,"iou":iou,"file":name})
            print("FIT",json.dumps(rows[-1]),flush=True)
rows.sort(key=lambda r:r["iou"],reverse=True)
k.write_json(out/"ranked.json",rows)
sheet=np.full((2*355,3*300,3),216,np.uint8)
for i,row in enumerate(rows[:6]):
    x=i%3*300;y=i//3*355
    k.label(sheet,f"A{row['azimuth']} E{row['elevation']} D{row['distance']}",x+10,y+10,2)
    k.label(sheet,f"IOU {row['iou']:.3f}",x+10,y+30,2)
    sheet[y+55:y+355,x:x+300]=k.resize(on_gray(k.load_image(out/row["file"])),300,300)
k.save_png(out/"top-six.png",sheet)
print("CAMERA DIAGNOSTIC COMPLETE",json.dumps(rows[:6]),flush=True)

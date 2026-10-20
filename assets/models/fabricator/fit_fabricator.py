"""Low-cost camera diagnostics using the actual saved geometry; no model edits."""
import sys
sys.dont_write_bytecode=True
import math
import json
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/"shield-generator"))
sys.path.insert(0,str(HERE))
import gen_kit as k
import kit_fab as f
REF=HERE.parent.parent/"concepts"/"fabricator-2026-10-19"
bpy.ops.wm.open_mainfile(filepath=str(HERE/"Fabricator.blend"))
scene=bpy.context.scene
try:
    scene.render.engine="BLENDER_WORKBENCH"
except TypeError:
    scene.render.engine="CYCLES"; scene.cycles.samples=1
scene.render.resolution_x=256;scene.render.resolution_y=256
scene.render.film_transparent=True
scene.render.image_settings.color_mode="RGBA"
scene.render.filepath=str(HERE/".runtime"/"camera-probe.png")
N=256
view="three-quarter"
ref=k.load_image(REF/("view-"+view+".png"))
_,rm,_=k.aligned(ref,k.reference_mask(ref,saturation=.16,dark=125),N)
cam=bpy.data.objects["GEN_Camera_three-quarter"];scene.camera=cam
scores=[]


def sample(az,el,dist):
    target=Vector((0,0,3.2))
    a,e=math.radians(az),math.radians(el)
    cam.location=target+Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)))*dist
    cam.data.type="PERSP"; cam.data.lens=dist*1.65
    k.aim(cam,target)
    bpy.ops.render.render(write_still=True)
    ren=k.load_image(scene.render.filepath)
    _,mask,_=k.aligned(ren,ren[:,:,3]>127,N)
    iou=float(np.sum(rm&mask)/np.sum(rm|mask))
    row={"azimuth":az,"elevation":el,"distance":dist,"iou":iou}
    scores.append(row)
    return row


for az in (8,16,24,32):
    for el in (4,10,16,22):
        for dist in (18,26,40):
            sample(az,el,dist)
    print("CAMERA FIT",az,max(scores,key=lambda r:r["iou"]),flush=True)
best=max(scores,key=lambda r:r["iou"])
for az in (best["azimuth"]-4,best["azimuth"],best["azimuth"]+4):
    for el in (best["elevation"]-3,best["elevation"],best["elevation"]+3):
        for dist in (max(12,best["distance"]-6),best["distance"],best["distance"]+6):
            sample(az,el,dist)
scores.sort(key=lambda r:-r["iou"])
k.write_json(HERE/"camera-fit.json",{"method":"Actual geometry, 256px workbench alpha, MK1 uniform silhouette alignment with calibrated mask. Diagnostic only; no geometry deformation.","best":scores[0],"candidates":scores})
for view in ("front","back","left","right","top","three-quarter"):
    masks=k.load_image(HERE/("mask-"+view+".png"))
    a=masks[:,:640,0]>127;b=masks[:,640:,0]>127
    diff=np.full((640,640,3),35,np.uint8)
    diff[a&b]=(210,210,210);diff[a&~b]=(255,90,75);diff[b&~a]=(70,150,255)
    k.save_png(HERE/("difference-"+view+".png"),diff)
    bands=[]
    for z in range(0,640,80):
        aa=a[z:z+80];bb=b[z:z+80]
        bands.append([z,int(np.sum(aa&~bb)),int(np.sum(bb&~aa))])
    print("DIFF BANDS",view,bands,flush=True)
print("BEST",scores[0],flush=True)

"""Read the saved mesh and fit orthographic view angles, without altering it.

CPU triangle rasterization, silhouette-only. Writes camera-fit.json here.
"""
import sys
sys.dont_write_bytecode=True
from pathlib import Path
import math
import bpy
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
import gen_kit as k

bpy.ops.wm.open_mainfile(filepath=str(HERE/'Shield_Generator_MK1.blend'))
vertices=[]; triangles=[]
for obj in bpy.data.collections['MK1'].objects:
    if obj.type!='MESH': continue
    offset=len(vertices)
    vertices.extend([tuple(obj.matrix_world@v.co) for v in obj.data.vertices])
    obj.data.calc_loop_triangles()
    triangles.extend([tuple(i+offset for i in t.vertices) for t in obj.data.loop_triangles])
vertices=np.array(vertices); triangles=np.array(triangles)
N=320
ref=k.load_image(HERE.parent.parent/'concepts/shield-generator-2026-10-19/view-three-quarter.png')
_,rm,_=k.aligned(ref,k.reference_mask(ref),N)

def project(az,el):
    a,e=np.radians([az,el])
    right=np.array([math.cos(a),math.sin(a),0])
    up=np.array([-math.sin(a)*math.sin(e),math.cos(a)*math.sin(e),math.cos(e)])
    xy=np.column_stack([vertices@right,-vertices@up])
    lo=xy.min(0); hi=xy.max(0)
    scale=(N-32)/(hi-lo).max()
    xy=(xy-(lo+hi)/2)*scale+N/2
    mask=np.zeros((N,N),bool)
    for tri in triangles:
        a,b,c=xy[tri]
        low=np.maximum(0,np.floor(np.minimum(np.minimum(a,b),c)).astype(int))
        high=np.minimum(N-1,np.ceil(np.maximum(np.maximum(a,b),c)).astype(int))
        if np.any(high<low):continue
        d=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
        if abs(d)<1e-8:continue
        ys,xs=np.mgrid[low[1]:high[1]+1,low[0]:high[0]+1]
        w0=((b[1]-c[1])*(xs-c[0])+(c[0]-b[0])*(ys-c[1]))/d
        w1=((c[1]-a[1])*(xs-c[0])+(a[0]-c[0])*(ys-c[1]))/d
        inside=(w0>=-1e-6)&(w1>=-1e-6)&(w0+w1<=1.000001)
        mask[low[1]:high[1]+1,low[0]:high[0]+1]|=inside
    return mask

scores=[]
for az in range(8,33,3):
    for el in range(5,33,3):
        m=project(az,el)
        iou=float(np.sum(m&rm)/np.sum(m|rm))
        scores.append({'azimuth':az,'elevation':el,'iou':iou})
    print('FIT',az,max(scores,key=lambda r:r['iou']),flush=True)
scores.sort(key=lambda r:-r['iou'])
k.write_json(HERE/'camera-fit.json',{'method':'320px CPU mesh triangle rasterization; orthographic, no mesh deformation',
                                    'best':scores[0],'candidates':scores})
print('BEST',scores[0],flush=True)

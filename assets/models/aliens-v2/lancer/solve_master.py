"""Fit a perspective camera to unchanged idle t=0, then render that exact camera.

No pose, mesh, reference or aspect-ratio fitting. A deterministic multistart
search varies yaw, pitch, distance, focal length and image framing. Windows GDI
only accelerates triangle-union masks; final IoU uses the kit's pixel-centre
triangle rasterizer and is checked against Blender's transparent render.
"""
import ctypes as C
from ctypes import wintypes as W
import hashlib
import json
import math
from pathlib import Path
import sys
import time
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
import numpy as np
import bpy
from mathutils import Vector
from anim import Clip
from build_common import meshes_from_scene
from compare import posed_vertices, rasterize
from geometry import Mesh, write_json
from refs import read_png, write_png, foreground_mask
from rig import JOINTS

class FastMask:
    def __init__(self,w,h):
        self.w,self.h=w,h
        g=self.g=C.WinDLL('gdi32');self.dc=g.CreateCompatibleDC
        self.dc.argtypes=[W.HDC];self.dc.restype=W.HDC;self.dc=self.dc(None)
        class Header(C.Structure):
            _fields_=[('size',W.DWORD),('width',W.LONG),('height',W.LONG),('planes',W.WORD),
                      ('bits',W.WORD),('compression',W.DWORD),('image_size',W.DWORD),
                      ('xppm',W.LONG),('yppm',W.LONG),('used',W.DWORD),('important',W.DWORD)]
        header=Header(C.sizeof(Header),w,-h,1,32,0,0,0,0,0,0);bits=C.c_void_p()
        g.CreateDIBSection.argtypes=[W.HDC,C.c_void_p,W.UINT,C.POINTER(C.c_void_p),W.HANDLE,W.DWORD]
        g.CreateDIBSection.restype=W.HANDLE
        self.bitmap=g.CreateDIBSection(self.dc,C.byref(header),0,C.byref(bits),None,0)
        g.SelectObject.argtypes=[W.HDC,W.HANDLE];g.SelectObject.restype=W.HANDLE
        g.GetStockObject.argtypes=[C.c_int];g.GetStockObject.restype=W.HANDLE
        g.SelectObject(self.dc,self.bitmap);g.SelectObject(self.dc,g.GetStockObject(0)) # WHITE_BRUSH
        g.SelectObject(self.dc,g.GetStockObject(8)) # NULL_PEN
        g.SetPolyFillMode.argtypes=[W.HDC,C.c_int];g.SetPolyFillMode(self.dc,2)
        g.PatBlt.argtypes=[W.HDC,C.c_int,C.c_int,C.c_int,C.c_int,W.DWORD]
        g.PolyPolygon.argtypes=[W.HDC,C.c_void_p,C.c_void_p,C.c_int]
        self.pixels=np.ctypeslib.as_array((C.c_ubyte*(w*h*4)).from_address(bits.value)).reshape(h,w,4)
    def draw(self,xy,triangles):
        points=np.rint(xy[triangles]-.5).astype(np.int32)
        area=(points[:,1,0]-points[:,0,0])*(points[:,2,1]-points[:,0,1])-(points[:,1,1]-points[:,0,1])*(points[:,2,0]-points[:,0,0])
        points[area<0]=points[area<0,::-1,:]
        counts=np.full(len(points),3,np.int32)
        self.g.PatBlt(self.dc,0,0,self.w,self.h,0x00000042)
        # Limit overlap complexity in GDI's winding tessellator. Opaque white
        # batches union correctly on the same black destination.
        for start in range(0,len(points),96):
            batch=points[start:start+96]
            if not self.g.PolyPolygon(self.dc,batch.ctypes.data,counts.ctypes.data,len(batch)):
                raise RuntimeError('triangle mask rasterization failed')
        self.g.GdiFlush()
        return self.pixels[:,:,0]>0

def camera(p,width,height):
    yaw,pitch,distance,ppu,ox,oy=p
    a,b=np.radians([yaw,pitch])
    forward=np.array([math.sin(a)*math.cos(b),math.cos(a)*math.cos(b),-math.sin(b)])
    right=np.cross(forward,[0,0,1]);right/=np.linalg.norm(right)
    up=np.cross(right,forward)
    target=np.array([0.,0.,3.55])+right*ox+up*oy
    location=target-forward*distance
    focal=ppu*distance*36/width
    return location,target,right,up,forward,focal

def main():
    preview='--preview' in sys.argv
    model=F/('.runtime/surface-preview.blend' if preview else 'Alien_Lancer.blend')
    bpy.ops.wm.open_mainfile(filepath=str(model))
    rig=json.loads((F/'rig-Lancer.json').read_text())
    source=json.loads((F/'anims/idle.json').read_text());pose=Clip(source).pose(source['keyframes'][0]['time'])
    meshes=meshes_from_scene()
    points=[];triangles=[]
    for mesh in meshes:
        triangles.extend(mesh.triangles()+len(points));points.extend(posed_vertices(mesh,pose,rig))
    vertices=np.array(points);triangles=np.array(triangles)
    master_path=F/'../../../concepts/aliens-2026-10-24/lancer/master.png'
    master=read_png(master_path);h,w=master.shape[:2]
    fullmask,bbox=foreground_mask(master,55)
    ratio=4;targetmask=fullmask[ratio//2::ratio,ratio//2::ratio]
    fast=FastMask(w//ratio,h//ratio)
    count=0;bestscore=-1;best=None;trace=[]
    def score(p,announce=True):
        nonlocal count,bestscore,best
        location,target,right,up,forward,focal=camera(p,w,h)
        rel=vertices-location;depth=rel@forward
        if depth.min()<=.1:return -1
        f=focal/36*w/ratio
        xy=np.column_stack([w/ratio/2+f*(rel@right)/depth,h/ratio/2-f*(rel@up)/depth])
        mask=fast.draw(xy,triangles)
        value=float((mask&targetmask).sum()/np.maximum(1,(mask|targetmask).sum()))
        count+=1
        if value>bestscore:
            bestscore=value;best=np.array(p);trace.append({'evaluation':count,'iou':value,'parameters':list(map(float,p))})
            if announce:print('CAMERA BEST',count,round(value,6),np.round(p,4).tolist(),flush=True)
        return value
    # Bounds cover front and both three-quarter sides, modest elevations, and
    # near-perspective through long-lens perspective. Focal varies with ppu and distance.
    bounds=np.array([[-80,80],[-12,30],[10,120],[165,215],[-.65,.65],[-.50,.50]])
    rng=np.random.default_rng(241024)
    population=rng.uniform(bounds[:,0],bounds[:,1],(36,6))
    population[:12,0]=np.tile([-65,-45,-25,0,25,45],2)
    population[:12,1]=np.repeat([4,14],6);population[:12,2]=40;population[:12,3]=190
    population[:12,4:]=0
    oldpath=F/'compare-master.json'
    if oldpath.exists():
        old=json.loads(oldpath.read_text())
        if 'search_parameters' in old:population[0]=old['search_parameters']
    scores=np.array([score(p) for p in population])
    for generation in range(2 if '--smoke' in sys.argv else 45):
        for i in range(len(population)):
            candidates=[j for j in range(len(population)) if j!=i]
            a,b,c=rng.choice(candidates,3,replace=False)
            mutant=population[a]+.65*(population[b]-population[c])
            cross=rng.random(6)<.8;cross[rng.integers(6)]=True
            p=np.clip(np.where(cross,mutant,population[i]),bounds[:,0],bounds[:,1])
            s=score(p)
            if s>scores[i]:population[i]=p;scores[i]=s
        if generation%5==0:print('CAMERA GENERATION',generation,'best',round(bestscore,6),flush=True)
    for step in [1,.5,.25,.12,.06]:
        delta=np.array([4,2,12,4,.06,.06])*step
        for iteration in range(12):
            previous=bestscore
            for axis in range(6):
                for sign in [-1,1]:
                    p=best.copy();p[axis]+=sign*delta[axis];score(np.clip(p,bounds[:,0],bounds[:,1]))
            if bestscore<=previous+1e-9:break
    location,target,right,up,forward,focal=camera(best,w,h)
    # Kit rasterizer takes arbitrary projected vertices; flatten the perspective
    # projection to its orthographic pixel-plane without changing the silhouette.
    rel=vertices-location;depth=rel@forward;f=focal/36*w
    projected=np.column_stack([f*(rel@right)/depth,f*(rel@up)/depth,depth])
    class PixelCamera:
        pass
    from compare import Camera
    cam=Camera(w,h,np.array([1,0,0]),np.array([0,1,0]),np.array([0,0,1]),1,np.array([w/2,h/2]),np.zeros(3))
    exactmask,_=rasterize([Mesh(projected,triangles,'Head','Chitin')],cam,{'Chitin':[70,70,70]})
    exactiou=float((exactmask&fullmask).sum()/(exactmask|fullmask).sum())
    overlay=np.full((h,w,3),220,np.uint8);overlay[fullmask&~exactmask]=[240,55,55]
    overlay[exactmask&~fullmask]=[0,220,240];overlay[exactmask&fullmask]=[110,110,110]
    write_png(F/'overlay-master.png',overlay);write_png(F/'master-reference-mask.png',fullmask.astype(np.uint8)*255)
    for joint,(_,part) in JOINTS.items():
        obj=bpy.data.objects[part];v=pose[joint];obj.rotation_mode='XYZ';obj.rotation_euler=np.radians(v['rot'] if isinstance(v,dict) else v)
        if joint=='Root':obj.location=np.array(obj['rest_location'])+v['pos']
    bpy.context.view_layer.update()
    scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT'
    scene.render.resolution_x=w;scene.render.resolution_y=h;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA';scene.render.image_settings.color_depth='8'
    scene.render.film_transparent=True;scene.view_settings.view_transform='Standard';scene.view_settings.look='None'
    scene.view_settings.exposure=0
    if scene.world is None:scene.world=bpy.data.worlds.new('LancerNeutralWorld')
    scene.world.use_nodes=True;world=scene.world.node_tree.nodes.get('Background')
    world.inputs['Color'].default_value=(.65,.65,.65,1);world.inputs['Strength'].default_value=.65
    for obj in list(scene.objects):
        if obj.type=='LIGHT':bpy.data.objects.remove(obj,do_unlink=True)
    for name,offset,power in [('Key',(-4,-6,7),650),('Fill',(4,-3,3),280),('Rim',(1,4,6),400)]:
        data=bpy.data.lights.new('LancerMaster'+name,'AREA');data.energy=power;data.size=5
        obj=bpy.data.objects.new(data.name,data);scene.collection.objects.link(obj);obj.location=target+offset
        obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    data=bpy.data.cameras.new('LancerSolvedMaster');data.type='PERSP';data.lens=focal;data.sensor_width=36;data.sensor_fit='HORIZONTAL';data.clip_end=1000
    obj=bpy.data.objects.new(data.name,data);scene.collection.objects.link(obj);obj.location=location
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler();scene.camera=obj
    render_path=F/'beauty-Lancer-master-angle.png';scene.render.filepath=str(render_path)
    bpy.ops.render.render(write_still=True)
    img=bpy.data.images.load(str(render_path),check_existing=False);a=np.array(img.pixels[:]).reshape(h,w,4)[::-1,:,3]
    render_mask=a>.5;bpy.data.images.remove(img)
    render_iou=float((render_mask&fullmask).sum()/(render_mask|fullmask).sum())
    agreement=float((render_mask&exactmask).sum()/(render_mask|exactmask).sum())
    write_png(F/'compare-master.png',np.concatenate([master,read_png(render_path)],axis=1))
    result={'method':'deterministic differential evolution + coordinate refinement; fixed idle first keyframe',
        'pose_source':'anims/idle.json','pose_time':source['keyframes'][0]['time'],
        'pose_sha256':hashlib.sha256((F/'anims/idle.json').read_bytes()).hexdigest(),
        'master_sha256':hashlib.sha256(master_path.read_bytes()).hexdigest(),
        'model_file':str(model.relative_to(F)),'model_sha256':hashlib.sha256(model.read_bytes()).hexdigest(),
        'mask_method':'kit foreground_mask threshold=55 largest connected component and enclosed-hole fill',
        'master_bbox':list(map(int,bbox)),'resolution':[w,h],'search_evaluations':count,'search_resolution':[w//ratio,h//ratio],
        'search_parameters':best.tolist(),'search_bounds':bounds.tolist(),'search_parameter_order':['yaw_deg','pitch_deg','distance_studs','pixels_per_stud_at_target','frame_x_studs','frame_y_studs'],
        'camera':{'yaw_degrees':float(best[0]),'pitch_degrees':float(best[1]),'distance_studs':float(best[2]),
            'focal_length_mm':focal,'sensor_width_mm':36,'sensor_fit':'HORIZONTAL','location':location.tolist(),'target':target.tolist()},
        'search_iou':bestscore,'iou':exactiou,'render_alpha_iou':render_iou,'raster_render_agreement_iou':agreement,
        'required_iou':.85,'pass':exactiou>=.85,'trace':trace,
        'limitations':'Numerical best found within recorded bounds, not proof of a global optimum or original source camera.'}
    write_json(F/'compare-master.json',result);write_json(F/'master-camera.json',result['camera'])
    print('MASTER CAMERA RESULT',json.dumps({k:result[k] for k in ['iou','render_alpha_iou','raster_render_agreement_iou','camera','pass']}),flush=True)

if __name__=='__main__':main()

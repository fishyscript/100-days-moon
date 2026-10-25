"""Reproducible perspective silhouette camera search at unchanged idle time zero.

Uses only Blender-bundled numpy. Triangle scan conversion is independent of
Blender's beauty renderer; its final silhouette is cross-checked against alpha.
No pose, mesh, reference calibration or palette is fitted by this program.
"""
import hashlib
import json
import math
from pathlib import Path
import sys
sys.dont_write_bytecode=True
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
import bpy
import numpy as np
from mathutils import Vector
from build_common import meshes_from_scene
from compare import posed_vertices
from refs import read_png,write_png,_components
from rig import JOINTS

def basis(yaw,pitch):
    yaw,pitch=np.radians([yaw,pitch])
    forward=np.array([np.sin(yaw)*np.cos(pitch),np.cos(yaw)*np.cos(pitch),-np.sin(pitch)])
    right=np.array([np.cos(yaw),-np.sin(yaw),0.])
    up=np.cross(right,forward)
    return right,up,forward

def project(vertices,p,w,h,target):
    yaw,pitch,distance,lens,sx,sy=p
    right,up,forward=basis(yaw,pitch)
    v=vertices-target;depth=v@forward+distance
    f=w*lens/36
    return np.column_stack([w/2+sx*w+f*(v@right)/depth,
                            h/2+sy*w-f*(v@up)/depth])

def silhouette(vertices,faces,p,w,h,target):
    t=project(vertices,p,w,h,target)[faces]
    ymin=np.clip(np.ceil(t[:,:,1].min(axis=1)-.5).astype(int),0,h)
    ymax=np.clip(np.floor(t[:,:,1].max(axis=1)-.5).astype(int)+1,0,h)
    counts=np.maximum(0,ymax-ymin);idx=np.repeat(np.arange(len(t)),counts)
    if not len(idx):return np.zeros((h,w),bool)
    starts=np.repeat(np.cumsum(counts)-counts,counts)
    yy=np.arange(len(idx))-starts+np.repeat(ymin,counts);yf=yy+.5
    tri=t[idx];xx=[]
    for j,k in [(0,1),(1,2),(2,0)]:
        a,b=tri[:,j],tri[:,k];dy=b[:,1]-a[:,1]
        valid=(np.abs(dy)>1e-10)&(yf>=np.minimum(a[:,1],b[:,1])-1e-9)&(yf<=np.maximum(a[:,1],b[:,1])+1e-9)
        value=a[:,0]+(yf-a[:,1])*(b[:,0]-a[:,0])/np.where(abs(dy)>1e-10,dy,1)
        xx.append(np.where(valid,value,np.nan))
    xs=np.array(xx)
    low=np.min(np.where(np.isnan(xs),np.inf,xs),axis=0)
    high=np.max(np.where(np.isnan(xs),-np.inf,xs),axis=0)
    valid=np.isfinite(low)&np.isfinite(high)
    low=np.where(valid,low,0);high=np.where(valid,high,-1)
    left=np.clip(np.ceil(low-.5).astype(int),0,w)
    right=np.clip(np.floor(high-.5).astype(int)+1,0,w)
    valid &= right>left
    diff=np.zeros((h,w+1),np.int32)
    np.add.at(diff,(yy[valid],left[valid]),1)
    np.add.at(diff,(yy[valid],right[valid]),-1)
    return np.cumsum(diff,axis=1)[:,:w]>0

def iou(a,b):
    return int(np.count_nonzero(a&b))/max(1,int(np.count_nonzero(a|b)))

def grip_check(meshes):
    point=np.array([(207-997)*.0076,.35,5.18])
    intervals={}
    for part in ['RightHand','ClubHandle']:
        crossings=[]
        for mesh in meshes:
            if mesh.part!=part:continue
            tri=mesh.vertices[mesh.triangles()];a,b,c=tri[:,0],tri[:,1],tri[:,2]
            den=(b[:,2]-c[:,2])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,2]-c[:,2])
            valid=abs(den)>1e-9;den=np.where(valid,den,1)
            u=((b[:,2]-c[:,2])*(point[0]-c[:,0])+(c[:,0]-b[:,0])*(point[2]-c[:,2]))/den
            v=((c[:,2]-a[:,2])*(point[0]-c[:,0])+(a[:,0]-c[:,0])*(point[2]-c[:,2]))/den
            good=valid&(u>=0)&(v>=0)&(u+v<=1)
            yy=u*a[:,1]+v*b[:,1]+(1-u-v)*c[:,1]
            crossings.extend(yy[good].tolist())
        intervals[part]=[min(crossings),max(crossings)] if crossings else None
    valid=all(interval and interval[0]<=point[1]<=interval[1] for interval in intervals.values())
    return {'pass':bool(valid),'grip_point':point.tolist(),'ray_axis':'Y',
        'surface_crossing_intervals':intervals,'method':'grip ray crosses both hand and shaft around the shared center'}

def main():
    preview='--preview' in sys.argv
    model=F/('.runtime/surface-preview.blend' if preview else 'Alien_Brute.blend')
    bpy.ops.wm.open_mainfile(filepath=str(model))
    rig=json.loads((F/'rig-Brute.json').read_text())
    pose=json.loads((F/'anims/idle.json').read_text())['keyframes'][0]['joints']
    meshes=meshes_from_scene();grip=grip_check(meshes);vertices=[];faces=[];offset=0
    for mesh in meshes:
        vv=posed_vertices(mesh,pose,rig);vertices.extend(vv);faces.extend(mesh.triangles()+offset);offset+=len(vv)
    vertices=np.array(vertices);faces=np.array(faces);target=np.array([0.,0.,3.8])
    original=F/'../../../concepts/aliens-2026-10-24/brute/master.png'
    rgb=read_png(original);h,w=rgb.shape[:2]
    # Neutral contact shadows are background; warm ivory highlights remain body.
    delta=rgb.max(axis=2).astype(int)-rgb.min(axis=2).astype(int)
    raw=(delta>=12)|(rgb.min(axis=2)<145)
    component=max(_components(raw),key=len);mask=np.zeros((h,w),bool)
    yy,xx=zip(*component);mask[yy,xx]=True
    write_png(F/'master-reference-mask.png',mask.astype(np.uint8)*255)
    coarse_h=256;coarse_w=round(w*coarse_h/h)
    ref=mask[(np.arange(coarse_h)*h/coarse_h).astype(int)[:,None],
             (np.arange(coarse_w)*w/coarse_w).astype(int)[None,:]]
    yy,xx=np.nonzero(ref);bbox=[xx.min(),yy.min(),xx.max()+1,yy.max()+1]
    evaluations=0;history=[]
    limits=np.array([[-85,85],[-15,35],[10,160],[15,240],[-.4,.4],[-.4,.4]])
    def evaluate(p):
        nonlocal evaluations
        if np.any(p<limits[:,0]) or np.any(p>limits[:,1]):return -1.
        evaluations+=1
        return iou(ref,silhouette(vertices,faces,p,coarse_w,coarse_h,target))
    candidates=[]
    for yaw in np.arange(-65,66,13):
        for pitch in (0,12,24):
            for distance in (16,32,75):
                p=np.array([yaw,pitch,distance,50.,0.,0.])
                projected=project(vertices,p,coarse_w,coarse_h,target)
                lo=projected.min(axis=0);hi=projected.max(axis=0)
                factor=min((bbox[2]-bbox[0])/(hi[0]-lo[0]),(bbox[3]-bbox[1])/(hi[1]-lo[1]))
                p[3]*=factor
                projected=project(vertices,p,coarse_w,coarse_h,target)
                center=(projected.min(axis=0)+projected.max(axis=0))/2
                p[4:]=((np.array(bbox[:2])+np.array(bbox[2:]))/2-center)/coarse_w
                candidates.append((evaluate(p),p))
    candidates.sort(key=lambda a:a[0],reverse=True)
    print('MASTER coarse best',candidates[0],flush=True)
    best_score,best=candidates[0]
    for seed_score,seed in candidates[:6]:
        p=seed.copy();score=seed_score
        for scale in (1,.5,.25,.125):
            steps=np.array([6,4,8,6,.018,.018])*scale
            for sweep in range(7):
                improved=False
                for axis in range(6):
                    trials=[]
                    for sign in (-1,1):
                        q=p.copy();q[axis]+=steps[axis]*sign;trials.append((evaluate(q),q))
                    value,q=max(trials,key=lambda a:a[0])
                    if value>score:
                        score,p=value,q;improved=True
                # Distance/focal-length ratio is ill-conditioned; also search
                # them together so perspective changes without losing framing.
                for ratio in (.88,1.12):
                    q=p.copy();q[2:4]*=ratio
                    value=evaluate(q)
                    if value>score:score,p=value,q;improved=True
                if not improved:break
            if score>best_score:best_score,best=score,p.copy()
        history.append({'iou':score,'parameters':p.tolist()})
        print('MASTER refined',score,p.tolist(),flush=True)
    final_mask=silhouette(vertices,faces,best,w,h,target)
    final_iou=iou(mask,final_mask)
    write_png(F/'master-build-mask.png',final_mask.astype(np.uint8)*255)
    overlay=np.full((h,w,3),220,np.uint8)
    overlay[mask&final_mask]=[110,110,110];overlay[mask&~final_mask]=[240,55,55];overlay[~mask&final_mask]=[0,220,240]
    write_png(F/'overlay-master.png',overlay)
    for joint,(_,part) in JOINTS.items():
        obj=bpy.data.objects[part];value=pose.get(joint,[0,0,0]);obj.rotation_mode='XYZ'
        obj.rotation_euler=np.radians(value.get('rot',[0,0,0]) if isinstance(value,dict) else value)
        if joint=='Root':obj.location=np.array(obj['rest_location'])+(value.get('pos',[0,0,0]) if isinstance(value,dict) else [0,0,0])
    bpy.context.view_layer.update()
    scene=bpy.context.scene
    for obj in list(scene.objects):
        if obj.type in ('LIGHT','CAMERA'):bpy.data.objects.remove(obj,do_unlink=True)
    yaw,pitch,distance,lens,sx,sy=best
    right,up,forward=basis(yaw,pitch)
    camera=bpy.data.cameras.new('SolvedMasterCamera');camera.type='PERSP'
    camera.lens=lens;camera.sensor_width=36;camera.sensor_fit='HORIZONTAL'
    camera.shift_x=-sx;camera.shift_y=sy;camera.clip_end=1000
    obj=bpy.data.objects.new(camera.name,camera);scene.collection.objects.link(obj)
    obj.location=target-distance*forward;obj.rotation_euler=Vector(forward).to_track_quat('-Z','Y').to_euler();scene.camera=obj
    scene.render.engine='BLENDER_EEVEE_NEXT';scene.render.resolution_x=w;scene.render.resolution_y=h
    scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA'
    scene.render.film_transparent=True
    scene.view_settings.view_transform='Standard';scene.view_settings.look='None';scene.view_settings.exposure=0
    if hasattr(scene,'eevee'):scene.eevee.taa_render_samples=32
    if scene.world is None:scene.world=bpy.data.worlds.new('NeutralWorld')
    scene.world.use_nodes=True;world=scene.world.node_tree.nodes.get('Background')
    world.inputs['Color'].default_value=(.65,.65,.65,1);world.inputs['Strength'].default_value=.65
    for name,location,power in [('MasterKey',(-4,-6,10),650),('MasterFill',(4,-3,7),300),('MasterRim',(1,4,9),400)]:
        light=bpy.data.lights.new(name,'AREA');light.energy=power;light.size=5
        ob=bpy.data.objects.new(name,light);scene.collection.objects.link(ob);ob.location=location
        ob.rotation_euler=(Vector(target)-ob.location).to_track_quat('-Z','Y').to_euler()
    output=F/'beauty-Brute-master-angle.png';scene.render.filepath=str(output)
    bpy.ops.render.render(write_still=True)
    img=bpy.data.images.load(str(output),check_existing=False)
    alpha=np.array(img.pixels[:]).reshape(h,w,4)[::-1,:,3]>.5
    bpy.data.images.remove(img)
    parity=iou(final_mask,alpha)
    write_png(F/'compare-master.png',np.concatenate([rgb,read_png(output)],axis=1))
    report={'schema':'solved-master-camera-1','pose':'anims/idle.json keyframes[0], unmodified',
        'pose_sha256':hashlib.sha256((F/'anims/idle.json').read_bytes()).hexdigest(),
        'model':str(model.relative_to(F)),'model_sha256':hashlib.sha256(model.read_bytes()).hexdigest(),
        'build_artifact_sha256':{name:hashlib.sha256((F/name).read_bytes()).hexdigest() for name in
            ['compare.json','rig-Brute.json','surface-feature-inventory.json','surface.json','surface_details.py']},
        'club_grip_validation':grip,
        'master_sha256':hashlib.sha256(original.read_bytes()).hexdigest(),
        'projection':'perspective','yaw_degrees':yaw,'pitch_degrees':pitch,'distance_studs':distance,
        'focal_length_mm':lens,'sensor_width_mm':36,'sensor_fit':'HORIZONTAL',
        'target':target.tolist(),'location':obj.location[:],'direction':forward.tolist(),
        'shift_x':float(camera.shift_x),'shift_y':float(camera.shift_y),'resolution':[w,h],
        'mask_method':'largest connected component of RGB channel spread >=12 or minimum channel <145; neutral ground shadows excluded; holes preserved',
        'search':{'evaluations':evaluations,'coarse_resolution':[coarse_w,coarse_h],'limits':limits.tolist(),'multi_start_results':history},
        'iou':final_iou,'coarse_iou':best_score,'intersection_pixels':int((mask&final_mask).sum()),
        'union_pixels':int((mask|final_mask).sum()),'threshold':.85,'pass':final_iou>=.85,
        'blender_alpha_iou':iou(mask,alpha),'raster_blender_parity_iou':parity,
        'camera_parity_pass':parity>=.99,'geometry_or_pose_fitted':False}
    (F/'compare-master.json').write_text(json.dumps(report,indent=2)+'\n')
    (F/'master-camera.json').write_text(json.dumps(report,indent=2)+'\n')
    print('MASTER SOLVED',json.dumps({'iou':final_iou,'blender_alpha_iou':report['blender_alpha_iou'],
        'camera_parity_iou':parity,'evaluations':evaluations,'camera':best.tolist()}),flush=True)
    if parity<.99:raise ValueError('Perspective camera/render silhouette parity failed')

if __name__=='__main__':main()

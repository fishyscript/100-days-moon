"""Fit a perspective camera to the untouched first idle keyframe and master mask.
No display-pose fitting, nonuniform image warp, or palette alteration is used.
"""
import json, math, sys, time, hashlib
from pathlib import Path
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
import numpy as np
import bpy
from mathutils import Vector
from build_common import meshes_from_scene
from compare import posed_vertices
from refs import read_png, write_png
from geometry import write_json
from rig import JOINTS


def image_rgb(path):
    img=bpy.data.images.load(str(path.resolve()),check_existing=False)
    try:
        img.colorspace_settings.name='Non-Color'
        a=np.array(img.pixels[:]).reshape(img.size[1],img.size[0],4)[::-1]
        return np.rint(np.clip(a[:,:,:3],0,1)*255).astype(np.uint8)
    finally:bpy.data.images.remove(img)


def basis(yaw,pitch):
    a,b=np.radians([yaw,pitch])
    forward=np.array([np.sin(a)*np.cos(b),np.cos(a)*np.cos(b),-np.sin(b)])
    right=np.cross(forward,[0,0,1]);right/=np.linalg.norm(right)
    return right,np.cross(right,forward),forward


def project(vertices,p,w,h,target):
    right,up,forward=basis(p[0],p[1]);v=vertices-target
    distance,scale=np.exp(p[2:4]);depth=v@forward+distance
    return np.column_stack([w/2+scale*distance*(v@right)/depth+p[4]*w,
                            h/2-scale*distance*(v@up)/depth+p[5]*w,depth])


def mask_triangles(projected,triangles,w,h):
    # Batched per-triangle bounding boxes: identical pixel-centre barycentrics
    # to the kit rasterizer, with no z-buffer needed for a silhouette union.
    tri=projected[triangles,:2]
    lo=np.maximum(0,np.floor(tri.min(axis=1))).astype(int)
    hi=np.minimum([w,h],np.ceil(tri.max(axis=1))).astype(int)
    sizes=np.maximum(0,hi-lo);counts=np.prod(sizes,axis=1)
    nonzero=np.flatnonzero(counts)
    if not len(nonzero):return np.zeros((h,w),bool)
    tri=tri[nonzero];lo=lo[nonzero];sizes=sizes[nonzero];counts=counts[nonzero]
    # Avoid adversarial off-camera triangles allocating unbounded arrays.
    out=np.zeros((h,w),bool)
    for start in range(0,len(tri),256):
        t=tri[start:start+256];l=lo[start:start+256];sz=sizes[start:start+256];n=counts[start:start+256]
        idx=np.repeat(np.arange(len(t)),n)
        offset=np.arange(int(n.sum()))-np.repeat(np.r_[0,np.cumsum(n)[:-1]],n)
        xx=l[idx,0]+offset%sz[idx,0];yy=l[idx,1]+offset//sz[idx,0]
        a,b,c=t[:,0],t[:,1],t[:,2]
        den=(b[:,1]-c[:,1])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,1]-c[:,1])
        safe=np.where(abs(den)>1e-12,den,1)
        px,py=xx+.5,yy+.5
        wa=((b[idx,1]-c[idx,1])*(px-c[idx,0])+(c[idx,0]-b[idx,0])*(py-c[idx,1]))/safe[idx]
        wb=((c[idx,1]-a[idx,1])*(px-c[idx,0])+(a[idx,0]-c[idx,0])*(py-c[idx,1]))/safe[idx]
        inside=(wa>=-1e-9)&(wb>=-1e-9)&(wa+wb<=1+1e-9)&(abs(den[idx])>1e-12)
        out[yy[inside],xx[inside]]=True
    return out


def score_masks(a,b):
    i=int(np.count_nonzero(a&b));u=int(np.count_nonzero(a|b))
    return {'iou':i/u if u else 0,'intersection_pixels':i,'union_pixels':u,
            'reference_pixels':int(b.sum()),'render_pixels':int(a.sum())}


def solve(vertices,triangles,master_mask,target):
    full_h,full_w=master_mask.shape
    stride=8;ref=master_mask[stride//2::stride,stride//2::stride];h,w=ref.shape
    y,x=np.nonzero(ref);ref_bounds=[x.min(),y.min(),x.max()+1,y.max()+1]
    evaluations=0
    def score(p):
        nonlocal evaluations
        distance,scale=np.exp(p[2:4]);lens=scale*distance/w*36
        if not (-100<=p[0]<=100 and -30<=p[1]<=40 and 7<=distance<=80 and 18<=lens<=240):return -1
        pr=project(vertices,p,w,h,target)
        if pr[:,2].min()<.5:return -1
        if (pr[:,:2].min(0)<[1,1]).any() or (pr[:,:2].max(0)>[w-1,h-1]).any():return -1
        evaluations+=1
        return score_masks(mask_triangles(pr,triangles,w,h),ref)['iou']
    seeds=[]
    for yaw in np.arange(-85,86,10):
        for pitch in [-12,0,10,22]:
            for distance in [10,22,45]:
                p=np.array([yaw,pitch,np.log(distance),0.,0.,0.])
                pr=project(vertices,p,w,h,target)
                lo,hi=pr[:,:2].min(0),pr[:,:2].max(0)
                scale=min((ref_bounds[2]-ref_bounds[0])/(hi[0]-lo[0]),
                          (ref_bounds[3]-ref_bounds[1])/(hi[1]-lo[1]))
                p[3]=np.log(scale)
                pr=project(vertices,p,w,h,target);lo,hi=pr[:,:2].min(0),pr[:,:2].max(0)
                p[4]=(sum(ref_bounds[::2])/2-(lo[0]+hi[0])/2)/w
                p[5]=(sum(ref_bounds[1::2])/2-(lo[1]+hi[1])/2)/w
                val=score(p)
                if val>=0:seeds.append((val,p))
    seeds.sort(key=lambda x:-x[0]);print('CAMERA COARSE',seeds[0][0],seeds[0][1].tolist(),flush=True)
    # Retain different views, not twelve almost-identical scale starts.
    selected=[]
    for val,p in seeds:
        if all(abs(p[0]-q[1][0])>8 or abs(p[1]-q[1][1])>9 for q in selected):selected.append((val,p))
        if len(selected)>=8:break
    candidates=[]
    for val,p in selected:
        for factor in [1,.5,.25,.1]:
            steps=np.array([5,4,.25,.055,.022,.022])*factor
            for sweep in range(7):
                changed=False
                for i,step in enumerate(steps):
                    options=[]
                    for sign in [-1,1]:
                        q=p.copy();q[i]+=sign*step;options.append((score(q),q))
                    best=max(options,key=lambda a:a[0])
                    if best[0]>val+1e-7:val,p=best;changed=True
                if not changed:break
        candidates.append((val,p.copy()));print('CAMERA LOCAL',val,p.tolist(),flush=True)
    val,p=max(candidates,key=lambda a:a[0])
    # Re-score and refine at half the final image dimension (not just a tiny mask).
    stride=3;ref=master_mask[1::3,1::3];h,w=ref.shape
    p[3]+=math.log(w/(full_w/8))
    val=score(p)
    for factor in [1,.4]:
        for sweep in range(4):
            changed=False
            for i,step in enumerate(np.array([.6,.6,.05,.009,.003,.003])*factor):
                for sign in [-1,1]:
                    q=p.copy();q[i]+=step*sign;s=score(q)
                    if s>val+1e-7:p=q;val=s;changed=True
            if not changed:break
    p[3]+=math.log(full_w/w)
    return p,{'evaluations':evaluations,'coarse_top_iou':seeds[0][0],
              'refined_search_iou':val,'coarse_resolution':[full_w//8,full_h//8],
              'refined_resolution':[w,h], 'algorithm':'perspective yaw/pitch grid, 8 distinct multi-start coordinate searches, fine resolution search',
              'bounds':{'yaw_degrees':[-100,100],'pitch_degrees':[-30,40],
                        'distance_studs':[7,80],'focal_length_mm':[18,240]},
              'full_creature_in_frame':True, 'additional_nuisance_parameters':'camera horizontal/vertical shift; no image warp or pose fitting'}


def main():
    start=time.time();config=json.loads((F/'body.json').read_text());settings=json.loads((F/'surface.json').read_text())
    preview='--preview' in sys.argv
    model=F/('.runtime/surface-preview.blend' if preview else 'Alien_Scythe.blend')
    bpy.ops.wm.open_mainfile(filepath=str(model))
    rig=json.loads((F/'rig-Scythe.json').read_text());clip=json.loads((F/'anims/idle.json').read_text())
    pose=clip['keyframes'][0]['joints'];meshes=meshes_from_scene()
    vertices=[];triangles=[];offset=0
    for mesh in meshes:
        v=posed_vertices(mesh,pose,rig);vertices.extend(v);triangles.extend(mesh.triangles()+offset);offset+=len(v)
    vertices=np.asarray(vertices);triangles=np.asarray(triangles)
    master=image_rgb(F/settings['master']);h,w=master.shape[:2]
    rgb=master.astype(int)
    # This is the reference author's documented foreground rule. Neutral soft
    # shadows/background stay excluded; no dilation or filling pose gaps.
    mask=((rgb.max(2)-rgb.min(2)>=14)&(rgb.min(2)<235))|(rgb.max(2)<160)
    write_png(F/'master-mask.png',mask.astype(np.uint8)*255)
    target=np.array([0.,0.,3.3])
    cached=F/'compare-master.json'
    if '--reuse-camera' in sys.argv and cached.exists():
        previous=json.loads(cached.read_text());p=np.array(previous['parameters']);search=previous['search']
    else:p,search=solve(vertices,triangles,mask,target)
    projected=project(vertices,p,w,h,target)
    software_mask=mask_triangles(projected,triangles,w,h);metrics=score_masks(software_mask,mask)
    overlay=np.full((h,w,3),220,np.uint8);overlay[mask&~software_mask]=[240,55,55]
    overlay[software_mask&~mask]=[0,220,240];overlay[mask&software_mask]=[110,110,110]
    write_png(F/'overlay-master.png',overlay)
    for joint,(_,part) in JOINTS.items():
        obj=bpy.data.objects[part];value=pose.get(joint,[0,0,0]);obj.rotation_mode='XYZ'
        obj.rotation_euler=np.radians(value.get('rot',[0,0,0]) if isinstance(value,dict) else value)
        if joint=='Root':obj.location=np.array(obj['rest_location'])+(value.get('pos',[0,0,0]) if isinstance(value,dict) else [0,0,0])
    bpy.context.view_layer.update()
    # Confirm native rigid hierarchy is the same posed geometry the search saw.
    native=np.concatenate([m.vertices for m in meshes_from_scene()])
    pose_error=float(abs(native-vertices).max())
    scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT'
    scene.render.resolution_x=w;scene.render.resolution_y=h;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA';scene.render.film_transparent=True
    scene.view_settings.view_transform='Standard';scene.view_settings.look='None';scene.view_settings.exposure=0
    if hasattr(scene,'eevee'):scene.eevee.taa_render_samples=16
    if scene.world is None:scene.world=bpy.data.worlds.new('FairMasterWorld')
    scene.world.use_nodes=True;world=scene.world.node_tree.nodes.get('Background')
    world.inputs['Color'].default_value=(.65,.65,.65,1);world.inputs['Strength'].default_value=.65
    for obj in list(scene.objects):
        if obj.type=='LIGHT':bpy.data.objects.remove(obj,do_unlink=True)
    for name,offset,power in [('FairKey',(-4,-6,7),650),('FairFill',(4,-3,3),280),('FairRim',(1,4,6),400)]:
        light=bpy.data.lights.new(name,'AREA');light.energy=power;light.size=5
        obj=bpy.data.objects.new(name,light);scene.collection.objects.link(obj);obj.location=target+offset
        obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    right,up,forward=basis(p[0],p[1]);distance,scale=np.exp(p[2:4]);lens=scale*distance/w*36
    cam=bpy.data.cameras.new('SolvedMasterCamera');cam.type='PERSP';cam.sensor_fit='HORIZONTAL';cam.sensor_width=36
    cam.lens=lens;cam.shift_x=-p[4];cam.shift_y=p[5];cam.clip_end=1000
    obj=bpy.data.objects.new(cam.name,cam);scene.collection.objects.link(obj);obj.location=target-forward*distance
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler();scene.camera=obj
    output=F/'beauty-Scythe-master-angle.png';scene.render.filepath=str(output)
    bpy.ops.render.render(write_still=True)
    # Read alpha as numeric data; composite on a flat neutral background only.
    img=bpy.data.images.load(str(output),check_existing=False);img.colorspace_settings.name='Non-Color'
    rgba=np.array(img.pixels[:]).reshape(h,w,4)[::-1];bpy.data.images.remove(img)
    alpha=rgba[:,:,3];render_mask=alpha>=.5
    render_rgb=np.rint(np.clip(rgba[:,:,:3]*alpha[:,:,None]+.86*(1-alpha[:,:,None]),0,1)*255).astype(np.uint8)
    write_png(F/'compare-master.png',np.concatenate([master,render_rgb],axis=1))
    write_png(F/'render-master-mask.png',render_mask.astype(np.uint8)*255)
    evidence={'schema':'alien-fair-master-1','pose':'anims/idle.json, keyframes[0], unchanged',
         'pose_sha256':hashlib.sha256((F/'anims/idle.json').read_bytes()).hexdigest(),
         'model':str(model.relative_to(F)),'parameters':p.tolist(),'target':target.tolist(),
         'yaw_degrees':float(p[0]),'pitch_degrees':float(p[1]),'distance_studs':float(distance),
         'focal_length_mm':float(lens),'sensor_width_mm':36,'shift_x':float(cam.shift_x),'shift_y':float(cam.shift_y),
         'location':list(obj.location),'direction':forward.tolist(),'resolution':[w,h],
         'master_mask_rule':'(max-min >= 14 and min < 235) OR max < 160; from reference notes; no dilation, fill, or warp',
         'silhouette':metrics,'render_alpha_silhouette':score_masks(render_mask,mask),
         'render_vs_search_mask':score_masks(render_mask,software_mask),
         'native_pose_max_coordinate_error_studs':pose_error,'search':search,
         'projected_bounds_pixels':[projected[:,:2].min(0).tolist(),projected[:,:2].max(0).tolist()],
         'full_creature_in_frame':bool((projected[:,:2].min(0)>=[0,0]).all() and (projected[:,:2].max(0)<=[w,h]).all()),
         'threshold':.85,'pass':metrics['iou']>=.85,'seconds':time.time()-start,
         'palette':'body.json original six material swatches; neutral lights; no colour substitutions'}
    write_json(cached,evidence);write_json(F/'master-camera.json',evidence)
    print('FAIR MASTER',json.dumps(evidence),flush=True)

if __name__=='__main__':main()

"""Constrained rigid-pose refinement against fixed-scale reference silhouettes.

Changes joint rotations and Root height only. Foot targets remain fixed and
two-link arm/leg lengths remain invariant. The input PNGs are never modified.
"""
import copy,json,math,sys,time
from pathlib import Path
import numpy as np
import bpy
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'kit'))
from build_common import meshes_from_scene
from refs import Reference
from rig import pose_matrices
from anim import Clip
from compare import Camera,comparison,rasterize
from paint import load_palette

ns={'__file__':str(HERE/'author_anims.py'),'__name__':'pose_helpers'}
exec((HERE/'author_anims.py').read_text().split("save('idle'")[0],ns)
arm,leg,transform=ns['arm'],ns['leg'],ns['transform']
J,RIG=ns['J'],ns['RIG']
bpy.ops.wm.open_mainfile(filepath=str(HERE/'Alien_Brute.blend'))
meshes=meshes_from_scene();rig=json.loads((HERE/'rig-Brute.json').read_text())
palette,_=load_palette(HERE/'../../aliens/palette.json')
packed=[]
for m in meshes:
    packed.append((m.part if m.part!='ClubHandle' else 'RightHand',m.vertices,m.triangles()))

def mask_for(pose,ref,step=6):
    h,w=ref.mask[::step,::step].shape;mask=np.zeros((h,w),bool)
    mat=pose_matrices(RIG,pose)
    camera=Camera.from_reference(ref);camera.studs_per_pixel*=step;camera.origin_px/=step
    for part,v,tri in packed:
        mm=mat[part];pts=camera.project(v@mm[:3,:3].T+mm[:3,3])[:,:2]
        for ind in tri:
            a,b,c=pts[ind]
            x0=max(0,math.floor(min(a[0],b[0],c[0])));x1=min(w,math.ceil(max(a[0],b[0],c[0])))
            y0=max(0,math.floor(min(a[1],b[1],c[1])));y1=min(h,math.ceil(max(a[1],b[1],c[1])))
            if x0>=x1 or y0>=y1:continue
            den=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
            if abs(den)<1e-10:continue
            yy,xx=np.ogrid[y0:y1,x0:x1];xx=xx+.5;yy=yy+.5
            u=((b[1]-c[1])*(xx-c[0])+(c[0]-b[0])*(yy-c[1]))/den
            v=((c[1]-a[1])*(xx-c[0])+(a[0]-c[0])*(yy-c[1]))/den
            mask[y0:y1,x0:x1]|=(u>=0)&(v>=0)&(u+v<=1)
    return mask

results=[]
for clipname in ['attack','jump','walk','fall']:
    path=HERE/'anims'/f'{clipname}.json';data=json.loads(path.read_text());source=copy.deepcopy(data);clip=Clip(source)
    refs=[s for s in data['refs'] if s['view']=='left']
    corrections=[]
    for spec in refs:
        pose=clip.pose(spec['time']);mat=pose_matrices(RIG,pose)
        feet={s:transform(mat[s+'Foot'],J[s+'Ankle']) for s in ['Left','Right']}
        targets={s:transform(mat[s+'Hand'],J[s+'Wrist']) for s in ['Left','Right']}
        poles={s:transform(mat[s+'LowerArm'],J[s+'Elbow']) for s in ['Left','Right']}
        clubdir=mat['RightHand'][:3,:3]@np.array([0,0,-1])
        ref=Reference.load(HERE/'anims'/spec['image'],spec['view'],studs_per_pixel=spec['studs_per_pixel'],origin_px=spec['origin_px'],threshold=65)
        target_mask=ref.mask[::6,::6]
        def candidate(vals):
            p=copy.deepcopy(pose);p['Root']['pos'][2]+=vals[0];p['Waist'][0]+=vals[1];p['Neck'][0]-=vals[1]*.45
            for s in ['Left','Right']:
                leg(p,s,feet[s][1],feet[s][2]-J[s+'Ankle'][2])
            for s,offset in [('Left',2),('Right',4)]:
                goal=targets[s].copy();goal[1]+=vals[offset];goal[2]+=vals[offset+1]
                pole=poles[s].copy();pole[1]+=vals[6 if s=='Left' else 7]
                arm(p,s,goal,pole,club=clubdir if s=='Right' or clipname=='attack' else None)
            return p
        def score(vals):
            a=mask_for(candidate(vals),ref)
            return np.count_nonzero(a&target_mask)/np.count_nonzero(a|target_mask)
        values=np.zeros(8);best=score(values);before=best
        # Bounded, coarse-to-fine parameter search; no geometry or scale fitting.
        limits=np.array([.7,20,.8,.65,.8,.65,.65,.65])
        for turn,step in enumerate([np.array([.22,8,.28,.22,.28,.22,.25,.25]),np.array([.10,4,.13,.1,.13,.1,.12,.12])]):
            for dim in range(8):
                winner=values.copy()
                for sign in [-1,1]:
                    trial=values.copy();trial[dim]=np.clip(trial[dim]+sign*step[dim],-limits[dim],limits[dim])
                    value=score(trial)
                    if value>best:best=value;winner=trial
                values=winner
            print('FIT',clipname,spec['image'],turn,round(before,4),'->',round(best,4),values.tolist(),flush=True)
        corrections.append((spec['time'],values,candidate,copy.deepcopy(pose)))
        result=dict(clip=clipname,image=spec['image'],before=before,after=best,parameters=values.tolist())
        results.append(result)
        # Apply optimized pose to keys that held this exact pose, preserving times.
        optimized=candidate(values)
        for key in data['keyframes']:
            old=clip.pose(key['time'])
            if key['time']==spec['time'] or all(np.allclose(old[n]['rot'] if n=='Root' else old[n],pose[n]['rot'] if n=='Root' else pose[n]) for n in old):
                key['joints']=copy.deepcopy(optimized)
        # Passing/contact walk must keep solved foot targets throughout the curve.
        if clipname=='walk':
            for key in data['keyframes']:
                t=key['time'];phase=t/clip.duration
                weight=(1+math.cos(4*math.pi*phase))/2 if spec['time']==0 else (1-math.cos(4*math.pi*phase))/2
                p=Clip(data).pose(t);pm=pose_matrices(RIG,p)
                f={s:transform(pm[s+'Foot'],J[s+'Ankle']) for s in ['Left','Right']}
                p['Root']['pos'][2]+=values[0]*weight;p['Waist'][0]+=values[1]*weight;p['Neck'][0]-=values[1]*weight*.45
                for s in ['Left','Right']:leg(p,s,f[s][1],f[s][2]-J[s+'Ankle'][2])
                # Retain the authored arm cycle; torso/ground changes apply smoothly.
                key['joints']=p
        if data['loop']:data['keyframes'][-1]['joints']=copy.deepcopy(data['keyframes'][0]['joints'])
    previous={}
    for key in data['keyframes']:
        for name,value in key['joints'].items():
            if name=='Root':continue
            if name in previous:value=[v+360*round((p-v)/360) for v,p in zip(value,previous[name])];key['joints'][name]=value
            previous[name]=value
    if data['loop']:data['keyframes'][-1]['joints']=copy.deepcopy(data['keyframes'][0]['joints'])
    path.write_text(json.dumps(data,indent=2)+'\n')
(HERE/'pose-refinement.json').write_text(json.dumps(results,indent=2)+'\n')

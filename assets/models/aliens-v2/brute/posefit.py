"""Brute-only fixed-scale rigid pose fitting and reproducible export.

Run with Blender 4.4's bundled Python; no installed dependencies required.
All writes go to anims/posefit, anims/, or this new helper. The current .blend
and rig are read-only. The NumPy silhouette accelerator uses exactly the kit's
pixel-centre triangle coverage; full-resolution scores use compare.rasterize.
"""
import argparse
import copy
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import time
import numpy as np

F = Path(__file__).resolve().parent
KIT = F.parent / 'kit'
OUT = F / 'anims' / 'posefit'
sys.path.insert(0, str(KIT))
from anim import Clip
from compare import Camera, rasterize, comparison
from geometry import Mesh, transform_points, euler_matrix, write_json
from refs import Reference, read_png, write_png
from rig import pose_matrices, JOINTS

BLENDER = Path(r'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe')
NAMES = ('idle', 'walk', 'attack', 'jump', 'fall')

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def launch(script, folder, args=(), log_name='export.log'):
    """Kit launcher interface, with every runtime write redirected into anims."""
    runtime = OUT / 'runtime'
    env = os.environ.copy()
    for key, sub in {'BLENDER_USER_RESOURCES':'', 'BLENDER_USER_CONFIG':'config',
                     'BLENDER_USER_SCRIPTS':'scripts', 'BLENDER_USER_EXTENSIONS':'extensions',
                     'TEMP':'temp', 'TMP':'temp', 'TMPDIR':'temp'}.items():
        p = runtime / sub; p.mkdir(parents=True, exist_ok=True); env[key] = str(p)
    env['PYTHONDONTWRITEBYTECODE'] = '1'; env['OMP_NUM_THREADS'] = '2'
    cmd = [str(BLENDER), '--background', '--factory-startup', '--threads', '2',
           '--python-exit-code', '1', '--python', str(script), '--', *map(str,args)]
    with (OUT / log_name).open('w', encoding='utf8') as log:
        proc = subprocess.Popen(cmd, env=env, cwd=F, stdout=log, stderr=subprocess.STDOUT,
                                creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
        print('BLENDER', proc.pid, OUT/log_name, flush=True)
        return proc.wait()

def extract():
    import bpy
    from build_common import meshes_from_scene
    bpy.ops.wm.open_mainfile(filepath=str(F/'Alien_Brute.blend'))
    meshes = meshes_from_scene(); data = {}; meta = []
    for i,m in enumerate(meshes):
        data[f'v{i}'] = m.vertices; data[f't{i}'] = m.triangles()
        meta.append([m.name,m.part,m.colour])
    data['meta'] = np.array(meta)
    np.savez_compressed(OUT/'current-geometry.npz', **data)
    print('CURRENT GEOMETRY', len(meshes), sum(len(m.triangles()) for m in meshes), flush=True)

def downsample(ref, factor):
    # Sample at the coarse pixel centre, not the original top-left corner.
    iy = np.minimum((np.arange(math.ceil(ref.mask.shape[0]/factor))+.5)*factor,ref.mask.shape[0]-1).astype(int)
    ix = np.minimum((np.arange(math.ceil(ref.mask.shape[1]/factor))+.5)*factor,ref.mask.shape[1]-1).astype(int)
    return Reference(ref.view, ref.rgb[iy[:,None],ix], ref.mask[iy[:,None],ix], ref.bbox,
                     ref.studs_per_pixel*factor, ref.origin_px/factor)

def triangle_mask(projected, triangles, width, height):
    """Vectorised kit barycentric coverage, including clipping and shared edges."""
    q = projected[triangles,:2]
    lo = np.maximum(np.floor(q.min(axis=1)).astype(int), [0,0])
    hi = np.minimum(np.ceil(q.max(axis=1)).astype(int), [width,height])
    sizes = np.maximum(0,hi-lo); counts = sizes[:,0]*sizes[:,1]
    ids = np.repeat(np.arange(len(q)),counts)
    out = np.zeros((height,width),bool)
    if not len(ids): return out
    offset = np.arange(len(ids))-np.repeat(np.cumsum(counts)-counts,counts)
    x = lo[ids,0]+offset%sizes[ids,0]; y = lo[ids,1]+offset//sizes[ids,0]
    a,b,c = q[:,0],q[:,1],q[:,2]
    denom = (b[:,1]-c[:,1])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,1]-c[:,1])
    valid = abs(denom[ids])>=1e-12
    safe = np.where(abs(denom)<1e-12,1,denom)
    xx=x+.5-c[ids,0]; yy=y+.5-c[ids,1]
    wa=((b[ids,1]-c[ids,1])*xx+(c[ids,0]-b[ids,0])*yy)/safe[ids]
    wb=((c[ids,1]-a[ids,1])*xx+(a[ids,0]-c[ids,0])*yy)/safe[ids]
    inside=valid&(wa>=-1e-9)&(wb>=-1e-9)&(1-wa-wb>=-1e-9)
    out[y[inside],x[inside]]=True
    return out

class Scene:
    def __init__(self):
        manifest=json.loads((OUT/'baseline-manifest.json').read_text())
        for filename in ('Alien_Brute.blend','rig-Brute.json'):
            if sha(F/filename)!=manifest[filename]:
                raise ValueError(f'{filename} changed after extraction; create a fresh pose-fit baseline')
        self.rig=json.loads((F/'rig-Brute.json').read_text())
        self.joints={k:np.array(v['position']) for k,v in self.rig['joints'].items()}
        cache=np.load(OUT/'current-geometry.npz'); self.meshes=[]; self.groups={}
        for i,(name,part,colour) in enumerate(cache['meta']):
            m=Mesh(cache[f'v{i}'],cache[f't{i}'],str(part),str(colour),str(name)); self.meshes.append(m)
            part=self.rig['equipment']['limb'] if part=='ClubHandle' else str(part)
            self.groups.setdefault(part,[]).append(m)
        self.parts={}
        for part,meshes in self.groups.items():
            vertices=[];triangles=[];n=0
            for m in meshes:
                vertices.append(m.vertices);triangles.append(m.triangles()+n);n+=len(m.vertices)
            self.parts[part]=(np.concatenate(vertices),np.concatenate(triangles))
        from paint import load_palette
        self.palette=load_palette(F/'../../aliens/palette.json')[0]
        self.cache={}

    def render(self,pose,ref):
        camera=Camera.from_reference(ref); mats=pose_matrices(self.rig['joints'],pose)
        out=np.zeros_like(ref.mask)
        camkey=(ref.view,ref.studs_per_pixel,*ref.origin_px,*ref.mask.shape)
        for part,(v,t) in self.parts.items():
            key=(part,camkey,mats[part].tobytes())
            mask=self.cache.get(key)
            if mask is None:
                mask=triangle_mask(camera.project(transform_points(v,mats[part])),t,camera.width,camera.height)
                if len(self.cache)>900:self.cache.clear()
                self.cache[key]=mask
            out|=mask
        return out

    def foot(self,pose,side):
        m=pose_matrices(self.rig['joints'],pose)[side+'Foot']
        v=transform_points(self.parts[side+'Foot'][0],m)
        return float(v[:,2].min()),transform_points([self.joints[side+'Ankle']],m)[0],m[:3,:3]

def iou(a,b):
    return float((a&b).sum())/max(1,int((a|b).sum()))

def grounded_sides(name,t):
    if name=='walk':return ('Left','Right') if t==0 else ('Left',)
    if name in ('idle','attack') or (name=='jump' and t==0):return ('Left','Right')
    return ()

def load_reference(spec):
    path=(F/'anims'/spec['image']).resolve(); cached=OUT/(path.stem+'-mask.npz')
    if cached.exists():
        d=np.load(cached);rgb=d['rgb'];mask=d['mask'];bbox=tuple(d['bbox'])
    else:
        ref=Reference.load(path,spec['view'],studs_per_pixel=0.0076,origin_px=spec['origin_px'],threshold=65)
        rgb,mask,bbox=ref.rgb,ref.mask,ref.bbox
        np.savez_compressed(cached,rgb=rgb,mask=mask,bbox=bbox)
    # The turnaround determines scale. Placement is subsequently fitted.
    return Reference(spec['view'],rgb,mask,bbox,0.0076,np.array(spec['origin_px'],float))

def prepare():
    OUT.mkdir(parents=True,exist_ok=True); baseline=OUT/'baseline';baseline.mkdir(exist_ok=True)
    if not (OUT/'baseline-manifest.json').exists():
        manifest={}
        for name in NAMES:
            for suffix in ('.json','-report.json'):
                p=F/'anims'/f'{name}{suffix}';(baseline/p.name).write_bytes(p.read_bytes());manifest[str(p.relative_to(F))]=sha(p)
        for p in [F/'Alien_Brute.blend',F/'rig-Brute.json',F/'body.json']:
            manifest[p.name]=sha(p)
        write_json(OUT/'baseline-manifest.json',manifest)
    if launch(Path(__file__),F,['extract'],'extract.log'):raise RuntimeError('current geometry extraction failed')
    for name in NAMES:
        data=json.loads((baseline/f'{name}.json').read_text())
        for spec in data['refs']:load_reference(spec)
    print('PREPARED current model and immutable before sources',flush=True)

def angle_array(pose):
    return np.array([pose[j]['rot'] if j=='Root' else pose[j] for j in JOINTS],float)

def matrix_euler(r):
    y=math.asin(float(np.clip(-r[2,0],-1,1)))
    if abs(math.cos(y))>1e-7:x=math.atan2(r[2,1],r[2,2]);z=math.atan2(r[1,0],r[0,0])
    else:x=math.atan2(-r[1,2],r[1,1]);z=0
    return np.degrees([x,y,z]).tolist()

def align(a,b):
    a=np.array(a,float);b=np.array(b,float);a/=np.linalg.norm(a);b/=np.linalg.norm(b)
    v=np.cross(a,b);c=float(a@b)
    if c<-.999999:return euler_matrix([0,180,0])
    k=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]])
    return np.eye(3)+k+k@k/(1+c)

def solve_arm(scene,pose,side,target,pole,rotation=None):
    J=scene.joints;shoulder,elbow,wrist=[side+n for n in ('Shoulder','Elbow','Wrist')]
    parent=pose_matrices(scene.rig['joints'],pose)['UpperTorso'];origin=transform_points([J[shoulder]],parent)[0]
    delta=np.asarray(target)-origin;distance=np.linalg.norm(delta);axis=delta/max(distance,1e-9)
    a,b=J[elbow]-J[shoulder],J[wrist]-J[elbow];la,lb=np.linalg.norm(a),np.linalg.norm(b)
    distance=np.clip(distance,abs(la-lb)+.001,la+lb-.001)
    along=(la*la-lb*lb+distance*distance)/(2*distance)
    perp=np.asarray(pole)-origin;perp-=axis*(perp@axis);perp/=np.linalg.norm(perp)
    middle=origin+axis*along+perp*math.sqrt(max(0,la*la-along*along))
    upper=align(a,middle-origin);lower=align(b,np.asarray(target)-middle)
    pose[shoulder]=matrix_euler(parent[:3,:3].T@upper);pose[elbow]=matrix_euler(upper.T@lower)
    if rotation is not None:pose[wrist]=matrix_euler(lower.T@rotation)

def solve_leg(scene,pose,side,ankle,rotation):
    """Two rigid bones; forward knee bend and preserved rigid foot orientation."""
    J=scene.joints; hip,knee,ank=[side+x for x in ('Hip','Knee','Ankle')]
    def pivot(j):
        m=pose_matrices(scene.rig['joints'],pose)[scene.rig['joints'][j]['part0']]
        return transform_points([J[j]],m)[0],m[:3,:3]
    h,_=pivot(hip);delta=np.array(ankle)-h;length=np.linalg.norm(delta)
    l1=np.linalg.norm(J[knee]-J[hip]);l2=np.linalg.norm(J[ank]-J[knee])
    d=min(length,l1+l2-1e-5);direction=delta/max(length,1e-9)
    along=(d*d+l1*l1-l2*l2)/(2*d);height=math.sqrt(max(0,l1*l1-along*along))
    bend=np.array([0.,-1,0]);bend-=direction*(bend@direction);bend/=np.linalg.norm(bend)
    k=h+direction*along+bend*height
    for joint,end,target in ((hip,knee,k),(knee,ank,ankle)):
        p,r=pivot(joint);pose[joint]=matrix_euler(align(J[end]-J[joint],r.T@(np.array(target)-p)))
    _,r=pivot(ank);pose[ank]=matrix_euler(r.T@rotation)
    return max(0,length-l1-l2)

def ground(scene,pose):
    result=copy.deepcopy(pose)
    # Lower the root if grounding would require stretching a leg.
    for _ in range(25):
        excess=0
        for side in ('Left','Right'):
            z,a,r=scene.foot(result,side);a[2]-=z
            excess=max(excess,solve_leg(scene,result,side,a,r))
        if excess<1e-4:break
        result['Root']['pos'][2]-=excess+.005
    return result

def walk_pose(scene,pose,t):
    """Exact .60-second / 2.70-stud stance, on the current rigid feet."""
    p=copy.deepcopy(pose)
    targets={}
    for side,offset in [('Left',0),('Right',.5)]:
        phase=(t/.6+offset)%1
        if phase<=.5:
            y=-1.35+phase*5.4;lift=0
        else:
            u=(phase-.5)*2;edge=.08
            # Preserve stance velocity until the toe has cleared the contact band.
            if u<edge:y=1.35+2.7*u
            elif u>1-edge:y=-1.35+2.7*(u-1)
            else:
                v=(u-edge)/(1-2*edge);a=1.35+2.7*edge;b=-a;d=2.7*(1-2*edge)
                y=(2*v**3-3*v*v+1)*a+(v**3-2*v*v+v)*d+(-2*v**3+3*v*v)*b+(v**3-v*v)*d
            lift=.55*math.sin(math.pi*u)**1.25
        v=scene.parts[side+'Foot'][0];a=scene.joints[side+'Ankle'].copy()
        a[1]=y;a[2]-=v[:,2].min();a[2]+=lift
        targets[side]=a
    # Reserve a little knee flexion instead of hitting the straight-leg IK
    # singularity, which creates a sharp knee snap as the swing comes forward.
    lower=0.
    mats=pose_matrices(scene.rig['joints'],p)
    for side,a in targets.items():
        hip=transform_points([scene.joints[side+'Hip']],mats['LowerTorso'])[0]
        length=sum(np.linalg.norm(scene.joints[side+b]-scene.joints[side+c])
                   for c,b in [('Hip','Knee'),('Knee','Ankle')])-.10
        horizontal=float(np.sum((hip[:2]-a[:2])**2))
        allowed=a[2]+math.sqrt(max(.001,length*length-horizontal))
        d=float(hip[2]-allowed)
        lower=max(lower,.5*(d+math.sqrt(d*d+.02**2)))
    p['Root']['pos'][2]-=lower
    for _ in range(25):
        excess=max(solve_leg(scene,p,s,a,np.eye(3)) for s,a in targets.items())
        if excess<1e-5:break
        p['Root']['pos'][2]-=excess+.003
    return p

def anatomical_pose(scene,pose,name,t):
    p=copy.deepcopy(pose)
    # Sideways head/torso tilts can increase silhouette IoU while looking broken.
    for joint,limit in [('Root',6),('Waist',10),('Neck',8)]:
        angles=p[joint]['rot'] if joint=='Root' else p[joint]
        for axis in (1,2):angles[axis]=float(np.clip(angles[axis],-limit,limit))
    if name=='walk':return walk_pose(scene,p,t)
    if name in ('idle','attack') or (name=='jump' and t==0):return ground(scene,p)
    return p

def fit_one(scene, name, t, specs, resume=False):
    baseline=json.loads((OUT/'baseline'/f'{name}.json').read_text());clip=Clip(baseline)
    initial=clip.pose(t); refs=[load_reference(s) for s in specs]
    tag=f'{name}-{t:g}'; resultpath=OUT/f'fit-{tag}.json'
    pose=copy.deepcopy(initial); origins=np.array([r.origin_px for r in refs],float)
    if resume and resultpath.exists():
        previous=json.loads(resultpath.read_text());pose=previous['pose'];origins=np.array(previous['origins'])
    init_angles=angle_array(initial); init_root=np.array(initial['Root']['pos'])
    contacts=grounded_sides(name,t)
    dual=len(refs)>1
    # Initial alignment can otherwise trap thin limbs in an empty-image plateau.
    params=[(j,a) for j in JOINTS for a in range(3)
            if not (name=='walk' and j.endswith(('Hip','Knee','Ankle')))]
    params += [('position',a) for a in range(3)]
    params += [(f'camera{i}',a) for i in range(len(refs)) for a in range(2)]
    def prior(p):
        angles=angle_array(p);delta=(angles-init_angles+180)%360-180
        cost=.0006*np.mean((delta/40)**2)
        cost+=.0004*np.mean(((np.array(p['Root']['pos'])-init_root)/.6)**2)
        mats=pose_matrices(scene.rig['joints'],p)
        # Knee may bend towards the front; a backwards knee is not a silhouette shortcut.
        for side in ('Left','Right'):
            hip=transform_points([scene.joints[side+'Hip']],mats['LowerTorso'])[0]
            knee=transform_points([scene.joints[side+'Knee']],mats[side+'UpperLeg'])[0]
            ankle=transform_points([scene.joints[side+'Ankle']],mats[side+'LowerLeg'])[0]
            line=(hip+ankle)/2
            cost+=.08*max(0,knee[1]-line[1]-.3)**2
            # Retain each authored elbow's bend side in its upper-arm frame.
            upper=scene.joints[side+'Elbow']-scene.joints[side+'Shoulder']
            lower=scene.joints[side+'Wrist']-scene.joints[side+'Elbow']
            reference_normal=np.cross(upper,euler_matrix(initial[side+'Elbow'])@lower)
            actual_normal=np.cross(upper,euler_matrix(p[side+'Elbow'])@lower)
            if np.linalg.norm(reference_normal)>1e-5:
                signed=float(actual_normal@reference_normal/np.linalg.norm(reference_normal))
                cost+=.08*max(0,-signed)**2
            # A soft flexion bound avoids folded-through elbows.
            flex=math.degrees(math.acos(float(np.clip(upper@(euler_matrix(p[side+'Elbow'])@lower)/(np.linalg.norm(upper)*np.linalg.norm(lower)),-1,1))))
            cost+=.0001*max(0,flex-145)**2
            if side in contacts:
                z=scene.foot(p,side)[0];cost+=.12*z*z
            # Keep limb bones outboard of the torso, allowing shoulders and hips at their sockets.
            sign=1 if side=='Left' else -1
            for joint,part in (('Elbow','UpperArm'),('Wrist','LowerArm')):
                point=transform_points([scene.joints[side+joint]],mats[side+part])[0]
                cost+=.05*max(0,.25-sign*point[0])**2
            # Signed sagittal hinge priors. The 0.15 tolerance permits nearly
            # straight limbs and small yaw; it does not reward hyperextension.
            shoulder=transform_points([scene.joints[side+'Shoulder']],mats['UpperTorso'])[0]
            elbow=transform_points([scene.joints[side+'Elbow']],mats[side+'UpperArm'])[0]
            wrist=transform_points([scene.joints[side+'Wrist']],mats[side+'LowerArm'])[0]
            a,b=elbow-shoulder,wrist-elbow
            cost+=.03*max(0,float(np.cross(a,b)[0]/np.linalg.norm(a)/np.linalg.norm(b))-.15)**2
            vertices=scene.parts[side+'Foot'][0]
            toes=vertices[vertices[:,2]<vertices[:,2].min()+.1].mean(axis=0)
            toes=transform_points([toes],mats[side+'Foot'])[0]
            a,b=ankle-knee,toes-ankle
            cost+=.03*max(0,float(np.cross(a,b)[0]/np.linalg.norm(a)/np.linalg.norm(b))-.15)**2
        if not dual:
            # Penalise sagittal limb deflection by geometry, not Euler coordinates:
            # a T-pose shoulder needs ~90 degrees around Y simply to lower the arm.
            for side in ('Left','Right'):
                for joint,part in (('Elbow','UpperArm'),('Wrist','LowerArm'),('Knee','UpperLeg'),('Ankle','LowerLeg')):
                    point=transform_points([scene.joints[side+joint]],mats[side+part])[0]
                    rest=scene.joints[side+'Shoulder' if joint in ('Elbow','Wrist') else side+'Hip'][0]
                    cost+=.002*max(0,abs(point[0]-rest)-.7)**2
        return cost
    def values(j):
        if j=='position':return pose['Root']['pos']
        if j.startswith('camera'):return origins[int(j[6:])]
        return pose[j]['rot'] if j=='Root' else pose[j]
    history=[]
    project=lambda p: anatomical_pose(scene,p,name,t)
    if name=='walk' and abs(t-.15)<1e-8:
        # The authored passing pose has its club facing forward, but the reference
        # clearly swings it behind. Seed that discrete arc before local descent.
        small=[downsample(r,8) for r in refs]
        for i,r in enumerate(small):r.origin_px=origins[i]/8
        def seed_score(p):return np.mean([iou(scene.render(project(p),r),r.mask) for r in small])-prior(project(p))
        winner=copy.deepcopy(pose);best_seed=seed_score(winner)
        for y in (.65,1.2,1.8):
            for z in (2.1,2.7,3.2):
                trial=copy.deepcopy(pose)
                solve_arm(scene,trial,'Right',[-1.9,y,z],[-3,0,4],align([0,0,-1],[0,1,-.2]))
                score=seed_score(trial)
                if score>best_seed:best_seed=score;winner=trial
        pose=winner;print('PASSING SEED',best_seed,flush=True)
    stages=((6,(6,3),3),(3,(2,1),3),(2,(.6,),2)) if resume else ((8,(18,9,4),4),(4,(5,2,1),3),(2,(1.5,.7),2))
    for factor,steps,cycles in stages:
        small=[downsample(r,factor) for r in refs]
        def objective():
            scores=[]
            projected=project(pose)
            for i,r in enumerate(small):
                r.origin_px=origins[i]/factor;scores.append(iou(scene.render(projected,r),r.mask))
            # Give the worse view extra weight so frontal evidence is not sacrificed.
            return .65*np.mean(scores)+.35*min(scores)-prior(projected),scores
        best,scores=objective();start=best
        for step in steps:
            for cycle in range(cycles):
                count=0
                for j,a in params:
                    v=values(j);old=float(v[a]);chosen=old
                    amount=step*.016 if j=='position' else step*2 if j.startswith('camera') else step
                    for sign in (-1,1):
                        candidate=old+sign*amount
                        if j=='position' and abs(candidate-init_root[a])>2:continue
                        if j.startswith('camera') and abs(candidate-refs[int(j[6:])].origin_px[a])>180:continue
                        if j=='Root' and a!=0 and abs(candidate)>15:continue
                        if j in ('Waist','Neck') and a!=0 and abs(candidate)>25:continue
                        v[a]=candidate;score,new_scores=objective()
                        if score>best+1e-6:best=score;chosen=candidate;scores=new_scores;count+=1
                    v[a]=chosen
                print('FIT',tag,'res',factor,'step',step,'cycle',cycle,'IoU',np.round(scores,4).tolist(),'moves',count,flush=True)
                if not count:break
            history.append({'factor':factor,'step':step,'scores':scores,'objective':best})
            write_json(resultpath,{'clip':name,'time':t,'pose':project(pose),'origins':origins.tolist(),'history':history})
        scene.cache.clear()
    pose=project(pose)
    before=[];after=[]
    for i,r in enumerate(refs):
        bm,br=rasterize(scene.meshes,r,scene.palette,initial,scene.rig)
        before.append(iou(bm,r.mask));r.origin_px=origins[i]
        mask,rgb=rasterize(scene.meshes,r,scene.palette,pose,scene.rig)
        after.append(comparison(r,mask,rgb,OUT,f'fit-{tag}-{r.view}')['iou'])
    result={'clip':name,'time':t,'pose':pose,'origins':origins.tolist(),'before':before,'after':after,'history':history}
    write_json(resultpath,result);print('RESULT',tag,before,after,flush=True)
    return result

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command',choices=['prepare','extract','fit','export'])
    parser.add_argument('--clip',choices=NAMES);parser.add_argument('--resume',action='store_true')
    parser.add_argument('--time',type=float)
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else None)
    OUT.mkdir(parents=True,exist_ok=True)
    if args.command=='extract':extract()
    elif args.command=='prepare':prepare()
    elif args.command=='export':
        import run_anim
        run_anim.launch=launch;sys.argv=['run_anim.py','brute',args.clip or 'all']
        status=run_anim.main()
        if status==0:
            from render_posefit_strips import render
            render(args.clip or 'all')
        sys.exit(status)
    elif args.command=='fit':
        scene=Scene()
        for name in ([args.clip] if args.clip else NAMES):
            data=json.loads((OUT/'baseline'/f'{name}.json').read_text());bytime={}
            for spec in data['refs']:bytime.setdefault(spec['time'],[]).append(spec)
            for t,specs in bytime.items():
                if args.time is None or abs(t-args.time)<1e-8:fit_one(scene,name,t,specs,args.resume)

if __name__=='__main__':main()

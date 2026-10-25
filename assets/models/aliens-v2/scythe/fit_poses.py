"""Local rigid-pose refinement against unchanged references at fixed scale.

Search uses cheap per-segment convex silhouettes; official kit rasterization is
the final score. No mesh deformation, reference warp, or scale fitting occurs.
Walk refinement changes upper body only, retaining planted-foot trajectories.
"""
import sys,json,copy,math
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from rig import pose_matrices
from geometry import transform_points,write_json
from refs import Reference
from anim import Clip
rig=json.loads((F/'rig-Scythe.json').read_text());cache=np.load(F/'geometry-cache.npz')
groups={};weapons=[]
for i,(name,part,colour) in enumerate(cache['meta']):
    v=cache[f'v{i}'];groups.setdefault(part,[]).append(v)
    if part=='SwordHandle':weapons.append((v,cache[f't{i}']))
groups={p:np.concatenate(v) for p,v in groups.items()}

def hull(points):
    pts=sorted(set(map(tuple,np.round(points,3))))
    if len(pts)<3:return np.array(pts)
    def cross(o,a,b):return (a[0]-o[0])*(b[1]-o[1])-(a[1]-o[1])*(b[0]-o[0])
    lower=[];upper=[]
    for p in pts:
        while len(lower)>=2 and cross(lower[-2],lower[-1],p)<=0:lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper)>=2 and cross(upper[-2],upper[-1],p)<=0:upper.pop()
        upper.append(p)
    return np.array(lower[:-1]+upper[:-1])

def polygon(mask,p):
    if len(p)<3:return
    h,w=mask.shape;lo=max(0,int(np.floor(p[:,1].min())));hi=min(h,int(np.ceil(p[:,1].max())))
    if lo>=hi:return
    a=p;b=np.roll(p,-1,axis=0);yy=np.arange(lo,hi)+.5
    valid=(yy[:,None]>=np.minimum(a[:,1],b[:,1]))&(yy[:,None]<np.maximum(a[:,1],b[:,1]))
    xx=a[:,0]+(yy[:,None]-a[:,1])*(b[:,0]-a[:,0])/(b[:,1]-a[:,1]+1e-14)
    left=np.min(np.where(valid,xx,np.inf),axis=1);right=np.max(np.where(valid,xx,-np.inf),axis=1)
    mask[lo:hi]|=(np.arange(w)[None,:]+.5>=left[:,None])&(np.arange(w)[None,:]+.5<=right[:,None])

def render(pose,ref):
    mats=pose_matrices(rig['joints'],pose);mask=np.zeros_like(ref.mask);d=ref.studs_per_pixel;o=ref.origin_px
    def project(v):return np.column_stack((o[0]+v[:,0 if ref.view=='front' else 1]/d,o[1]-v[:,2]/d))
    for part,v in groups.items():
        if part=='SwordHandle':continue
        # Avoid copying hundreds of internal vertices that cannot affect the
        # convex proxy: unique projected points are reduced by monotone hull.
        p=project(transform_points(v,mats[part]));polygon(mask,hull(p))
    for v,tris in weapons:
        p=project(transform_points(v,mats['RightLowerArm']))
        for tri in tris:polygon(mask,p[tri])
    return mask

def reference(spec):
    path=(F/'anims'/spec['image']).resolve();p=F/'.runtime'/('fit-'+path.stem+'.npz');p.parent.mkdir(exist_ok=True)
    if p.exists():
        d=np.load(p);rgb=d['rgb'];mask=d['mask'];bbox=tuple(d['bbox'])
        ref=Reference(spec['view'],rgb,mask,bbox,spec['studs_per_pixel']*8,np.array(spec['origin_px'])/8)
    else:
        ref=Reference.load(path,spec['view'],studs_per_pixel=spec['studs_per_pixel'],origin_px=spec['origin_px'])
        ref.rgb=ref.rgb[::8,::8];ref.mask=ref.mask[::8,::8];ref.origin_px/=8;ref.studs_per_pixel*=8
        np.savez_compressed(p,rgb=ref.rgb,mask=ref.mask,bbox=ref.bbox)
    return ref

def score(pose,refs):
    values=[]
    for ref in refs:
        mask=render(pose,ref);values.append(float((mask&ref.mask).sum())/max(1,(mask|ref.mask).sum()))
    return sum(values)/len(values)

def fit(pose,refs,walk=False):
    pose=copy.deepcopy(pose);initial=copy.deepcopy(pose)
    params=[('Waist',a) for a in (0,2)]+[('Neck',a) for a in (0,2)]
    params +=[(side+j,a) for side in ('Left','Right') for j in ('Shoulder','Elbow','Wrist') for a in (0,1,2)]
    if not walk:
        params=[('RootPos',1),('RootPos',2),('RootRot',0),('RootRot',2)]+params
        params +=[(side+j,a) for side in ('Left','Right') for j in ('Hip','Knee','Ankle') for a in (0,1)]
    best=score(pose,refs);start=best
    def values(p,j):return p['Root']['pos'] if j=='RootPos' else p['Root']['rot'] if j=='RootRot' else p[j]
    for step in (15,8,4,2):
        for cycle in range(2):
            improved=0
            for joint,axis in params:
                v=values(pose,joint);orig=v[axis];candidate=orig
                amount=step/65 if joint=='RootPos' else step
                for sign in (-1,1):
                    proposed=orig+sign*amount
                    limit=.55 if joint=='RootPos' else 25 if joint.startswith('Root') else 65
                    if abs(proposed-values(initial,joint)[axis])>limit:continue
                    v[axis]=proposed;value=score(pose,refs)
                    if value>best+.0001:best=value;candidate=proposed;improved+=1
                v[axis]=candidate
            if not improved:break
    print('FIT',round(start,4),'->',round(best,4),[r.view for r in refs],flush=True)
    return pose,{'proxy_start':start,'proxy_final':best}

if __name__=='__main__':
    names=sys.argv[1:] or ['idle','attack','jump','fall','walk'];records={}
    for name in names:
        path=F/'anims'/f'{name}.json';data=json.loads(path.read_text());clip=Clip(data);bytime={}
        for spec in data['refs']:bytime.setdefault(spec['time'],[]).append(reference(spec))
        fits={};records[name]={}
        for t,refs in bytime.items():
            print(name,t,flush=True);fits[t],records[name][str(t)]=fit(clip.pose(t),refs,name=='walk')
        if name=='walk':
            # The contact and passing upper-body fits interpolate over both
            # steps, leaving every original hip/knee/ankle/root key untouched.
            ts=sorted(fits)
            for key in data['keyframes']:
                phase=key['time']%(.5*clip.duration);alpha=min(1,phase/(ts[-1] or 1))
                for j in fits[ts[0]]:
                    if j in ('Waist','Neck') or any(k in j for k in ('Shoulder','Elbow','Wrist')):
                        key['joints'][j]=(np.array(fits[ts[0]][j])*(1-alpha)+np.array(fits[ts[-1]][j])*alpha).tolist()
        else:
            for t,p in fits.items():
                nearest=min(data['keyframes'],key=lambda k:abs(k['time']-t));old=nearest['joints']
                # Move repeated holds together, retaining easing/timing.
                for key in data['keyframes']:
                    if key['joints']==old:key['joints']=copy.deepcopy(p)
                nearest['joints']=copy.deepcopy(p)
            if name in ('idle','fall'):
                fitted=fits[0];original=clip.pose(0)
                for key in data['keyframes'][1:-1]:
                    for j,v in fitted.items():
                        if j=='Root':
                            key['joints'][j]=copy.deepcopy(v)
                        else:
                            key['joints'][j]=(np.array(v)+np.array(clip.pose(key['time'])[j])-np.array(original[j])).tolist()
        if data['loop']:data['keyframes'][-1]['joints']=copy.deepcopy(data['keyframes'][0]['joints'])
        write_json(path,data)
        write_json(F/'pose-fit-record.json',records)
    print('Rigid pose refinement written; official kit verification required.',flush=True)

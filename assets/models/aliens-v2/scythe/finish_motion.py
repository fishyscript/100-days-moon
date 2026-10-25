"""Remove attack Euler detours and improve sampled jump floor clearance."""
import bisect,copy,json,sys
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip,easing_value,rotation_lerp
from geometry import euler_matrix,transform_points,write_json
from rig import pose_matrices
env={'__file__':str(F/'ground_clips.py')};exec((F/'ground_clips.py').read_text().split("for name in ('idle'")[0],env)
path=F/'anims/attack.json';d=json.loads(path.read_text());clip=Clip(d)
anchors=[0,.28,.42,.50,.69,.91,1.15]
poses=[clip.pose(t) for t in anchors];keys=[]
times=sorted(set([*np.linspace(0,clip.duration,round(clip.duration*120)+1),*anchors]))
for t in times:
    i=max(0,bisect.bisect_right(anchors,t)-1);j=min(i+1,len(anchors)-1)
    # A fast, steady strike; ease anticipation and recovery at their ends.
    u=0 if i==j else (t-anchors[i])/(anchors[j]-anchors[i]);a=u if i==2 else u*u*(3-2*u)
    p=clip.pose(t)
    for joint in ('RightShoulder','RightElbow','RightWrist','LeftShoulder','LeftElbow','LeftWrist'):
        p[joint]=env['euler'](rotation_lerp(euler_matrix(poses[i][joint]),euler_matrix(poses[j][joint]),a))
    keys.append({'time':float(t),'easing':'Linear','direction':'InOut','joints':p})
for i in range(1,len(keys)):
    for joint,v in keys[i]['joints'].items():
        cur=v['rot'] if isinstance(v,dict) else v;old=keys[i-1]['joints'][joint];old=old['rot'] if isinstance(old,dict) else old
        for axis in range(3):cur[axis]+=360*round((old[axis]-cur[axis])/360)
d['keyframes']=keys;write_json(path,d)
path=F/'anims/jump.json';d=json.loads(path.read_text())
for key in d['keyframes']:
    p=key['joints'];mats=pose_matrices(env['rig']['joints'],p)
    minimum=min(float(transform_points(v,mats[s+'Foot'])[:,2].min()) for s,v in env['feet'].items())
    if minimum<.003:p['Root']['pos'][2]+=.003-minimum
write_json(path,d)
print('Attack arm detours removed; exact .50 Strike retained. Jump samples clear floor.')

"""Bake shortest rotations between the authored jump keys, preserving key poses."""
import bisect,copy,json,sys
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip,easing_value,rotation_lerp
from geometry import euler_matrix,write_json
env={'__file__':str(F/'ground_clips.py')};exec((F/'ground_clips.py').read_text().split("for name in ('idle'")[0],env)
path=F/'anims/jump.json';source=F/'jump-motion-keys.json'
if not source.exists():source.write_bytes(path.read_bytes())
d=json.loads(source.read_text());clip=Clip(d);keys=[]
times=sorted(set([*np.linspace(0,clip.duration,round(clip.duration*120)+1),*clip.times]))
for t in times:
    i=max(0,bisect.bisect_right(clip.times,t)-1);j=min(i+1,len(clip.times)-1)
    a=0 if i==j else easing_value((t-clip.times[i])/(clip.times[j]-clip.times[i]),clip.keys[i]['easing'],clip.keys[i]['direction'])
    pose={}
    for joint in clip.states[i]:
        v,w=clip.states[i][joint],clip.states[j][joint]
        rot=env['euler'](rotation_lerp(euler_matrix(v[:3]),euler_matrix(w[:3]),a))
        pose[joint]={'rot':rot,'pos':(v[3:]*(1-a)+w[3:]*a).tolist()} if joint=='Root' else rot
    # Contact is planted until launch; airborne states retain their authored lift.
    if t<=.16:pose=env['ground'](pose)
    keys.append({'time':float(t),'easing':'Linear','direction':'InOut','joints':pose})
for i in range(1,len(keys)):
    for joint,v in keys[i]['joints'].items():
        cur=v['rot'] if isinstance(v,dict) else v;old=keys[i-1]['joints'][joint];old=old['rot'] if isinstance(old,dict) else old
        for axis in range(3):cur[axis]+=360*round((old[axis]-cur[axis])/360)
d['keyframes']=keys;write_json(path,d)
print('Jump: shortest rigid rotations baked at 120 Hz; key poses and .60 s duration retained.')

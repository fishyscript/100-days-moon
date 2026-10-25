"""Retain fitted upper-body offsets while restoring smooth opposite arm swings."""
import sys,json,math,copy
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from geometry import write_json
# Load the authoring functions only: no source clips are regenerated here.
env={'__file__':str(F/'author_anims.py')}
exec((F/'author_anims.py').read_text().split('idle=base')[0],env)
base,arm=env['base'],env['arm']
path=F/'anims/walk.json';d=json.loads(path.read_text());clip=Clip(d);period=clip.duration
def upper(t):
    p=base(.40+.035*(1-math.cos(4*math.pi*t/period)),-3)
    for side,offset in [('Left',0),('Right',.5)]:
        phase=(t/period+offset)%1;arm(p,side,42*math.cos(2*math.pi*phase),16,18)
    return p
channels=['Waist','Neck']+[s+j for s in ('Left','Right') for j in ('Shoulder','Elbow','Wrist')]
diff=[]
for t in (0,.12):
    authored=upper(t);fitted=clip.pose(t)
    diff.append({j:(np.array(fitted[j])-np.array(authored[j])+180)%360-180 for j in channels})
for key in d['keyframes']:
    t=key['time'];a=.5-.5*math.cos(4*math.pi*t/period);p=upper(t)
    for j in channels:key['joints'][j]=(np.array(p[j])+diff[0][j]*(1-a)+diff[1][j]*a).tolist()
d['keyframes'][-1]['joints']=copy.deepcopy(d['keyframes'][0]['joints'])
write_json(path,d)
print('Restored continuous opposite arm swing; retained original grounded walk legs.')

"""Continuous landing velocity and clearance, preserving fitted upper motion."""
import json,sys,math,copy
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from geometry import write_json
env={'__file__':str(F/'author_anims.py')};exec((F/'author_anims.py').read_text().split('idle=base')[0],env)
leg,J=env['leg'],env['J'];path=F/'anims/walk.json';d=json.loads(path.read_text());period=d['keyframes'][-1]['time'];stance=.52;stride=12*period*stance
for key in d['keyframes']:
    for side,offset in [('Left',0),('Right',.5)]:
        phase=(key['time']/period+offset)%1;ankle=J[side+'Ankle'].copy()
        if phase<stance:ankle[1]+=-stride/2+12*phase*period
        else:
            u=(phase-stance)/(1-stance);velocity=12*period*(1-stance)
            ankle[1]+=(2*u**3-3*u*u+1)*(stride/2)+(u**3-2*u*u+u)*velocity+(-2*u**3+3*u*u)*(-stride/2)+(u**3-u*u)*velocity
            ankle[2]+=.95*math.sin(math.pi*u)
        leg(key['joints'],side,ankle)
d['keyframes'][-1]['joints']=copy.deepcopy(d['keyframes'][0]['joints']);write_json(path,d)
print('120 Hz rigid IK walk: 12 studs/s, continuous landing velocity, increased swing clearance.')

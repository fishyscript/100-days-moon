"""Sample the eased attack and keep rigid foot soles at ground through the arc."""
import sys,json,copy
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from geometry import write_json
env={'__file__':str(F/'ground_clips.py')};exec((F/'ground_clips.py').read_text().split("for name in ('idle'")[0],env);ground=env['ground']
path=F/'anims/attack.json';d=json.loads(path.read_text());clip=Clip(d)
times=sorted(set([*np.linspace(0,clip.duration,round(clip.duration*120)+1).tolist(),*clip.times,*[m['time'] for m in clip.markers]]))
d['keyframes']=[{'time':float(t),'easing':'Linear','direction':'InOut','joints':ground(clip.pose(t))} for t in times]
idle=json.loads((F/'anims/idle.json').read_text())['keyframes'][0]['joints'];d['keyframes'][0]['joints']=copy.deepcopy(idle);d['keyframes'][-1]['joints']=copy.deepcopy(idle)
for i in range(1,len(d['keyframes'])):
    for joint,v in d['keyframes'][i]['joints'].items():
        current=v['rot'] if isinstance(v,dict) else v;prev=d['keyframes'][i-1]['joints'][joint];prev=prev['rot'] if isinstance(prev,dict) else prev
        for a in range(3):current[a]+=360*round((prev[a]-current[a])/360)
write_json(path,d);print('Attack easing sampled at 120 Hz with grounded rigid feet; Strike preserved at .50.')

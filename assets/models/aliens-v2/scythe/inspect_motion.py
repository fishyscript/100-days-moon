import json,sys
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from rig import pose_matrices
rig=json.loads((F/'rig-Scythe.json').read_text())
for name in ('attack','jump','walk'):
    d=json.loads((F/'anims'/f'{name}.json').read_text());clip=Clip(d);steps=[];previous=None
    for t in np.linspace(0,clip.duration,round(clip.duration*120)+1):
        mats=pose_matrices(rig['joints'],clip.pose(t))
        if previous:
            for p in mats:
                delta=previous[p][:3,:3].T@mats[p][:3,:3];angle=np.degrees(np.arccos(np.clip((np.trace(delta)-1)/2,-1,1)));steps.append((float(angle),float(t),p))
        previous=mats
    print(name,sorted(steps,reverse=True)[:10])

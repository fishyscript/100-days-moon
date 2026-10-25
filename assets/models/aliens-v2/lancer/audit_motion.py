"""Independent continuous-time floor and firing-stance checks on source clips."""
import json,math,sys
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from rig import pose_matrices
from geometry import transform_points
rig=json.loads((F/'rig-Lancer.json').read_text())
meshes=json.loads((F/'.runtime/mesh-cache.json').read_text())
feet={s:np.concatenate([np.array(m['vertices']) for m in meshes if m['part']==s+'Foot']) for s in ['Left','Right']}
result={}
for name in ['idle','walk','attack','jump','fall','toolHold']:
    c=Clip(json.loads((F/'anims'/f'{name}.json').read_text()))
    lows=[];stance={s:[] for s in feet}
    for t in np.linspace(0,c.duration,math.ceil(c.duration*240)+1):
        mats=pose_matrices(rig['joints'],c.pose(float(t)))
        lows.append([float(transform_points(v,mats[s+'Foot'])[:,2].min()) for s,v in feet.items()])
        if name=='attack' and .18<=t<=.61:
            for s in feet:stance[s].append(transform_points(np.array([rig['joints'][s+'Ankle']['position']]),mats[s+'Foot'])[0])
    entry={'sample_hz':240,'minimum_foot_z':float(np.min(lows)),'floor_pass':name=='fall' or float(np.min(lows))>=-.002}
    if name=='attack':
        entry['held_stance_ankle_position_range_studs']={s:np.ptp(v,axis=0).tolist() for s,v in stance.items()}
        entry['held_stance_pass']=all(float(np.max(np.ptp(v,axis=0)))<.002 for v in stance.values())
    result[name]=entry
result['pass']=all(v['floor_pass'] and v.get('held_stance_pass',True) for v in result.values())
(F/'motion-audit.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result,indent=2))

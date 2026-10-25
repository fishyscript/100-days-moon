"""Visual corrections after numerical fitting: stable gaze and airborne tuck."""
import sys,json,copy,math
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from geometry import euler_matrix,write_json
from rig import pose_matrices
env={'__file__':str(F/'author_anims.py')};exec((F/'author_anims.py').read_text().split('idle=base')[0],env)
base,arm,leg,euler=env['base'],env['arm'],env['leg'],env['euler'];J=env['J'];rig=env['rig']

path=F/'anims/jump.json';d=json.loads(path.read_text())
air=base(.42,-8);air['Root']['rot']=[0,0,-12]
for side,dy,dz in [('Left',-.64,1.1),('Right',.80,.92)]:
    ankle=J[side+'Ankle'].copy();ankle[1]+=dy;ankle[2]+=dz;leg(air,side,ankle,[48,0,-12])
arm(air,'Right',-85,14,5,-180);arm(air,'Left',68,18,28)
d['keyframes'][-1]['joints']=air
for r in d['refs']:
    if r['time']==.6:r['origin_px'][0]=978
write_json(path,d)

path=F/'anims/attack.json';d=json.loads(path.read_text())
for key in d['keyframes']:
    if key['time'] in (.28,.42):
        arm(key['joints'],'Right',120,12,35,-180)
write_json(path,d)

for name in ('idle','walk','attack','jump','fall'):
    path=F/'anims'/f'{name}.json';d=json.loads(path.read_text())
    for key in d['keyframes']:
        p=key['joints'];parent=pose_matrices(rig['joints'],p)['UpperTorso'][:3,:3]
        # The head keeps the master silhouette and looks toward the target;
        # silhouette fitting must not turn it upside down to gain overlap.
        pitch=(.8*math.sin(2*math.pi*key['time']/2.4)) if name=='idle' else 0
        desired=euler_matrix([pitch,0,-5 if name in ('attack','jump') else 0])
        p['Neck']=euler(parent.T@desired)
    # Keep equivalent Euler angles on the same branch through every segment.
    for i in range(1,len(d['keyframes'])):
        for joint,v in d['keyframes'][i]['joints'].items():
            current=v['rot'] if isinstance(v,dict) else v;prev=d['keyframes'][i-1]['joints'][joint];prev=prev['rot'] if isinstance(prev,dict) else prev
            for a in range(3):current[a]+=360*round((prev[a]-current[a])/360)
    if d['loop']:d['keyframes'][-1]['joints']=copy.deepcopy(d['keyframes'][0]['joints'])
    write_json(path,d)
idle=json.loads((F/'anims/idle.json').read_text())['keyframes'][0]['joints'];path=F/'anims/attack.json';d=json.loads(path.read_text());d['keyframes'][0]['joints']=copy.deepcopy(idle);d['keyframes'][-1]['joints']=copy.deepcopy(idle);write_json(path,d)
print('Stable forward gaze, fused-blade windup, corrected airborne origin/tuck.')

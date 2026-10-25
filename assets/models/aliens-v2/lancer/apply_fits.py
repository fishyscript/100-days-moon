"""Apply reviewed reference keys without changing clip timing or active layers."""
import copy,json,math
from pathlib import Path
import sys
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from ground_fits import plant_pose
from author_anims import planted,J
from rig import pose_matrices
from geometry import transform_points
fits=json.loads((F/'pose-fits.json').read_text())

def save(n,d):(F/'anims'/f'{n}.json').write_text(json.dumps(d,indent=2)+'\n')
def load(n):return json.loads((F/'anims'/f'{n}.json').read_text())
def refs(d,items):
    d['refs']=[copy.deepcopy(r) for item in items for r in item['refs']]
def offset_loop(n):
    d=load(n);original=Clip(d).pose(0);f=fits[f'{n}-0'];target=f['pose']
    active=set(d['keyframes'][0]['joints'])
    for k in d['keyframes']:
        for j in active:
            if j=='Root':
                for field in ['rot','pos']:
                    k['joints'][j][field]=(np.array(k['joints'][j][field])+np.array(target[j][field])-np.array(original[j][field])).tolist()
            else:k['joints'][j]=(np.array(k['joints'][j])+np.array(target[j])-np.array(original[j])).tolist()
    d['keyframes'][-1]['joints']=copy.deepcopy(d['keyframes'][0]['joints']);refs(d,[f]);save(n,d)
for n in ['idle','fall','toolHold']:offset_loop(n)
idle=load('idle')['keyframes'][0]['joints']
attack=load('attack');mapping={0:idle,.18:fits['attack-0.18']['pose'],.36:fits['attack-0.18']['pose'],
    .40:fits['attack-0.4']['pose'],.46:fits['attack-0.46']['pose'],.61:fits['attack-0.18']['pose'],.75:idle}
for k in attack['keyframes']:k['joints']=copy.deepcopy(mapping[k['time']])
refs(attack,[fits[x] for x in ['attack-0.18','attack-0.4','attack-0.46']]);save('attack',attack)
jump=load('jump')
for k in jump['keyframes']:
    if k['time']<=.12:k['joints']=copy.deepcopy(fits['jump-0']['pose'])
    elif k['time']>=.46:k['joints']=copy.deepcopy(fits['jump-0.6']['pose'])
refs(jump,[fits['jump-0'],fits['jump-0.6']]);save('jump',jump)
if 'walk-0' in fits:
    d=load('walk');clip=Clip(d);upper=['Waist','Neck','LeftShoulder','RightShoulder','LeftElbow','RightElbow']
    p0=fits['walk-0']['pose'];p1=fits['walk-0.135']['pose']
    old0=clip.pose(0);old1=clip.pose(.135)
    for k in d['keyframes']:
        # Periodic correction shares contact/passing fits across both strides;
        # the original counter-swing remains present in the source curve.
        w=(1-math.cos(4*math.pi*k['time']/.54))/2
        for j in upper:
            delta=(np.array(p0[j])-old0[j])*(1-w)+(np.array(p1[j])-old1[j])*w
            k['joints'][j]=(np.array(k['joints'][j])+delta).tolist()
    d['keyframes'][-1]['joints']=copy.deepcopy(d['keyframes'][0]['joints'])
    refs(d,[fits['walk-0'],fits['walk-0.135']]);save('walk',d)
# Bake the original eased motion at 60 Hz and solve standing feet at every
# sample, so interpolation between fitted poses cannot cut through the floor.
rig=json.loads((F/'rig-Lancer.json').read_text())
meshes=json.loads((F/'.runtime/mesh-cache.json').read_text())
feet={side:np.concatenate([np.array(m['vertices']) for m in meshes if m['part']==side+'Foot']) for side in ['Left','Right']}
for name in ['idle','attack','jump']:
    d=load(name);clip=Clip(d);fps=240 if name=='jump' else 60
    times=sorted(set([round(float(t),9) for t in np.linspace(0,clip.duration,round(clip.duration*fps)+1)]+[k['time'] for k in d['keyframes']]))
    if name=='attack':
        # A side reference cannot identify which leg is in front. Independent
        # fits exchanged them at Fire; retain one actual stance throughout.
        brace=pose_matrices(rig['joints'],clip.pose(.18))
        start=pose_matrices(rig['joints'],clip.pose(0))
        ankle_y=lambda matrices,s:float(transform_points(np.array([J[s+'Ankle']]),matrices[s+'Foot'])[0,1])
        brace_y={s:ankle_y(brace,s) for s in feet};start_y={s:ankle_y(start,s) for s in feet}
    keys=[]
    for t in times:
        p=clip.pose(t)
        if name=='attack':
            # Quick bracing step and recovery; feet lift during repositioning.
            u=t/.18 if t<.18 else (clip.duration-t)/(.75-.61) if t>.61 else 1
            u=max(0,min(1,u));w=u*u*(3-2*u);lift=.16*math.sin(math.pi*u)
            for s in feet:planted(p,s,start_y[s]+(brace_y[s]-start_y[s])*w,J[s+'Ankle'][2]+lift)
        elif name!='jump' or t<=.12:p=plant_pose(p)
        else:
            matrices=pose_matrices(rig['joints'],p)
            low=min(float(transform_points(v,matrices[s+'Foot'])[:,2].min()) for s,v in feet.items())
            if low<0:p['Root']['pos'][2]-=low
        keys.append({'time':t,'easing':'Linear','direction':'InOut','joints':p})
    if d['loop']:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
    d['keyframes']=keys;save(name,d)
print('Applied rigid pose fits; grounded standing clips, loops closed, Fire at 0.4, upper-body hold.')

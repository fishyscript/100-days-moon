"""Restore grounded contact after pose fitting; leave the analytic walk intact."""
import sys,json,copy,math
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from geometry import euler_matrix,transform_points,write_json
from rig import pose_matrices
rig=json.loads((F/'rig-Scythe.json').read_text());cache=np.load(F/'geometry-cache.npz')
J={k:np.array(v['position']) for k,v in rig['joints'].items()}
feet={s:np.concatenate([cache[f'v{i}'] for i,(_,p,_) in enumerate(cache['meta']) if p==s+'Foot']) for s in ('Left','Right')}
def euler(r):
    y=math.asin(float(np.clip(-r[2,0],-1,1)));x=math.atan2(r[2,1],r[2,2]);z=math.atan2(r[1,0],r[0,0]);return np.degrees([x,y,z]).tolist()
def align(a,b):
    a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);c=float(a@b)
    if c<-.999999:return euler_matrix([0,180,0])
    k=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]])
    return np.eye(3)+k+k@k/(1+c)
def pivot(pose,name):
    m=pose_matrices(rig['joints'],pose)[rig['joints'][name]['part0']]
    return transform_points([J[name]],m)[0],m[:3,:3]
def target(pose,joint,end,point):
    p,r=pivot(pose,joint);pose[joint]=euler(align(J[end]-J[joint],r.T@(point-p)))
def ground(pose):
    # Preserve the fitted rigid foot orientation and horizontal position, solving
    # only the two leg hinges to put its lowest vertex on the ground plane.
    pose=copy.deepcopy(pose)
    for side in ('Left','Right'):
        mats=pose_matrices(rig['joints'],pose);fm=mats[side+'Foot'];rotation=fm[:3,:3]
        minimum=transform_points(feet[side],fm)[:,2].min()
        ankle=transform_points([J[side+'Ankle']],fm)[0];ankle[2]-=minimum
        hip=side+'Hip';knee=side+'Knee';ank=side+'Ankle';h,parent=pivot(pose,hip)
        delta=ankle-h;distance=np.linalg.norm(delta);direction=delta/distance
        l1=np.linalg.norm(J[knee]-J[hip]);l2=np.linalg.norm(J[ank]-J[knee]);distance=min(distance,l1+l2-.0001)
        along=(distance**2+l1*l1-l2*l2)/(2*distance);height=math.sqrt(max(0,l1*l1-along*along))
        bend=np.array([0,-1,0.]);bend-=direction*(bend@direction);bend/=np.linalg.norm(bend)
        target(pose,hip,knee,h+direction*along+bend*height);target(pose,knee,ank,ankle)
        _,r=pivot(pose,ank);pose[ank]=euler(r.T@rotation)
    return pose
for name in ('idle','attack','jump'):
    path=F/'anims'/f'{name}.json';d=json.loads(path.read_text())
    for key in d['keyframes']:
        if name!='jump' or key['time']<=.16:key['joints']=ground(key['joints'])
    if d['loop']:d['keyframes'][-1]['joints']=copy.deepcopy(d['keyframes'][0]['joints'])
    write_json(path,d)
idle=json.loads((F/'anims/idle.json').read_text())['keyframes'][0]['joints']
path=F/'anims/attack.json';d=json.loads(path.read_text());d['keyframes'][0]['joints']=copy.deepcopy(idle);d['keyframes'][-1]['joints']=copy.deepcopy(idle);write_json(path,d)
print('Grounded idle/attack/crouch; attack recovers to authored idle; walk untouched.')

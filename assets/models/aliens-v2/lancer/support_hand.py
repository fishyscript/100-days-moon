"""Rigid two-link left-arm contact for the fused cannon's supporting hand."""
import copy,json,math,sys
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from geometry import transform_points,euler_matrix
from rig import pose_matrices
RIG=json.loads((F/'rig-Lancer.json').read_text())
J={n:np.array(v['position']) for n,v in RIG['joints'].items()}
S=7.2/1280

def unit(v):return v/np.linalg.norm(v)
def from_to(a,b):
    a=unit(a);b=unit(b);v=np.cross(a,b);c=float(np.dot(a,b))
    if c>1-1e-10:return np.eye(3)
    if c<-1+1e-8:
        axis=unit(np.cross(a,[0,0,1]));return 2*np.outer(axis,axis)-np.eye(3)
    k=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]])
    return np.eye(3)+k+k@k/(1+c)
def angles(r):
    return np.degrees([math.atan2(r[2,1],r[2,2]),math.asin(np.clip(-r[2,0],-1,1)),math.atan2(r[1,0],r[0,0])]).tolist()
def continuous(value,previous):
    # XYZ has two equivalent Euler branches; choose the continuous one before
    # weighting a contact pose, otherwise the shortest-angle sign can pop.
    value=np.array(value);previous=np.array(previous)
    alternate=np.array([value[0]+180,180-value[1],value[2]+180])
    candidates=[previous+(v-previous+180)%360-180 for v in [value,alternate]]
    return min(candidates,key=lambda v:float(np.linalg.norm(v-previous)))

def support(p):
    q=copy.deepcopy(p);m=pose_matrices(RIG['joints'],p)
    shoulder=transform_points(np.array([J['LeftShoulder']]),m['UpperTorso'])[0]
    barrel=m['RightLowerArm'];direction=unit(barrel[:3,:3]@[-1,0,0])
    rear=np.array([(410-766)*S,(750-770)*S,(1440-497)*S])
    target=transform_points(np.array([rear]),barrel)[0]+np.array([.34,0,-.35])
    a=J['LeftElbow']-J['LeftShoulder'];b=J['LeftWrist']-J['LeftElbow']
    l1=np.linalg.norm(a);l2=np.linalg.norm(b);delta=target-shoulder;distance=np.linalg.norm(delta)
    if distance>=l1+l2-.01:target=shoulder+unit(delta)*(l1+l2-.01)
    delta=target-shoulder;distance=np.linalg.norm(delta);axis=unit(delta)
    pole=np.array([1,0,-.8]);bend=unit(pole-axis*np.dot(pole,axis))
    along=(l1*l1+distance*distance-l2*l2)/(2*distance)
    elbow=shoulder+axis*along+bend*math.sqrt(max(0,l1*l1-along*along))
    upper=from_to(a,elbow-shoulder);lower=from_to(b,target-elbow)
    q['LeftShoulder']=angles(m['UpperTorso'][:3,:3].T@upper)
    q['LeftElbow']=angles(upper.T@lower)
    # Fingers run forward under the barrel and curl upward around its side.
    z=unit(np.array([0,0,-1])-direction*np.dot([0,0,-1],direction))
    y=unit(np.cross(z,direction));hand=np.column_stack([direction,y,z])
    q['LeftWrist']=angles(lower.T@hand)
    actual=transform_points(np.array([J['LeftWrist']]),pose_matrices(RIG['joints'],q)['LeftHand'])[0]
    if np.linalg.norm(actual-target)>1e-6:raise ValueError('Supporting-hand IK transform mismatch')
    return q

if __name__=='__main__':
    for name in ['attack','toolHold']:
        path=F/'anims'/f'{name}.json';d=json.loads(path.read_text());c=Clip(d)
        baseline=c.pose(0);previous={j:np.array(baseline[j]) for j in ['LeftShoulder','LeftElbow','LeftWrist']}
        brace=support(c.pose(.18)) if name=='attack' else None
        recovery=support(c.pose(.61)) if name=='attack' else None
        keys=[]
        for t in sorted(set([round(float(t),9) for t in np.linspace(0,c.duration,round(c.duration*60)+1)]+[k['time'] for k in d['keyframes']])):
            p=c.pose(t)
            solved=brace if name=='attack' and t<.18 else recovery if name=='attack' and t>.61 else support(p)
            w=1 if name=='toolHold' else min(1,t/.18,(c.duration-t)/(.75-.61))
            w=max(0,w);w=w*w*(3-2*w)
            for joint in ['LeftShoulder','LeftElbow','LeftWrist']:
                target=continuous(solved[joint],previous[joint]);previous[joint]=target
                original=np.array(baseline[joint])
                p[joint]=(original+(target-original)*w).tolist()
            if name=='toolHold':p={j:p[j] for j in c.active}
            keys.append({'time':t,'easing':'Linear','direction':'InOut','joints':p})
        if d['loop']:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
        if name=='attack':keys[-1]['joints']=copy.deepcopy(c.pose(c.duration))
        d['keyframes']=keys;path.write_text(json.dumps(d,indent=2)+'\n')
    print('Applied rigid left-hand support to attack and upper-only toolHold.')

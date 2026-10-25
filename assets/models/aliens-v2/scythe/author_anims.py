"""Rigid pose authoring and grounded two-link leg IK; run in Blender's Python.

Only Root translates. All segment transforms are rotations. The foot trajectory
is solved at 120 Hz so planted material points cancel the 12 stud/s travel.
"""
import sys,json,math,copy
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from geometry import euler_matrix,write_json,transform_points
from rig import pose_matrices,JOINTS
rig=json.loads((F/'rig-Scythe.json').read_text())
J={k:np.array(v['position']) for k,v in rig['joints'].items()}

def euler(r):
    y=math.asin(float(np.clip(-r[2,0],-1,1)))
    if abs(math.cos(y))>1e-7:x=math.atan2(r[2,1],r[2,2]);z=math.atan2(r[1,0],r[0,0])
    else:x=math.atan2(-r[1,2],r[1,1]);z=0
    return np.degrees([x,y,z]).tolist()
def align(a,b):
    a=np.array(a,float);a/=np.linalg.norm(a);b=np.array(b,float);b/=np.linalg.norm(b)
    v=np.cross(a,b);c=float(a@b)
    if c<-.999999:return euler_matrix([0,180,0])
    k=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]])
    return np.eye(3)+k+k@k/(1+c)
def pivot(pose,name):
    mats=pose_matrices(rig['joints'],pose);j=rig['joints'][name]
    return transform_points([J[name]],mats[j['part0']])[0],mats[j['part0']][:3,:3]
def target_bone(pose,joint,end,target):
    p,r=pivot(pose,joint);pose[joint]=euler(align(J[end]-J[joint],r.T@(np.array(target)-p)))

def leg(pose,side,ankle,foot_rotation=(0,0,0)):
    hip=side+'Hip';knee=side+'Knee';ank=side+'Ankle'
    h,parent=pivot(pose,hip);a=np.array(ankle,float)
    l1=np.linalg.norm(J[knee]-J[hip]);l2=np.linalg.norm(J[ank]-J[knee]);delta=a-h;d=np.linalg.norm(delta)
    d=min(d,l1+l2-.0001);direction=delta/np.linalg.norm(delta)
    dist=(d*d+l1*l1-l2*l2)/(2*d);height=math.sqrt(max(0,l1*l1-dist*dist))
    bend=np.array([0,-1,0.]);bend-=direction*(bend@direction);bend/=np.linalg.norm(bend)
    k=h+direction*dist+bend*height
    target_bone(pose,hip,knee,k);target_bone(pose,knee,ank,a)
    _,r=pivot(pose,ank);pose[ank]=euler(r.T@euler_matrix(foot_rotation))

def arm(pose,side,pitch,spread=16,bend=15,twist=0):
    s=1 if side=='Left' else -1
    # World orientations keep the long bone in the sagittal swing plane.
    upper=euler_matrix([pitch,0,0])@euler_matrix([0,s*(90-spread),0])
    _,parent=pivot(pose,side+'Shoulder');pose[side+'Shoulder']=euler(parent.T@upper)
    lower=euler_matrix([pitch-bend,0,0])@euler_matrix([0,s*(90-spread),0])@euler_matrix([twist+(90 if side=='Right' else -70),0,0])
    pose[side+'Elbow']=euler(upper.T@lower)
    pose[side+'Wrist']=[0,0,0]

def base(drop=.12,lean=0):
    p={k:[0.,0.,0.] for k in JOINTS};p['Root']={'rot':[0,0,0],'pos':[0,0,-drop]};p['Waist']=[-lean,0,0]
    for side in ('Left','Right'):
        ankle=J[side+'Ankle'].copy();leg(p,side,ankle);arm(p,side,8,20,24)
    return p
def k(t,p,e='Cubic'):return {'time':round(float(t),7),'easing':e,'direction':'InOut','joints':copy.deepcopy(p)}
def ref(t,name,origin,view='left'):
    return {'time':t,'image':'../refs/'+name+'.png','view':view,'studs_per_pixel':6.6/900,'origin_px':[origin,963]}
def save(name,keys,refs,loop,priority,markers=None,**more):
    data={'schema':'alien-anim-1','body':'Scythe','clip':name,'loop':loop,'priority':priority,'keyframes':keys,'markers':markers or [],'refs':refs,**more}
    # Euler branch continuity is necessary when an IK solve crosses +/-180.
    for i in range(1,len(keys)):
        for joint,v in keys[i]['joints'].items():
            current=v['rot'] if isinstance(v,dict) else v
            prev=keys[i-1]['joints'][joint];prev=prev['rot'] if isinstance(prev,dict) else prev
            for a in range(3):current[a]+=360*round((prev[a]-current[a])/360)
    if loop:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
    write_json(F/'anims'/f'{name}.json',data)

idle=base(.12)
keys=[]
for t,breathe in [(0,0),(.6,.5),(1.2,1),(1.8,.5),(2.4,0)]:
    p=copy.deepcopy(idle);p['Waist']=[-1.8*breathe,0,.7*breathe];p['Neck']=[1.0*breathe,1.1*breathe,0];arm(p,'Right',8+breathe*2,20,24-breathe*2);keys.append(k(t,p))
save('idle',keys,[ref(0,'pose-idle-left',819),ref(0,'pose-idle-front',794,'front')],True,'Idle')

period=.48;stance=.52;keys=[]
for t in np.linspace(0,period,round(period*120)+1):
    p=base(.40+.035*(1-math.cos(4*math.pi*t/period)),-3)
    for side,offset in [('Left',0),('Right',.5)]:
        phase=(t/period+offset)%1
        ankle=J[side+'Ankle'].copy()
        stride=12*period*stance
        if phase<stance:
            ankle[1]+=-stride/2+12*phase*period
        else:
            u=(phase-stance)/(1-stance);ease=u*u*(3-2*u)
            ankle[1]+=stride/2-stride*ease;ankle[2]+=.65*math.sin(math.pi*u)
        leg(p,side,ankle)
        arm(p,side,42*math.cos(2*math.pi*phase),16,18)
    keys.append(k(t,p,'Linear'))
save('walk',keys,[ref(0,'pose-walk-contact-left',821),ref(.12,'pose-walk-passing-left',782),ref(0,'pose-walk-front',794,'front')],True,'Movement',walkSpeed=12)

def stance_pose(drop,lean,left_y,right_y):
    p=base(drop,lean)
    for side,y in [('Left',left_y),('Right',right_y)]:
        ankle=J[side+'Ankle'].copy();ankle[1]+=y;leg(p,side,ankle)
    return p
wind=stance_pose(.65,-8,-1.25,1.3);arm(wind,'Right',140,12,65,0);arm(wind,'Left',-38,15,55)
strike=stance_pose(.95,-22,-1.5,1.6);arm(strike,'Right',-55,12,8,0);arm(strike,'Left',15,35,100)
follow=stance_pose(.52,-10,-1.2,1.3);arm(follow,'Right',-15,25,58,30);arm(follow,'Left',-50,17,25)
save('attack',[k(0,idle),k(.28,wind),k(.42,wind),k(.50,strike),k(.69,follow),k(.91,stance_pose(.2,-3,-.3,.3)),k(1.15,idle)],
    [ref(.28,'pose-attack-windup-left',746),ref(.50,'pose-attack-strike-left',786),ref(.69,'pose-attack-follow-left',798)],False,'Action',[{'name':'Strike','time':.50}])

crouch=stance_pose(1.7,-30,-.5,.65);arm(crouch,'Right',95,14,8);arm(crouch,'Left',70,20,10)
extension=base(-.15,-5);arm(extension,'Right',-65,15,20);arm(extension,'Left',-60,15,25)
air=base(.18,-10);air['Root']['pos'][2]=.55
for side,dy,dz in [('Left',-.65,1.6),('Right',.45,1.0)]:
    ankle=J[side+'Ankle'].copy();ankle[1]+=dy;ankle[2]+=dz;leg(air,side,ankle,[-18,0,0])
arm(air,'Right',-85,20,15);arm(air,'Left',40,22,35)
save('jump',[k(0,crouch),k(.16,crouch),k(.32,extension),k(.60,air)],[ref(0,'pose-jump-crouch-left',752),ref(.60,'pose-jump-air-left',792)],False,'Movement')
fall=base(.15,-5);fall['Root']['pos'][2]=.4
for side,dy,dz in [('Left',-.1,.55),('Right',.5,.3)]:
    ankle=J[side+'Ankle'].copy();ankle[1]+=dy;ankle[2]+=dz;leg(fall,side,ankle,[-18,0,0])
arm(fall,'Right',90,22,8);arm(fall,'Left',-75,22,25)
fall2=copy.deepcopy(fall);arm(fall2,'Right',94,24,12);arm(fall2,'Left',-71,24,28);fall2['Neck']=[2,0,0]
save('fall',[k(0,fall),k(.5,fall2),k(1,fall)],[ref(0,'pose-fall-left',766)],True,'Movement')
print('Authored idle, walk, attack, jump, fall; rigid rotation channels only.')

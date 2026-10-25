"""Author the five brute clips with rigid two-link IK and measured pose cameras.

Run with Blender's bundled Python (numpy). No installed dependencies or Studio.
The in-place walk solves ankle targets moving at +9 Y during planted stance;
the engine supplies -9 Y travel. All non-root channels contain rotations only.
"""
import copy
import json
import math
from pathlib import Path
import sys
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'kit'))
from geometry import euler_matrix
from rig import JOINTS,pose_matrices

J=json.loads((HERE/'joints.json').read_text())
RIG={n:dict(part0=a,part1=b,position=J[n]) for n,(a,b) in JOINTS.items()}
def norm(v):
    v=np.asarray(v,float);return v/np.linalg.norm(v)
def angles(r):
    y=math.asin(np.clip(-r[2,0],-1,1))
    if abs(math.cos(y))>.00001:x,z=math.atan2(r[2,1],r[2,2]),math.atan2(r[1,0],r[0,0])
    else:x,z=math.atan2(-r[1,2],r[1,1]),0
    return np.degrees([x,y,z]).tolist()
def align(a,b):
    a,b=norm(a),norm(b);v=np.cross(a,b);c=np.dot(a,b)
    if c<-.999999:return euler_matrix([0,0,180])
    k=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]])
    return np.eye(3)+k+k@k/(1+c)
def transform(m,p):return m[:3,:3]@np.array(p)+m[:3,3]

def arm(pose,side,target,pole,club=None):
    shoulder,elbow,wrist=[np.array(J[side+n]) for n in ['Shoulder','Elbow','Wrist']]
    parent=pose_matrices(RIG,pose)['UpperTorso'];origin=transform(parent,shoulder)
    delta=np.array(target)-origin;distance=np.linalg.norm(delta);axis=norm(delta)
    a,b=elbow-shoulder,wrist-elbow;la,lb=np.linalg.norm(a),np.linalg.norm(b)
    distance=min(distance,la+lb-.008)
    along=(la*la-lb*lb+distance*distance)/(2*distance)
    perp=np.array(pole)-origin;perp-=axis*np.dot(perp,axis);perp=norm(perp)
    desired_elbow=origin+axis*along+perp*math.sqrt(max(0,la*la-along*along))
    upper=align(a,desired_elbow-origin)
    lower=align(b,np.array(target)-desired_elbow)
    pose[side+'Shoulder']=angles(parent[:3,:3].T@upper)
    pose[side+'Elbow']=angles(upper.T@lower)
    if club is None:
        pose[side+'Wrist']=[0,0,0]
    else:
        # Rest club points -Z; choose its world direction and a transverse hand axis.
        zz=-norm(club);xx=norm(np.cross([1,0,0],zz))
        if side=='Left':xx=-xx
        yy=np.cross(zz,xx);hand=np.column_stack([xx,yy,zz])
        pose[side+'Wrist']=angles(lower.T@hand)

def leg(pose,side,y,zlift=0):
    h,k,a=[np.array(J[side+n]) for n in ['Hip','Knee','Ankle']]
    root=np.array(pose['Root']['pos'])
    v1,v2=(k-h)[1:],(a-k)[1:];l1,l2=np.linalg.norm(v1),np.linalg.norm(v2)
    dy=y-h[1]-root[1];dz=h[2]+root[2]-(a[2]+zlift)
    d=min(math.hypot(dy,dz),l1+l2-.0001)
    theta=math.atan2(dy,dz)
    t1=theta-math.acos(np.clip((l1*l1+d*d-l2*l2)/(2*l1*d),-1,1))
    t2=theta+math.acos(np.clip((l2*l2+d*d-l1*l1)/(2*l2*d),-1,1))
    q1=t1-math.atan2(v1[0],-v1[1]);q2=t2-math.atan2(v2[0],-v2[1])-q1
    pose[side+'Hip']=[math.degrees(q1),0,0]
    pose[side+'Knee']=[math.degrees(q2),0,0]
    pose[side+'Ankle']=[-math.degrees(q1+q2),0,0]

def base(drop=0,lean=0):
    p={name:[0,0,0] for name in JOINTS};p['Root']={'rot':[0,0,0],'pos':[0,0,drop]}
    p['Waist']=[lean,0,0];p['Neck']=[-lean*.45,0,0]
    for side in ['Left','Right']:leg(p,side,J[side+'Ankle'][1])
    return p
def idle(breath=0):
    p=base(-.04,1.0+breath)
    arm(p,'Left',[2.1,.0,2.40+breath*.02],[3,.45,4])
    arm(p,'Right',[-1.9,-1.22,2.45+breath*.02],[-2.8,.2,4],club=[.12,-1,-.30])
    p['Neck']=[-1+breath*.5,breath*.5,0]
    return p
def key(time,p,easing='Cubic',direction='InOut'):return dict(time=time,easing=easing,direction=direction,joints=p)
def ref(time,name,view='left',origin=1100):
    return dict(time=time,image='../refs/pose-'+name+'.png',view=view,
                studs_per_pixel=.0076,origin_px=[origin,1317],threshold=65)
def save(clip,keys,loop,priority,refs,**extra):
    # Choose the equivalent Euler angle nearest the previous key; this prevents
    # 360-degree flips between two otherwise neighboring IK solutions.
    previous={}
    for k in keys:
        for n,a in k['joints'].items():
            if n=='Root':continue
            if n in previous:
                a=[v+360*round((p-v)/360) for v,p in zip(a,previous[n])]
                k['joints'][n]=a
            previous[n]=a
    if loop:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
    data=dict(schema='alien-anim-1',body='Brute',clip=clip,loop=loop,priority=priority,
              keyframes=keys,markers=[],refs=refs,**extra)
    (HERE/'anims'/f'{clip}.json').write_text(json.dumps(data,indent=2)+'\n')

save('idle',[key(0,idle()),key(.65,idle(1.2)),key(1.3,idle(.2)),key(1.9,idle(-.8)),key(2.5,idle())],True,'Idle',
     [ref(0,'idle-front','front',997),ref(0,'idle-left',origin=1180)])

walk=[];period=.60
for i in range(37):
    t=i/60;phase=t/period
    p=base(-.36+.035*math.cos(4*math.pi*phase),6)
    for side,offset in [('Left',0),('Right',.5)]:
        ph=(phase+offset)%1
        if ph<=.5:y=-1.35+ph*5.4;lift=0
        else:
            u=(ph-.5)*2;y=1.35*math.cos(math.pi*u);lift=.40*math.sin(math.pi*u)**1.5
        leg(p,side,y,lift)
    swing=math.cos(2*math.pi*phase)
    arm(p,'Left',[2.02,.12+.74*swing,2.45],[3,.5,4])
    arm(p,'Right',[-1.9,-.42-.83*swing,2.5],[-3,.2,4],club=[.08,-1,-.20])
    p['Neck']=[-3,0,-2*swing]
    walk.append(key(round(t,8),p,'Linear'))
save('walk',walk,True,'Movement',[ref(0,'walk-contact-left',origin=1150),ref(.15,'walk-passing-left',origin=1010),ref(0,'walk-front','front',997)],walkSpeed=9)

wind=base(-.22,-9)
leg(wind,'Left',-.8);leg(wind,'Right',.85)
arm(wind,'Right',[-.40,.05,7.48],[-2.5,-.2,7.0],club=[0,1,-.12])
arm(wind,'Left',[.27,.58,7.42],[2.5,-.1,7.0],club=[0,1,-.12])
strike=base(-.58,28)
leg(strike,'Left',-.45);leg(strike,'Right',.7)
arm(strike,'Right',[-.42,-2.70,1.14],[-2,-1.7,3.7],club=[0,-1,-.23])
arm(strike,'Left',[.26,-2.15,1.28],[2,-1.8,3.7],club=[0,-1,-.23])
follow=base(-.48,19)
leg(follow,'Left',-.45);leg(follow,'Right',.7)
arm(follow,'Right',[-.44,-2.65,1.27],[-2,-1.5,3.8],club=[0,-1,-.16])
arm(follow,'Left',[.26,-2.10,1.39],[2,-1.6,3.8],club=[0,-1,-.16])
save('attack',[key(0,idle()),key(.32,wind,'Cubic','Out'),key(.64,wind,'Cubic','In'),key(.80,strike,'Cubic','Out'),key(.94,follow),key(1.22,follow),key(1.65,idle())],False,'Action',
     [ref(.64,'attack-windup-left',origin=1000),ref(.8,'attack-strike-left',origin=1260),ref(.94,'attack-follow-left',origin=1240)])
p=HERE/'anims/attack.json';d=json.loads(p.read_text());d['markers']=[dict(name='Strike',time=.80)];p.write_text(json.dumps(d,indent=2)+'\n')

crouch=base(-1.10,36)
for side in ['Left','Right']:leg(crouch,side,.25)
arm(crouch,'Left',[2,-2.2,.77],[2.8,-.4,2.5])
arm(crouch,'Right',[-1.7,1.45,2.65],[-3,.5,3.8],club=[0,1,-.32])
extend=base(.1,-5)
arm(extend,'Left',[2.8,-1.25,4.15],[3,0,4.5]);arm(extend,'Right',[-2.7,.4,4.2],[-3,0,4.5],club=[0,1,.5])
air=base(1.40,5)
for side in ['Left','Right']:leg(air,side,.1,1.95)
arm(air,'Left',[3.2,-2.65,4.9],[3.7,-.4,5.6]);arm(air,'Right',[-2.8,2.2,4.8],[-3.4,.2,5.4],club=[0,.70,.8])
save('jump',[key(0,crouch,'Cubic','In'),key(.18,crouch,'Cubic','Out'),key(.32,extend),key(.60,air)],False,'Movement',
     [ref(0,'jump-crouch-left',origin=1110),ref(.6,'jump-air-left',origin=1050)])

fall=base(1.18,0)
for side in ['Left','Right']:
    fall[side+'Hip']=[-15,0,0];fall[side+'Knee']=[25,0,0];fall[side+'Ankle']=[19,0,0]
arm(fall,'Left',[4.35,-.15,5.15],[2.8,-.5,5.8]);arm(fall,'Right',[-4.35,.15,5.12],[-2.8,.5,5.8],club=[0,.12,-1])
fall2=copy.deepcopy(fall);fall2['Neck']=[2,0,1];fall2['LeftWrist']=[2,0,-2];fall2['Waist']=[1,0,0]
save('fall',[key(0,fall),key(.5,fall2),key(1,fall)],True,'Movement',[ref(0,'fall-left',origin=1020)])
print('Authored idle 2.5s, walk .6s at 9 studs/s, attack 1.65s Strike .80s, jump .6s, fall 1s.')

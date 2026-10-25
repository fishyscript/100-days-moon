"""Authored rigid-segment clips. IK bakes planted foot positions into rotations.

Run with Blender's bundled Python (numpy); output is alien-anim-1 JSON only.
No clip scales a segment or translates anything except Root.
"""
import copy
import json
import math
from pathlib import Path
import sys
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from geometry import euler_matrix
from rig import JOINTS
J=json.loads((F/'joints.json').read_text())
S=7.2/1280

def base():return {n:[0,0,0] for n in JOINTS}
def key(t,p,easing='Cubic',label=None):
    k={'time':float(t),'easing':easing,'direction':'InOut','joints':copy.deepcopy(p)}
    if label:k['label']=label
    return k
def ref(name,t,view,origin=770,ground=1440):
    return {'time':t,'image':f'../refs/pose-{name}.png','view':view,
            'studs_per_pixel':S,'origin_px':[origin,ground],'threshold':55}
def save(name,keys,refs,loop,priority,**extra):
    data={'schema':'alien-anim-1','body':'Lancer','clip':name,'loop':loop,
          'priority':priority,'keyframes':keys,'markers':[], 'refs':refs,**extra}
    (F/'anims'/f'{name}.json').write_text(json.dumps(data,indent=2)+'\n')

def planted(p,side,target_y,target_z=None,foot_angle=0):
    """YZ two-link analytic IK, preserving the rest X stance and segment lengths."""
    hip=np.array(J[side+'Hip']);knee=np.array(J[side+'Knee']);ank=np.array(J[side+'Ankle'])
    root=p.get('Root',{})
    if not isinstance(root,dict):root={'rot':root,'pos':[0,0,0]}
    rr=root.get('rot',[0,0,0]); rp=np.array(root.get('pos',[0,0,0]));R=euler_matrix(rr)
    rootpivot=np.array(J['Root'])
    hworld=R@(hip-rootpivot)+rootpivot+rp
    target=np.array([ank[0],target_y,ank[2] if target_z is None else target_z])
    v=R.T@(target-hworld)
    a=knee-hip;b=ank-knee
    l1=np.linalg.norm(a[1:]);l2=np.linalg.norm(b[1:]);d=np.linalg.norm(v[1:])
    if not abs(l1-l2)+1e-5<d<l1+l2-1e-5:
        raise ValueError(f'{side} unreachable ankle: {d}, limits {l1,l2}')
    alpha=math.atan2(v[1],-v[2])-math.acos((l1*l1+d*d-l2*l2)/(2*l1*d))
    end=v[1:]-[l1*math.sin(alpha),-l1*math.cos(alpha)]
    beta=math.atan2(end[0],-end[1])
    a0=math.atan2(a[1],-a[2]);b0=math.atan2(b[1],-b[2])
    h=math.degrees(alpha-a0);k=math.degrees(beta-alpha-(b0-a0))
    p[side+'Hip']=[h,0,0];p[side+'Knee']=[k,0,0]
    p[side+'Ankle']=[foot_angle-rr[0]-h-k,0,0]

def idle_pose(breath=0):
    p=base();p['Root']={'rot':[0,0,0],'pos':[0,0,-.10+breath*.012]}
    p.update(Waist=[-1+breath*.7,0,0],Neck=[1-breath*.4,0,breath*.5],
        RightShoulder=[0,-63+breath*.4,37],RightElbow=[0,-5,0],
        LeftShoulder=[0,68-breath*.35,3],LeftElbow=[0,10,0],LeftWrist=[0,-13,0])
    for side in ['Left','Right']:planted(p,side,J[side+'Ankle'][1])
    return p

def aim_pose(breath=0,full=True):
    p=idle_pose() if full else {}
    p.update(Waist=[3+breath*.5,0,-3],Neck=[-3-breath*.3,0,3],
        RightShoulder=[0,-8+breath*.3,90],RightElbow=[0,8,0],RightWrist=[0,0,0],
        LeftShoulder=[0,48,-113],LeftElbow=[0,-70,17],LeftWrist=[65,-10,0])
    return p

if __name__=='__main__':
    p=idle_pose();save('idle',[key(0,p),key(.6,idle_pose(.6)),key(1.2,idle_pose(1)),key(1.8,idle_pose(.3)),key(2.4,p)],
        [ref('idle-front',0,'front',768),ref('idle-left',0,'left',802)],True,'Idle')
    # Linear ankle travel through each planted half-cycle cancels 10 studs/s
    # world motion. Swing uses a smooth arc; densely baked IK is not easing
    # each contact interval, which would reintroduce foot sliding.
    duration=.54;stride=10*duration/2;keys=[]
    for i in range(109):
        t=duration*i/108;phase=t/duration
        p=idle_pose();p['Root']={'rot':[0,0,0],'pos':[0,0,-.55+.045*math.cos(4*math.pi*phase)]}
        p['Waist']=[4,0,3*math.sin(2*math.pi*phase)];p['Neck']=[-4,0,-2*math.sin(2*math.pi*phase)]
        for side,offset in [('Left',0),('Right',.5)]:
            u=(phase+offset)%1
            if u<=.5:
                yy=.08-stride/2+stride*u/.5;zz=J[side+'Ankle'][2];fa=0
            else:
                q=(u-.5)*2
                yy=.08+stride/2-stride*(q*q*(3-2*q))
                zz=J[side+'Ankle'][2]+.85*math.sin(math.pi*q)
                fa=0
            planted(p,side,yy,zz,fa)
        swing=math.sin(2*math.pi*phase)
        p['RightShoulder']=[0,-58,38+45*swing];p['LeftShoulder']=[0,65,5+55*swing]
        p['RightElbow']=[0,-7-4*swing,0];p['LeftElbow']=[0,12-6*swing,0]
        keys.append(key(t,p,'Linear', ['contact','down','passing','up'][(i//14)%4] if i%14==0 else None))
    keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
    save('walk',keys,[ref('walk-contact-left',0,'left',803),ref('walk-passing-left',duration*.25,'left',801),ref('walk-front',0,'front',768)],True,'Movement',walkSpeed=10)
    wind=aim_pose();wind['RightElbow']=[0,-4,0];wind['RightShoulder']=[0,-8,83]
    fire=aim_pose();recoil=aim_pose();recoil['RightShoulder']=[0,13,90];recoil['LeftShoulder']=[0,32,-113]
    recoil['Waist']=[-5,0,-3];recoil['Neck']=[5,0,3]
    save('attack',[key(0,idle_pose()),key(.18,wind),key(.36,wind),key(.40,fire,'Linear','Fire'),key(.46,recoil),key(.61,aim_pose()),key(.75,idle_pose())],
        [ref('attack-windup-left',.18,'left',956),ref('attack-strike-left',.40,'left',1010),ref('attack-follow-left',.46,'left',944)],False,'Action',markers=[{'name':'Fire','time':.40}])
    crouch=idle_pose();crouch['Root']={'rot':[26,0,0],'pos':[0,0,-1.65]};crouch['Waist']=[10,0,0];crouch['Neck']=[-24,0,0]
    crouch['RightShoulder']=[0,-54,63];crouch['LeftShoulder']=[0,23,40]
    for side in ['Left','Right']:planted(crouch,side,J[side+'Ankle'][1]+(.2 if side=='Left' else -.35))
    ext=idle_pose();ext['Root']={'rot':[-4,0,0],'pos':[0,0,.1]}
    ext['LeftShoulder']=[0,45,-20];ext['RightShoulder']=[0,-43,45]
    air=copy.deepcopy(crouch);air['Root']={'rot':[18,0,0],'pos':[0,0,-.35]};air['Waist']=[8,0,0];air['Neck']=[-19,0,0]
    for side in ['Left','Right']:planted(air,side,J[side+'Ankle'][1]+.4,J[side+'Ankle'][2]+1.1,15)
    save('jump',[key(0,crouch),key(.12,crouch),key(.30,ext),key(.46,air),key(.60,air)],
        [ref('jump-crouch-left',0,'left',865),ref('jump-air-left',.60,'left',856)],False,'Movement')
    fall=base();fall['Root']={'rot':[8,0,0],'pos':[0,0,.03]};fall.update(Waist=[3,0,0],Neck=[-11,0,0],
        LeftShoulder=[0,12,-90],LeftElbow=[0,-15,0],LeftWrist=[0,-10,0],
        RightShoulder=[0,-18,-90],RightElbow=[0,-5,0],LeftHip=[-22,0,0],RightHip=[-8,0,0],
        LeftKnee=[37,0,0],RightKnee=[22,0,0],LeftAnkle=[-18,0,0],RightAnkle=[-10,0,0])
    balance=copy.deepcopy(fall);balance['LeftShoulder'][1]+=3;balance['RightShoulder'][1]-=3;balance['Neck'][2]=2
    save('fall',[key(0,fall),key(.5,balance),key(1,fall)],[ref('fall-left',0,'left',831)],True,'Movement')
    hold=aim_pose(full=False)
    save('toolHold',[key(0,hold),key(.6,aim_pose(.7,False)),key(1.2,aim_pose(1,False)),key(1.8,aim_pose(.4,False)),key(2.4,hold)],
        [ref('aim-front',0,'front',768),ref('aim-left',0,'left',979)],True,'Action')
    print('Wrote six Lancer animation sources; walkSpeed=10; Fire=0.40; toolHold has eight upper-body joints.')

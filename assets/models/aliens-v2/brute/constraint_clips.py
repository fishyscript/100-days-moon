"""Bake rigid, grounded motion and a shared two-hand weapon trajectory.

Keeps a pre-constraint source snapshot for repeatable regeneration. The model
and kit are read-only. Run through kit.run.launch after the final model build.
"""
import copy,json,math,sys
from pathlib import Path
import bpy
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'kit'))
from anim import Clip,rotation_lerp,easing_value
from build_common import meshes_from_scene
from rig import pose_matrices
ns={'__file__':str(HERE/'author_anims.py'),'__name__':'helpers'}
exec((HERE/'author_anims.py').read_text().split("save('idle'")[0],ns)
arm,leg,transform,angles=ns['arm'],ns['leg'],ns['transform'],ns['angles']
J,RIG=ns['J'],ns['RIG']
bpy.ops.wm.open_mainfile(filepath=str(HERE/'Alien_Brute.blend'))
club=np.concatenate([m.vertices for m in meshes_from_scene() if m.part=='ClubHandle'])
snapshot=HERE/'sources-before-constraints';snapshot.mkdir(exist_ok=True)
for name in ['idle','walk','attack','jump','fall']:
    p=snapshot/(name+'.json')
    if not p.exists():p.write_bytes((HERE/'anims'/(name+'.json')).read_bytes())
def frame(direction,side='Right'):
    zz=-ns['norm'](direction);xx=ns['norm'](np.cross([1,0,0],zz))
    if side=='Left':xx=-xx
    return np.column_stack([xx,np.cross(zz,xx),zz])
def solve_arm(p,side,target,pole,rotation):
    arm(p,side,target,pole)
    lower=pose_matrices(RIG,p)[side+'LowerArm'][:3,:3]
    p[side+'Wrist']=angles(lower.T@rotation)
def smooth(u):return u*u*(3-2*u)
def nearby_euler(value,previous):
    x,y,z=value
    options=[value,[x+180,180-y,z+180]]
    options=[[v+360*round((q-v)/360) for v,q in zip(a,previous)] for a in options]
    return min(options,key=lambda a:sum((v-q)**2 for v,q in zip(a,previous)))
def write(name,data,poses):
    previous={};keys=[]
    for t,p in poses:
        for n,a in p.items():
            if n=='Root':continue
            if n in previous:a=nearby_euler(a,previous[n]);p[n]=a
            previous[n]=a
        keys.append(dict(time=round(float(t),8),easing='Linear',direction='InOut',joints=p))
    if data['loop']:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
    data['keyframes']=keys
    (HERE/'anims'/(name+'.json')).write_text(json.dumps(data,indent=2)+'\n')

# Attack: interpolate one world-space club frame, then solve both wrists at
# 120 Hz. During the overhand arc the head travels over the crown, not through
# the chest. Legs are re-solved against the ground at every sample.
data=json.loads((snapshot/'attack.json').read_text());clip=Clip(data)
anchor_times=[0,.32,.64,.80,.94,1.22,1.65]
anchors=[];left_anchors=[]
for t in anchor_times:
    p=clip.pose(t);m=pose_matrices(RIG,p)
    anchors.append((transform(m['RightHand'],J['RightWrist']),m['RightHand'][:3,:3]))
    left_anchors.append((transform(m['LeftHand'],J['LeftWrist']),m['LeftHand'][:3,:3]))
out=[];corrections=[]
for t in sorted(set(round(float(v),8) for v in [*np.linspace(0,1.65,826),*anchor_times])):
    p=clip.pose(t);m=pose_matrices(RIG,p)
    ground_targets={side:transform(m[side+'Foot'],J[side+'Ankle'])[1] for side in ['Left','Right']}
    for side,y in ground_targets.items():
        h,k,a=[np.array(J[side+n]) for n in ['Hip','Knee','Ankle']]
        length=np.linalg.norm((k-h)[1:])+np.linalg.norm((a-k)[1:])-.001
        allowed=a[2]+math.sqrt(max(.001,length*length-(y-h[1])**2))-h[2]
        p['Root']['pos'][2]=min(p['Root']['pos'][2],allowed)
    for side in ['Left','Right']:
        leg(p,side,ground_targets[side],0)
    i=min(np.searchsorted(anchor_times,t,side='right')-1,len(anchor_times)-2)
    u=(t-anchor_times[i])/(anchor_times[i+1]-anchor_times[i]);w=smooth(u)
    a,ra=anchors[i];b,rb=anchors[i+1];goal=a*(1-w)+b*w
    rotation=rotation_lerp(ra,rb,w)
    if .64<=t<=.8:
        w=u**1.65;goal=a*(1-w)+b*w
        da,db=-ra[:,2],-rb[:,2]
        start=math.atan2(da[1],da[2]);end=math.atan2(db[1],db[2])
        if end>start:end-=2*math.pi
        theta=start+(end-start)*w
        rotation=frame([0,math.sin(theta),math.cos(theta)])
    left_rotation=rotation@np.diag([-1,-1,1])
    support_offset=rotation@(np.array([-6.004,.55,5.70])-J['RightWrist'])-left_rotation@np.array([.65,0,0])
    blend=smooth(min(1,t/.28)) if t<.32 else (1-smooth((t-1.22)/.43) if t>1.22 else 1)
    if blend>.999:
        upper=pose_matrices(RIG,p)['UpperTorso']
        # Project one shared weapon target into both rigid arm reach spheres.
        for _ in range(12):
            for side,offset in [('Right',np.zeros(3)),('Left',support_offset)]:
                shoulder=transform(upper,J[side+'Shoulder'])
                reach=sum(np.linalg.norm(np.array(J[side+b])-J[side+a]) for a,b in [('Shoulder','Elbow'),('Elbow','Wrist')])-.012
                delta=goal+offset-shoulder;distance=np.linalg.norm(delta)
                if distance>reach:goal-=delta*(1-reach/distance)
    floor=float((goal+(club-np.array(J['RightWrist']))@rotation.T)[:,2].min())
    correction=max(0,.012-floor);goal[2]+=correction
    if correction>0:corrections.append(dict(time=float(t),lift=correction))
    solve_arm(p,'Right',goal,[-2.8,-.4,5.4],rotation)
    actual=pose_matrices(RIG,p)['RightHand']
    # The support palm occupies a second position on the same bone shaft.
    shaft=transform(actual,[-6.004,.55,5.70])
    target=shaft-left_rotation@np.array([.65,0,0])
    la,lra=left_anchors[i];lb,lrb=left_anchors[i+1]
    old_left=la*(1-smooth(u))+lb*smooth(u)
    target=old_left*(1-blend)+target*blend
    if t<.32:
        left_rotation=rotation_lerp(left_anchors[0][1],anchors[1][1]@np.diag([-1,-1,1]),smooth(t/.32))
    elif t>1.22:
        left_rotation=rotation_lerp(anchors[-2][1]@np.diag([-1,-1,1]),left_anchors[-1][1],smooth((t-1.22)/.43))
    solve_arm(p,'Left',target,[2.8,-.4,5.4],left_rotation)
    out.append((t,p))
# Exact recovery to the idle source rather than an equivalent solved stance.
idle_data=json.loads((snapshot/'idle.json').read_text());idle=Clip(idle_data).pose(0)
out[0]=(0,copy.deepcopy(idle));out[-1]=(1.65,copy.deepcopy(idle))
write('attack',data,out)

# Jump: keep support soles at zero through the crouch/extension transition.
data=json.loads((snapshot/'jump.json').read_text());clip=Clip(data);out=[]
for t in sorted(set([*np.linspace(0,.6,73),*clip.times])):
    p=clip.pose(t);m=pose_matrices(RIG,p)
    for side in ['Left','Right']:
        f=transform(m[side+'Foot'],J[side+'Ankle'])
        lift=max(0,float(f[2])-J[side+'Ankle'][2])
        ankle=p[side+'Ankle'].copy()
        leg(p,side,f[1],lift)
        if t>.32:p[side+'Ankle']=ankle
    out.append((t,p))
write('jump',data,out)

# Rebuild the original continuous foot-target walk and compose both body
# corrections at once; neither contact nor passing overwrites the other.
data=json.loads((snapshot/'walk.json').read_text())
adjust=[r for r in json.loads((HERE/'pose-refinement.json').read_text()) if r['clip']=='walk']
out=[]
for t in np.linspace(0,.6,73):
    phase=t/.6;p=ns['base'](-.36+.035*math.cos(4*math.pi*phase),6)
    arm_adjust=np.zeros(8)
    for r in adjust:
        contact='contact' in r['image'];weight=(1+(1 if contact else -1)*math.cos(4*math.pi*phase))/2
        v=r['parameters'];p['Root']['pos'][2]+=v[0]*weight;p['Waist'][0]+=v[1]*weight;p['Neck'][0]-=v[1]*weight*.45
        arm_adjust+=np.array(v)*weight
    for side,offset in [('Left',0),('Right',.5)]:
        ph=(phase+offset)%1
        if ph<=.5:y=-1.35+ph*5.4;lift=0
        else:
            u=(ph-.5)*2;y=1.35*math.cos(math.pi*u);lift=.4*math.sin(math.pi*u)**1.5
        leg(p,side,y,lift)
    swing=math.cos(2*math.pi*phase)
    left_goal=np.array([2.02,.12+.74*swing,2.45]);left_goal[1:]+=arm_adjust[2:4]
    arm(p,'Left',left_goal,[3,.5+arm_adjust[6],4])
    right_goal=np.array([-1.9,-.42-.83*swing,2.5]);right_goal[1:]+=arm_adjust[4:6]
    rotation=frame([.08,-1,-.20])
    floor=float((right_goal+(club-np.array(J['RightWrist']))@rotation.T)[:,2].min())
    right_goal[2]+=max(0,.012-floor)
    solve_arm(p,'Right',right_goal,[-3,.2+arm_adjust[7],4],rotation)
    p['Neck'][2]=-2*swing
    out.append((t,p))
write('walk',data,out)

# Small balance motion about the refined airborne reference, not a return to
# the old unrefined pose halfway through the loop.
data=json.loads((snapshot/'fall.json').read_text());p0=Clip(data).pose(0);out=[]
for t in np.linspace(0,1,61):
    p=copy.deepcopy(p0);wave=math.sin(2*math.pi*t)
    p['Neck'][0]+=wave*1.2;p['Waist'][0]+=.7*wave
    p['LeftShoulder'][2]+=.8*wave;p['RightShoulder'][2]-=.8*wave
    out.append((t,p))
write('fall',data,out)
(HERE/'constraint-authoring.json').write_text(json.dumps(dict(
    attack_support_window=[.32,1.22],support_palm_local=[.65,0,0],
    shaft_support_rest=[-6.004,.55,5.70],attack_club_floor_lifts=corrections,
    sample_fps=dict(attack=500,jump=120,walk=120,fall=60)),indent=2)+'\n')
print('CONSTRAINED attack grip/club clearance; jump grounding; composed walk; fall balance',flush=True)

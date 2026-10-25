"""Apply fitted poses, then regenerate rigid, grounded 120 Hz motion sources."""
import copy
import json
import math
import sys
import numpy as np
import posefit as p

def compatible_angles(rot,previous):
    rot=np.array(rot,float);previous=np.array(previous,float)
    candidates=[rot,np.array([rot[0]+180,180-rot[1],rot[2]+180])]
    candidates=[v+360*np.round((previous-v)/360) for v in candidates]
    return min(candidates,key=lambda v:float(np.sum((v-previous)**2)))

def linear_pose(a,b,u):
    result={}
    for j in p.JOINTS:
        aa=np.array(a[j]['rot'] if j=='Root' else a[j]);bb=compatible_angles(b[j]['rot'] if j=='Root' else b[j],aa)
        result[j]=(aa*(1-u)+bb*u).tolist()
        if j=='Root':result[j]={'rot':result[j],'pos':(np.array(a[j]['pos'])*(1-u)+np.array(b[j]['pos'])*u).tolist()}
    return result

def mix(a,b,u,lag=True):
    result={}
    for j in p.JOINTS:
        # Delay upper body by up to two 120 Hz samples inside the interval;
        # both endpoints remain exact, including every contact/marker pose.
        amount=.07 if j=='Neck' else .055 if ('Elbow' in j or 'Wrist' in j) else .035 if ('Shoulder' in j or j=='Waist') else 0
        v=np.clip(u-amount*math.sin(math.pi*u),0,1) if lag else u
        v=v*v*(3-2*v)
        aa=np.array(a[j]['rot'] if j=='Root' else a[j]);bb=np.array(b[j]['rot'] if j=='Root' else b[j])
        angles=aa+(compatible_angles(bb,aa)-aa)*v
        result[j]=angles.tolist()
        if j=='Root':result[j]={'rot':angles.tolist(),'pos':(np.array(a[j]['pos'])*(1-v)+np.array(b[j]['pos'])*v).tolist()}
    return result

def sample(anchors,t):
    if t<=anchors[0][0]:return copy.deepcopy(anchors[0][1])
    if t>=anchors[-1][0]:return copy.deepcopy(anchors[-1][1])
    for (a,pa),(b,pb) in zip(anchors,anchors[1:]):
        if a<=t<=b:return mix(pa,pb,(t-a)/(b-a))
    raise AssertionError(t)

def source(name):
    return json.loads((p.OUT/'baseline'/f'{name}.json').read_text())

def fits(name):
    data=source(name);result={}
    for t in sorted(set(r['time'] for r in data['refs'])):
        result[t]=json.loads((p.OUT/f'fit-{name}-{t:g}.json').read_text())
    return result

def save(name,data,poses,times):
    keys=[{'time':round(float(t),8),'easing':'Linear','direction':'InOut','joints':v} for t,v in zip(times,poses)]
    for prev,key in zip(keys,keys[1:]):
        for j in p.JOINTS:
            a=prev['joints'][j]['rot'] if j=='Root' else prev['joints'][j]
            b=key['joints'][j]['rot'] if j=='Root' else key['joints'][j]
            b[:]=compatible_angles(b,a).tolist()
    if data['loop']:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
    data['keyframes']=keys
    fitted=fits(name)
    bytime={}
    for ref in data['refs']:
        index=bytime.get(ref['time'],0);bytime[ref['time']]=index+1
        ref['origin_px']=fitted[ref['time']]['origins'][index]
        ref['studs_per_pixel']=6.6/900
    p.write_json(p.F/'anims'/f'{name}.json',data)

def times_for(duration,extras=()):
    return sorted({round(float(t),8) for t in [*np.arange(0,duration,1/120),duration,*extras]})

def polish_idle(scene):
    data=source('idle');pose=p.ground(scene,fits('idle')[0]['pose']);times=times_for(2.4);poses=[]
    for t in times:
        v=copy.deepcopy(pose);wave=(1-math.cos(2*math.pi*t/2.4))/2
        v['Waist'][0]-=1.1*wave;v['Neck'][0]+=.65*wave;v['LeftShoulder'][0]+=.55*wave;v['RightShoulder'][0]+=.75*wave
        poses.append(v)
    save('idle',data,poses,times)
    return pose

def polish_attack(scene,idle):
    data=source('attack');f=fits('attack');w,s,follow=[p.ground(scene,f[t]['pose']) for t in (.28,.5,.69)]
    anticip=mix(idle,w,.62);anticip['Root']['pos'][2]-=.035
    hold=copy.deepcopy(w);hold['Waist'][0]+=2;hold['Neck'][0]-=1.5
    settle=mix(follow,idle,.72);settle['Neck'][0]+=1.5
    anchors=[(0,idle),(.13,anticip),(.28,w),(.36,hold),(.5,s),(.69,follow),(.89,settle),(1.06,idle),(1.15,idle)]
    times=times_for(1.15,[x[0] for x in anchors]);poses=[p.ground(scene,sample(anchors,t)) for t in times]
    save('attack',data,poses,times)

def polish_jump(scene):
    data=source('jump');f=fits('jump');old=p.Clip(data);crouch=p.ground(scene,f[0]['pose']);air=f[.6]['pose']
    pre=copy.deepcopy(crouch);pre['Root']['pos'][2]-=.05;pre['Waist'][0]-=2;pre=p.ground(scene,pre)
    extended=old.pose(.3)
    # Match the new takeoff's torso orientation while retaining the authored extension arc.
    for j in ('Waist','Neck'):
        extended[j]=(np.array(extended[j])+.5*(np.array(crouch[j])-np.array(old.pose(0)[j]))).tolist()
    extended['Root']['pos'][2]=max(.15,extended['Root']['pos'][2])
    anchors=[(0,crouch),(.1,pre),(.27,extended),(.6,air)]
    times=times_for(.6,[x[0] for x in anchors]);poses=[]
    for t in times:
        pose=sample(anchors,t)
        if t<=.1:pose=p.ground(scene,pose)
        else:
            u=(t-.1)/.5;clearance=min(scene.foot(air,s)[0] for s in ('Left','Right'))*u*u*(3-2*u)
            minimum=min(scene.foot(pose,s)[0] for s in ('Left','Right'))
            pose['Root']['pos'][2]+=max(0,clearance-minimum)
        poses.append(pose)
    save('jump',data,poses,times)

def polish_fall(scene):
    data=source('fall');base=fits('fall')[0]['pose'];times=times_for(1);poses=[]
    for t in times:
        v=copy.deepcopy(base);wave=(1-math.cos(2*math.pi*t))/2
        v['Neck'][0]+=1.1*wave;v['LeftShoulder'][0]+=.9*wave;v['RightShoulder'][0]-=.7*wave;v['Waist'][0]-=.6*wave
        poses.append(v)
    save('fall',data,poses,times)

def project_root_to_reach(scene,pose,targets):
    # Closest feasible pelvis, alternating projections into the two reach balls.
    # Simply lowering Z fails when the required correction is horizontal.
    for _ in range(60):
        largest=0
        for side,ankle,_ in targets:
            mats=p.pose_matrices(scene.rig['joints'],pose)
            hip=p.transform_points([scene.joints[side+'Hip']],mats['LowerTorso'])[0]
            radius=(np.linalg.norm(scene.joints[side+'Knee']-scene.joints[side+'Hip'])+
                    np.linalg.norm(scene.joints[side+'Ankle']-scene.joints[side+'Knee'])-.002)
            delta=hip-ankle;distance=np.linalg.norm(delta);excess=distance-radius
            if excess>0:
                pose['Root']['pos']=(np.array(pose['Root']['pos'])-delta*(excess/distance)).tolist()
                largest=max(largest,excess)
        if largest<1e-7:break

def polish_walk(scene):
    data=source('walk');f=fits('walk');contact=p.ground(scene,f[0]['pose']);passing=f[.12]['pose']
    period=.48;stance=.52;speed=12.;times=times_for(period,(.0096,.12,.24,.2496,.36));poses=[]
    contact_feet={s:scene.foot(contact,s) for s in ('Left','Right')}
    pass_feet={s:scene.foot(passing,s) for s in ('Left','Right')}
    # Translation is a camera gauge: put the passing stance ankle exactly on
    # its 12 stud/s path and compensate the reference placement, preserving
    # the fitted silhouette. Only leg rotations then enforce the rigid sole.
    expected=contact_feet['Left'][1].copy();expected[1]+=speed*.12
    shift=expected-pass_feet['Left'][1]
    passing['Root']['pos']=(np.array(passing['Root']['pos'])+shift).tolist()
    pass_feet={s:scene.foot(passing,s) for s in ('Left','Right')}
    contact_angles={s:np.array(p.matrix_euler(contact_feet[s][2])) for s in ('Left','Right')}
    pass_angles={s:np.array(p.matrix_euler(pass_feet[s][2])) for s in ('Left','Right')}
    # Body follows fitted contact/passing extremes twice per loop. Arm swings use
    # the fitted extremes then swap their swing direction on the opposite step.
    opposite=copy.deepcopy(contact);otherpass=copy.deepcopy(passing)
    for side in ('Left','Right'):
        for joint in ('Shoulder','Elbow','Wrist'):
            j=side+joint
            opposite[j]=(2*np.array(passing[j])-np.array(contact[j])).tolist() if joint=='Shoulder' else copy.deepcopy(passing[j])
            otherpass[j]=passing[j]
    anchors=[(0,contact),(.12,passing),(.24,opposite),(.36,otherpass),(.48,contact)]
    maximum_unreachable=[0.]
    def solve(t):
        v=sample(anchors,t)
        targets=[]
        for side,offset in (('Left',0),('Right',.5)):
            phase=(t/period+offset)%1
            _,a0,r0=contact_feet[side];ankle=a0.copy()
            origin=a0[1]-speed*offset*period
            if phase<=stance:
                ankle[1]=origin+speed*phase*period;rotation=r0
            else:
                u=(phase-stance)/(1-stance);travel=speed*period*stance;velocity=speed*period*(1-stance)
                umid=(.75-stance)/(1-stance)
                def swing(v):
                    result=a0.copy()
                    result[1]=origin+(2*v**3-3*v*v+1)*travel+(2*v**3-3*v*v+v)*velocity
                    result[2]+=.9*math.sin(math.pi*v)**2
                    return result
                ankle=swing(u)
                hump=(u*u*(1-u)**2)/(umid*umid*(1-umid)**2)
                if side=='Right':
                    ankle+=(pass_feet[side][1]-swing(umid))*hump
                    delta=(pass_angles[side]-contact_angles[side]+180)%360-180
                    rotation=p.euler_matrix(contact_angles[side]+hump*delta)
                else:
                    rotation=r0
                desired_clearance=(max(.4,pass_feet['Right'][0])/math.sin(math.pi*umid) if side=='Right' else .95)*math.sin(math.pi*u)
                local=scene.parts[side+'Foot'][0]-scene.joints[side+'Ankle']
                ankle[2]=desired_clearance-float((local@rotation.T)[:,2].min())
            targets.append((side,ankle,rotation))
        project_root_to_reach(scene,v,targets)
        unreachable=max(p.solve_leg(scene,v,*target) for target in targets)
        maximum_unreachable[0]=max(maximum_unreachable[0],unreachable)
        return v
    cache={t:solve(t) for t in times}
    def at(t):
        if t not in cache:cache[t]=solve(t)
        return cache[t]
    max_probe=0.
    for refinement in range(13):
        insert=[];max_probe=0.
        for a,b in zip(times,times[1:]):
            pa,pb=at(a),at(b);error=0.
            for u in (.25,.5,.75):
                t=a+(b-a)*u;interpolated=linear_pose(pa,pb,u)
                actual=p.pose_matrices(scene.rig['joints'],interpolated)
                expected=p.pose_matrices(scene.rig['joints'],at(t))
                for side,offset in (('Left',0),('Right',.5)):
                    if (t/period+offset)%1>stance:continue
                    verts=scene.parts[side+'Foot'][0]
                    delta=p.transform_points(verts,actual[side+'Foot'])-p.transform_points(verts,expected[side+'Foot'])
                    # A displacement/duration bound avoids a sample-rate-only pass.
                    error=max(error,float(np.linalg.norm(delta,axis=1).max())/(b-a))
            max_probe=max(max_probe,error)
            if error>.025:insert.append(round((a+b)/2,12))
        if not insert:break
        times=sorted(set(times+insert))
    if max_probe>.025:raise ValueError(f'walk contact interpolation did not converge: {max_probe}')
    poses=[at(t) for t in times];max_unreachable=maximum_unreachable[0]
    print('ADAPTIVE WALK',len(times),'keys; worst sole error / interval',max_probe,flush=True)
    data['walkSpeed']=12
    save('walk',data,poses,times)
    path=p.F/'anims/walk.json';written=json.loads(path.read_text())
    for ref in written['refs']:
        if ref['time']==.12:
            ref['origin_px'][0]-=float(shift[1])/(6.6/900)
            ref['origin_px'][1]+=float(shift[2])/(6.6/900)
    p.write_json(path,written)
    p.write_json(p.OUT/'walk-contact-solve.json',{'passing_root_translation':shift.tolist(),
        'speed':speed,'period':period,'stance_fraction':stance,'maximum_unreachable_studs':float(max_unreachable),
        'source_keys':len(times),'max_probed_sole_error_over_interval':max_probe,'quarter_mid_three_quarter_probes':True,
        'method':'constant rigid sole during stance; two-bone IK; adaptive material-point probes; C1 swing through fitted airborne hock'})
    report=p.__dict__['Clip'](json.loads((p.F/'anims/walk.json').read_text()))
    from anim import walk_slide
    print('WALK',json.dumps(walk_slide(scene.meshes,scene.rig,report)), 'unreachable',max_unreachable,flush=True)

def main():
    scene=p.Scene();idle=polish_idle(scene)
    names=sys.argv[1:] or ['attack','jump','fall','walk']
    for name in names:
        if name=='attack':polish_attack(scene,idle)
        elif name=='jump':polish_jump(scene)
        elif name=='fall':polish_fall(scene)
        elif name=='walk':polish_walk(scene)
        print('POLISHED',name,flush=True)

if __name__=='__main__':main()

"""Apply fitted poses, then regenerate rigid, grounded 120 Hz motion sources."""
import copy
import json
import math
import sys
import numpy as np
import posefit as p

def mix(a,b,u,lag=True):
    result={}
    for j in p.JOINTS:
        # Delay upper body by up to two 120 Hz samples inside the interval;
        # both endpoints remain exact, including every contact/marker pose.
        amount=.07 if j=='Neck' else .055 if ('Elbow' in j or 'Wrist' in j) else .035 if ('Shoulder' in j or j=='Waist') else 0
        v=np.clip(u-amount*math.sin(math.pi*u),0,1) if lag else u
        v=v*v*(3-2*v)
        aa=np.array(a[j]['rot'] if j=='Root' else a[j]);bb=np.array(b[j]['rot'] if j=='Root' else b[j])
        angles=aa+((bb-aa+180)%360-180)*v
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
    if name=='toolHold':poses=[{j:v[j] for j in p.UPPER} for v in poses]
    keys=[{'time':round(float(t),8),'easing':'Linear','direction':'InOut','joints':v} for t,v in zip(times,poses)]
    for prev,key in zip(keys,keys[1:]):
        for j in list(key['joints']):
            a=prev['joints'][j]['rot'] if j=='Root' else prev['joints'][j]
            b=key['joints'][j]['rot'] if j=='Root' else key['joints'][j]
            for k in range(3):b[k]+=360*round((a[k]-b[k])/360)
    if data['loop']:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
    data['keyframes']=keys
    fitted=fits(name)
    bytime={}
    for ref in data['refs']:
        index=bytime.get(ref['time'],0);bytime[ref['time']]=index+1
        ref['origin_px']=fitted[ref['time']]['origins'][index]
        ref['studs_per_pixel']=7.2/1280
    p.write_json(p.F/'anims'/f'{name}.json',data)

def times_for(duration,extras=(),fps=120):
    return sorted({round(float(t),8) for t in [*np.arange(0,duration,1/fps),duration,*extras]})

def polish_idle(scene):
    data=source('idle');pose=p.ground(scene,fits('idle')[0]['pose']);times=times_for(2.4);poses=[]
    for t in times:
        v=copy.deepcopy(pose);wave=(1-math.cos(2*math.pi*t/2.4))/2
        v['Waist'][0]-=1.1*wave;v['Neck'][0]+=.65*wave;v['LeftShoulder'][0]+=.55*wave;v['RightShoulder'][0]+=.75*wave
        poses.append(v)
    save('idle',data,poses,times)
    return pose

def polish_attack(scene,idle):
    data=source('attack');f=fits('attack');w,s,follow=[p.ground(scene,f[t]['pose']) for t in (.18,.4,.46)]
    anticip=mix(idle,w,.62);anticip['Root']['pos'][2]-=.035
    hold=copy.deepcopy(w);hold['Waist'][0]+=2;hold['Neck'][0]-=1.5
    settle=mix(follow,idle,.72);settle['Neck'][0]+=1.5
    anchors=[(0,idle),(.09,anticip),(.18,w),(.32,hold),(.4,s),(.46,follow),(.62,settle),(.72,idle),(.75,idle)]
    start={side:scene.foot(idle,side) for side in ('Left','Right')}
    stance=[]
    for side in ('Left','Right'):
        _,ankle,_=scene.foot(w,side);rotation=np.eye(3)
        ankle[2]=-float((scene.parts[side+'Foot'][0]-scene.joints[side+'Ankle'])[:,2].min())
        stance.append((side,ankle,rotation))
    if (p.OUT/'attack-stance.json').exists():
        stance=[(side,np.array(a),np.array(r)) for side,a,r in json.loads((p.OUT/'attack-stance.json').read_text())]
    else:p.write_json(p.OUT/'attack-stance.json',[[side,a.tolist(),r.tolist()] for side,a,r in stance])
    times=times_for(.75,[x[0] for x in anchors],fps=240);poses=[]
    for t in times:
        v=sample(anchors,t);targets=[]
        u=t/.18 if t<.18 else (1-(t-.62)/(.75-.62)) if t>.62 else 1
        u=float(np.clip(u,0,1));weight=u*u*(3-2*u)
        for side,ankle,rotation in stance:
            _,a0,r0=start[side]
            target=a0*(1-weight)+ankle*weight
            angles=np.array(p.matrix_euler(r0))*(1-weight)+np.array(p.matrix_euler(rotation))*weight
            rot=p.euler_matrix(angles)
            local=scene.parts[side+'Foot'][0]-scene.joints[side+'Ankle']
            target[2]=-float((local@rot.T)[:,2].min())+.18*math.sin(math.pi*u)**2
            targets.append((side,target,rot))
        project_root_to_reach(scene,v,targets)
        for target in targets:p.solve_leg(scene,v,*target)
        poses.append(v)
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
        # Interpolating crouch into extension can dip a toe below the floor.
        # Translate the whole rigid pose up until its lowest foot clears it.
        lowest=min(scene.foot(pose,side)[0] for side in ('Left','Right'))
        if lowest<0:pose['Root']['pos'][2]-=lowest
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
                    np.linalg.norm(scene.joints[side+'Ankle']-scene.joints[side+'Knee'])-.15)
            delta=hip-ankle;distance=np.linalg.norm(delta);excess=distance-radius
            if excess>0:
                pose['Root']['pos']=(np.array(pose['Root']['pos'])-delta*(excess/distance)).tolist()
                largest=max(largest,excess)
        if largest<1e-7:break

def polish_walk(scene, root_height=-.80, lift_height=.45):
    if (p.OUT/'walk-gait-fit.json').exists():
        from posefit_walk import write_clip
        write_clip(scene,json.loads((p.OUT/'walk-gait-fit.json').read_text()))
        return
    data=source('walk');f=fits('walk');contact=p.ground(scene,f[0]['pose']);passing=f[.135]['pose']
    period=.54;stance=.52;speed=10.;times=times_for(period,(.135,.27,.405),fps=240);poses=[]
    contact_feet={}
    for side,sign in (('Left',-1),('Right',1)):
        rotation=np.eye(3);ankle=scene.joints[side+'Ankle'].copy()
        ankle[1]=.08+sign*speed*period/4
        ankle[2]=-float((scene.parts[side+'Foot'][0]-scene.joints[side+'Ankle'])[:,2].min())
        contact_feet[side]=(0.,ankle,rotation)
    # Body follows fitted contact/passing extremes twice per loop. Arm swings use
    # the fitted extremes then swap their swing direction on the opposite step.
    opposite=copy.deepcopy(contact);otherpass=copy.deepcopy(passing)
    for side in ('Left','Right'):
        for joint in ('Shoulder','Elbow','Wrist'):
            j=side+joint
            opposite[j]=(2*np.array(passing[j])-np.array(contact[j])).tolist() if joint=='Shoulder' else copy.deepcopy(passing[j])
            otherpass[j]=passing[j]
    anchors=[(0,contact),(.135,passing),(.27,opposite),(.405,otherpass),(.54,contact)]
    max_unreachable=0
    for t in times:
        v=sample(anchors,t)
        v['Waist']=p.matrix_euler(p.euler_matrix(v['Root']['rot'])@p.euler_matrix(v['Waist']))
        v['Root']['rot']=[0,0,0]
        v['Root']['pos'][1]=float((contact_feet['Left'][1][1]+contact_feet['Right'][1][1])/2)
        v['Root']['pos'][2]=root_height+.025*(1-math.cos(4*math.pi*t/period))
        targets=[]
        for side,offset in (('Left',0),('Right',.5)):
            phase=(t/period+offset)%1
            _,a0,r0=contact_feet[side];ankle=a0.copy()
            origin=a0[1]-speed*offset*period
            if phase<=stance:
                ankle[1]=origin+speed*phase*period;rotation=r0
            else:
                u=(phase-stance)/(1-stance);travel=speed*period*stance;velocity=speed*period*(1-stance)
                def swing(v):
                    result=a0.copy()
                    edge=.10
                    if v<edge:result[1]=origin+travel+velocity*v
                    elif v>1-edge:result[1]=origin+velocity*(v-1)
                    else:
                        q=(v-edge)/(1-2*edge);a=travel+velocity*edge;b=-velocity*edge;d=velocity*(1-2*edge)
                        result[1]=origin+(2*q**3-3*q*q+1)*a+(-2*q**3+3*q*q)*b+(2*q**3-3*q*q+q)*d
                    return result
                ankle=swing(u)
                rotation=r0
                edge_distance=min(u,1-u)
                if edge_distance<=.10:
                    q=edge_distance/.10;desired_clearance=.12*q**5*(6-5*q)
                else:
                    q=(edge_distance-.10)/.40;desired_clearance=.12+(lift_height-.12)*math.sin(math.pi*q/2)**2
                local=scene.parts[side+'Foot'][0]-scene.joints[side+'Ankle']
                ankle[2]=desired_clearance-float((local@rotation.T)[:,2].min())
            targets.append((side,ankle,rotation))
        project_root_to_reach(scene,v,targets)
        unreachable=max(p.solve_leg(scene,v,*target) for target in targets)
        max_unreachable=max(max_unreachable,unreachable)
        poses.append(v)
    data['walkSpeed']=10
    save('walk',data,poses,times)
    p.write_json(p.OUT/'walk-contact-solve.json',{'speed':speed,'period':period,
        'stance_fraction':stance,'maximum_unreachable_studs':float(max_unreachable),
        'root_height':root_height,'lift_height':lift_height,
        'method':'fixed 10-stud/s rigid soles; two-bone IK with 0.15-stud bend reserve; C1 Hermite swing with ground clearance before reversal. Fitted upper-body extremes retained; contact legs re-solved symmetrically.'})
    report=p.__dict__['Clip'](json.loads((p.F/'anims/walk.json').read_text()))
    from anim import walk_slide
    print('WALK',json.dumps(walk_slide(scene.meshes,scene.rig,report)), 'unreachable',max_unreachable,flush=True)

def polish_toolHold(scene):
    data=source('toolHold');base=fits('toolHold')[0]['pose'];times=times_for(2.4);poses=[]
    for t in times:
        v=copy.deepcopy(base);wave=(1-math.cos(2*math.pi*t/2.4))/2
        v['Waist'][0]+=.5*wave;v['Neck'][0]-=.3*wave
        v['RightShoulder'][1]+=.2*wave;v['LeftElbow'][1]+=.25*wave
        poses.append(v)
    save('toolHold',data,poses,times)

def main():
    scene=p.Scene();idle=polish_idle(scene)
    names=sys.argv[1:] or ['attack','jump','fall','walk','toolHold']
    for name in names:
        if name=='attack':polish_attack(scene,idle)
        elif name=='jump':polish_jump(scene)
        elif name=='fall':polish_fall(scene)
        elif name=='walk':polish_walk(scene)
        elif name=='toolHold':polish_toolHold(scene)
        print('POLISHED',name,flush=True)

if __name__=='__main__':main()

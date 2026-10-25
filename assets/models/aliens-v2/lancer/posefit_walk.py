"""Fit a continuous constant-speed gait, rather than fitting isolated feet."""
import copy
import json
import math
import sys
import numpy as np
import posefit as p
import posefit_polish as polish


class Gait:
    def __init__(self,scene,config):
        self.scene=scene;self.config=config;self.period=.54;self.stance=.52
        self.maximum_unreachable=0
        f=polish.fits('walk');self.contact=p.ground(scene,f[0]['pose']);self.passing=f[.135]['pose']
        self.contact.update(copy.deepcopy(config.get('upper_contact',{})))
        self.passing.update(copy.deepcopy(config.get('upper_passing',{})))
        opposite=copy.deepcopy(self.contact);otherpass=copy.deepcopy(self.passing)
        for side in ('Left','Right'):
            for suffix in ('Shoulder','Elbow','Wrist'):
                j=side+suffix
                opposite[j]=(2*np.array(self.passing[j])-np.array(self.contact[j])).tolist() if suffix=='Shoulder' else copy.deepcopy(self.passing[j])
                otherpass[j]=self.passing[j]
        self.anchors=[(0,self.contact),(.135,self.passing),(.27,opposite),(.405,otherpass),(.54,self.contact)]

    def pose(self,t):
        c=self.config;s=self.scene;period=self.period;stance=self.stance;speed=10
        v=polish.sample(self.anchors,t);wave=(1-math.cos(4*math.pi*t/period))/2
        wave=1-(1-wave)**c.get('body_shape',1)
        v['Waist']=p.matrix_euler(p.euler_matrix(v['Root']['rot'])@p.euler_matrix(v['Waist']))
        v['Root']['rot']=[0,0,0]
        v['Root']['pos']=[c.get('root_x',0),c['root_y_contact']*(1-wave)+c['root_y_pass']*wave,c['height_contact']*(1-wave)+c['height_pass']*wave]
        targets=[]
        for side,offset,sign in (('Left',0,1),('Right',.5,-1)):
            phase=(t/period+offset)%1
            rotation=p.euler_matrix(c[side+'Angles'])
            ankle=s.joints[side+'Ankle'].copy();ankle[0]=c['foot_center_x']+sign*c['foot_width']
            origin=.08-speed*period/4
            clearance=0
            if phase<=stance:ankle[1]=origin+speed*phase*period
            else:
                u=(phase-stance)/(1-stance);travel=speed*period*stance;velocity=speed*period*(1-stance);edge=.1
                if u<edge:ankle[1]=origin+travel+velocity*u
                elif u>1-edge:ankle[1]=origin+velocity*(u-1)
                else:
                    q=(u-edge)/(1-2*edge);a=travel+velocity*edge;b=-velocity*edge;d=velocity*(1-2*edge)
                    ankle[1]=origin+(2*q**3-3*q*q+1)*a+(-2*q**3+3*q*q)*b+(2*q**3-3*q*q+q)*d
                edge_distance=min(u,1-u)
                if edge_distance<=.1:
                    q=edge_distance/.1;clearance=.12*q**5*(6-5*q)
                else:
                    q=(edge_distance-.1)/.4;clearance=.12+(c['lift']-.12)*math.sin(math.pi*q/2)**2
            local=s.parts[side+'Foot'][0]-s.joints[side+'Ankle']
            ankle[2]=clearance-float((local@rotation.T)[:,2].min())
            targets.append((side,ankle,rotation))
        polish.project_root_to_reach(s,v,targets)
        for target in targets:self.maximum_unreachable=max(self.maximum_unreachable,p.solve_leg(s,v,*target))
        return v


def default_config():
    return {'height_contact':-.8,'height_pass':-.75,'root_y_contact':.08,'root_y_pass':.08,
            'root_x':0,'foot_width':.79875,'foot_center_x':0,'LeftAngles':[0,0,0],'RightAngles':[0,0,0],'lift':.45}


def knee_peak(scene,config):
    gait=Gait(scene,config);poses=[gait.pose(t) for t in np.arange(0,.54+1e-6,1/120)]
    return float(max(np.degrees(np.arccos(np.clip((np.trace(p.euler_matrix(a[side+'Knee']).T@p.euler_matrix(b[side+'Knee']))-1)/2,-1,1)))
                     for a,b in zip(poses,poses[1:]) for side in ('Left','Right')))


def write_clip(scene,config):
    data=polish.source('walk');gait=Gait(scene,config)
    times=polish.times_for(.54,(.135,.27,.405),fps=240)
    polish.save('walk',data,[gait.pose(t) for t in times],times)
    # Fitted placement belongs to the same coupled gait objective.
    path=p.F/'anims/walk.json';data=json.loads(path.read_text())
    if 'origins' in config:
        for ref,origin in zip(data['refs'],config['origins']):ref['origin_px']=origin
    p.write_json(path,data)
    write_record(scene,config)


def write_record(scene,config):
    gait=Gait(scene,config)
    for t in polish.times_for(.54,(.135,.27,.405),fps=240):gait.pose(t)
    p.write_json(p.OUT/'walk-contact-solve.json',{'speed':10,'period':.54,'stance_fraction':.52,
        'maximum_unreachable_studs':gait.maximum_unreachable,'knee_peak_120hz_degrees':knee_peak(scene,config),
        'parameters':{k:v for k,v in config.items() if k not in ('origins','upper_contact','upper_passing','knee_peak')},
        'method':'Coupled gait fit with fixed 10-stud/s rigid soles; two-bone IK with 0.15-stud bend reserve; C1 Hermite swing, eased pelvis timing and explicit full-cycle knee gate. Upper-body extremes refitted against this fixed gait.'})


def fit():
    scene=p.Scene();path=p.OUT/'walk-gait-fit.json'
    c=json.loads(path.read_text()) if path.exists() else default_config()
    motion_cache={}
    data=json.loads((p.F/'anims/walk.json').read_text());refs=[p.load_reference(r) for r in data['refs']]
    origins=np.array(c.get('origins',[r.origin_px for r in refs]),float)
    ranges={'height_contact':(-1.1,-.1,.025),'height_pass':(-1.1,-.1,.025),
            'root_y_contact':(-1,1,.04),'root_y_pass':(-1,1,.04),'root_x':(-.3,.3,.025),
            'foot_width':(.3,1,.025),'foot_center_x':(-.3,.3,.025),'lift':(.25,.75,.025)}
    params=[(k,None) for k in ranges]+[(side+'Angles',a) for side in ('Left','Right') for a in range(3)]+[(f'camera{i}',a) for i in range(3) for a in range(2)]
    for factor,steps in ((8,(4,2,1)),(4,(1,.5))):
        small=[p.downsample(r,factor) for r in refs]
        def objective():
            gait=Gait(scene,c);poses={t:gait.pose(t) for t in (0,.135)};scores=[]
            for i,(ref,spec) in enumerate(zip(small,data['refs'])):
                ref.origin_px=origins[i]/factor;scores.append(p.iou(scene.render(poses[spec['time']],ref),ref.mask))
            # Balanced contact views with a smaller weight for the passing view.
            value=.35*np.mean(scores)+.25*min(scores[:2])+.4*np.mean(scores[:2])
            prior=.0005*sum((x/15)**2 for k in ('LeftAngles','RightAngles') for x in c[k])
            prior+=.002*((c['height_contact']-c['height_pass'])/.4)**2
            prior+=.001*((c['root_y_contact']-c['root_y_pass'])/.4)**2
            motion_key=json.dumps({k:v for k,v in c.items() if k!='origins'},sort_keys=True)
            if motion_key not in motion_cache:motion_cache[motion_key]=knee_peak(scene,c)
            prior+=.015*max(0,motion_cache[motion_key]-11.8)**2
            return value-prior,scores
        best,scores=objective()
        for step in steps:
            for cycle in range(5):
                changes=0
                for key,axis in params:
                    camera=key.startswith('camera')
                    array=origins[int(key[6:])] if camera else c[key] if axis is not None else None
                    old=float(array[axis] if array is not None else c[key]);chosen=old
                    delta=step*4 if camera else step*2 if axis is not None else ranges[key][2]*step
                    for sign in (-1,1):
                        value=old+delta*sign
                        lo,hi=(-25,25) if axis is not None and not camera else ranges[key][:2] if not camera else (-1e9,1e9)
                        if not lo<=value<=hi:continue
                        if array is None:c[key]=value
                        else:array[axis]=value
                        score,ss=objective()
                        if score>best+1e-6:best=score;chosen=value;scores=ss;changes+=1
                    if array is None:c[key]=chosen
                    else:array[axis]=chosen
                print('GAIT',factor,step,cycle,np.round(scores,4).tolist(),changes,flush=True)
                c['origins']=origins.tolist();p.write_json(p.OUT/'walk-gait-candidate.json',c)
                if changes==0:break
    c['knee_peak']=knee_peak(scene,c)
    if c['knee_peak']>=12:raise RuntimeError('Candidate rejected: full-cycle knee motion exceeds 12 degrees per 120 Hz interval')
    p.write_json(path,c)
    write_clip(scene,c)
    print('CONFIG',json.dumps(c),flush=True)


def fit_upper():
    scene=p.Scene();path=p.OUT/'walk-gait-fit.json';c=json.loads(path.read_text())
    data=json.loads((p.F/'anims/walk.json').read_text());allrefs=[p.load_reference(r) for r in data['refs']]
    origins=np.array(c['origins'],float)
    for t,key,indices in ((0,'upper_contact',[0,1]),(.135,'upper_passing',[2])):
        original=polish.fits('walk')[t]['pose']
        c.setdefault(key,{j:copy.deepcopy(original[j]) for j in p.UPPER})
        initial=copy.deepcopy(c[key]);params=[(j,a) for j in p.UPPER for a in range(3)]+[(f'camera{i}',a) for i in indices for a in range(2)]
        for factor,steps,cycles in ((8,(6,3),3),(4,(2,1),3),(2,(.5,),2)):
            refs=[p.downsample(allrefs[i],factor) for i in indices]
            def objective():
                pose=Gait(scene,c).pose(t);scores=[]
                for i,ref in zip(indices,refs):
                    ref.origin_px=origins[i]/factor;scores.append(p.iou(scene.render(pose,ref),ref.mask))
                prior=.0008*np.mean([((c[key][j][a]-initial[j][a])/25)**2 for j in p.UPPER for a in range(3)])
                return .65*np.mean(scores)+.35*min(scores)-prior,scores
            best,scores=objective()
            for step in steps:
                for cycle in range(cycles):
                    moves=0
                    for joint,axis in params:
                        cam=joint.startswith('camera');array=origins[int(joint[6:])] if cam else c[key][joint]
                        old=float(array[axis]);chosen=old
                        for sign in (-1,1):
                            candidate=old+sign*step*(2 if cam else 1)
                            if not cam and abs(candidate-initial[joint][axis])>25:continue
                            if joint in ('Waist','Neck') and axis!=0 and abs(candidate)>25:continue
                            array[axis]=candidate;score,ss=objective()
                            if score>best+1e-6:best=score;scores=ss;chosen=candidate;moves+=1
                        array[axis]=chosen
                    print('GAIT UPPER',t,factor,step,cycle,np.round(scores,4).tolist(),moves,flush=True)
                    c['origins']=origins.tolist();p.write_json(path,c)
                    if not moves:break
    write_clip(scene,c)


if __name__=='__main__':
    if 'write' in sys.argv:write_clip(p.Scene(),json.loads((p.OUT/'walk-gait-fit.json').read_text()))
    elif 'record' in sys.argv:write_record(p.Scene(),json.loads((p.OUT/'walk-gait-fit.json').read_text()))
    elif 'upper' in sys.argv:fit_upper()
    else:fit()

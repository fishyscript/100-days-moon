"""alien-anim-1 Euler animation, Blender actions, pose previews and Roblox XML.

Input rotations: degrees XYZ in world-aligned joint rest axes, Rz @ Ry @ Rx.
Root pos is a rest-axis displacement in studs. World travel for walk checks is
-Y * walkSpeed * time, independent of Root's animated offset. Roblox conversion
uses M=[[-1,0,0],[0,0,1],[0,1,0]], R'=M R M.T, p'=M p (det M=+1).

XML exports at least 30 fps plus authored/marker times, with adaptive keys near
nonlinear authored keys. Interior interpolation probes must stay within 1
degree/.01 studs of the source (invisible at gameplay scale; the earlier .05
degree bound produced ~1,000 keyframes and 14 MB files for a 1.65 s clip). Authored easing tokens are preserved; generated
keys are Linear (or Constant for held steps). This is a sampled approximation,
not native Roblox playback proof. Easing tokens are Pose enums, not Tween enums.
"""
import argparse
import bisect
import copy
import json
import math
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path:sys.path.insert(0,str(HERE))
import numpy as np
from geometry import euler_matrix,write_json,transform_points
from rig import JOINTS,PARTS,pose_matrices,validate_rig
from compare import Camera,rasterize,comparison,contact_sheet,posed_vertices
from refs import Reference

# Primary references (checked 2026-10-24):
# https://create.roblox.com/docs/reference/engine/enums/PoseEasingStyle
# https://create.roblox.com/docs/reference/engine/enums/PoseEasingDirection
# https://create.roblox.com/docs/reference/engine/enums/AnimationPriority
EASING={'Linear':0,'Constant':1,'Elastic':2,'Cubic':3,'Bounce':4,'CubicV2':5}
DIRECTION={'In':0,'Out':1,'InOut':2}
PRIORITY={'Idle':0,'Movement':1,'Action':2,'Action2':3,'Action3':4,'Action4':5,'Core':1000}
M=np.array([[-1,0,0],[0,0,1],[0,1,0]],float)
# Export interpolation tolerance against the authored curve (see module docstring).
EXPORT_MAX_ANGLE_DEGREES=1.0
EXPORT_MAX_POSITION_STUDS=.01


def easing_value(t,style,direction):
    """Analytic preview easing. Legacy Cubic and CubicV2 both use cubic curves here."""
    t=float(np.clip(t,0,1))
    if style=='Linear':return t
    if style=='Constant':return 1. if t>=1 else 0.
    def bounce_out(x):
        n,d=7.5625,2.75
        if x<1/d:return n*x*x
        if x<2/d:x-=1.5/d;return n*x*x+.75
        if x<2.5/d:x-=2.25/d;return n*x*x+.9375
        x-=2.625/d;return n*x*x+.984375
    def ease_in(x):
        if style in ('Cubic','CubicV2'):return x*x*x
        if style=='Bounce':return 1-bounce_out(1-x)
        if style=='Elastic':
            if x==0 or x==1:return x
            return -2**(10*x-10)*math.sin((x*10-10.75)*2*math.pi/3)
        raise ValueError('unsupported easing')
    if direction=='In':return ease_in(t)
    if direction=='Out':return 1-ease_in(1-t)
    return ease_in(2*t)/2 if t<.5 else 1-ease_in(2*(1-t))/2


class Clip:
    """Validated clip with held omitted channels; easing belongs to the outgoing key."""
    def __init__(self,data):
        self.data=copy.deepcopy(data)
        if data.get('schema')!='alien-anim-1':raise ValueError('invalid animation schema')
        if data.get('priority') not in PRIORITY or not isinstance(data.get('loop'),bool):raise ValueError('invalid animation priority/loop')
        if data.get('clip') not in ('idle','walk','attack','jump','fall','toolHold'):raise ValueError('invalid clip name')
        keys=data.get('keyframes',[])
        if not keys:raise ValueError('animation needs keyframes')
        self.times=[float(k['time']) for k in keys]
        if not np.isfinite(self.times).all() or self.times[0]!=0 or any(b<=a for a,b in zip(self.times,self.times[1:])):raise ValueError('key times must start at zero and increase')
        self.duration=self.times[-1]
        if self.duration<=0:raise ValueError('animation duration must be positive')
        self.states=[];self.active=set();self.keys=[]
        state={name:np.zeros(6) for name in JOINTS}
        for key in keys:
            style=key.get('easing','Linear');direction=key.get('direction','InOut')
            if style not in EASING or direction not in DIRECTION:raise ValueError('invalid Pose easing enum')
            for name,value in key.get('joints',{}).items():
                if name not in JOINTS:raise ValueError(f'unknown joint {name}')
                if isinstance(value,dict):
                    if name!='Root':raise ValueError('only Root supports rot/pos objects')
                    rot=value.get('rot',state[name][:3]);pos=value.get('pos',state[name][3:])
                else:rot=value;pos=[0,0,0]
                if np.shape(rot)!=(3,) or np.shape(pos)!=(3,) or not np.isfinite([*rot,*pos]).all():raise ValueError('expected finite joint XYZ values')
                state[name]=np.array([*rot,*pos],float);self.active.add(name)
            self.states.append({name:value.copy() for name,value in state.items()})
            self.keys.append({'time':float(key['time']),'easing':style,'direction':direction})
        self.markers=data.get('markers',[])
        for marker in self.markers:
            if not isinstance(marker.get('name'),str) or not marker['name'] or not np.isfinite(marker['time']) or not 0<=marker['time']<=self.duration:raise ValueError('invalid marker name/time')
        if 'walkSpeed' in data and (not np.isfinite(data['walkSpeed']) or data['walkSpeed']<=0):raise ValueError('walkSpeed must be positive')
        for ref in data.get('refs',[]):
            if not 0<=ref['time']<=self.duration:raise ValueError('pose reference outside clip')

    def key_at(self,time):
        return self.keys[max(0,bisect.bisect_right(self.times,float(time)+1e-10)-1)]

    def pose(self,time):
        time=float(np.clip(time,0,self.duration));left=max(0,bisect.bisect_right(self.times,time)-1)
        right=min(left+1,len(self.times)-1)
        if left==right:alpha=0
        else:
            key=self.keys[left];alpha=easing_value((time-self.times[left])/(self.times[right]-self.times[left]),key['easing'],key['direction'])
        result={}
        for name in JOINTS:
            v=self.states[left][name]*(1-alpha)+self.states[right][name]*alpha
            result[name]={'rot':v[:3].tolist(),'pos':v[3:].tolist()} if name=='Root' else v[:3].tolist()
        return result

    def sample_times(self,fps=30):
        return sorted(set([*np.arange(0,self.duration,1/fps).tolist(),self.duration]))

    def export_key(self,time):
        for key in self.keys:
            if abs(key['time']-time)<1e-10:return key
        style='Constant' if self.key_at(time)['easing']=='Constant' else 'Linear'
        return {'time':time,'easing':style,'direction':'InOut'}

    def export_timeline(self):
        """Preserve original tokens without restarting an entire nonlinear segment.

Extra keys bound the approximation using actual rotation interpolation probes.
The source remains the authoritative editable Euler curve.
"""
        if hasattr(self,'_export_cache'):return self._export_cache
        # Never round source/marker times: rounding a Constant step down samples
        # its previous value. Prefer exact anchors over nearby generated samples.
        times=sorted(set([*self.times,*[float(m['time']) for m in self.markers]]))
        times=sorted(times+[t for t in self.sample_times() if not any(abs(t-a)<1e-10 for a in times)])
        max_angle,max_position=EXPORT_MAX_ANGLE_DEGREES,EXPORT_MAX_POSITION_STUDS
        cache={}
        def state(t):
            if t not in cache:cache[t]=pose_transforms(self.pose(t),self.active)
            return cache[t]
        for _ in range(18):
            inserts=[];errors=[]
            for a,b in zip(times,times[1:]):
                error=interval_error(a,b,state(a),state(b),self.export_key(a),state)
                errors.append(error)
                if error[0]>max_angle or error[1]>max_position:inserts.append((a+b)/2)
            if not inserts:
                result={'times':times,'validation':{'pass':True,'sample_fps_minimum':30,
                    'angular_tolerance_degrees':max_angle,'position_tolerance_studs':max_position,
                    'max_probed_angular_error_degrees':max((e[0] for e in errors),default=0),
                    'max_probed_position_error_studs':max((e[1] for e in errors),default=0),
                    'probes_per_interval':3,'exported_keyframes':len(times)}}
                self._export_cache=result;return result
            times=sorted(set(times+inserts))
            if len(times)>20000:break
        raise ValueError('animation interpolation could not meet export sampling tolerances')


def roblox_transform(rot,pos=(0,0,0)):
    return M@euler_matrix(rot)@M.T,M@np.asarray(pos,float)


def pose_transforms(pose,joints):
    result={}
    for name in joints:
        value=pose[name]
        result[name]=(euler_matrix(value['rot'] if isinstance(value,dict) else value),
                      np.array(value['pos'] if isinstance(value,dict) else [0,0,0],float))
    return result


def rotation_lerp(a,b,t):
    """Shortest rotation interpolation, via axis-angle, including a stable pi case."""
    delta=a.T@b;angle=math.acos(float(np.clip((np.trace(delta)-1)/2,-1,1)))
    if angle<1e-9:return a.copy()
    if abs(math.pi-angle)<1e-5:
        _,vectors=np.linalg.eigh((delta+np.eye(3))/2);axis=vectors[:,-1]
    else:axis=np.array([delta[2,1]-delta[1,2],delta[0,2]-delta[2,0],delta[1,0]-delta[0,1]])/(2*math.sin(angle))
    x,y,z=axis;K=np.array([[0,-z,y],[z,0,-x],[-y,x,0]])
    step=np.eye(3)+math.sin(angle*t)*K+(1-math.cos(angle*t))*(K@K)
    return a@step


def interval_error(start,end,left,right,key,source):
    angle_error=position_error=0.
    for fraction in (.25,.5,.75):
        alpha=easing_value(fraction,key['easing'],key['direction'])
        expected=source(start+fraction*(end-start))
        for name,(ra,pa) in left.items():
            rb,pb=right[name];want_r,want_p=expected[name]
            actual=rotation_lerp(ra,rb,alpha)
            error=math.degrees(math.acos(float(np.clip((np.trace(actual.T@want_r)-1)/2,-1,1))))
            angle_error=max(angle_error,error)
            position_error=max(position_error,float(np.linalg.norm(pa*(1-alpha)+pb*alpha-want_p)))
    return angle_error,position_error


def _item(parent,kind,name):
    item=ET.SubElement(parent,'Item',{'class':kind})
    props=ET.SubElement(item,'Properties');ET.SubElement(props,'string',{'name':'Name'}).text=name
    return item,props


def _prop(props,kind,name,value):
    ET.SubElement(props,kind,{'name':name}).text=str(value)


def export_xml(clip,path):
    root=ET.Element('roblox',{'version':'4'})
    seq,props=_item(root,'KeyframeSequence',clip.data['clip'])
    _prop(props,'bool','Loop',str(clip.data['loop']).lower());_prop(props,'token','Priority',PRIORITY[clip.data['priority']])
    times=clip.export_timeline()['times']
    for time in times:
        frame,fp=_item(seq,'Keyframe',f'Keyframe_{time:.6f}');_prop(fp,'float','Time',format(time,'.17g'))
        key=clip.export_key(time);pose=clip.pose(time)
        def add_pose(parent,part,joint=None):
            item,props=_item(parent,'Pose',part)
            value=pose[joint] if joint else [0,0,0]
            rot=value['rot'] if isinstance(value,dict) else value
            pos=value['pos'] if isinstance(value,dict) else [0,0,0]
            R,p=roblox_transform(rot,pos)
            cf=ET.SubElement(props,'CoordinateFrame',{'name':'CFrame'})
            for tag,value in zip(('X','Y','Z'),p):ET.SubElement(cf,tag).text=format(float(value),'.12g')
            for i in range(3):
                for j in range(3):ET.SubElement(cf,f'R{i}{j}').text=format(float(R[i,j]),'.12g')
            _prop(props,'float','Weight',1 if joint in clip.active else 0)
            _prop(props,'token','EasingStyle',EASING[key['easing']]);_prop(props,'token','EasingDirection',DIRECTION[key['direction']])
            for name,(p0,p1) in JOINTS.items():
                if p0==part:add_pose(item,p1,name)
        add_pose(frame,'HumanoidRootPart')
        for marker in clip.markers:
            if abs(marker['time']-time)<1e-10:
                _,mp=_item(frame,'KeyframeMarker',marker['name']);_prop(mp,'string','Value',marker.get('value',''))
    Path(path).write_text(ET.tostring(root,encoding='unicode',xml_declaration=True)+'\n',encoding='utf8')
    return validate_xml(path,clip)


def validate_xml(path,clip):
    """Reparse exported XML: exact pose edges/weights/enums, matrices and marker times."""
    root=ET.parse(path).getroot();seqs=root.findall("Item[@class='KeyframeSequence']")
    if root.tag!='roblox' or root.get('version')!='4' or len(seqs)!=1:raise ValueError('invalid XML root')
    seq=seqs[0]
    def value(item,name):
        prop=item.find(f"Properties/*[@name='{name}']")
        if prop is None:raise ValueError(f'missing property {name}')
        return prop.text
    if value(seq,'Loop')!=str(clip.data['loop']).lower() or int(value(seq,'Priority'))!=PRIORITY[clip.data['priority']]:raise ValueError('sequence flags mismatch')
    expected_edges=set(JOINTS.values());markers=[];times=[];counts=[];max_error=0
    part_joint={p1:name for name,(_,p1) in JOINTS.items()}
    for frame in seq.findall("Item[@class='Keyframe']"):
        time=float(value(frame,'Time'));times.append(time);roots=frame.findall("Item[@class='Pose']")
        if len(roots)!=1 or value(roots[0],'Name')!='HumanoidRootPart':raise ValueError('missing root pose')
        pose=clip.pose(time);key=clip.export_key(time);edges=set();seen=set()
        def check(item,parent=None):
            nonlocal max_error
            name=value(item,'Name')
            if name in seen:raise ValueError('duplicate Pose')
            seen.add(name)
            if parent is not None:edges.add((parent,name))
            cf=item.find("Properties/CoordinateFrame[@name='CFrame']")
            if cf is None:raise ValueError('missing CFrame')
            R=np.array([[float(cf.findtext(f'R{i}{j}')) for j in range(3)] for i in range(3)])
            p=np.array([float(cf.findtext(k)) for k in ('X','Y','Z')])
            if not np.isfinite(R).all() or not np.isfinite(p).all() or np.max(abs(R.T@R-np.eye(3)))>1e-6 or abs(np.linalg.det(R)-1)>1e-6:raise ValueError('non-orthonormal CFrame')
            j=part_joint.get(name);v=pose[j] if j else [0,0,0]
            wanted_R,wanted_p=roblox_transform(v['rot'] if isinstance(v,dict) else v,v['pos'] if isinstance(v,dict) else [0,0,0])
            error=max(float(np.max(abs(R-wanted_R))),float(np.max(abs(p-wanted_p))));max_error=max(max_error,error)
            if error>1e-6:raise ValueError('pose transform mismatch')
            if float(value(item,'Weight'))!=(1 if j in clip.active else 0):raise ValueError('pose weight mismatch')
            if int(value(item,'EasingStyle'))!=EASING[key['easing']] or int(value(item,'EasingDirection'))!=DIRECTION[key['direction']]:raise ValueError('pose easing mismatch')
            for child in item.findall("Item[@class='Pose']"):check(child,name)
        check(roots[0]);counts.append(len(seen))
        if edges!=expected_edges or seen!={'HumanoidRootPart',*PARTS}:raise ValueError('incorrect pose tree')
        for marker in frame.findall("Item[@class='KeyframeMarker']"):
            markers.append({'name':value(marker,'Name'),'time':time})
    expected_times=clip.export_timeline()['times']
    if len(times)!=len(expected_times) or not np.allclose(times,expected_times,atol=1e-9,rtol=0):raise ValueError('keyframe time mismatch')
    wanted=sorted([{'name':m['name'],'time':float(m['time'])} for m in clip.markers],key=lambda m:(m['time'],m['name']))
    if sorted(markers,key=lambda m:(m['time'],m['name']))!=wanted:raise ValueError('marker times mismatch')
    return {'pass':True,'keyframes':len(times),'poses_per_keyframe':min(counts),'markers':markers,'max_cframe_error':max_error,
            'loop':clip.data['loop'],'priority':clip.data['priority'],
            'interpolation_validation':clip.export_timeline()['validation']}


def walk_slide(meshes,rig,clip,fps=30):
    """Measure the same rest-vertex contact point across adjacent stance samples.

Do not difference independently selected vertex indices (rolling contacts can
jump). For each interval choose the start's lowest vertices and track those
material points to its end. Both endpoints must be near z=0; no contact fails.
"""
    if 'walkSpeed' not in clip.data:return {'skipped':True,'reason':'clip has no walkSpeed'}
    times=clip.sample_times(fps);threshold=float(clip.data.get('stanceHeight',.06));speed=clip.data['walkSpeed']
    speeds=[];feet_report={};penetration=0
    for foot in ('LeftFoot','RightFoot'):
        owned=[m for m in meshes if m.part==foot]
        if not owned:raise ValueError('walk check requires both feet')
        vertices=np.concatenate([m.vertices for m in owned]);samples=[]
        for time in times:
            matrix=pose_matrices(rig['joints'],clip.pose(time))[foot]
            v=transform_points(vertices,matrix);v[:,1]-=speed*time;samples.append(v)
        foot_speeds=[];contact_frames=0
        for i,(a,b) in enumerate(zip(samples,samples[1:])):
            za,zb=float(a[:,2].min()),float(b[:,2].min())
            penetration=min(penetration,za,zb)
            if abs(za)<=threshold and abs(zb)<=threshold:
                contact_frames+=1;indices=np.flatnonzero(a[:,2]<=za+.005)
                delta=(b[indices,:2].mean(axis=0)-a[indices,:2].mean(axis=0))/(times[i+1]-times[i])
                foot_speeds.append(float(np.linalg.norm(delta)))
        speeds+=foot_speeds
        feet_report[foot]={'stance_samples':contact_frames,'average_studs_per_second':float(np.mean(foot_speeds)) if foot_speeds else None}
    average=float(np.mean(speeds)) if speeds else None
    return {'pass':bool(speeds) and all(v['stance_samples']>0 for v in feet_report.values()) and average<.3,
            'average_studs_per_second':average,'max_studs_per_second':max(speeds) if speeds else None,
            'stance_samples':len(speeds),'sample_fps':fps,'target_studs_per_second':.3,'walk_speed':speed,
            'stance_height_tolerance':threshold,'minimum_foot_z':penetration,'feet':feet_report}


def bake_action(clip,rig,meshes):
    """One Blender 4.4 layered Action, 15 object slots, Euler/location samples at 30 fps."""
    import bpy
    scene=bpy.context.scene;scene.render.fps=30;scene.frame_start=1;scene.frame_end=math.ceil(clip.duration*30)+1
    action=bpy.data.actions.new(clip.data['clip']);action.use_fake_user=True
    empties={part:bpy.data.objects[part] for part in PARTS}
    for part,obj in empties.items():
        obj.animation_data_clear();obj.animation_data_create();obj.animation_data.action=action
        slot=action.slots.new(id_type='OBJECT',name=part);obj.animation_data.action_slot=slot
        obj.rotation_mode='XYZ'
    times=clip.sample_times()
    for time in times:
        pose=clip.pose(time);frame=1+time*30
        for joint,(_,part) in JOINTS.items():
            obj=empties[part];value=pose[joint];rot=value['rot'] if isinstance(value,dict) else value
            pos=value['pos'] if isinstance(value,dict) else [0,0,0]
            obj.rotation_euler=np.radians(rot);obj.location=np.array(obj['rest_location'])+pos
            obj.keyframe_insert(data_path='rotation_euler',frame=frame,group=joint)
            obj.keyframe_insert(data_path='location',frame=frame,group=joint)
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                for curve in bag.fcurves:
                    for point in curve.keyframe_points:point.interpolation='LINEAR'
    # Verify Blender's evaluated world vertices against the numpy pose path.
    max_error=0
    for time in times:
        frame=1+time*30;scene.frame_set(int(frame),subframe=frame-int(frame));bpy.context.view_layer.update()
        pose=clip.pose(time)
        for mesh in meshes:
            obj=bpy.data.objects[mesh.name]
            actual=np.array([obj.matrix_world@v.co for v in obj.data.vertices])
            expected=posed_vertices(mesh,pose,rig)
            max_error=max(max_error,float(np.max(abs(actual-expected))))
    scene.frame_set(1)
    return {'pass':max_error<1e-4,'action':action.name,'slots':len(action.slots),'sample_fps':30,
            'sampled_frames':len(times),'max_world_vertex_error_studs':max_error}


def preview_clip(meshes,rig,clip,palette,folder,clip_path):
    folder=Path(folder);results=[]
    all_v=np.concatenate([posed_vertices(m,clip.pose(t),rig) for t in np.linspace(0,clip.duration,9) for m in meshes])
    lo,hi=all_v.min(axis=0),all_v.max(axis=0);target=(lo+hi)/2;scale=max(hi-lo)*1.15/320
    for view in ('front','left'):
        camera=Camera.from_spec({'view':view,'width':320,'height':320,'studs_per_pixel':scale,'target':target.tolist()})
        images=[rasterize(meshes,camera,palette,clip.pose(t),rig)[1] for t in np.linspace(0,clip.duration,8)]
        contact_sheet(images,folder/f"{clip.data['clip']}-strip-{view}.png",columns=8)
    for i,spec in enumerate(clip.data.get('refs',[])):
        path=Path(clip_path).parent/spec['image'];view=spec['view']
        calibration={k:v for k,v in spec.items() if k not in ('image','time','view')}
        # Posed bbox scaling would erase crouching or movement; use explicit camera
        # calibration or the matching rest camera recorded with the body.
        if not ('studs_per_pixel' in calibration and 'origin_px' in calibration):
            config=json.loads((folder.parent/'body.json').read_text())
            rest_spec=config['refs'][view]
            rest=Reference.load(folder.parent/rest_spec['image'],view,height=rig['height'],**{k:v for k,v in rest_spec.items() if k!='image'})
            calibration={'studs_per_pixel':rest.studs_per_pixel,'origin_px':rest.origin_px.tolist(),**calibration}
        ref=Reference.load(path,view,height=rig['height'],**calibration)
        mask,rgb=rasterize(meshes,ref,palette,clip.pose(spec['time']),rig)
        result=comparison(ref,mask,rgb,folder,f"{clip.data['clip']}-pose-{i}-{view}")
        results.append({'time':spec['time'],'image':spec['image'],'view':view,**result})
    return results


def run_animation(folder,clip_name):
    import bpy
    from build_common import meshes_from_scene
    from paint import load_palette
    folder=Path(folder);config=json.loads((folder/'body.json').read_text())
    rig=json.loads((folder/f"rig-{config['body']}.json").read_text());validate_rig(rig)
    clip_path=folder/'anims'/f'{clip_name}.json';clip=Clip(json.loads(clip_path.read_text()))
    if clip.data['body']!=rig['body'] or clip.data['clip']!=clip_name:raise ValueError('clip/body mismatch')
    bpy.ops.wm.open_mainfile(filepath=str(folder/f"{config['importModelName']}.blend"))
    bpy.context.preferences.filepaths.save_version=0
    meshes=meshes_from_scene();palette,_=load_palette(folder/config.get('palette','../../aliens/palette.json'))
    report={'clip':clip_name,'duration':clip.duration}
    report['xml_validation']=export_xml(clip,clip_path.with_suffix('.rbxmx'))
    report['walk_slide']=walk_slide(meshes,rig,clip)
    report['pose_references']=preview_clip(meshes,rig,clip,palette,folder/'anims',clip_path)
    report['blender_action_validation']=bake_action(clip,rig,meshes)
    bpy.ops.wm.save_as_mainfile(filepath=str(folder/'anims'/f'{clip_name}.blend'))
    report['pass']=report['xml_validation']['pass'] and report['blender_action_validation']['pass'] and report['walk_slide'].get('pass',True)
    write_json(folder/'anims'/f'{clip_name}-report.json',report)
    print('ANIMATION REPORT',json.dumps(report),flush=True)
    if not report['pass']:raise ValueError(f'{clip_name} validation failed; see report')
    return report


if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('folder');parser.add_argument('clip')
    opts=parser.parse_args(sys.argv[sys.argv.index('--')+1:]);folder=Path(opts.folder)
    names=sorted(p.stem for p in (folder/'anims').glob('*.json') if not p.stem.endswith('-report')) if opts.clip=='all' else [opts.clip]
    if not names:raise ValueError('no animation clips found')
    failures=[]
    for name in names:
        try:run_animation(folder,name)
        except Exception as exc:
            import traceback
            traceback.print_exc();failures.append(f'{name}: {exc}')
    if failures:raise RuntimeError('; '.join(failures))

"""Apply brute-only fitted anchors, overlapping motion and rigid foot constraints.

Uses immutable anims/posefit/baseline inputs. Run with Blender's bundled Python.
No model, rig, kit, reference image, or neighbouring job is changed.
"""
import argparse
import copy
import json
import math
from pathlib import Path
import numpy as np
import posefit as pf
from anim import Clip, walk_slide, validate_xml, rotation_lerp
from geometry import write_json, transform_points, euler_matrix
from rig import pose_matrices

F,OUT=pf.F,pf.OUT
UPPER=('Waist','Neck','LeftShoulder','LeftElbow','LeftWrist','RightShoulder','RightElbow','RightWrist')

def near(values,previous):
    x,y,z=values
    choices=[values,[x+180,180-y,z+180]]
    choices=[[v+360*round((p-v)/360) for v,p in zip(c,previous)] for c in choices]
    return min(choices,key=lambda c:sum((v-p)**2 for v,p in zip(c,previous)))

def vector(p):
    return np.concatenate([np.array(p[j]['rot'] if j=='Root' else p[j]) for j in pf.JOINTS]+[np.array(p['Root']['pos'])])

def pose(v):
    p={j:v[i*3:i*3+3].tolist() for i,j in enumerate(pf.JOINTS)}
    p['Root']={'rot':p['Root'],'pos':v[-3:].tolist()};return p

def correction(new,old):
    p=copy.deepcopy(new)
    for j in pf.JOINTS:
        if j=='Root':p[j]['rot']=near(p[j]['rot'],old[j]['rot'])
        else:p[j]=near(p[j],old[j])
    return vector(p)-vector(old)

def smooth(u):return u*u*(3-2*u)

def blend_pose(a,b,w,upper_w=None):
    p={}
    for j in pf.JOINTS:
        amount=upper_w if j in UPPER and upper_w is not None else w
        ar=a[j]['rot'] if j=='Root' else a[j];br=b[j]['rot'] if j=='Root' else b[j]
        r=pf.matrix_euler(rotation_lerp(euler_matrix(ar),euler_matrix(br),amount))
        p[j]=r
    p['Root']={'rot':p['Root'],'pos':((1-w)*np.array(a['Root']['pos'])+w*np.array(b['Root']['pos'])).tolist()}
    return p

def apply():
    scene=pf.Scene();diagnostics={}
    fitted={name:{} for name in pf.NAMES}
    for name in pf.NAMES:
        for path in OUT.glob('fit-'+name+'-*.json'):
            result=json.loads(path.read_text());fitted[name][result['time']]=result
    idle=fitted['idle'][0]['pose']
    for name in pf.NAMES:
        data=json.loads((OUT/'baseline'/f'{name}.json').read_text());base=Clip(data)
        fits=fitted[name]
        if {r['time'] for r in data['refs']}-set(fits):raise ValueError('missing fitted anchor: '+name)
        corrections={t:correction(r['pose'],base.pose(t)) for t,r in fits.items()}
        if name=='attack':
            corrections[0]=correction(idle,base.pose(0));corrections[1.65]=correction(idle,base.pose(1.65))
            corrections[.32]=corrections[.64].copy();corrections[1.22]=corrections[.94].copy()
        if name=='jump':
            corrections[.18]=corrections[0].copy()
            corrections[.32]=corrections[0]*.5+corrections[.6]*.5
        anchors={t:pose(vector(base.pose(t))+delta) for t,delta in corrections.items()}
        if name in ('attack','jump'):
            # Correct fitted anchors directly, avoiding inherited Euler spins in
            # the old constraint bake between its 500Hz samples.
            for t in anchors:anchors[t]=pf.anatomical_pose(scene,anchors[t],name,t)
        bake_fps=1920 if name=='walk' else 120
        times=sorted(set([round(float(t),8) for t in np.linspace(0,base.duration,round(base.duration*bake_fps)+1)]+list(corrections)))
        keys=[];previous=None;max_reach=0;mins=[]
        for t in times:
            if name=='walk':
                # Repeat stance/body corrections every half cycle while retaining arm swing.
                weight=(1-math.cos(4*math.pi*t/.6))/2
                delta=corrections[0]*(1-weight)+corrections[.15]*weight
            elif len(corrections)==1:delta=next(iter(corrections.values())).copy()
            else:
                correction_times=sorted(corrections);i=min(max(0,np.searchsorted(correction_times,t,side='right')-1),len(correction_times)-2)
                a,b=correction_times[i:i+2];u=(t-a)/(b-a);w=smooth(u)
                delta=corrections[a]*(1-w)+corrections[b]*w
                # Small bounded lag vanishes at exact reference keys; two frames behind hips.
                lag=min(.065/(b-a),.20);upper_w=smooth(np.clip(u-lag*math.sin(math.pi*u),0,1))
                for j in UPPER:
                    k=list(pf.JOINTS).index(j)*3
                    delta[k:k+3]=corrections[a][k:k+3]*(1-upper_w)+corrections[b][k:k+3]*upper_w
            if name in ('attack','jump'):
                ordered=sorted(anchors);i=min(max(0,np.searchsorted(ordered,t,side='right')-1),len(ordered)-2)
                a,b=ordered[i:i+2];u=(t-a)/(b-a);w=smooth(u)
                lag=min(.04/(b-a),.15);upper_w=smooth(np.clip(u-lag*math.sin(math.pi*u),0,1))
                p=blend_pose(anchors[a],anchors[b],w,upper_w)
            else:p=pose(vector(base.pose(t))+delta)
            if name=='walk':
                # One weapon/arm swing per full gait cycle. A half-cycle body
                # correction must not make the club reverse twice per stride.
                if t<.15:arm_weight=smooth(t/.15)
                elif t<=.3:arm_weight=1
                elif t<.45:arm_weight=1-smooth((t-.3)/.15)
                else:arm_weight=0
                arm_pose=blend_pose(fits[0]['pose'],fits[.15]['pose'],arm_weight)
                for j in UPPER:
                    if j not in ('Waist','Neck'):p[j]=arm_pose[j]
            p=pf.anatomical_pose(scene,p,name,0 if name=='jump' and t<=.18 else t)
            if name=='jump':
                if .18<t<.32:
                    # Release both contact constraints continuously into take-off.
                    p=blend_pose(pf.ground(scene,p),p,smooth((t-.18)/.14))
                lowest=min(scene.foot(p,s)[0] for s in ('Left','Right'))
                if lowest<0:p['Root']['pos'][2]-=lowest
            # Existing authored breathing/balance remains; a tiny head overlap adds settle.
            if name=='attack':
                for a,b in ((.64,.8),(.94,1.22),(1.22,1.65)):
                    if a<t<b:
                        p['Neck'][0]+=1.8*math.sin(2*math.pi*(t-a)/(b-a))*math.sin(math.pi*(t-a)/(b-a))
            if previous is not None:
                for j in pf.JOINTS:
                    if j=='Root':p[j]['rot']=near(p[j]['rot'],previous[j]['rot'])
                    else:p[j]=near(p[j],previous[j])
            keys.append({'time':t,'easing':'Linear','direction':'InOut','joints':p});previous=p
            mins.append(min(scene.foot(p,s)[0] for s in ('Left','Right')))
        if data['loop']:keys[-1]['joints']=copy.deepcopy(keys[0]['joints'])
        data['keyframes']=keys
        for spec in data['refs']:
            result=fits[spec['time']]
            originals=[r for r in base.data['refs'] if r['time']==spec['time']]
            i=originals.index(spec)
            spec['origin_px']=result['origins'][i];spec['studs_per_pixel']=.0076;spec['threshold']=65
        path=F/'anims'/f'{name}.json';write_json(path,data)
        clip=Clip(data)
        diagnostics[name]={'keys':len(keys),'duration':clip.duration,'min_foot_z':min(mins),'source_sha256':pf.sha(path)}
        if name=='walk':
            diagnostics[name]['slide']=walk_slide(scene.meshes,scene.rig,clip,120)
            diagnostics[name]['slide_off_keys_7680fps']=walk_slide(scene.meshes,scene.rig,clip,7680)
        print('APPLIED',name,json.dumps(diagnostics[name]),flush=True)
    write_json(OUT/'polish.json',diagnostics)

def audit():
    scene=pf.Scene();results=[];clips={}
    for name in pf.NAMES:
        data=json.loads((F/'anims'/f'{name}.json').read_text());clip=Clip(data)
        baseline=Clip(json.loads((OUT/'baseline'/f'{name}.json').read_text()))
        report=json.loads((F/'anims'/f'{name}-report.json').read_text())
        loop_error=float(np.max(abs(vector(clip.pose(0))-vector(clip.pose(clip.duration))))) if data['loop'] else None
        clips[name]={'duration':clip.duration,'markers':report['xml_validation']['markers'],'loop':data['loop'],
                     'loop_endpoint_error':loop_error,'xml':validate_xml(F/'anims'/f'{name}.rbxmx',clip),
                     'blender_action':report['blender_action_validation']}
        if name=='walk':
            clips[name]['slide_30fps']=report['walk_slide'];clips[name]['slide_120fps']=walk_slide(scene.meshes,scene.rig,clip,120)
            clips[name]['slide_off_keys_7680fps']=walk_slide(scene.meshes,scene.rig,clip,7680)
        for i,(spec,original) in enumerate(zip(data['refs'],baseline.data['refs'])):
            ref=pf.load_reference(original)
            before_mask,_=pf.rasterize(scene.meshes,ref,scene.palette,baseline.pose(spec['time']),scene.rig)
            before=pf.iou(before_mask,ref.mask)
            ref.origin_px=np.array(spec['origin_px'])
            # Same final placement isolates articulation improvement from registration.
            registered_mask,_=pf.rasterize(scene.meshes,ref,scene.palette,baseline.pose(spec['time']),scene.rig)
            row={'clip':name,'time':spec['time'],'image':spec['image'],'view':spec['view'],'before':before,
                 'before_at_final_placement':pf.iou(registered_mask,ref.mask),'after':report['pose_references'][i]['iou'],
                 'studs_per_pixel':spec['studs_per_pixel'],'origin_px':spec['origin_px']}
            row['pass']=row['after']>=.75;results.append(row);print('POSE',json.dumps(row),flush=True)
    baseline=json.loads((OUT/'baseline-manifest.json').read_text())
    preserved={name:pf.sha(F/name)==baseline[name] for name in ('Alien_Brute.blend','rig-Brute.json','body.json')}
    protected=json.loads((OUT/'protected-files.json').read_text())
    preserved['all_preexisting_non_animation_brute_files']=all(pf.sha(F/name)==digest for name,digest in protected.items())
    result={'poses':results,'clips':clips,'preserved':preserved,'all_pose_iou_pass':all(r['pass'] for r in results)}
    write_json(OUT/'final-report.json',result)
    lines=['# Brute fitted animation clips','',
        'Current `../Alien_Brute.blend` and `../rig-Brute.json` were used unchanged. Fixed scale: 0.0076 studs/pixel; placement is fitted independently for each image. Evidence: [calibration](posefit/calibration.json), [full audit](posefit/final-report.json), [numerical checks](posefit/local-checks.json).','',
        '| Clip / reference | Before IoU | Final IoU | >= 0.75 |','|---|---:|---:|:---:|']
    for row in results:
        label=Path(row['image']).stem.replace('pose-','')
        lines.append(f"| {label} | {row['before']:.6f} | {row['after']:.6f} | {'PASS' if row['pass'] else 'FAIL'} |")
    lines+=['','Before uses the original clip and placement with the same current mesh and fixed scale. The audit also records before at the final placement, separating registration from articulation.','',
        '| Clip | Duration | Loop | Marker | XML / Blender action |','|---|---:|:---:|---|---|']
    for name,c in clips.items():
        marker=', '.join(f"{m['name']} {m['time']:.2f} s" for m in c['markers']) or '-'
        lines.append(f"| {name} | {c['duration']:.2f} s | {c['loop']} | {marker} | {'PASS' if c['xml']['pass'] and c['blender_action']['pass'] else 'FAIL'} |")
    slide=clips['walk']['slide_off_keys_7680fps']
    lines+=['',f"Walk speed 9 studs/s; cycle 0.60 s; stance travel 2.70 studs. Between-key check at 7680 Hz: mean **{slide['average_studs_per_second']:.6f}**, peak **{slide['max_studs_per_second']:.6f} studs/s**; {slide['stance_samples']} contact intervals. Loop endpoints are identical. Native Roblox playback remains untested.", '',
        'Polish: direct rigid-rotation interpolation removes inherited attack wrist spins; upper-body transitions lag hips by up to 0.04 s and head overlap settles after impact. Jump releases ground constraints continuously. Walk reserves knee flexion and samples at 1920 Hz to bound interpolation slide. All non-root transforms are rotation only.','',
        'Replay the delivered fitted anchors with Blender 4.4 bundled Python: `polish_posefit.py apply`, `test_posefit.py`, `posefit.py export`, `polish_posefit.py audit`. Export dispatches the unmodified `run_anim.py brute all`, redirecting runtime/log writes into `anims/posefit/`. Baseline sources are retained in `posefit/baseline/`; final fitted anchors are `posefit/fit-*.json`.','',
        'For a new fit rather than delivery replay: `posefit.py prepare`, `posefit.py fit`, then `posefit.py fit --clip <clip> --time <seconds> --resume` for constrained refinement. `seed_passing_pose.py` explores the backward club-swing basin before resuming walk time 0.15. The original baseline is never replaced. Fit logs retain the coarse-to-fine search history.','',
        'Scope: only animation outputs and new brute-local helpers. This README is inside the permitted animation folder; the existing model README stays unchanged. No Studio, upload or commit. Reference copies match the supplied concept PNGs byte-for-byte.','']
    (F/'anims/README-Brute.md').write_text('\n'.join(lines),encoding='utf8')
    print('AUDIT',json.dumps({'all_pose_iou_pass':result['all_pose_iou_pass'],'preserved':preserved}),flush=True)

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('command',choices=['apply','audit']);args=p.parse_args()
    (apply if args.command=='apply' else audit)()

"""Focused numerical checks for the local fitter, using the current brute rig."""
import copy
import json
import numpy as np
import posefit as pf
from anim import Clip, walk_slide
from geometry import transform_points
from geometry import euler_matrix
from rig import pose_matrices

scene=pf.Scene()
checks={}
for name,t in [('idle',0),('attack',.8),('walk',.15)]:
    data=json.loads((pf.OUT/'baseline'/f'{name}.json').read_text());clip=Clip(data)
    spec=next(r for r in data['refs'] if r['time']==t)
    ref=pf.downsample(pf.load_reference(spec),8);pose=clip.pose(t)
    fast=scene.render(pose,ref);actual,_=pf.rasterize(scene.meshes,ref,scene.palette,pose,scene.rig)
    diff=int(np.count_nonzero(fast!=actual));checks[f'{name}_raster_mismatch']=diff
    assert diff==0,(name,diff)
data=json.loads((pf.OUT/'baseline'/'walk.json').read_text());clip=Clip(data)
keys=[]
for t in np.linspace(0,.6,73):
    p=pf.walk_pose(scene,clip.pose(float(t)),float(t))
    keys.append({'time':float(t),'joints':p,'easing':'Linear','direction':'InOut'})
keys[-1]['joints']=copy.deepcopy(keys[0]['joints']);data['keyframes']=keys
report=walk_slide(scene.meshes,scene.rig,Clip(data),120);checks['walk_ik_slide_120fps']=report
assert report['pass'],report
assert report['minimum_foot_z']>-.01,report
if (pf.OUT/'polish.json').exists():
    final={}
    for name in pf.NAMES:
        data=json.loads((pf.F/'anims'/f'{name}.json').read_text());clip=Clip(data)
        times=np.linspace(0,clip.duration,round(clip.duration*120)+1)
        previous=None;max_step=0;worst=None;floor=1e9
        for t in times:
            current=clip.pose(float(t))
            floor=min(floor,*(scene.foot(current,s)[0] for s in ('Left','Right')))
            if previous is not None:
                for j in pf.JOINTS:
                    a=previous[j]['rot'] if j=='Root' else previous[j]
                    b=current[j]['rot'] if j=='Root' else current[j]
                    distance=np.degrees(np.arccos(np.clip((np.trace(euler_matrix(a).T@euler_matrix(b))-1)/2,-1,1)))
                    if distance>max_step:max_step=float(distance);worst=[float(t),j]
            previous=current
        entry={'max_joint_step_degrees_120fps':max_step,'worst_step':worst,'minimum_foot_z':floor}
        final[name]=entry
        assert floor>-.01,(name,entry)
        assert max_step<25,(name,entry)
        if name=='walk':
            entry['slide']=walk_slide(scene.meshes,scene.rig,clip,120)
            assert entry['slide']['pass'],entry
            entry['slide_off_keys_7680fps']=walk_slide(scene.meshes,scene.rig,clip,7680)
            assert entry['slide_off_keys_7680fps']['max_studs_per_second']<.3,entry
        if data['loop']:
            assert clip.pose(0)==clip.pose(clip.duration),(name,'loop endpoints differ')
    checks['final_clips']=final
pf.write_json(pf.OUT/'local-checks.json',checks)
print('PASS raster parity (3 poses), rigid walk IK, final 120fps slide/clearance/joint steps/loops')

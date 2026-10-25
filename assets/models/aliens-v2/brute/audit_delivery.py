"""Offline delivery audit; includes gates omitted from the kit's pass flag."""
import hashlib,json,math,sys
from pathlib import Path
import bpy
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'kit'))
from anim import Clip,validate_xml
from build_common import meshes_from_scene
from rig import pose_matrices
bpy.ops.wm.open_mainfile(filepath=str(HERE/'Alien_Brute.blend'))
meshes=meshes_from_scene()
rig=json.loads((HERE/'rig-Brute.json').read_text())
J=rig['joints']
vertices={part:np.concatenate([m.vertices for m in meshes if m.part==part]) for part in ['LeftFoot','RightFoot','ClubHandle']}
def point(m,p):return m[:3,:3]@np.array(p)+m[:3,3]
model=json.loads((HERE/'mesh-report-Brute.json').read_text())
comparison=json.loads((HERE/'compare.json').read_text())
out={'scope':'Offline Blender, source JSON, exported XML. No Roblox Studio.',
     'triangles':model['triangles'],'objects':model['object_count'],
     'model_views':{n:dict(iou=v['iou'],minimum=.85 if n in ['front','left'] else .8,pass_gate=v['iou']>=(.85 if n in ['front','left'] else .8)) for n,v in comparison['views'].items()},
     'budget_pass':model['budget_pass'],'geometry_pass':model['geometry_pass'],
     'fbx_roundtrip':model['export_roundtrip_fbx'],'rig':model['rig_validation'],
     'root':rig['root'],'hipHeight':rig['hipHeight'],'clips':{}}
for name in ['idle','walk','attack','jump','fall']:
    data=json.loads((HERE/'anims'/f'{name}.json').read_text());clip=Clip(data)
    r=json.loads((HERE/'anims'/f'{name}-report.json').read_text())
    minimum={p:dict(z=math.inf,time=0) for p in vertices};grip=[];maxstep={};previous=None
    fps=1000 if name=='attack' else 240
    for t in np.linspace(0,clip.duration,round(clip.duration*fps)+1):
        mat=pose_matrices(J,clip.pose(t))
        for part,v in vertices.items():
            m=mat['RightHand' if part=='ClubHandle' else part]
            z=float((v@m[:3,:3].T+m[:3,3])[:,2].min())
            if z<minimum[part]['z']:minimum[part]=dict(z=z,time=float(t))
        if name=='attack' and .32<=t<=1.22:
            a=point(mat['RightHand'],[-6.004,.55,5.70])
            b=point(mat['LeftHand'],np.array(J['LeftWrist']['position'])+[.65,0,0])
            grip.append((float(np.linalg.norm(a-b)),float(t)))
        if previous:
            for part in ['LeftHand','RightHand']:
                angle=math.degrees(math.acos(np.clip((np.trace(previous[part][:3,:3].T@mat[part][:3,:3])-1)/2,-1,1)))
                if angle>maxstep.get(part,{}).get('degrees',0):maxstep[part]=dict(degrees=angle,time=float(t))
        previous=mat
    first,last=pose_matrices(J,clip.pose(0)),pose_matrices(J,clip.pose(clip.duration))
    loop_error=max(float(np.max(abs(first[p]-last[p]))) for p in first)
    item=dict(duration=clip.duration,loop=data['loop'],priority=data['priority'],markers=data['markers'],
        xml_current_source_validation=validate_xml(HERE/'anims'/f'{name}.rbxmx',clip),
        blender_action_validation=r['blender_action_validation'],walk_slide=r['walk_slide'],
        pose_references=[dict(image=q['image'],iou=q['iou'],minimum=.65,pass_gate=q['iou']>=.65) for q in r['pose_references']],
        loop_transform_error=loop_error if data['loop'] else None,
        dense_sample_fps=fps,minimum_geometry_z=minimum,maximum_hand_rotation_per_sample=maxstep,
        source_sha256=hashlib.sha256((HERE/'anims'/f'{name}.json').read_bytes()).hexdigest())
    if grip:item['support_grip']=dict(max_studs=max(grip)[0],worst_time=max(grip)[1],mean_studs=float(np.mean([g[0] for g in grip])))
    out['clips'][name]=item
refs={}
for view in ['front','back','left','top']:
    a=HERE/'refs'/f'{view}.png';b=HERE.parents[2]/'concepts/aliens-2026-10-24/brute'/f'tpose-{view}.png'
    refs[view]=hashlib.sha256(a.read_bytes()).hexdigest()==hashlib.sha256(b.read_bytes()).hexdigest()
out['reference_copies_byte_identical']=refs
out['visual_gates_pass']=all(v['pass_gate'] for v in out['model_views'].values()) and all(q['pass_gate'] for c in out['clips'].values() for q in c['pose_references'])
out['one_to_one_visual_acceptance']=False
out['unmatched']=[
    'Left rest silhouette below .85; side reference moves the far club behind the shared arm plane. Head/neck/back and foot contours also differ.',
    'Crown, cheeks, jaw, shoulder shells, hand segmentation, crack continuity and crystal facets remain approximations of the master; beauty does not establish 1:1 art acceptance.',
    'Some posed silhouettes remain below .65. Fixed segment lengths, common .0076 scale and shared ground are preserved; generated poses include oblique views and inconsistent proportions.',
    'No native Roblox playback, imported collision behavior, mobile performance, upload or publication was tested.'
]
(HERE/'delivery-report.json').write_text(json.dumps(out,indent=2)+'\n')
print(json.dumps(dict(visual_gates_pass=out['visual_gates_pass'],reference_copies=refs,clips={n:dict(xml=c['xml_current_source_validation']['pass'],minimum_z=c['minimum_geometry_z'],grip=c.get('support_grip')) for n,c in out['clips'].items()})),flush=True)

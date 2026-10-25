"""Offline source/output audit, including gates the kit does not combine."""
import json,sys,hashlib
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from geometry import Mesh,write_json,transform_points
from anim import Clip,validate_xml
from rig import pose_matrices,validate_rig
rig=json.loads((F/'rig-Scythe.json').read_text());report=json.loads((F/'mesh-report-Scythe.json').read_text());compare=json.loads((F/'compare.json').read_text())
cache=np.load(F/'geometry-cache.npz');meshes=[Mesh(cache[f'v{i}'],cache[f't{i}'].tolist(),p,c,n) for i,(n,p,c) in enumerate(cache['meta'])]
feet={side:np.concatenate([m.vertices for m in meshes if m.part==side+'Foot']) for side in ('Left','Right')}
result={'rig':validate_rig(rig),'model':{'triangles':report['triangles'],'objects':report['object_count'],'budgets_pass':report['budget_pass'],'geometry_pass':report['geometry_pass'],'fbx_roundtrip':report['export_roundtrip_fbx'],'bounds_min':report['bounds_min'],'bounds_max':report['bounds_max'],'hipHeight':rig['hipHeight']},'views':{},'clips':{}}
for view,r in compare['views'].items():
    threshold=.85 if view in ('front','left') else .80;result['views'][view]={'iou':r['iou'],'target':threshold,'pass':r['iou']>=threshold}
for name in ('idle','walk','attack','jump','fall'):
    path=F/'anims'/f'{name}.json';d=json.loads(path.read_text());clip=Clip(d);r=json.loads((F/'anims'/f'{name}-report.json').read_text())
    # Independently re-parse delivered XML using the same exported source curve.
    xml=validate_xml(path.with_suffix('.rbxmx'),clip)
    first=pose_matrices(rig['joints'],clip.pose(0));last=pose_matrices(rig['joints'],clip.pose(clip.duration))
    seam=max(float(np.max(abs(first[p]-last[p]))) for p in first)
    mins={s:[] for s in feet};max_step=0;previous=None
    for t in np.linspace(0,clip.duration,round(clip.duration*120)+1):
        mats=pose_matrices(rig['joints'],clip.pose(t))
        for s,v in feet.items():mins[s].append(float(transform_points(v,mats[s+'Foot'])[:,2].min()))
        if previous:
            for p in mats:
                delta=previous[p][:3,:3].T@mats[p][:3,:3];angle=np.degrees(np.arccos(np.clip((np.trace(delta)-1)/2,-1,1)));max_step=max(max_step,float(angle))
        previous=mats
    result['clips'][name]={'duration':clip.duration,'loop':d['loop'],'priority':d['priority'],'markers':d['markers'],'xml_reparse_pass':xml['pass'],'blender_action_pass':r['blender_action_validation']['pass'],'loop_endpoint_matrix_error':seam if d['loop'] else None,'loop_endpoint_pass':seam<1e-8 if d['loop'] else None,'max_adjacent_world_rotation_degrees_120hz':max_step,'minimum_foot_z_120hz':{s:min(v) for s,v in mins.items()},'walk_slide':r['walk_slide'],'pose_references':[{'image':p['image'],'time':p['time'],'view':p['view'],'iou':p['iou'],'pass':p['iou']>=.65} for p in r['pose_references']]}
    result['clips'][name]['loop_source_endpoints_identical']=(d['keyframes'][0]['joints']==d['keyframes'][-1]['joints']) if d['loop'] else None
result['file_and_rig_gates_pass']=all([result['rig']['pass'],report['geometry_pass'],report['budget_pass'],report['export_roundtrip_fbx']['pass'],*[r['xml_reparse_pass'] and r['blender_action_pass'] and r.get('loop_endpoint_pass') is not False and r['walk_slide'].get('pass',True) for r in result['clips'].values()]])
result['sampled_contact_check']={'penetration_tolerance_studs':.01,'pass':all(min(r['minimum_foot_z_120hz'].values())>=-.01 for r in result['clips'].values())}
result['mechanical_gates_pass']=result['file_and_rig_gates_pass'] and result['sampled_contact_check']['pass']
result['angular_motion_note']='Rotation measurements are diagnostic, not a smooth-motion approval. Inspect strips and motion before integration.'
result['visual_gates_pass']=all(v['pass'] for v in result['views'].values()) and all(p['pass'] for r in result['clips'].values() for p in r['pose_references'])
result['master_art_review']={'pass':False,'status':'Approximate silhouette and sculpt; master details and action poses remain unmatched.'}
result['accepted_1_to_1']=result['mechanical_gates_pass'] and result['visual_gates_pass'] and result['master_art_review']['pass']
result['scope']='Scythe folder only. No Studio, upload, commit, or published proof.'
result['sources']={p.relative_to(F).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in [F/'build.py',F/'body.json',F/'segments.json',*[F/'anims'/f'{n}.json' for n in result['clips']]]}
original=F.parents[2]/'concepts/aliens-2026-10-24/scythe'
result['reference_copy_checks']={p.name:p.read_bytes()==(original/('tpose-'+p.name if p.stem in ('front','back','left','top') else p.name)).read_bytes() for p in (F/'refs').glob('*.png')}
outputs=[F/f'Alien_Scythe.{ext}' for ext in ('blend','fbx','glb')]+[F/'anims'/f'{name}.{ext}' for name in result['clips'] for ext in ('blend','rbxmx')]
result['output_sha256']={p.relative_to(F).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in outputs}
write_json(F/'delivery-audit.json',result)
print(json.dumps(result,indent=2))

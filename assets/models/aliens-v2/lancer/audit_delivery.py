"""Strict local delivery gate: keep visual failures separate from file validity."""
import hashlib,json,math,sys
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip,validate_xml
from rig import validate_rig
from rig import pose_matrices
from geometry import transform_points

mesh=json.loads((F/'mesh-report-Lancer.json').read_text())
rig=json.loads((F/'rig-Lancer.json').read_text())
compare=json.loads((F/'compare.json').read_text())['views']
cache=json.loads((F/'.runtime/mesh-cache.json').read_text())
feet={side:np.concatenate([np.array(m['vertices']) for m in cache if m['part']==side+'Foot']) for side in ['Left','Right']}
clips={};names=['idle','walk','attack','jump','fall','toolHold']
for name in names:
    data=json.loads((F/'anims'/f'{name}.json').read_text());clip=Clip(data)
    report=json.loads((F/'anims'/f'{name}-report.json').read_text())
    xml=validate_xml(F/'anims'/f'{name}.rbxmx',clip)
    seam=max(float(np.max(abs(clip.states[0][j]-clip.states[-1][j]))) for j in clip.active)
    allowed={'Waist','Neck','LeftShoulder','RightShoulder','LeftElbow','RightElbow','LeftWrist','RightWrist'}
    floors=[]
    for t in np.linspace(0,clip.duration,math.ceil(clip.duration*120)+1):
        matrices=pose_matrices(rig['joints'],clip.pose(float(t)))
        floors.append([float(transform_points(v,matrices[s+'Foot'])[:,2].min()) for s,v in feet.items()])
    clips[name]={'duration':clip.duration,'loop':data['loop'],'priority':data['priority'],
        'markers':data['markers'],'active_joints':sorted(clip.active),'xml_reparse_pass':xml['pass'],
        'blender_action_validation':report['blender_action_validation'],
        'blender_between_frame_validation':report['blender_between_frame_validation'],
        'loop_seam_max_degrees_or_studs':seam if data['loop'] else None,
        'loop_seam_pass':not data['loop'] or seam<1e-8,
        'partial_layer_pass':name!='toolHold' or clip.active==allowed,
        'floor_minimum_z_at_120_hz':float(np.min(floors)),
        'floor_clearance_pass':name=='fall' or float(np.min(floors))>=-.002,
        'pose_ious':[{'image':Path(r['image']).name,'time':r['time'],'iou':r['iou']} for r in report['pose_references']],
        'pose_gate_pass':all(r['iou']>=.65 for r in report['pose_references']),
        'walk_slide':report['walk_slide']}
targets={'front':.85,'left':.85,'back':.80,'top':.80}
body={v:{'iou':r['iou'],'threshold':targets[v],'pass':r['iou']>=targets[v]} for v,r in compare.items()}
source=F.parents[2]/'concepts'/'aliens-2026-10-24'/'lancer'
reference_hashes={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in (F/'refs').glob('*.png')}
copies=all((source/name).exists() and hashlib.sha256((source/name).read_bytes()).hexdigest()==sha for name,sha in reference_hashes.items())
data={'scope':'assets/models/aliens-v2/lancer only; no Studio, upload or commit',
    'continuous_motion_audit':json.loads((F/'motion-audit.json').read_text()),
    'rig':validate_rig(rig),'rest_height':mesh['dimensions'][2], 'rest_soles_z':mesh['bounds_min'][2],
    'root':rig['root'],'hipHeight':rig['hipHeight'],'single_muzzle':len(rig['attachments'])==1 and rig['attachments'][0]['name']=='Muzzle',
    'triangles':mesh['triangles'],'objects':mesh['object_count'],'budget_pass':mesh['budget_pass'],
    'geometry_pass':mesh['geometry_pass'],'fbx_roundtrip':mesh['export_roundtrip_fbx'],
    'reference_copy_hashes_pass':copies,'reference_sha256':reference_hashes,'rest_views':body,'clips':clips}
data['file_and_rig_gate_pass']=all([data['rig']['pass'],data['single_muzzle'],data['budget_pass'],data['geometry_pass'],
    data['continuous_motion_audit']['pass'],
    data['fbx_roundtrip'].get('pass',False),copies,abs(data['rest_soles_z'])<1e-6,
    all(c['xml_reparse_pass'] and c['blender_action_validation']['pass'] and c['blender_between_frame_validation']['after']['pass'] and c['loop_seam_pass'] and c['partial_layer_pass'] and c['floor_clearance_pass'] for c in clips.values()),
    clips['walk']['walk_slide'].get('pass',False), clips['attack']['markers']==[{'name':'Fire','time':.4}]])
data['visual_gate_pass']=all(v['pass'] for v in body.values()) and all(c['pose_gate_pass'] for c in clips.values())
data['full_acceptance_pass']=data['file_and_rig_gate_pass'] and data['visual_gate_pass']
(F/'delivery-audit.json').write_text(json.dumps(data,indent=2)+'\n')
print(json.dumps({k:data[k] for k in ['file_and_rig_gate_pass','visual_gate_pass','full_acceptance_pass','triangles','objects','rest_views']},indent=2))
for n,c in clips.items():print(n,c['duration'],[round(r['iou'],6) for r in c['pose_ious']],c['walk_slide'])

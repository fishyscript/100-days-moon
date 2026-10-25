"""Summarize actual surface artifacts; numerical validity is not art acceptance."""
import hashlib
import json
from pathlib import Path
import sys
from run import body_folder


def read(path):
    return json.loads(path.read_text(encoding='utf8'))


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def audit(folder):
    config=read(folder/'body.json');body=config['body']
    mesh=read(folder/f'mesh-report-{body}.json');rig=read(folder/f'rig-{body}.json')
    compare=read(folder/'compare.json');baseline=folder/'.runtime/surface-baseline'
    before=read(baseline/f'rig-{body}.json');hashes=read(baseline/'hashes.json')
    original_config=read(baseline/'body.json')
    unchanged={}
    for name,expected in hashes.items():
        path=folder/Path(name)
        keep=name in ('build.py','segments.json') or name.startswith('refs')
        if path.suffix=='.json' and name.startswith('anims'):
            keep=read(path).get('schema')=='alien-anim-1'
        if keep:unchanged[name]=sha(path)==expected
    contracts={
        'original_sources_and_references':all(unchanged.values()),
        'reference_calibration':config['refs']==original_config['refs'],
        'joints_and_pivots':rig['joints']==before['joints'],
        'root':rig['root']==before['root'],
        'part_names':set(rig['parts'])==set(before['parts']),
        'attachments':rig['attachments']==before['attachments'],
        'equipment_handle_and_limb':all(rig['equipment'][k]==before['equipment'][k] for k in ('handleName','limb')),
    }
    clips={}
    for source in sorted((folder/'anims').glob('*.json')):
        if read(source).get('schema')!='alien-anim-1':continue
        report=read(source.with_name(source.stem+'-report.json'))
        clips[source.stem]={
            'pass':report['pass'],'xml':report['xml_validation'],
            'blender_action':report['blender_action_validation'],'walk_slide':report['walk_slide'],
            'pose_ious':[item['iou'] for item in report['pose_references']],
            'report':str(source.with_name(source.stem+'-report.json').relative_to(folder)),
        }
    thresholds={'front':.88,'left':.88,'back':.85,'top':.85}
    views={view:{'iou':compare['views'][view]['iou'],'required':minimum,
                 'pass':compare['views'][view]['iou']>=minimum} for view,minimum in thresholds.items()}
    details=read(folder/'surface-report.json')['details']
    detail_names=[item['name'] for item in details if 'name' in item]
    anatomy={
        'left_hand_claws':sum('LeftHandClaw' in name for name in detail_names),
        'right_hand_tucked_claws':sum('RightHandTucked' in name for name in detail_names),
        'toe_claws':sum('FootToe' in name and 'ToeBase' not in name for name in detail_names),
        'dorsal_spines':sum('Dorsal' in name and name.endswith('_Bone') for name in detail_names),
        'teeth':sum('Tooth' in name for name in detail_names),
    }
    result={
        'status':'incomplete: master-art review is not accepted',
        'master_visual_pass':False,'self_review':'surface-review.md',
        'compare_master':'compare-master.png','master_camera':read(folder/'master-camera.json'),
        'silhouettes':views,'silhouette_pass':all(v['pass'] for v in views.values()),
        'triangles':mesh['triangles'],'objects':mesh['object_count'],'budgets':mesh['budgets'],
        'budget_pass':mesh['budget_pass'],'geometry_pass':mesh['geometry_pass'],
        'rig_validation':mesh['rig_validation'],'fbx_roundtrip':mesh['export_roundtrip_fbx'],
        'contracts':contracts,'unchanged_input_hashes':unchanged,'animations':clips,
        'anatomy_counts':anatomy,
        'animation_pass':all(clip['pass'] for clip in clips.values()),
        'artifact_sha256':{name:sha(folder/name) for name in [
            config['importModelName']+suffix for suffix in ('.blend','.fbx','.glb')
        ]+['compare-master.png',f'rig-{body}.json']},
        'native_acceptance':'No Roblox Studio run, import, mobile or published verification.',
    }
    (folder/'surface-acceptance.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
    lines=[f'# {body} - organic surface candidate',
        '**Incomplete: the master-art and silhouette targets are not accepted.**',
        'Sources: body.json -> surface.json, author_surface.py and surface_details.py; kit/surface.py. '
        'Reference images and calibration are unchanged.',
        f"Budget: {mesh['triangles']} / 7,000 triangles; {mesh['object_count']} / 64 single-material objects.",
        '| View | IoU | Required | Result |','|---|---:|---:|---|']
    lines.extend(f"| {view} | {v['iou']:.6f} | {v['required']:.2f} | {'PASS' if v['pass'] else 'FAIL'} |" for view,v in views.items())
    lines.extend(['',
        f"Geometry: {mesh['geometry_pass']}; rig: {mesh['rig_validation']['pass']}; FBX roundtrip: {mesh['export_roundtrip_fbx']['pass']}; all animation validations: {result['animation_pass']}.",
        'See [compare-master.png](compare-master.png), [surface-review.md](surface-review.md) '
        'and [surface-acceptance.json](surface-acceptance.json). The master camera is estimated; '
        'the display pose is separate from unchanged animation source clips. Pose-reference '
        'IoUs are not part of the XML/action pass flag.',
        'No Roblox Studio run, import, upload, mobile test or publish was performed. No commit.',
        'Replay: `python -B assets/models/aliens-v2/kit/rebuild_surface.py scythe` from the repository root. '
        'This returns nonzero while art gates remain unmet.'])
    # Keep the table rows together, with blank paragraphs around the prose.
    text='\n\n'.join(lines[:4])+'\n\n'+'\n'.join(lines[4:8+len(views)])
    text+='\n\n'+'\n\n'.join(lines[8+len(views):])+'\n'
    (folder/f'README-{body}.md').write_text(text,encoding='utf8')
    print('SURFACE AUDIT',json.dumps({k:result[k] for k in ('status','triangles','objects','silhouette_pass','budget_pass','geometry_pass','animation_pass')}))
    return result


if __name__=='__main__':audit(body_folder(sys.argv[1]))

"""Evidence-only Brute acceptance; export success cannot hide unmet art gates."""
import hashlib
import json
from pathlib import Path
F=Path(__file__).resolve().parent

def read(path):return json.loads(path.read_text())
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()

def audit():
    baseline=F/'.runtime/surface-baseline'
    original=read(baseline/'body.json');config=read(F/'body.json')
    before=read(baseline/'rig-Brute.json');rig=read(F/'rig-Brute.json')
    mesh=read(F/'mesh-report-Brute.json');comparison=read(F/'compare.json')['views']
    master=read(F/'compare-master.json')
    hashes=read(baseline/'manifest.json')
    preserved={name:sha(F/name)==value for name,value in hashes.items() if name!='body.json'}
    contracts={'protected_source_hashes':all(preserved.values()),'calibration':config['refs']==original['refs'],
        'root':rig['root']==before['root'],'joints':rig['joints']==before['joints'],
        'parts':set(rig['parts'])==set(before['parts']),'attachments':rig['attachments']==before['attachments'],
        'equipment':all(rig['equipment'][k]==before['equipment'][k] for k in ['handleName','limb'])}
    thresholds={'front':.88,'left':.88,'back':.85,'top':.80}
    views={v:{'iou':comparison[v]['iou'],'minimum':minimum,'pass':comparison[v]['iou']>=minimum}
        for v,minimum in thresholds.items()}
    clips={}
    model=F/'Alien_Brute.blend'
    for source in sorted((F/'anims').glob('*.json')):
        if read(source).get('schema')!='alien-anim-1':continue
        report_path=source.with_name(source.stem+'-report.json');report=read(report_path)
        clips[source.stem]={'pass':report['pass'],'xml':report['xml_validation'],
            'blender_action':report['blender_action_validation'],'walk_slide':report['walk_slide'],
            'pose_ious':[r['iou'] for r in report['pose_references']],
            'report_newer_than_model':report_path.stat().st_mtime>=model.stat().st_mtime,
            'source_sha256':sha(source)}
    names=[x.get('name','') for x in read(F/'surface-feature-inventory.json')]
    counts={'dorsal_spines':sum('DorsalSpine' in n for n in names),
        'left_hand_claws':sum('LeftHandClaw' in n for n in names),
        'toe_claws':sum('FootToe' in n for n in names),
        'tusks':sum(n.startswith('Tusk') for n in names),
        'teeth':sum('Tooth' in n for n in names),'club_crystals':sum('ClubHandleCrystal' in n for n in names)}
    animation_pass=(set(clips)=={'attack','fall','idle','jump','walk'} and
        all(c['pass'] and c['report_newer_than_model'] for c in clips.values()))
    master_current=master['model']=='Alien_Brute.blend' and master['model_sha256']==sha(model)
    generation_matches=all(sha(F/name)==digest for name,digest in master.get('build_artifact_sha256',{}).items())
    generation_matches &= bool(master.get('build_artifact_sha256'))
    grip=master.get('club_grip_validation',{'pass':False})
    technical=(mesh['budget_pass'] and mesh['geometry_pass'] and mesh['rig_validation']['pass']
        and mesh['export_roundtrip_fbx']['pass'] and all(contracts.values()) and animation_pass
        and master_current and generation_matches and grip['pass'] and master['camera_parity_pass'])
    # Human/master art acceptance is not inferred from silhouette or export checks.
    visual_pass=False
    result={'schema':'brute-surface-acceptance-1','status':'surface candidate; art acceptance incomplete',
        'triangles':mesh['triangles'],'objects':mesh['object_count'],'budgets':mesh['budgets'],
        'budget_pass':mesh['budget_pass'],'geometry_pass':mesh['geometry_pass'],
        'rig':mesh['rig_validation'],'fbx_roundtrip':mesh['export_roundtrip_fbx'],
        'tpose_views':views,'master_iou':master['iou'],'master_threshold':.85,
        'master_camera_pass':master['pass'],'master_current_export':master_current,
        'all_measurements_same_generation':generation_matches,'club_grip_validation':grip,
        'camera_raster_blender_parity':master['raster_blender_parity_iou'],
        'master_visual_pass':visual_pass,'technical_pass':technical,
        'animation_rerun_pass':animation_pass,'animations':clips,'contracts':contracts,
        'protected_sources':preserved,'feature_counts':counts,'self_review':'surface-review.md',
        'acceptance_pass':technical and visual_pass and master['pass'] and all(v['pass'] for v in views.values()),
        'artifact_sha256':{name:sha(F/name) for name in ['Alien_Brute.blend','Alien_Brute.fbx','Alien_Brute.glb',
            'compare-master.png','compare-master.json','rig-Brute.json','surface.json','surface_details.py']},
        'verification_scope':'Blender and offline file checks only; no Studio, upload, commit or publish.'}
    (F/'surface-acceptance.json').write_text(json.dumps(result,indent=2)+'\n')
    lines=['# Brute - organic surface candidate','',
        '**Art acceptance incomplete.** See [surface-review.md](surface-review.md).','',
        f"Budget: {mesh['triangles']:,}/7,000 triangles, {mesh['object_count']}/64 objects.",
        f"Geometry: {mesh['geometry_pass']}; rig: {mesh['rig_validation']['pass']}; FBX round-trip: {mesh['export_roundtrip_fbx']['pass']}.",'',
        '| View | IoU | Required | Result |','|---|---:|---:|---|']
    lines.extend(f"| {view} | {value['iou']:.6f} | {value['minimum']:.2f} | {'PASS' if value['pass'] else 'FAIL'} |" for view,value in views.items())
    lines.append(f"| Master, solved perspective | {master['iou']:.6f} | 0.85 | {'PASS' if master['pass'] else 'FAIL'} |")
    lines.extend(['',f"All five animations rerun/validated: {animation_pass}. Sources and rig preserved: {all(contracts.values())}.",
        f"Walk mean slide: {clips['walk']['walk_slide']['average_studs_per_second']:.6f} studs/s (target <0.3).",'',
        '[Master comparison](compare-master.png) | [Camera and IoU](compare-master.json) | [Full audit](surface-acceptance.json).','',
        'The master uses exactly the first idle keyframe. The search changes only perspective camera parameters and framing.',
        'Offline Blender/XML evidence does not establish Roblox/native/mobile animation acceptance.','',
        'Replay: `python -B assets/models/aliens-v2/brute/run_surface.py all` from repo root.',
        'Exit 2 means an acceptance gate remains unmet. Old carve/delivery reports are historical.',
        'Only Brute files changed; no Studio, upload or commit.'])
    (F/'README-Brute.md').write_text('\n'.join(lines)+'\n')
    print('BRUTE SURFACE AUDIT',json.dumps({k:result[k] for k in ['triangles','objects','technical_pass',
        'animation_rerun_pass','master_iou','acceptance_pass']}))
    return result

if __name__=='__main__':raise SystemExit(0 if audit()['acceptance_pass'] else 2)

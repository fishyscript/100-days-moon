"""Lancer-specific delivery evidence; never turn export success into art approval."""
import hashlib
import json
from pathlib import Path

F=Path(__file__).resolve().parent
def read(path):return json.loads(path.read_text(encoding='utf8'))
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()

def audit():
    mesh=read(F/'mesh-report-Lancer.json');rig=read(F/'rig-Lancer.json')
    config=read(F/'body.json');baseline=F/'.runtime/surface-baseline'
    old=read(baseline/'rig-Lancer.json');original_config=read(baseline/'body.json')
    hashes=read(baseline/'hashes.json')
    protected={name:sha(F/name)==expected for name,expected in hashes.items()
        if name in ('build.py','segments.json','joints.json') or name.startswith(('refs/','anims/'))}
    contracts=dict(protected_sources=all(protected.values()),reference_calibration=config['refs']==original_config['refs'],
        joints=rig['joints']==old['joints'],root=rig['root']==old['root'],parts=set(rig['parts'])==set(old['parts']),
        attachments=rig['attachments']==old['attachments'],
        equipment=all(rig['equipment'][k]==old['equipment'][k] for k in ('handleName','limb')))
    comparisons=read(F/'compare.json')['views']
    views={name:dict(iou=comparisons[name]['iou'],required=threshold,passed=comparisons[name]['iou']>=threshold)
        for name,threshold in dict(front=.88,left=.88,back=.85,top=.80).items()}
    camera=read(F/'compare-master.json');geometry=read(F/'surface-geometry-audit.json')
    animations={}
    for name in ('idle','walk','attack','jump','fall','toolHold'):
        report_path=F/'anims'/f'{name}-report.json';report=read(report_path)
        animations[name]=dict(pass_validation=report['pass'],xml=report['xml_validation'],
            blender_action=report['blender_action_validation'],walk_slide=report['walk_slide'],
            pose_ious=[r['iou'] for r in report['pose_references']],
            source_unchanged=protected[f'anims/{name}.json'],
            regenerated_after_model=report_path.stat().st_mtime>=(F/'Alien_Lancer.blend').stat().st_mtime,
            report_sha256=sha(report_path),xml_sha256=sha(F/'anims'/f'{name}.rbxmx'))
    details=read(F/'surface-report.json')['details'];names=[d['name'] for d in details if 'name' in d]
    anatomy=dict(left_hand_claws=sum('LeftHandFinger' in n for n in names),
        forward_toe_claws=sum('FootToe' in n for n in names),heel_spurs=sum('FootHeel' in n for n in names),
        crown_lofts=2,nape_spines=sum('HeadNape' in n for n in names),
        cannon_bone_ribs=sum('CannonHandleRib' in n for n in names),
        muzzle_attachments=sum(a['name']=='Muzzle' for a in rig['attachments']))
    files=['Alien_Lancer.blend','Alien_Lancer.fbx','Alien_Lancer.glb','rig-Lancer.json','mesh-report-Lancer.json',
           'compare.json','compare-master.png','compare-master.json','surface.json','surface_details.py','author_surface.py']
    technical=all(contracts.values()) and mesh['budget_pass'] and mesh['geometry_pass'] and mesh['rig_validation']['pass'] and mesh['export_roundtrip_fbx']['pass'] and geometry['pass']
    anim_pass=all(a['pass_validation'] and a['source_unchanged'] and a['regenerated_after_model'] for a in animations.values())
    master_current=camera['model_sha256']==sha(F/'Alien_Lancer.blend') and camera['pose_sha256']==sha(F/'anims/idle.json')
    result=dict(status='Rebuilt and checked; visual acceptance remains incomplete.',
        scope='Lancer folder only. No kit/other body edits, commit, Roblox Studio or upload.',
        authoritative_report='surface-acceptance.json; earlier carve/delivery audits describe superseded builds',
        silhouettes=views,master_camera=camera['camera'],master_iou=camera['iou'],master_required=.85,
        master_silhouette_pass=camera['iou']>=.85,master_art_pass=False,master_art_review='surface-review.md',
        master_model_and_pose_hash_match=master_current,master_render_raster_agreement=camera['raster_render_agreement_iou'],
        triangles=mesh['triangles'],objects=mesh['object_count'],budgets=mesh['budgets'],budget_pass=mesh['budget_pass'],
        geometry_pass=mesh['geometry_pass'],component_geometry_pass=geometry['pass'],rig_validation=mesh['rig_validation'],
        fbx_roundtrip=mesh['export_roundtrip_fbx'],contracts=contracts,protected_hashes=protected,anatomy=anatomy,
        animations=animations,animation_rerun_pass=anim_pass,technical_pass=technical,
        artifact_sha256={name:sha(F/name) for name in files},
        reference_inconsistency=dict(side_y_span_studs=comparisons['left']['calibration']['implied_horizontal_studs'],
            top_y_span_studs=comparisons['top']['calibration']['implied_vertical_studs'],
            note='Fixed-calibration top is 25 percent deeper than side; top also moves toes inward. This explains some mismatch, not all of it.'),
        native_status='Not run, as instructed. Offline XML/actions are not Roblox playback or mobile acceptance.')
    result['full_acceptance_pass']=technical and anim_pass and master_current and all(v['passed'] for v in views.values()) and result['master_silhouette_pass'] and result['master_art_pass']
    (F/'surface-acceptance.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
    lines=['# Lancer surface candidate','',result['status'],'',
        'Current evidence: [surface-acceptance.json](surface-acceptance.json), [surface-review.md](surface-review.md), [compare-master.png](compare-master.png). Earlier carve and delivery reports describe superseded geometry.','',
        f"Budget: {mesh['triangles']} / 7000 triangles, {mesh['object_count']} / 64 single-material objects.",'',
        '| View | IoU | Required | Result |','|---|---:|---:|---|']
    lines += [f"| {n} | {v['iou']:.6f} | {v['required']:.2f} | {'PASS' if v['passed'] else 'FAIL'} |" for n,v in views.items()]
    lines += [f"| Master camera | {camera['iou']:.6f} | 0.85 | {'PASS' if result['master_silhouette_pass'] else 'FAIL'} |",'',
        f"Technical checks: {technical}. Animation re-run: {anim_pass}. Full art acceptance: {result['full_acceptance_pass']}.",'',
        'Replay from repo root: `python -B assets/models/aliens-v2/lancer/rebuild_surface_local.py`. It returns 2 when technical delivery succeeds but visual acceptance fails.','',result['scope'],result['native_status'],'']
    (F/'README-Lancer.md').write_text('\n'.join(lines),encoding='utf8')
    print('LANCER SURFACE AUDIT',json.dumps({k:result[k] for k in ('triangles','objects','technical_pass','animation_rerun_pass','master_iou','full_acceptance_pass')}))
    return result

if __name__=='__main__':audit()

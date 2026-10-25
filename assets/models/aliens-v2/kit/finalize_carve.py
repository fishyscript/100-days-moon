"""Write evidence-based delivery reports after build, animation and master review."""
import hashlib
import json
from pathlib import Path

ROOT=Path(__file__).resolve().parent.parent
THRESHOLDS={'front':.92,'back':.92,'left':.90,'top':.90}


def read(path):
    return json.loads(path.read_text(encoding='utf8'))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def finalize(slug):
    folder=ROOT/slug;body=slug.title();baseline=folder/'.runtime/carve-baseline'
    model=read(folder/f'mesh-report-{body}.json');views=read(folder/'compare.json')['views']
    rig=read(folder/f'rig-{body}.json');old_rig=read(baseline/f'rig-{body}.json')
    animation=read(folder/'carve-animation-audit.json');settings=read(folder/'carve.json')
    clip_names=read(baseline/'clip-hashes.json')
    contract=(rig['joints']==old_rig['joints'] and rig['root']==old_rig['root'] and rig['attachments']==old_rig['attachments']
              and all(rig['equipment'][k]==old_rig['equipment'][k] for k in ('handleName','limb')))
    unchanged={name:digest(folder/name)==digest(baseline/name) for name in ('build.py','segments.json')}
    calibration_unchanged=read(folder/'body.json')['refs']==read(baseline/'body.json')['refs']
    sources={name:digest(folder/'anims'/name) for name in clip_names}
    if sources!=clip_names:raise ValueError(f'{slug}: clip JSON hash changed')
    if not contract or not all(unchanged.values()) or not calibration_unchanged:raise ValueError(f'{slug}: original contract/source changed')
    clips={};model_time=(folder/f'Alien_{body}.blend').stat().st_mtime
    for name,entry in animation['clips'].items():
        report_path=folder/'anims'/f'{name}-report.json';report=read(report_path)
        if (folder/'carve-animation-audit.json').stat().st_mtime<report_path.stat().st_mtime:
            raise ValueError(f'{slug}/{name}: animation audit is older than report')
        if entry['after_pose_ious']!=[p['iou'] for p in report['pose_references']]:
            raise ValueError(f'{slug}/{name}: animation audit does not match report')
        artifacts=[folder/'anims'/f'{name}{suffix}' for suffix in ('.rbxmx','.blend','-report.json')]
        artifacts+=[folder/'anims'/f'{name}-strip-{view}.png' for view in ('front','left')]
        artifacts+=[folder/'anims'/f"compare-{name}-pose-{i}-{pose['view']}.png"
                    for i,pose in enumerate(report['pose_references'])]
        if any(p.stat().st_size==0 or p.stat().st_mtime<model_time for p in artifacts):
            raise ValueError(f'{slug}/{name}: missing, empty or stale animation artifact')
        if len(entry['after_pose_ious'])!=len(entry['before_pose_ious']):
            raise ValueError(f'{slug}/{name}: pose reference count changed')
        clips[name]={'pose_ious':entry['after_pose_ious'],'pose_iou_deltas':entry['pose_iou_deltas'],
                     'dropped_pose_indices':entry['dropped_pose_indices'],
                     'xml_pass':entry['xml']['pass'],'xml_keyframes':entry['xml']['keyframes'],
                     'blender_pass':entry['blender_action']['pass'],'blender_sampled_frames':entry['blender_action']['sampled_frames'],
                     'max_world_vertex_error_studs':entry['blender_action']['max_world_vertex_error_studs'],
                     'walk_slide':entry['walk_slide'],'pass':entry['pass'],
                     'markers':entry['xml']['markers'],'duration':report['duration'],
                     'artifacts_regenerated_after_model':True,
                     'artifact_paths':[str(p.relative_to(folder)) for p in artifacts]}
    result={'body':body,'method':'visual hull with skeleton labels, overlap, remesh, facets and palette/detail projection',
            'iou':{v:views[v]['iou'] for v in THRESHOLDS},'iou_thresholds':THRESHOLDS,
            'silhouette_pass':all(views[v]['iou']>=t for v,t in THRESHOLDS.items()),
            'triangles':model['triangles'],'objects':model['object_count'],'budgets':model['budgets'],
            'budget_pass':model['budget_pass'],'geometry_pass':model['geometry_pass'],
            'fbx_roundtrip':model['export_roundtrip_fbx'],'rig_contract_unchanged':contract,
            'loft_sources_unchanged':unchanged,'reference_calibration_unchanged':calibration_unchanged,
            'clip_jsons_unchanged':True,'clip_json_sha256':sources,
            'carve_inputs_sha256':{name:digest(folder/name) for name in ('carve.json','carve-details.json')},
            'grid_step_studs':settings['voxel_size'],'view_dilation_pixels':settings['dilation'],
            'master_art_pass':False,'master_art_notes':[
                'Visual hull recovers silhouettes but leaves overly flat volumes and simpler plate relief than the master.',
                'Head/neck shapes, material boundaries, glow continuity, weapon and claw presentation remain approximate.',
                'Master camera is estimated and uses existing idle pose; original master camera and exact pose are unavailable.'],
            'compare_master':str((folder/'compare-master.png').resolve()),
            'reference_consistency':read(folder/'reference-consistency.json'),
            'animations':clips,'animation_count':len(clips),
            'dropped_clips':[n for n,c in clips.items() if c['dropped_pose_indices']],
            'native_studio_verified':False,'accepted':False,
            'exports_sha256':{suffix:digest(folder/f'Alien_{body}.{suffix}') for suffix in ('blend','fbx','glb')}}
    (folder/'carve-acceptance.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
    lines=[f'# {body}: visual-hull rebuild', '', '**Exported build; full visual acceptance is NOT met.**', '',
           'Source: `tmp/codex-briefs/alien-carve.md`, `carve.json`, `carve-details.json`, and the calibrated `refs/` images.', '',
           f"- {model['triangles']:,} / 7,000 triangles; {model['object_count']} / 64 single-material objects.",
           f"- FBX round-trip: {model['export_roundtrip_fbx']['pass']}; maximum bounds error {model['export_roundtrip_fbx']['max_bounds_error_studs']:.9g} studs.",
           '- Original loft build.py, segments.json, reference calibration, 15 joint positions, equipment binding and attachments preserved.',
           '- All clip JSONs are SHA-256 unchanged. No Studio, upload, commit or runtime acceptance.', '',
           '| View | IoU | Required | Result |','|---|---:|---:|---|']
    for v,t in THRESHOLDS.items():lines.append(f"| {v} | {views[v]['iou']:.6f} | {t:.2f} | {'PASS' if views[v]['iou']>=t else 'FAIL'} |")
    lines += ['', '[Master | carved render](compare-master.png), '+f'[master-angle beauty](beauty-{body}-master-angle.png).',
              'The master comparison still fails: broad flat hull surfaces, simplified head/neck anatomy, plate relief, glow and fine weapon/claw details remain different.',
              'The render uses unchanged idle time zero; the exported model remains in T-pose. See `master-camera.json` for the estimated angle.', '',
              f"Calibrated front/back reference IoU: {result['reference_consistency']['front_back_calibrated_iou']:.6f}. "
              f"The upper bound on meeting the same front/back IoU is {result['reference_consistency']['maximum_equal_front_back_iou_bound']:.6f}."]
    if slug=='lancer':lines.append('Thus the fixed Lancer masks cannot both reach 0.92. This does not establish that the delivered mesh is an optimum.')
    lines += ['', '| Clip | XML keys | Blender frames | Pose IoUs (original reference order) | Drops (zero-based indices) |',
              '|---|---:|---:|---|---|']
    for name,c in clips.items():
        lines.append(f"| {name} | {c['xml_keyframes']} | {c['blender_sampled_frames']} | "+', '.join(f'{v:.6f}' for v in c['pose_ious'])+f" | {c['dropped_pose_indices']} |")
    walk=clips['walk']['walk_slide']
    lines += ['', f"Walk mean slide: {walk.get('average_studs_per_second')} studs/s; peak {walk.get('max_studs_per_second')}; gate pass: {walk['pass']}. "
              f"Minimum sampled foot z: {walk.get('minimum_foot_z')} studs.",
              'Clip poses were not retuned to hide geometry regressions. Any pose IoU decrease is listed above and in `carve-animation-audit.json`.', '',
              'Evidence: `carve-acceptance.json`, `carve-report.json`, `mesh-report-'+body+'.json`, `compare.json`, `anims/*-report.json`, and `carve-animation-audit.json`.', '',
              'Replay: `python -B assets/models/aliens-v2/kit/rebuild_carved.py '+slug+'` (build, run_anim.py all, master comparison and animation audit).',
              'After all bodies finish, run `python -B assets/models/aliens-v2/kit/finalize_carve.py` to regenerate this report.',
              'Older delivery-audit.json or review-final.json files refer to preceding loft iterations; carve-acceptance.json is the current delivery record.', '']
    (folder/f'README-{body}.md').write_text('\n'.join(lines),encoding='utf8')
    print('CARVE ACCEPTANCE',body,json.dumps({k:result[k] for k in ('iou','triangles','objects','silhouette_pass','animation_count','dropped_clips','accepted')}),flush=True)
    return result


if __name__=='__main__':
    results={slug:finalize(slug) for slug in ('scythe','brute','lancer')}
    (ROOT/'kit/carve-delivery.json').write_text(json.dumps(results,indent=2)+'\n',encoding='utf8')

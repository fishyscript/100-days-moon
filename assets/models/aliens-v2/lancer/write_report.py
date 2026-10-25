"""Write the local delivery README from the final measured audit."""
import json,hashlib
from pathlib import Path
F=Path(__file__).resolve().parent
d=json.loads((F/'delivery-audit.json').read_text())
status=lambda b:'PASS' if b else 'FAIL'
lines=[
'# Lancer v2 build and animation handoff',
'',
'**Exported artifact set; exact 1-to-1 visual acceptance is NOT met.** The top silhouette and several pose overlays remain below the brief thresholds. The master also retains visible differences listed below. Do not treat file validity as art approval.',
'',
f"File / rig / motion gates: **{status(d['file_and_rig_gate_pass'])}**. Numerical visual gates: **{status(d['visual_gate_pass'])}**. Full acceptance: **{status(d['full_acceptance_pass'])}**.",
'',
'Only `assets/models/aliens-v2/lancer/` was authored. Kit, source references, scythe and brute folders were not edited. No commit, Studio run, import, upload or publish was performed. These are headless Blender and offline serialization checks.',
'',
'## Model measurements',
'',
'Source: [compare.json](compare.json), [mesh report](mesh-report-Lancer.json), [rig](rig-Lancer.json), [strict delivery audit](delivery-audit.json). Final model build ran without `--quick`.',
'',
'| Rest view | IoU | Required | Result |',
'| --- | ---: | ---: | --- |',
]
for view in ['front','left','back','top']:
    r=d['rest_views'][view];lines.append(f"| {view} | {r['iou']:.6f} | {r['threshold']:.2f} | {status(r['pass'])} |")
lines += ['',
f"- Triangles: **{d['triangles']:,} / 6,000**. Single-material mesh objects: **{d['objects']} / 40**. Geometry and budget checks: {status(d['geometry_pass'] and d['budget_pass'])}.",
f"- FBX reimport: **{status(d['fbx_roundtrip']['pass'])}**, retaining names, object count, triangle count, one material per object and bounds. Maximum bounds error: {d['fbx_roundtrip']['max_bounds_error_studs']:.10f} studs.",
f"- Rest height: {d['rest_height']:.6f} studs. Soles: z={d['rest_soles_z']:.9f}. Rest pose remains a T-pose.",
f"- Fifteen R15 parts and fifteen joints; root center `[0, 0, 3.909375]`, size `[2, 1, 2]`; HipHeight {d['hipHeight']:.6f}. Coordinates here are Blender X-right / -Y-front / Z-up.",
'- Five left-hand claws, three forward toes per foot, two principal crown tips, three inferred pairs of smaller nape tips, two visor eyes, one back-sac assembly with lower aperture, five cannon ribs. The master exposes about five rib faces; unseen circumference topology is inferred.',
'- `CannonHandle` follows `RightLowerArm`; tiny `RightHand` muzzle-cap keeps the 15-part contract. Exactly one `Muzzle` attachment points down the -X barrel. RightWrist stays zero through all clips so the cap remains fused.',
'',
'## Animation checks',
'',
'Source: six `anims/*-report.json` files, re-parsed `.rbxmx` files, [motion audit](motion-audit.json), and [delivery audit](delivery-audit.json). Pose threshold is 0.65 per reference. Slide applies only to walk.',
'',
'| Clip | Seconds | Loop / priority | Marker | Reference IoUs | Pose gate |',
'| --- | ---: | --- | --- | --- | --- |',
]
for name,c in d['clips'].items():
    markers=', '.join(f"{m['name']} @ {m['time']:.2f}" for m in c['markers']) or 'none'
    ious='; '.join(f"{r['image'].removeprefix('pose-').removesuffix('.png')} {r['iou']:.6f}" for r in c['pose_ious'])
    lines.append(f"| {name} | {c['duration']:.2f} | {'yes' if c['loop'] else 'no'} / {c['priority']} | {markers} | {ious} | {status(c['pose_gate_pass'])} |")
w=d['clips']['walk']['walk_slide']
lines += ['',
f"All six XML files re-parse: **{status(all(c['xml_reparse_pass'] for c in d['clips'].values()))}**. All six Blender evaluated-action checks: **{status(all(c['blender_action_validation']['pass'] for c in d['clips'].values()))}**. All four looping clips have identical first/last joint values (maximum seam difference 0). Attack recovers to the idle-start pose.",
'',
f"Walk at {w['walk_speed']} studs/s: **{w['average_studs_per_second']:.9f} studs/s average slide**, target <0.3; peak {w['max_studs_per_second']:.9f}. There are {w['stance_samples']} measured stance intervals at {w['sample_fps']} Hz; minimum foot z {w['minimum_foot_z']:.9f}. The gate is an average, not a maximum-speed bound.",
'',
'`toolHold` activates exactly Waist, Neck, LeftShoulder, RightShoulder, LeftElbow, RightElbow, LeftWrist and RightWrist. Root and leg pose weights are zero in XML. It is a partial Action layer intended to play over Movement walk. Its standalone full-body side overlay is still scored and reported as a failure; inactive legs were not added to inflate that result.',
'',
'Attack keeps one staggered stance from 0.18 through 0.61 s, with short foot lifts when bracing and recovering. The previous independent reference fits swapped front/back legs; that source defect was corrected. Jump uses denser samples to prevent interpolation through the floor. The independent motion check samples at 240 Hz with a 0.002-stud numerical tolerance:',
'',
'| Clip | Minimum foot z, studs | Floor check |',
'| --- | ---: | --- |',
]
for name,m in d['continuous_motion_audit'].items():
    if isinstance(m,dict):lines.append(f"| {name} | {m['minimum_foot_z']:.9f} | {status(m['floor_pass'])} |")
lines += ['',
'Saved Blender actions also received an independent 120-Hz foot-motion check against the authored curves; attack/toolHold additionally check the supporting hand. The kit\'s original 30-Hz bake introduced between-frame deviations in some clips, so `verify_blender_motion.py` rebakes those Actions on the already validated XML sample timeline. The original and final measurements are retained in [blender-motion-audit.json](blender-motion-audit.json); all final checks pass. This helper stays local; the kit is unchanged.',
'',
'## Remaining visual differences',
'',
'- **Top view fails.** Outer leg/foot depth, overhead toe occlusion, crown taper and sac depth do not reproduce the generated top reference. Front/back/left elevation agreement was retained. All views use the same mesh; top uses the same 0.005625 studs/pixel scale as the front arm span. The authored mesh uses soft side/top contour constraints, not separate per-view versions.',
'- **Master is not reproduced 1-to-1.** The head remains a more angular wedge with simpler cheek/jaw edges; neck striations, overlapping shoulder/chest/back enclosure facets, hand-back detail, cannon-rib layering and toe shapes remain simplified. Shin/hock, instep and forearm guard shells are present, but their separation and faceting are less detailed than the master. These are model limitations, not passed acceptance checks.',
'- **Fire reach and fall pose remain approximate.** Rigid rest-length limbs do not match every generated pose contour; fire extends the depicted cannon farther, and fall has different crest inclination, leg spacing and near/far arm presentation. Failed numbers remain in the table. Additional art/pose refinement would still be needed.',
'- **Walk silhouettes remain below 0.65.** The authored gait preserves rigid segment lengths, planted contact and 10-stud/s travel. Contact/passing limb placement, foot yaw/occlusion and cannon counter-swing still differ from the drawings. The slide pass does not imply a reference match.',
'- **Aim side remains below 0.65.** The source side drawing includes a spread lower-body stance and different cannon foreshortening. An upper-body-only clip leaves legs at rest in the standalone overlay. The front/side drawings also disagree; no lower-body channels were added to toolHold.',
'- The reference handoff itself warns that exact common-geometry acceptance was never established: mirrored front/back silhouette IoU about 0.832, changing plate/crest/sac contours, non-identical orthographic cameras, and pose head-span ratios 0.87240–1.14995. See [reference notes](../../../concepts/aliens-2026-10-24/lancer/notes.md). These inconsistencies explain some compromises but do not turn this build’s failed gates into passes.',
'',
'## Files and replay',
'',
'- Model: [Alien_Lancer.blend](Alien_Lancer.blend), [FBX](Alien_Lancer.fbx), [GLB](Alien_Lancer.glb).',
'- Model sources: `build.py`, `body.json`, `segments.json`, `joints.json`, `anatomy.json`; `author_body.py` regenerates measured configuration.',
'- Animation sources and exports: `anims/{idle,walk,attack,jump,fall,toolHold}.{json,rbxmx,blend}`. Each Blender file contains its named Action. JSON is the authoritative authored curve source.',
'- Evidence: `compare.json`, four `compare-*.png` / `overlay-*.png`, four rest beauties, `sheet-Lancer.png`, two posed beauties, twelve animation strips, thirteen current pose comparison/overlay pairs, six clip reports, `delivery-audit.json`, `motion-audit.json` and `delivery-files.json`.',
'- Local helpers: `author_anims.py`, `apply_fits.py`, `fit_poses.py`, `refine_fits.py`, `ground_fits.py`, `stance_fits.py`, `support_hand.py`, `cache_mesh.py`, `pose_beauty.py`, `audit_motion.py`, `verify_blender_motion.py`, `audit_delivery.py`, `review_sheets.py`, `write_report.py`. Approximate low-resolution fitting scores are not final acceptance metrics.',
'- `refs/` holds byte-identical copies of the four T-pose and thirteen pose images. Their SHA-256 equality check passes. Logs, fit history and runtime caches are contained in this folder.',
'',
'From the repository root, rebuild the delivered authored sources with:',
'',
'```powershell',
'python -B assets/models/aliens-v2/kit/run.py lancer',
'python -B assets/models/aliens-v2/kit/run_anim.py lancer all',
'```',
'',
'The final full model run passed structural checks. The full six-clip run passed serialization/action/slide checks; attack, jump and toolHold then received targeted re-exports for interpolation and 3D supporting-hand corrections. To regenerate animation JSON, run `author_anims.py`, then `apply_fits.py`, then `support_hand.py` once with Blender\'s bundled Python (numpy required); the current `pose-fits.json` records the fitted poses. Do not apply fit offsets twice to already fitted sources.',
'After using the kit animation exporter, run `verify_blender_motion.py` inside headless Blender via the kit `run.launch` helper to reproduce the dense saved Action correction. Run `audit_motion.py`, `audit_delivery.py` and `write_report.py` with Blender’s bundled Python for the final reports.',
'',
'Visual review covers every rest beauty, rest comparison/overlay, all clip strips and all thirteen final overlays. No native Roblox animation blending, collision behavior or mobile playtest is claimed.',
'',
]
(F/'README-Lancer.md').write_text('\n'.join(lines),encoding='utf-8')
files=[]
for p in sorted(F.rglob('*')):
    if p.is_file() and '.runtime' not in p.parts and p.name!='delivery-files.json':
        files.append({'path':str(p.relative_to(F)).replace('\\','/'),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
(F/'delivery-files.json').write_text(json.dumps(files,indent=2)+'\n')
print('Wrote README-Lancer.md and delivery-files.json; visual acceptance remains explicit.')

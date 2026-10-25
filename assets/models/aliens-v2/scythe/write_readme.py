"""Keep the delivery README tied to measured final artifacts, including failures."""
import json
from pathlib import Path
F=Path(__file__).resolve().parent;d=json.loads((F/'delivery-audit.json').read_text());m=d['model']
lines=['# Scythe v2 — authored model and animation delivery','',
'**Status: exported, but NOT accepted as a 1:1 visual reconstruction.** See the failed gates below. Successful file/rig validation does not establish art or native Roblox acceptance.','',
'Scope: this folder only. No kit, brute, lancer, game source, Studio, upload, commit or published-place changes.','',
'## Measured model checks','',
f"- {m['triangles']:,} / 6,000 triangles; {m['objects']} / 40 single-material mesh objects.",
f"- Rig: 15 rigid R15 parts, 15 joints; SwordHandle on RightLowerArm. Validation: {d['rig']['pass']}.",
f"- Geometry gate: {m['geometry_pass']}; FBX round-trip: {m['fbx_roundtrip']['pass']} (maximum bounds error {m['fbx_roundtrip']['max_bounds_error_studs']:.9g} studs).",
f"- Root center: [0, 0, 3.57]; size [2, 1, 2]; HipHeight {m['hipHeight']:.3f}; lowest mesh z {m['bounds_min'][2]:.9g}. Rest file remains a T-pose.",'',
'| View | IoU | Required | Result |','|---|---:|---:|---|']
for view,r in d['views'].items():lines.append(f"| {view} | {r['iou']:.6f} | {r['target']:.2f} | {'PASS' if r['pass'] else 'FAIL'} |")
lines+=['','Evidence: [compare.json](compare.json), [mesh report](mesh-report-Scythe.json), [rig](rig-Scythe.json), [combined audit](delivery-audit.json).','',
'## Clip checks','',
'| Clip | Seconds | Loop / priority | Marker | Pose IoUs (reference order) |','|---|---:|---|---|---|']
for name,r in d['clips'].items():
    marker=', '.join(f"{x['name']} @ {x['time']:.2f}" for x in r['markers']) or '—'
    scores=', '.join(f"{p['iou']:.6f}{'' if p['pass'] else ' FAIL'}" for p in r['pose_references'])
    lines.append(f"| {name} | {r['duration']:.2f} | {r['loop']} / {r['priority']} | {marker} | {scores} |")
lines+=['','Required pose IoU is 0.65 **per image**, not the average. Reference order: idle left/front; walk contact-left/passing-left/front; attack windup/strike/follow-left; jump crouch/air-left; fall-left.','']
for name,r in d['clips'].items():
    lines.append(f"- `{name}`: XML re-parse {r['xml_reparse_pass']}; Blender action evaluation {r['blender_action_pass']}; loop endpoint {'PASS' if r['loop_endpoint_pass'] else 'not a loop' if not r['loop'] else 'FAIL'}; 120 Hz minimum foot z {r['minimum_foot_z_120hz']}.")
w=d['clips']['walk']['walk_slide']
lines += ['',f"Walk: speed {w['walk_speed']} studs/s; mean slide **{w['average_studs_per_second']:.6f}** studs/s (required <0.3), peak {w['max_studs_per_second']:.6f}; {w['stance_samples']} stance intervals at {w['sample_fps']} Hz. Per-foot: {w['feet']}. Ground minimum in kit test: {w['minimum_foot_z']:.9g}.",'',
'Endpoint equality and sampled interpolation checks are offline evidence. The kit checks 30 fps Blender evaluated vertices and XML interpolation probes, while the additional audit samples motion at 120 Hz. They do not establish native Roblox interpolation, touch readability, or runtime acceptance.','',
f"Additional sampled contact check: {d['sampled_contact_check']}. File/rig gates: {d['file_and_rig_gates_pass']}; combined mechanical gates: {d['mechanical_gates_pass']}; numeric visual gates: {d['visual_gates_pass']}; master art review: **FAIL**. Overall 1:1 acceptance: **False**. Angular motion values in the JSON are diagnostic, not an automatic smooth-motion gate.",'',
'Independent reviewer sampling at 480 Hz found minimum foot z of -0.007535 studs for attack, -0.000218 for jump, and -0.003249 for walk, all within the stated 0.01-stud tolerance. This is sampled toleranced contact, not a guarantee of zero continuous penetration. No Euler branch-wrap jumps were found. See [review record](review-final.json).','',
'## Inventory and remaining visual differences','',
'- Authored inventory: five graduated dorsal bone spines; three left-hand bone claws; three front bone toes on each foot; one continuous crimson eye region, two jaw prongs and ten small teeth; chest crystal, layered chest/abdomen/shoulder/forearm/thigh/shin armour; one fused forearm crescent and crimson channel. The small right hand remains tucked inside the blade arc. No tail, wings or extra weapon.',
'- **Top view remains unmatched.** Head/foot/dorsal-spine depths and projected blade thickness do not reconcile with the side image. Top uses the front span scale (6.6/900 studs/pixel), not standing height. Local fitting is still approximate; reference inconsistency is not a passing result.',
'- **Master art remains approximate.** Neck tendon flow and the visible basal seam in the posed beauty, crown/cheek proportions, armour facet layout, toe knuckles and the blade cross-section differ. The added posed beauty is a review image, not visual approval.',
'- **Action pose failures remain.** Generated poses change limb proportions, torso yaw and blade shape. In particular, the windup reference bends the blade around a wrist-like junction although the contract fuses it to the forearm. The exported weapon stays rigid. The attack, crouch, airborne tuck and walk silhouettes still need art refinement wherever the table says FAIL.',
'- Jump uses shortest-rotation in-betweens baked at 120 Hz to avoid the long Euler twists found during review. Attack contact is grounded at the same rate, and recovery has no endpoint Euler reset after unwrapping. These corrections preserve rigid parts; they do not resolve the failed pose matches.',
'- Walk prioritizes measured foot contact at 12 studs/s. Its cadence/stride and arm silhouettes do not exactly reproduce the pose illustrations. First/last loop states are identical, but visual motion acceptance remains unconfirmed.',
'- The source notes report front/back mirror IoU 0.880921 and non-rigid pose inconsistencies. See [reference notes](../../../concepts/aliens-2026-10-24/scythe/notes.md); these limits were not concealed or warped away.',
'- **Axis wording conflict:** the shared kit writes `Right +X` in rig metadata, while its front camera uses screen-right +X. This model places the anatomical right weapon at negative Blender X (image-left), which maps to positive Roblox X through the required `(-Bx, Bz, By)` conversion. Geometry was not blindly mirrored. Resolve the shared wording with the kit/installer owner before integration.',
'', '## Files and rebuilding','',
'Authoritative editable sources: `body.json`, `segments.json`, `build.py`, `refs/` and the five `anims/<clip>.json` files. `author.py` regenerates segment definitions; animation author/fit/polish scripts document the authoring iterations. The delivered clip JSONs are the final animation sources; rerunning only `author_anims.py` resets them to seed poses.','',
'Native model exports: `Alien_Scythe.blend`, `.fbx`, `.glb`; `rig-Scythe.json`, `mesh-report-Scythe.json`, `compare.json`; `beauty-Scythe-*.png`, `sheet-Scythe.png`, and all four `overlay-*.png` / `compare-*.png` pairs.','',
'Each clip has `.json`, `.rbxmx`, `.blend`, `*-report.json`, front/left eight-frame strips, and pose comparison/overlay pairs in `anims/`. `delivery-audit.json` combines mechanical and visual gates and hashes the final source files.','',
'Body-local helpers merge material groups, refine rigid poses and contacts, cache mesh data for local previews, and produce this report. Shared kit files were not edited.','',
'From repository root:','',
'```powershell',
'python -B assets/models/aliens-v2/kit/run.py scythe',
'python -B assets/models/aliens-v2/kit/run_anim.py scythe all',
'python -B assets/models/aliens-v2/scythe/local_run.py cache_scene.py',
'& "C:\\Program Files\\Blender Foundation\\Blender 4.4\\4.4\\python\\bin\\python.exe" -B assets/models/aliens-v2/scythe/audit_delivery.py',
'python -B assets/models/aliens-v2/scythe/write_readme.py',
'```','',
'The model launcher overwrites this README with its short model-only summary, so regenerate this report last. Full-quality model build and all-clip export were run for delivery. No dependency installation was needed.','',
'Requirements: [approved spec](../../../../docs/specs/alien-remake.md), `tmp/codex-briefs/alien-build-v2.md`, `tmp/codex-briefs/alien-rig2-schema.md`, and [kit workflow](../kit/README.md).']
(F/'README-Scythe.md').write_text('\n'.join(lines)+'\n',encoding='utf8')
print('README-Scythe.md updated from final audit; visual failures explicitly retained.')

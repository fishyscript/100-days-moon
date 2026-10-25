"""Write the readable report from the final verified artifacts."""
import hashlib,json
from pathlib import Path
HERE=Path(__file__).resolve().parent
r=json.loads((HERE/'delivery-report.json').read_text())
lines=['# Brute v2 — build and animation handoff','',
'Status: built and exported, but **not accepted as a 1:1 match**. The visual gates listed below remain authoritative even where a kit report says `pass: true`. Kit animation pass covers XML/action/slide checks; it does not include pose-IoU or artistic acceptance.','',
'All work is contained in this `brute/` folder. The shared kit and the scythe/lancer folders were not edited. No Roblox Studio, upload, publish or commit was performed.','',
'## Model verification','',
f"{r['triangles']:,} / 6,000 triangles; {r['objects']} / 40 mesh objects. Budget and geometry checks: **pass**. Exactly 15 rigid parts and 15 joints. Each exported mesh uses one of the six palette materials. `ClubHandle` belongs to `RightHand`.",'',
'| View | IoU | Required | Result |','|---|---:|---:|---|']
for n,v in r['model_views'].items():lines.append(f"| {n} | {v['iou']:.6f} | {v['minimum']:.2f} | {'PASS' if v['pass_gate'] else 'FAIL'} |")
lines+=['',f"FBX round-trip: **pass** for object count, names, triangles, single material and bounds; maximum bounds error {r['fbx_roundtrip']['max_bounds_error_studs']:.9g} studs.",'',
'Rest pose is a T-pose. Root center `[0, 0, 2.9032]`, size `[2, 1, 2]`, HipHeight `1.9032`; rest sole minimum is zero. Nominal height is 7.6 studs; exported vertex bounds height is approximately 7.6051 studs.','',
'Inventory: six dorsal bone spines, two tusks, two crimson eyes, seven small seam teeth, four left-hand claw tips, three bone toes per foot, one separate club with five crimson crystal lobes, three bone casing prongs, shaft and pommel. Feature names before part/material batching are in `feature-inventory.json`.','',
'Source: `mesh-report-Brute.json`, `rig-Brute.json`, `compare.json`, `feature-inventory.json` and the final full `build.log`.','',
'## Clip verification','',
'| Clip | Seconds | Loop / priority | Marker | Pose IoUs in reference order |','|---|---:|---|---|---|']
for n,c in r['clips'].items():
    marker=', '.join(f"{m['name']} @ {m['time']:.2f}" for m in c['markers']) or '—'
    scores=', '.join(f"{v['iou']:.6f}{'' if v['pass_gate'] else ' FAIL'}" for v in c['pose_references'])
    lines.append(f"| {n} | {c['duration']:.2f} | {'yes' if c['loop'] else 'no'} / {c['priority']} | {marker} | {scores} |")
lines+=['','Every listed pose requires IoU ≥ 0.65. Reference order: idle front/left; walk contact-left/passing-left/front; attack windup/strike/follow-through; jump crouch/air; fall left.','',
'All five `.rbxmx` files reparse and match the **current** source JSON. Evaluated Blender actions pass the kit world-vertex comparison. All three looping clips have identical endpoint transforms. Attack ends at idle; Strike remains exactly 0.80 s in the 1.65 s attack. These are offline checks, not native Roblox playback proof.','']
w=r['clips']['walk']['walk_slide']
lines+=[f"Walk at 9 studs/s: average planted-foot slide **{w['average_studs_per_second']:.9g} studs/s**, maximum {w['max_studs_per_second']:.9g}; required average < 0.3. {w['stance_samples']} stance samples at {w['sample_fps']} Hz, with samples on both feet.",'',
'An additional geometry audit (1,000 Hz attack; 240 Hz other clips) records ground clearance and grip drift in `delivery-report.json`:','',
'| Clip | Lowest foot z | Lowest club z |','|---|---:|---:|']
for n,c in r['clips'].items():
    g=c['minimum_geometry_z'];foot=min(g['LeftFoot']['z'],g['RightFoot']['z'])
    lines.append(f"| {n} | {foot:.6f} | {g['ClubHandle']['z']:.6f} |")
g=r['clips']['attack']['support_grip']
lines+=['',f"Attack support palm-to-shaft error during 0.32–1.22 s: maximum **{g['max_studs']:.6f} studs**, mean {g['mean_studs']:.6f}. The club remains rigidly attached to RightHand; LeftHand follows a second grip target on the same shaft. Small sub-key interpolation residuals remain.",'',
'## Unmatched and inferred details','',
'- **Left silhouette fails 0.85.** The generated side reference places the far club behind the otherwise shared T-pose arm plane. This build keeps the club in the right fist. Head/neck/back contours, spines and toe/shin profiles also contribute; the source inconsistency does not explain every modeling error.',
'- **Master appearance is approximate.** The head/jaw is still more angular and elongated, shoulder caps more upright, fingers/claws less articulated, crystal cluster simpler, and waist flesh more exposed than the master. The idle club points more downward instead of crossing the body. Crown slope and tusk size were revised, and the chest fissure now follows the armor surface continuously, but these changes are not 1:1 art approval.',
'- **Failed pose scores remain failed.** The walk references disagree about stride, trailing-foot lift and arm swing. The overhead windup is oblique and has different limb/club proportions. The airborne image separates the legs and exposes more torso/arm surfaces than a strict side projection. The fixed rigid rig and pose choices here also remain imperfect; no claim is made that the targets are mathematically impossible.',
'- Camera registration changes only each pose image horizontal origin. Standing scale stays 0.0076 studs/pixel; pose ground row stays 1317. All four copied turnaround PNGs are byte-identical to the inputs. Background threshold 65 excludes the pale gradient rather than repainting the creature. `camera-registration.json`, `pose-refinement.json` and `leg-refinement.json` preserve the fitting diagnostics; their scores are low-resolution exploratory scores, not final acceptance.',
'- Surface-painted material islands have open boundaries, as allowed by the kit geometry checker. Crimson fissures use surface ribbons; they are not solid carved cracks. Hidden surfaces, hand gripping details and some rear plates are inferred. Native import, animation blending, collision behavior and mobile performance remain untested.','',
'Independent offset-1,000-Hz review also found a brief first-2-ms attack interpolation residual (about 3.07 degrees at the right hand), despite removal of the large wrist flips. Support grip residual was 0.01495 studs maximum; dense audit values below use a different sampling phase. The attack is densely baked (1,023 exported keyframes, about 14.2 MB XML); runtime import and any key reduction still need separate verification.','',
'Reference authority: `assets/concepts/aliens-2026-10-24/brute/master.png`, the four T-pose PNGs, `weapon.png`, the pose PNGs, and that folder\'s `notes.md`. The reference notes already identify non-orthographic views and incompatible generated proportions.','',
'## Deliverables and reproduction','',
'- `Alien_Brute.blend`, `.fbx`, `.glb`; `rig-Brute.json`; `mesh-report-Brute.json`.',
'- `anims/{idle,walk,attack,jump,fall}.json`, `.rbxmx`, `.blend`, per-clip reports, front/left strips and all 11 pose overlays/comparisons.',
'- `compare.json`, four turnaround overlays/comparisons, kit beauty renders and `sheet-Brute.png`; brighter posed review in `beauty-Brute-master.png` and `beauty-Brute-idle-{front,left}.png`.',
'- `delivery-report.json` includes explicit visual gates, dense audit, source hashes and reference-copy checks. `file-manifest.json` lists retained files and hashes.',
'- Local sources: `build.py`, `body.json`, `segments.json`, `joints.json`. The delivered animation JSON files are the authoritative editable clips. `sources-before-constraints/` and `constraint_clips.py` reproduce the final constrained clips. `setup_sources.py`, `author_anims.py`, `fit_pose_cameras.py`, `refine_poses.py` and `refine_leg_poses.py` are earlier authoring/refinement stages; running them resets or changes the delivered snapshot.','',
'From the repository root:','',
'```powershell',
'python -B assets/models/aliens-v2/kit/run.py brute',
'python -B assets/models/aliens-v2/kit/run_anim.py brute all',
'```','',
'The full build rewrites this README with the kit summary. After rebuilding, run the local `audit_delivery.py` through `kit.run.launch`, then `python -B assets/models/aliens-v2/brute/closeout.py` to refresh this detailed report. The same local launch mechanism runs `constraint_clips.py` or `render_review.py`; it keeps Blender caches/logs inside brute.','',
'No new dependencies were installed. Blender 4.4.3 and the supplied kit performed the exports. Temporary cleanup messages (`Unable to delete file`) occurred after successful Blender runs; the export/roundtrip and current-source XML checks above are the completion evidence.']
(HERE/'README-Brute.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
manifest={str(p.relative_to(HERE)).replace('\\','/'):dict(bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest()) for p in sorted(HERE.rglob('*')) if p.is_file() and '.runtime' not in p.parts and '__pycache__' not in p.parts and p.name!='file-manifest.json'}
(HERE/'file-manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(f'REPORT {len(manifest)} retained files; visual acceptance remains false')

# Technical reviews

## Fix pass review, 2026-10-20

Independent reviewer: GPT-6 Astra `grinder_review`, read-only source and image
inspection. This section supersedes the baseline counts below. Sources:
`build_grinder.py`, `compare-three-quarter.png`, `compare-front.png`, and the
master/front PNGs under `../../concepts/grinder-2026-10-19/`.

Findings addressed:

1. The front-derived 4.04 mouth cannot also have the master's much larger
   mouth/plinth ratio. Keep the requested mouth width; document the conflict
   and retain every regressed comparison.
2. Lower roof, rollers, floor and fittings together. The final supported
   assembly drops .20 while the casing shortens and feet/plinth stay put.
   Roof/tooth clearance .105 and floor/tooth clearance .165 are retained.
3. Extend the hose socket inward to overlap the housing, removing its gap.
4. Expose the drive cover and caps. The forward/outward cover adjustment and
   rounded rear profile make it visible in the master comparison.
5. Bridge the drive-to-motor coupling with a small charcoal connector.
6. Replace stale 5.50-mouth prose and multiply the pivot drop by MODEL_SCALE.

Final static reviewer verdict: no concrete blocking defect. The connector
overlaps drive cover and coupling; extended bearings connect cheeks and caps.
The runtime floor remains an unrotated box. Base collision top is 1.90,
below floor top 2.05, and housing collision starts behind the floor rear.

Final model budget: 11,950 triangles. Export roundtrip, animation/rest-pose
and file/hash results are generated separately in `mesh-report.json` and
`artifact-audit.json`. A technical pass does not mean exact visual identity:
the master improves, other view scores regress, and the inherited 0.92
all-view acceptance target remains unmet.

## Baseline review, before this fix pass

Reviewer: independent `grinder_review` agent, 2026-10-20.
Scope: `build_grinder.py`, `kit_grinder.py`, `run_grinder.py`, generated contract
metadata, reference parts and comparison evidence. No edits or Blender processes
were performed by the reviewer.

Initial findings and corrections:

1. The lowest motor slot was visible above the yellow retaining block.
   Moved its center to Z=3.62, placing the slot across Z=3.57–3.67 while the
   block spans Z=3.445–3.675. Source: `build_grinder.py`, motor construction.
2. Export checks verified origins but not the complete local-axis basis.
   The source now records every world matrix and compares it after each FBX
   and GLB import. Floor identity rotation and unit scale have explicit checks.
   Source: `build_grinder.py`, mesh reporting and roundtrip checks.
3. The remaining-differences report understated the substantial reconstruction
   mismatch. It now explicitly lists the lower casing, housing, mouth,
   roller detail, motor and other registration failures, separately from
   reference conflicts. Source: `build_grinder.py`, `differences` list.

The follow-up confirmed all three code corrections and found no obvious
critical remaining technical-contract defect. The tooth-band width change
from 0.30 to 0.36 does not change five-band/eight-tooth topology.

This is a static technical review, not an exactness approval. The later
finished artifact audit is `artifact-audit.json`; the model's visual acceptance
must be read from its actual per-view IoU and overlays in `compare.json`.

Final local mesh follow-up: the casing loops now have 13 corresponding
vertices. The return face at X=2.35 and the following shoulder face are planar,
removing the twisted quad. The inner top boundary remains within the floor
rectangle at Z=2.70, below the separate floor's Z=2.73 bottom. The reviewer found
no concrete defect in this correction. The resulting mesh has 11,854 triangles.
Source: `build_grinder.py`, casing construction; `mesh-report.json`.

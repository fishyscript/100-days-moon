# Fabricator - reference reconstruction / fix pass

**Status: built and export-verified; exactness gate not yet met. Not art-approved.**

## Geometry
- Bounds [-6.5, -3.55, 0.0] to [6.5, 3.4, 7.00967] studs.
- Dimensions [13.0, 6.95, 7.00967]; 14,866 triangles / 16,000; 75 single-material mesh objects.
- Collection `Fabricator`; +Z up, front -Y; model ground origin (0,0,0).
- Required `Runtime_FAB_BuildPlate_LunarSilver` is a 2.43-stud diameter charcoal disc, 0.25218 studs thick, top Z=2.31632. The thick charcoal rim is 3.78 studs across; its bright cyan ring and seven chunky steel clamps are separate single-material objects.
- Chamfered sand slab top Z=1.96140, with four corner bolts. The green body and plinth use a flat central bow and swept front shoulders traced from `view-top.png`, resolved against the master.
- Steeper pods, enlarged console housing, longer articulated links, larger pin caps, revised hoses, chamfered sand posts and charcoal caps, raised foot nests, and refreshed drawer/guards/lights/stripe.
- All palette materials and exact names inherited from `../shield-generator/palette.json`. No new colours.

## Comparison
| View | Before | After | Gate |
|---|---:|---:|---|
| front | 0.876507 | 0.789659 | BELOW 0.92 |
| back | 0.709028 | 0.811435 | BELOW 0.92 |
| left | 0.896088 | 0.733008 | BELOW 0.92 |
| right | 0.762331 | 0.736277 | BELOW 0.92 |
| top | 0.924885 | 0.940405 | PASS |
| three-quarter | 0.865010 | 0.884459 | BELOW 0.92 |

The comparison uses the same uniform scale/centering, calibrated .16/125 reference threshold, enclosed-hole handling, and transparent render alpha as before. No image warp, silhouette editing or camera cropping. Raw .09/112 results are also refreshed. Silhouette overlap does not establish detail matching.

Master priority, then front, then secondary views. Earlier sources, exports, comparisons and metadata are preserved in `before-fixpass/`. `master-frame-fit.json` records the current camera and explicit authored height scale 0.9340; every view renders the same mesh. `camera-fit.json` is the old silhouette-only diagnostic.

## Rig
Every role has one leader MeshPart and optional single-material children at an identical joint origin. Group leader parents form the articulated hierarchy. `pivots.json` extends MK1 object records with members, parent group, world axes, parent-local rest matrices, limits and poses. Rest angles are zero offsets. Angles below are degrees, translations studs, emission entries strengths.

| Group | Rest pivot XYZ | Parent | Joint and limits | Craft offset |
|---|---|---|---|---:|
| PlateGlow | (0.0, -0.7, 2.321) | - | emission  (0.12, 3) | 2 |
| Status1 | (2.05, -3.21, 1.2235) | - | emission  (0, 2) | 1.2 |
| Status2 | (2.05, -3.21, 1.3917) | - | emission  (0, 2) | 1.2 |
| Status3 | (2.05, -3.21, 1.5598) | - | emission  (0, 2) | 1.2 |
| PrintHead | (-0.16, 2.08, 6.594) | - | translation X (-2.55, 2.55) | 0 |
| PrintNozzleLight | (-0.16, 2.04, 5.6507) | PrintHead | emission  (0.12, 3) | 3 |
| ArmL_Turret | (-4.1, 1.08, 3.3344) | - | yaw Z (-25, 25) | 10.0 |
| ArmL_Upper | (-4.1, 1.08, 3.8761) | ArmL_Turret | hinge X (-30, 30) | 20.0 |
| ArmL_Fore | (-2.8812, 0.5755, 5.4811) | ArmL_Upper | hinge X (-45, 55) | -9.0 |
| ArmL_Tool | (-1.5048, 0.1801, 4.0784) | ArmL_Fore | hinge X (-40, 40) | -35.5 |
| WelderTip | (-0.6523, -0.0812, 3.8253) | ArmL_Tool | emission  (0.12, 3) | 3 |
| ArmL_Hose | (-4.7654, 1.3755, 3.736) | ArmL_Turret | endpoint_span  (0, 1) | 0 |
| ArmR_Turret | (3.75, 1.08, 3.6146) | - | yaw Z (-25, 25) | 10.0 |
| ArmR_Upper | (3.75, 1.08, 4.1563) | ArmR_Turret | hinge X (-30, 30) | -23.0 |
| ArmR_Fore | (2.5459, 0.916, 5.7506) | ArmR_Upper | hinge X (-45, 55) | -8.5 |
| ArmR_Tool | (1.6271, 0.8432, 3.9704) | ArmR_Fore | hinge X (-40, 40) | 40 |
| ArmR_Finger1 | (1.1488, 0.8294, 3.8897) | ArmR_Tool | hinge X (-5, 38) | 0 |
| ArmR_Finger2 | (1.0098, 1.0711, 3.6376) | ArmR_Tool | hinge X (-5, 38) | 0 |
| ArmR_Finger3 | (1.301, 0.5656, 3.5964) | ArmR_Tool | hinge X (-38, 5) | 0 |
| ArmR_Hose | (4.471, 1.1806, 4.0162) | ArmR_Turret | endpoint_span  (0, 1) | 0 |

The craft pose uses the same eight manual pin/palm landmarks in `arms-pose.png`, at fixed link lengths, with constraints for tool reach and actual elbow lift. RMS is **46.31 -> 36.89 pixels** in the 1536x1024 source, using the updated rest camera registration; RMS excludes constraint penalties. `pivots.json` records each residual, the rest fit and measured angles. Elbow rise from rest is **left 0.340, right 0.330 studs**. Both arms lift and reach inward. All 20 groups, parent relationships and numeric limits survive; rest pivots and shoulder local frames are refitted. The six arm hinge axes align with their modeled round bearings, verified from pin-cap geometry.

`anim-check.png` is rendered from actual keys at 1/9/17/25: rest, craft/pulse, craft/fingers closing/head slide, rest. Keyframes/actions and demo materials are removed before save. Hoses use endpoint-following CFrame plus local-Z span scaling; all 25 sampled frames assert coincident endpoints. Metadata includes their endpoint parent-local coordinates, rest length and scale formula. This requires that extra presentation handling in the game; no game implementation is supplied.

## Markers
`markers.json`: HoverPart Blender position (0, -0.7, 4.01632); Roblox position (0, 4.01632, 0.7). Roblox size 2.5 x 2.8 x 2.5; Blender size 2.5 x 2.5 x 2.8. Bottom Z=2.61632, exactly 0.3 above the plate. Seven updated collision boxes avoid HoverPart. Console face prompt and the front camera at 10 degrees elevation target the new hover centre. Markers are metadata, not exported visible meshes.

## Remaining visible differences
- Exact reference matching is not achieved. The master, front and secondary projections disagree; the master drives the authored proportions and camera.
- The gantry width and print-head position are refitted to the master; the beam slope, post profiles and head details remain approximate.
- The plate is now thick and mounted on a raised sand slab, but the slab corner trajectories, plate position and ellipse remain offset from the master.
- Seven chunky steel clamps follow the master's front-central phase. Their individual positions and widths are approximate; the top reference uses a different phase.
- The console's screen tilt and housing profile, pod front transitions, three-slot vent frame and orange-band trajectory still differ in detail.
- The rigid hinge axes align with the visible bearing axes. Green-link depth, pin proportions and hidden joint details remain inferred from inconsistent projections.
- Both craft arms lift and reach inward at fixed lengths. The sand forearms remain flatter than the pose reference, especially on the right. Elevated tool working positions are toward the rear half/outer plate, rather than tightly over the central disc. The right elbow and shoulder retain the largest pose residuals.
- Gripper fingers have three separate knuckle pivots; their curl, thickness, spacing and tool-tip orientation remain approximate.
- Hose bows and collars differ from the source, and animation still requires endpoint-following orientation plus local-Z span scaling.
- Foot nests are taller, but their polygonal profiles, the front drawer depth, guard shapes, fastener sizes and panel seams are not exact traces.
- The master cannot establish the hidden back and left surfaces. Those service panels follow the secondary views and remain visibly inconsistent with some orthographic silhouettes.
- The inherited MK1 palette is unchanged. Clean PBR shading, orange/yellow intensity and cyan emission do not reproduce the concept's texture grain, bloom and highlights.

## Rebuild
```powershell
python -B assets/models/fabricator/run_fabricator.py
```
`--quick --master-preview`: two 512 px, 8-sample previews in `.runtime/`. `--quick --compare-only`: six comparison previews. Full build: 800 px, 32 samples, including animation. All use two CPU threads, no denoising, factory startup and background mode. `--geometry-only` skips evidence refresh and must not be used as final visual proof. Runtime/config/temp/log files stay here. `gen_kit.py` is imported read-only and its SHA-256 is checked against the baseline. Bytecode writes are disabled.

## Export verification
`Fabricator.blend`, `Fabricator.fbx`, `Fabricator.glb`. MK1 export flags exactly retained: FBX -Y forward/Z up, unit scale disabled; GLB standard Y up. Both fresh reimports check every object name/count, triangles, bounds, origins, material names, one material, parents, full world/parent-local transforms and no actions. Saved blend is reopened to verify all 75 rest matrices and no animation or modifiers. Print-head end-of-travel clearance from sand posts and rail end blocks is 0.042/0.042 studs, with the original +/-2.55 travel retained. `mesh-report.json` records evidence.

Post-build review clarification: dark post-top caps extend another 0.027 studs inward, leaving approximately 0.015 studs of positive X clearance at full travel. The automated slide check above measures sand posts and rail end blocks; it does not include those caps. This clarification and the explicit craft-pose limitations above were added after the generated README was reviewed.

Native Roblox importer/pivot and game animation are untested; no Studio work. No commit. Task writes confined to this directory.

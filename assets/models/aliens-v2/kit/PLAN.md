# Alien v2 kit implementation plan

Goal: implement the supplied Blender kit brief and prove it on image-only synthetic reconstruction.
Spec: `tmp/codex-briefs/alien-kit-v2.md`, `tmp/codex-briefs/alien-rig2-schema.md`, `docs/specs/alien-remake.md`.
Architecture: numpy mesh/reference/pose data feeds Blender only at scene assembly and export. The same orthographic rasterizer serves rest and animated comparisons. A separate procedural capsule fixture generates reference images; reconstruction consumes only those images, segment bounds, calibration and joint declarations.
Dependencies: standard library, Blender 4.4 bpy/mathutils/bmesh and bundled numpy only.

## Constraints and decisions
- Write only `kit/` and `_selftest/`; no commit, Studio, game source, dependency installation or changes to the older kits.
- Use the explicit brief as authorization to implement. Keep this plan and all execution notes here rather than in the normal docs/worktree locations.
- Front screen right = +X; back = -X; left = +Y; top screen right/up = +X/+Y.
- Upright mask bottom is ground. Top cannot infer depth from alien height: require explicit scale or vertical span, and use a 2D world-origin pixel instead of a ground line.
- Exactly 15 parts/joints, <=6000 triangles, <=40 exported single-material meshes; local rigid frames world aligned at rest.
- `--quick` reduces samples, retaining 800 px beauty renders. `--no-export` omits FBX/GLB/roundtrip, but still saves the Blender source.

## Tasks / interfaces
1. [x] `geometry.py`, `refs.py`, `loft.py`, `paint.py`, `details.py`: Mesh(vertices, faces, part, colour, name); Reference projection, sampling and PNG I/O; loft_segment(spec, refs) -> Mesh; paint_segment -> list[Mesh]. Test axis signs, clipping/holes and manifold winding; project colours and merge small islands.
2. [x] `rig.py`, `compare.py`: fixed JOINTS; Rig -> JSON + empties; pose_matrices(joints, pose) -> per-part world deformation; rasterize(meshes, camera, palette, pose, rig) -> mask/RGB. Test asymmetric projection, visibility and hierarchy.
3. [x] `build_common.py`, `run.py`: BuildContext reads refs/palette/segments and collects meshes/joints. Per-body `build(ctx)` configures root, joints, metadata, equipment and returns via ctx. Headless runner creates native assets, reports, 800 px beauty renders and overlay sheet; reimports FBX.
4. [x] `anim.py`, `run_anim.py`: parse alien-anim-1, hold omitted channels, interpolate Euler XYZ and Root offsets, sample Blender actions at 30 fps, XML export/reparse, pose overlays/contact strips and stance slide measurement. Test held joints, conversion, exact marker insertion, tree/enum validation and non-vacuous slide.
5. [x] `selftest.py`, `_selftest/build.py`, JSON and PNG fixtures: procedural capsule references independent of loft, reconstruct from PNGs, run public runners, require four IoUs >=0.9, budgets, rig, FBX, walk/attack XML, slide, posed IoU. Preserve outputs and logs.
6. [x] README, independent review and final measured report.

## Review focus
Calibrated top views; off-image samples; whole missing silhouettes; disconnected/tiny colour patches; invalid enum/marker inputs and foot-contact checks with no stance samples. Tests must reject these instead of silently reporting success.

## Execution ledger
- Initial scoped status: destination did not exist. Existing unrelated dirty files left alone.
- Graphify query read src-only graph; it has no asset kit coverage. Read named older kit files directly.
- Process command-line inventory unavailable (Access denied); destination was absent, so no evidence of ownership conflict.
- Core tests were run red before implementation, then green. First build failed on an absent World datablock in factory-empty Blender; explicit World creation fixed it.
- Review: `REVIEW.md`; three findings reproduced and fixed (joint declaration order, curved-detail frame transport, nonlinear marker timing). Follow-up fractional-time Constant regression also failed then passed. Reviewer accepted the scoped fixes.
- Ruling: XML uses at least 30 fps samples, exact authored/marker times and adaptive subdivision. Source-key tokens stay intact; generated keys are Linear or Constant. Quarter/mid/three-quarter probes gate approximation at 0.05 degrees / 0.0005 studs. Native Roblox easing parity is not established.
- Final command actually run: `python -B assets/models/aliens-v2/kit/selftest.py --quick`, exit 0, SELFTEST PASS. Evidence: `../_selftest/selftest-results.json`, build.log, animation-all.log, tests.log, blender-regressions.log.
- Final rest IoU front/back 0.9856187034, left 0.9843788743, top 0.9770191879; posed left 0.9700451700. 4620 triangles, 15 objects; rig/FBX PASS. Walk mean slide 0.1411764706 studs/s, 34 stance intervals, peak 1.2 studs/s.
- Walk/attack XML reparse PASS (61/60 keys), Strike at 0.42 s. Each Blender action has 15 slots and 31 samples at 30 fps; worst world-vertex error 1.20e-6 studs. Final ordinary discovery ran 16 tests with the Blender-only test skipped; 15 passed, and that separate Blender test also passed.
- Inspected the beauty/overlay sheet, side walk strip and posed overlay. GLB JSON inspection found exactly 15 mesh nodes and no root box. GLB was exported, not re-imported.
- Blender printed two `Unable to delete file` messages after reopening the saved source in the build process; the messages identify no path. Build/export checks and exit status passed, and the messages remain visible in build.log.
- All authored files are confined to kit/ and _selftest/. No commit, Studio, game source edit, dependency installation or upload. Real alien reconstruction and native animation playback remain outside this synthetic kit acceptance.

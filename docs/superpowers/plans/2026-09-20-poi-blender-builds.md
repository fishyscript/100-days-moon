# Approved POI Blender Builds Implementation Plan

> Execution: build the three independently approved art assets in their own folders, then review rendered results together. The user explicitly requested modeling now; no additional planning approval is needed. No commits or Studio changes in this stage.

**Goal:** Deliver editable Blender models and portable exports matching the three approved reference sheets.

**Architecture:** Each asset owns a reproducible Python modeling script, editable component collections, joined export assemblies, palette texture, renders and export validation. Cave dressing is separable from the repeatable site; Crimson's center vein is a separate mesh/material prepared for a future Studio pulse.

**Tech Stack:** Blender 4.4 Python, FBX, GLB, JSON validation.

**Spec:** assets/concepts/poi-expansion-2026-09-20/README.md and its three approved reference sheets. User approved all three and requested a pulsing center vein when implemented in Studio.

## Constraints

- Preserve the existing Selene clean low-poly art direction.
- No source/gameplay or Studio changes until approval of model renders.
- Prefer 15 or fewer assemblies and 30–35k or fewer triangles per asset.
- Source units approximate two Roblox studs; target footprints Drill 88x68, Rover 108x72, Crimson 112x92 studs.
- Presentation terrain, cameras and lights are excluded from exports.
- Final socket, cave, collision and world-generation checks belong to the later integration stage.
- Keep dirty unrelated work untouched and create no commits.

## Review focus

- Doorways and aisles remain visibly open, with low floors and sensible ramps.
- All silhouette and damage details are modeled geometry, not only preview effects.
- Repeatable sites keep optional cave dressing separate.
- Exported meshes retain palette UVs, named assemblies, scale, geometry and textures after reimport.
- Crimson center vein stays isolated for future client visual animation; do not imply a live Studio effect.

## Tasks

- [x] Borealis Drill 03: model tower, shelter/interior, equipment and optional portal; save/export/render; reimport and inspect.
- [x] Wayfarer Convoy 06: model rover/interior, ramp, damaged suspension and overturned trailer; save/export/render; reimport and inspect.
- [x] Crimson Impact 09: model split meteor, branching crystals, basalt cover, survey props and optional portal; isolate center vein; save/export/render; reimport and inspect.
- [x] Review all rendered views, export evidence and stated integration limits; package delivery notes and await user model approval.

## Execution record

Parallel art authoring follows the dispatching-parallel-agents skill: independent folders and Blender processes, no shared writes. Root builds Crimson; dedicated agents build Drill and Rover. Generated artwork is verified through render inspection and round-trip checks; implementation-mirroring tests are not appropriate here.

Independent export review found inward winding in 17 Crimson basalt slabs and three Borealis details. Closed-source normals were recalculated before saving and exporting. Fresh checks pass; the Crimson independent binary recheck found 88 main and 8 optional closed components, none inward. Open decorative fissure/curve geometry is intentionally excluded from closed-volume claims.

Final reimport checks pass for all ten FBX/GLB files (three main models plus two optional cave sets). Crimson verifies its three-second 0.25→1.5→0.25 material pulse at frames 1/37/73. The effect is Blender-only until the separately approved Studio stage. User-facing review: assets/models/POI_MODEL_REVIEW.md.

Delivery bundle: assets/models/POI_Blender_Models_2026-09-20.zip (54 entries, 3 editable scenes, 5 FBX and 5 GLB files). Source/export SHA-256 snapshot: assets/models/poi-blender-review-2026-09-20.json. All three asset folders are stable. Studio work and gameplay-count changes remain pending the user's explicit model approval, as requested.

## Current combined delivery

The user requested a more dramatic Crimson revision and clarified its crystals are decorative and non-mineable. Revision 2 is preserved separately in `assets/models/crimson-impact-09-v2`, with a larger branching crown, fractured shell, irregular ridges and separate static highlights. Main art is 13 modules / 16,916 triangles; optional cave is 1 module / 932 triangles. Its center vein has a three-second 0.35→2.2→0.35 Blender pulse. All four revised exports passed reimport validation.

On the follow-up request to build all models in Blender, all three existing native scenes were reopened successfully in Blender 4.4.3. The 33 Borealis/Wayfarer files match their previously validated SHA-256 snapshot. The current combined bundle is `assets/models/POI_Blender_Models_2026-09-20_v2.zip`; native opening evidence is `assets/models/poi-blender-native-check-2026-09-20-v2.json`. Original bundles are retained. This remains the Blender delivery stage; Studio implementation awaits model approval.

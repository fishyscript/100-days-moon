# Buried Research Habitat

Editable Frontier Utility adaptation of the approved three-room habitat reference: crew quarters, laboratory and damaged supply room surround a courtyard. Two 8.8-stud-wide external apertures feed open diagonal pressure passages. Roof panels are individually editable in three `ART_*_Roof_Removable` collections. A damaged lattice solar mast, folded breach panels, exposed structural bays and localized textured regolith banks establish abandonment.

## Files

- `Buried_Research_Habitat.blend`: editable named objects, packed textures, camera/light rig; LODs and collision proxies hidden by default.
- `buried-research-habitat-near.glb` / `.fbx`: complete near art, 66,760 triangles in 17 named assemblies, with embedded palette and lunar texture maps.
- `buried-research-habitat-lod1.glb`, `buried-research-habitat-lod2.glb`: progressively simplified silhouette exports; 22,192 triangles in 17 assemblies and 3,480 triangles in 9 assemblies respectively.
- `buried-research-habitat-collision.glb`, `colliders.json`: separate wall, floor, ramp and major furniture collision proxies. Open doorway/passage volumes are preserved. These are walking collision proxies; decorative rocks, mast and roof climbing are intentionally omitted.
- `markers-footprint.json`: Z-up ground origin, conservative placement footprint, entrance positions and common connected walk routes.
- `mesh-report.json`: final source triangle counts and 294 sampled walking-clearance checks for a 3-stud-wide, 6-stud-tall character.
- `export-validation.json`: independent fresh GLB/FBX imports, actual exported counts, bounds, UV/material/finite-geometry checks and topology exceptions. Entry ramps are intentionally open walkable sheets.
- `preview-hero.png`, `preview-reverse.png`, `preview-cutaway.png`, `preview-interior.png`, `preview-reimport-glb.png`: source views plus actual exported-GLB render.

## Authoring and scale

One Blender unit is one intended Roblox stud. Authoring uses Z up and front -Y; glTF/FBX exporters perform their standard axis conversion. Fresh Blender reimports measure both formats back in authoring space. The overall origin is the ground-level center of the POI. Export batching retains separate structures, removable roofs, furnishings, passages, access, mast and ground dressing. The Blender source preserves all 1,542 authored components alongside hidden export assemblies.

Run Blender 4.4 in background mode with `--threads 3 --python build.py`; run `validate.py` separately for fresh-file validation. `--skip-renders --validate` after Blender's `--` separator rebuilds exports and immediately performs the fresh import audit. All generators resolve paths relative to their own file. Material source maps come from `assets/materials/lunar-terrain/bold-v3/rough-pass/` and are packed into the blend and portable exports. Render-only ground, cameras, lights and hidden LODs never enter the near art exports.

`batch_exports.py` also runs automatically from the normal build. It can be run separately on the saved source and verifies that joining assemblies preserves every triangle. Fresh reimport checks pass for all formats, including actual mesh counts, UVs, finite geometry and zero-area faces; near GLB/FBX bounds differ by less than 0.000006 studs. `preview-lod1.png` and `preview-lod2.png` show the actual exported LODs and were visually inspected.

## Review repairs

1. Replaced inherited cylinder/rock UV maps with an explicit palette map, removing colored facet artifacts.
2. Replaced alternating high-contrast floor tiles and dark walls with neutral floor tiles and interior pressure liners.
3. Replaced uniform burial strips with variable-height closed regolith banks using the existing bedrock maps; preserved both ramps and courtyard access.
4. Added torn folded roof edges and selected missing armor bays with visible ribs/conduits. Reoriented the damaged solar wing so its damage reads from the hero view.
5. Moved furnishing assemblies and clipped floor tile coverage away from chamfered corners after reverse/cutaway inspection revealed protrusions.
6. Corrected thin-trim bevel limits and removed degenerate geometry during mesh realization. Removed one subpixel decorative subtitle with an unstable triangulation.
7. Repositioned obstructing storage furniture and documented the actual center-aisle routes; clearance sampling uses oriented collision boxes and a swept 1.5-stud character radius.
8. Reduced the near export from 1,542 small meshes to 17 named assemblies while preserving source editability, triangle counts, UVs and materials. Reimported and visually checked near/mid/far files after batching.

This is offline model/export evidence. Roblox importer scale, collision settings, mobile performance, nav traversal, runtime POI sockets and terrain placement have not been integrated or Play-tested. The palette treatment is intentionally stylized; it does not reproduce the concept image's photorealistic surface wear.

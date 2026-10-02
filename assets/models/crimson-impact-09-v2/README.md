# Crimson Impact 09 — dramatic revision 2

Revised Blender model based on the approved Crimson Impact reference for **100 Days on the Moon**. The user requested a more dramatic, closer interpretation after reviewing version 1. This version adds a taller, thicker faceted crystal crown, branching growth clusters, a more fractured meteor, layered impact ridges, radial ejecta and stronger luminous fissures. The first version remains in the sibling `crimson-impact-09` folder.

The user clarified that the crimson formations are **decorative and non-mineable**. No mining logic, ore deposits, rewards or mineable sockets are authored in this model. The artwork does not depend on mining interaction.

## Deliverables

- `Crimson_Impact_09_v2.blend`: editable geometry organized by assembly, presentation cameras and lighting, optional cave portal, and an animated center-vein material.
- `Crimson_Impact_09_v2.fbx` / `.glb`: repeatable POI artwork; optional cave surround and presentation objects excluded.
- `Crimson_Optional_CavePortal_v2.fbx` / `.glb`: independent open cave surround for the existing Crimson cave connection only.
- `Crimson_Palette.png`: shared palette texture, embedded in portable exports.
- `preview-hero.png`, `preview-cave.png`, `preview-vein.png`, `preview-vein-dim.png`: Blender preview renders. The dim/bright views show the planned center-vein contrast.
- `preview-export.png`: render of reimported GLB geometry, including optional cave surround.
- `mesh-report.json`, `validation.json`: measured assembly counts, triangle counts, bounds and independent export verification.
- `build_crimson.py`, `modeling.py`, `presentation_export.py`, `verify_exports.py`: reproducible authoring and checking scripts.

## Pulsing center vein

The user requested a pulsing glow when this asset is implemented in Studio. `Crimson_CenterVein` exports independently, with one emission material. The surrounding crystal meshes remain independent and do not pulse.

In the editable Blender scene, the `core` material's emission strength cycles from 0.35 at frame 1 to 2.2 at frame 37 and back to 0.35 at frame 73, repeating over three seconds at 24 fps. This is a Blender preview of the intended effect. Exported art has a static bright material; Blender shader animation does not automatically create a Roblox effect.

`Crystals_StaticGlow` is a separate mesh with fine growth seams on the crystal facets. It has static emission and must not join the central pulse. `Crystals_CentralSpines` uses a glossier faceted material. Preserve this distinction during import so the entire site does not flash.

At the separately approved Studio stage, recreate the effect on the center-vein mesh using a smooth client visual tween, with any light contribution distance-capped. Put all timing, distance and intensity values in the project configuration. Avoid changing the whole site's brightness or adding server gameplay loops. No Studio pulse or gameplay scripts have been implemented in this asset stage.

## Integration constraints

The source is Z-up, origin at the site's ground center. Approximate scale is two Roblox studs per source unit, subject to native importer measurement. Target template footprint is 112 x 92 studs. Exact root placement, footprint/apron limits, existing socket clearance, cave alignment and collision remain to be validated against the actual Studio template after model approval.

Keep `Optional_CavePortal` separate: only the site with the existing Crimson chamber should show an entrance. The portal is open through its depth, and preview renders show the actual open arch. The existing terrain cave will provide its underground continuation. No new underground chamber is authored.

Presentation terrain, backdrop, pebbles, lights and cameras are excluded from exports. The irregular regolith patch and its procedural grain are preview context; the exported shallow ejecta plates and debris provide the impact shape in the existing game terrain. Visual meshes should be anchored, noncolliding, nontouching and nonqueryable in Studio, with deliberate collision proxies added and checked independently. No astronaut geometry is included.

## Rebuild

Run Blender 4.4 in background mode with `--threads 4 --python build_crimson.py`, then `--threads 4 --python verify_exports.py`. Pass `-- --skip-renders` to the build script only when inspecting geometry/export changes without refreshing preview images.

Status: model review stage. Source game scripts, POI counts and astronaut counts are unchanged; the previously approved 12-POI / 10-astronaut changes belong to the later Studio implementation stage.

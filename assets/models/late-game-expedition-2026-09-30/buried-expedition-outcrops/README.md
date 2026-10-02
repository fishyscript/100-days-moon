# Buried expedition outcrops

Five regional families, each with **Intact → Exposed → Spent** excavation states. These are low, irregular regolith mounds with hints of previous expeditions. The host material recedes around fixed salvage. Spent states remove the primary payload while retaining bent straps, brackets, ribs and small chips at exactly the same world positions.

| Region | Existing terrain maps | Human clue | Intact / Exposed / Spent triangles |
|---|---|---|---:|
| Landing Basin | Regolith | Ration pouch, patch and cargo straps | 868 / 868 / 736 |
| Ejecta Fields | Regolith | Bent hull plate and broken structural rib | 752 / 752 / 692 |
| Fracture Belt | Bedrock | Corrugated oxygen pipe and bent bracket | 1,276 / 1,276 / 736 |
| Shattered Highlands | Basalt | Crushed communications module and antenna stub | 1,044 / 1,044 / 736 |
| Deep Frontier | Bedrock | Survey core and torn protective strap | 856 / 856 / 692 |

The full 15-model set contains **13,184 triangles and 177 meshes**; individual models contain 8–18 named meshes. Given the small individual budgets, no additional far LOD was authored.

## Deliverables

- `Buried_Expedition_Outcrops.blend`: editable meshes, packed materials and a labeled 5-by-3 review gallery. Ground, lights and labels are in the separate `PRESENTATION` collection.
- `buried-expedition-outcrops.glb` and `.fbx`: combined set, preserving all 15 model roots and the gallery offsets listed in the manifest. No presentation ground is included.
- `<Region>_<Stage>.glb`: 15 standalone exports, each rooted at local ground anchor `[0, 0, 0]`.
- `manifest.json`: per-stage filenames, triangle counts, common local anchors, gallery offsets, all 48 contact-ring points and closed skirt depth.
- `ground-fit-validation.json`: shared-transform results for flat, sloped and uneven analytic terrain.
- `export-validation.json`: fresh import results and explicit top-level `status: PASS` / empty `failures`.
- `preview-stage-lineup.png`, `preview-biome-lineup.png`, `preview-player-height.png`, `preview-ground-fit.png`: authored visual checks.
- `preview-reimport-glb.png`: independently imported combined GLB rendered with the same presentation setup.
- `build.py` and `validate.py`: reproducible Blender 4.4 generation and verification.

## Scale, materials and placement

One Blender unit is one intended Roblox stud; source coordinates use Z up. GLB/FBX exporters apply their normal axis conversion, verified by reimport. The buried skirt is closed and extends to Z = -1.0. The outer contact ring lies at Z = -0.17, so the visible edge intersects terrain rather than exposing an upright rim. Mounds remain separate from any terrain slab.

Terrain materials use the repository's actual `regolith`, `bedrock` and `basalt` color, roughness and normal maps from `assets/materials/lunar-terrain/bold-v3/rough-pass/`. Dominant-axis UVs tile at **12 studs**, with the same local phase used on matching presentation ground. Human-made clues use an embedded Frontier Utility palette. All required maps are packed into the blend and portable exports.

The three stage roots share one authored anchor and the same outer contact footprint. A placement implementation must fit the **entire three-stage lifecycle together**, using all stage contact points, and preserve that transform while swapping stages. Do not fit each stage separately or use combined-gallery offsets as placement pivots.

## Verification and review repairs

Fresh Blender sessions imported every standalone GLB plus the combined GLB and FBX. All 15 individual roots are at zero. Checks passed for finite vertices, nonzero triangle areas, closed manifold mesh topology, materials, UVs and exact 12-stud host UV scale. Combined GLB/FBX bounds differ by less than **0.000001 stud**. The actual reimport render was inspected.

Retained salvage continuity is checked using **`matrix_world @ vertex` positions** in the independently imported standalone files. Each family retains 7–8 identical meshes across all three states; the report lists the removed payload meshes. Intact and Exposed use the same salvage geometry and positions, while the mound surface changes to reveal it.

Ground fitting evaluates **45 stage cases**: five families × three states × flat/slope/uneven terrain. Each stage contributes 48 actual authored contact-ring vertices, for 2,160 contact samples. All stages in a family/terrain case use the same orientation and vertical offset. The largest sampled gap is **-0.0149999 stud**, meaning every tested contact point is slightly buried. The lowest maximum host exposure across those cases is **0.1263 stud**, above the 0.12-stud minimum.

Visual and validation repairs included:

1. Corrected slope orientation to a minimal ground-normal rotation, removing unintended yaw.
2. Enlarged and re-spaced terrain review patches so no buried skirts extend beyond them.
3. Added matching regional terrain patches with the same texture scale and phase, brighter untextured labels, closer biome framing and a player-height closeup.
4. Increased only the Spent mound's low remaining crown after shared uneven fitting revealed insufficient exposure. Payload removal and fixed salvage positions remain unchanged.
5. Strengthened the final validator with world-coordinate continuity and explicit assertions covering all 15 files and all 45 fit cases.

## Reproduction and limits

Run Blender 4.4 with `--background --threads 3 --python build.py`, then run `validate.py` the same way. The build is deterministic and uses no external helper modules.

This is an offline art and export delivery. The fit check samples the authored contact rings against three analytic test terrains; it is not proof for every point between samples, arbitrary terrain, or Roblox Terrain. Ground queries, placement rejection limits, runtime stage switching, salvage rewards, collision/hitbox registration, importer material persistence and mobile performance remain unintegrated and untested in Studio. No gameplay scripts, runtime templates or published places were changed.

# Chunk 4 regional geology

Twelve angular rock prototypes expand the approved V3 sample across the six existing imported-rock categories: two per category, one visual mesh per prototype. Their dimensions track the median sizes of the 46 currently authored Studio rocks in `.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk4-evidence/studio-asset-baseline.json`. Every asset remains inside its category's conservative placement radius after maximum configured scale and tilt.

| Category | Prototype profiles | Materials | Typical size (Roblox X×Y×Z) |
| --- | --- | --- | --- |
| Formation_Low | pale ejecta ledge; dark fracture slab | bedrock; basalt | 15×8–9×14–15 |
| Formation_Medium | broken highland ridge; basalt fault wall | bedrock; basalt | 15–16×16–17×16 |
| Formation_Tall | shattered ridgeline; restrained anomaly monolith | bedrock; basalt | 15–16×22–24×14–17 |
| Loose_Small | ejecta chips; basalt splinters | bedrock; basalt | 6–7×3–4×6 |
| Loose_Medium | regolith block; ejecta boulder | regolith; bedrock | 6×5×6 |
| Loose_Upright | basalt fault shard; highland blade | basalt; bedrock | 6×9–10×5 |

The material source is the exact nine 1024px `assets/materials/lunar-terrain/bold-v3/rough-pass/` maps. All colors are untinted white, metallic is zero, normal strength is one, and face-projected UVs use object coordinates divided by 12 studs. Each GLB embeds one color, one normal, and one roughness map for its material family. The `manifest.json` records `LunarMaterialFamily`, `LunarSharedMaterial=true`, and `GeologyProfile` for the Studio normalization and regional selector.

Run Blender 4.4 with `blender -b --python build_chunk4_geology.py`, then `blender -b --python verify_chunk4_geology.py`. The build writes editable `Chunk4RegionalGeology.blend`, a neutral-lit `preview.png`, per-asset GLB/FBX and geometry JSON, and separate simple collider reference GLBs for Medium/Tall. Those collider guides are **not** included in the visual GLBs or intended production source models: `ImportedRockPublisher` already adds one proxy for those categories. The 12 visuals total 2,666 triangles (186–248 each). `verification.json` records fresh independent GLB reimport checks for bounds, ground base, UV projection, outward winding, material images, and collider references.

This folder is source art only. Studio asset IDs, runtime family selection, white-tint opt-in, collision, and final mobile composition are owned by the integration lane.

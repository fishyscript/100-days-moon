# Lunar geology Detail V2

This is a separate, optional refinement of the four V1 terrain props. No V1 model, material, source script, or Studio asset was overwritten. `LunarGeologySample.blend` is the editable source; `preview.png` uses the same camera and lights as the V1 preview for direct visual comparison. Each prop has a GLB, FBX, and Roblox-basis geometry JSON under `exports/`.

| Prop | V1 visual triangles | V2 visual triangles | Visual mesh count | Proxy triangles |
| --- | ---: | ---: | ---: | ---: |
| `fractured_slab` | 558 | 920 | 1 | 12 |
| `broad_boulder` | 1,280 | 1,894 | 1 | 12 |
| `low_rim_shelf` | 684 | 1,262 | 1 | 12 |
| `rubble_cluster` | 336 | 576 | 1 | 0 |

V2 adds localized slab fault notches, clustered inset chips on the boulder, an uneven shelf top with broken strata lips, and small rubble fragments. The shelf lips and chips are joined into the single visual mesh for each prop; no new render instances were added. V1 visual bounds, ground pivots, and the three box collider envelopes are preserved to within the four-decimal precision recorded in both manifests. One Blender unit remains one Roblox stud.

The shared 1024px tileable regolith, bedrock, and basalt color/normal/roughness maps are under `../../../materials/lunar-terrain/detail-v2/`. They retain the V1 grayscale palette and brightness while adding midscale irregular fractures and more roughness variation. These are procedural Blender/Python outputs without external source imagery.

Build with Blender 4.4 using `blender --background --factory-startup --python assets/models/lunar-geology/detail-v2/build_lunar_geology_detail_v2.py`. Verify by independently reimporting each GLB with `blender --background --factory-startup --python assets/models/lunar-geology/detail-v2/verify_lunar_geology_detail_v2.py`. `manifest.json` gives precise bounds and V1 deltas; `verification.json` records fresh import checks for triangles, UVs, packed PBR images, bounds, colliders, and map dimensions. Roblox Studio import and mobile performance remain to be checked in the intended place before using V2 in runtime libraries.

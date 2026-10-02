# Late-game expedition models

Four approved POIs and five regional buried-salvage outcrop families, authored in Blender 4.4 in the established Frontier Utility style. The Stranded Excavator is excluded.

Open [the preview gallery](gallery.html) to browse source renders, interiors, damage details, actual exported-file renders and LOD views. It runs locally without external dependencies. Each asset page links its editable Blender source, near GLB, FBX and notes.

The follow-up [food resource collection](../outcrop-food-resources-2026-09-30/gallery.html) adds six modeled food pickups for the outcrops, with separate [source/export notes](../outcrop-food-resources-2026-09-30/README.md).

## Editable sources

| Asset | Blender source | Contents and placement notes |
|---|---|---|
| Buried Research Habitat | [Open source](buried-research-habitat/Buried_Research_Habitat.blend) | [Three connected rooms, removable roofs, damaged solar mast and burial banks](buried-research-habitat/README.md) |
| Broken Ridge Relay | [Open source](broken-ridge-relay/Broken_Ridge_Relay.blend) | [Damaged dish, structural support, service approaches and enterable shelter](broken-ridge-relay/README.md) |
| Crimson Containment Site | [Open source](crimson-containment-site/Crimson_Containment_Site.blend) | [Damaged baffles, service ring, fallen probe and two observation huts](crimson-containment-site/README.md) |
| Broken Mass Driver | [Open source](broken-mass-driver/Broken_Mass_Driver.blend) | [Five launch coils, broken rails, cargo sled, maintenance shelter and leaning control tower](broken-mass-driver/README.md) |
| Buried Expedition Outcrops | [Open source](buried-expedition-outcrops/Buried_Expedition_Outcrops.blend) | [Five regional families with Intact, Exposed and Spent states](buried-expedition-outcrops/README.md) |

The outcrop regions are Landing Basin, Ejecta Fields, Fracture Belt, Shattered Highlands and Deep Frontier. Every family includes three standalone GLBs sharing a local ground anchor. Mounds use the existing regional lunar terrain materials, closed buried skirts and fixed-position expedition debris. Mining states reveal and then remove the main salvage payload.

## Included files

- Five editable `.blend` sources with named components, packed textures and review cameras.
- Four POIs with near GLB/FBX, mid and far GLBs, separate collision GLBs, and placement/marker manifests.
- Fifteen standalone outcrop GLBs, plus a combined GLB/FBX collection and a stage/anchor manifest.
- Reproducible `build.py` scripts and fresh-import validators in each asset folder.
- A [completion audit](completion-audit.json), [file hashes](delivery-manifest.json) and [machine-readable gallery index](asset-index.json).

There are 32 GLBs and five FBXs. One Blender unit is one intended Roblox stud; the source scenes use Z up. Each asset's notes explain the exporter axis conversion, collision coverage, source structure and local origin. Render-only terrain, cameras and lights are excluded from the visible art exports. Outcrop combined-file gallery offsets are for review; use the standalone files for placement.

| POI | Near triangles | Mid triangles | Far triangles | Near export assemblies |
|---|---:|---:|---:|---:|
| Buried Research Habitat | 66,760 | 22,192 | 3,480 | 17 |
| Broken Ridge Relay | 52,596 | 23,476 | 7,786 | 49 |
| Crimson Containment Site | 40,656 | 15,800 | 1,288 | 13 |
| Broken Mass Driver | 64,404 | 23,173 | 3,760 | 12 |

Outcrops total 13,184 triangles across all 15 assets; individual states range from 692 to 1,276 triangles. These are model budgets, not measured Roblox draw calls or device performance.

## Review and verification

The review covers hero, reverse, layout/cutaway, interior/detail, fresh near-export and reduced-LOD views. Repairs include palette/terrain UV mismatches, protruding furniture, blocked walk routes, missing structural connections, thin bevel and font-cap slivers, damaged geometry readability and perforated distant models. Individual asset notes document the concrete changes.

Fresh Blender imports verify geometry, UVs, materials, texture resolution, object counts and bounds. The outcrop audit imports all 15 standalone assets and checks retained debris in world coordinates. Its 45 stage/terrain cases cover flat, sloped and uneven analytic surfaces using one transform throughout each excavation lifecycle. These checks supplement the visual review; they do not establish arbitrary-terrain compatibility.

To rebuild, run an asset's `build.py` with Blender 4.4 in background mode, then its validator as documented in its README. Generation of terrain materials reads this repository's `assets/materials/lunar-terrain/bold-v3/rough-pass/`; saved blends and exports already contain their textures. Run `make_gallery.py` and `audit_pack.py` with Python after changing any deliverable. The audit reads the real GLB containers, checks independent import reports, and regenerates the file manifest.

## Integration boundary

This delivery completes model authoring and offline export review. Roblox Studio import, importer scale/material behavior, Humanoid collision traversal, runtime terrain placement, LOD switching, loot/mining logic and mobile performance still require integration and Play-testing. Nothing has been added to runtime POI registration or published. Existing game scripts are unchanged by this asset pack.

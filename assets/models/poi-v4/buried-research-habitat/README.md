# Buried research habitat (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-36.929447, -30.001575, -0.471533] to [38.239693, 27.817965, 23.121946] studs; dimensions [75.16914, 57.81954, 23.593479].
- 16,080 triangles (budget 18,000), 27 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 39. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| HAB_ModulesRibs_Charcoal | 3,652 |
| HAB_Modules_Sand | 2,496 |
| HAB_ModulesRoof_Sage | 1,832 |
| HAB_Hardware_Yellow | 1,508 |
| HAB_Fasteners_Metal | 960 |
| HAB_Crates_Charcoal | 880 |
| HAB_Crates_Sand | 612 |
| HAB_SolarCells_Solar | 612 |
| HAB_DeckFrame_Charcoal | 484 |
| HAB_ModulesPorts_Glass | 360 |
| HAB_SolarPosts_Sand | 352 |
| HAB_DeckSlots_Recess | 348 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01, Entrance_02
- `EnemySpawns`: Enemy_01, Enemy_02, Enemy_03
- `LootSpawns`: Loot_01, Loot_02, Loot_03

## Notes

Three open octagonal pressure modules, two charcoal passages, split-level floors, regolith berms, intact and broken solar wings, comms mast and court supplies. All baseline sockets are retained. Layout source: assets/models/late-game-expedition-2026-09-30/buried-research-habitat/colliders.json; fixed sockets: assets/models/poi-v4/socket-baseline-2026-10-21.json. The original Loot_01 is the cache location.

## Rebuild

```powershell
python -B assets/models/poi-v4/buried-research-habitat/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

## Differences from the concept

- Flat family palette replaces photographed wear, dust textures and fine cracks.
- The three original module centres and all baseline sockets, including all three loot sockets, are retained. Living and lab have split-level rear platforms so the high loot and low enemy sockets both have floors.
- The kit's hab roof vents and portholes are retained; a local geometry helper replaces its closed shell and solid ring caps with open wall sections. The shared kit and its socket checker are unchanged.
- Front entries, court hatches and connector mouths are open; short internal ramps link the platforms. Door leaves are stowed instead of sealing the openings.
- Berms are low non-colliding basalt dressing along the outer bases, leaving the approach and court routes open. Thin mast hardware, solar wings and floor perimeter trim are also non-colliding dressing. Inscribed floor boxes cover circulation; entrance ramps bridge the outer floor trim without invisible ledges outside the octagon.
- Furnishings are a small bunk, lab bench and storage racks, rather than the concept's densely stocked interiors. These are consolidated with their wall-side collision envelopes.
- Studio traversal and mobile acceptance remain unverified; this delivery is Blender/export validation only.

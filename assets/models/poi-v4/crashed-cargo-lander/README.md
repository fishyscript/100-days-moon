# Crashed cargo lander (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-36.565926, -29.214972, -0.969335] to [38.157692, 21.269329, 12.777618] studs; dimensions [74.723618, 50.484301, 13.746953].
- 10,026 triangles (budget 18,000), 38 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 35. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| CGO_Frames_Charcoal | 1,720 |
| CGO_Crates_Charcoal | 1,320 |
| CGO_Fasteners_Metal | 704 |
| CGO_Dressing_Sand | 660 |
| CGO_Dressing_Charcoal | 648 |
| CGO_Hull_Sand | 518 |
| CGO_CratesBolts_Metal | 384 |
| CGO_MastRungs_Sand | 384 |
| CGO_Crates_Sand | 324 |
| CGO_DressingPipes_Steel | 304 |
| CGO_Hardware_Steel | 268 |
| CGO_Crates_Yellow | 264 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01
- `EnemySpawns`: Enemy_01
- `LootSpawns`: Loot_01
- `ConsumableSpawns`: Consumable_01
- `AstronautSpawns`: Astronaut_01, Astronaut_02
- `OreRegions`: OreRegion_01
- `NarrativeProps`: NarrativeProp_01

## Notes

Broken-backed sand hull with sage skirt panels, charcoal frame rings, two flank engine pods, a dropped rear ramp, a side hatch facing the court, two landing legs plus one sheared off, cargo crates, a fuel tank with hose, a leaning comms mast, a beacon and a floodlight. The skid trail of torn plates runs in from +X. Gameplay sockets are the V3 baseline; Loot_01 (supply cache) sits in the court behind the side hatch.

## Rebuild

```powershell
python -B assets/models/poi-v4/crashed-cargo-lander/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

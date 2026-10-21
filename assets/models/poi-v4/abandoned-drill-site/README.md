# Abandoned drill site (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-34.75, -31.682074, -0.202196] to [35.808006, 21.001297, 40.0] studs; dimensions [70.558006, 52.683371, 40.202196].
- 12,752 triangles (budget 18,000), 32 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 35. Optional cave objects: 3.

Largest objects:

| Object | Triangles |
|---|---:|
| DRL_Dressing_Orange | 1,620 |
| DRL_Drill_Charcoal | 1,332 |
| DRL_Crates_Charcoal | 1,320 |
| DRL_Drill_Sage | 924 |
| DRL_Drill_Steel | 852 |
| DRL_Dressing_Steel | 760 |
| DRL_Shelter_Charcoal | 740 |
| DRL_Dressing_Charcoal | 640 |
| DRL_Drill_Orange | 552 |
| DRL_Drill_Sand | 504 |
| DRL_Shelter_Sand | 400 |
| DRL_Drill_PanelFasteners | 384 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01
- `EnemySpawns`: Enemy_01
- `LootSpawns`: Loot_01
- `ConsumableSpawns`: Consumable_01
- `AstronautSpawns`: Astronaut_01, Astronaut_02
- `OreRegions`: OreRegion_01
- `NarrativeProps`: NarrativeProp_01
- `GameplaySockets`: ChamberCenter

## Notes

Forty-stud tripod drilling rig at the old shaft position (16,4), spiral bit, sand drive housings, sage leg panels and orange cross-braces. Open control shelter, console bank, generator and hose, tipped hopper, two sample racks, floodlight and three crates. The charcoal cave arch and its five colliders are optionalCave. All baseline sockets, including ChamberCenter and OreRegion_01, are unchanged. Loot_01 is in the clear court at (0,-17,2). Sources: build.py, ../socket-baseline-2026-10-21.json, ../../../concepts/poi-expansion-2026-09-20/borealis-drill-03-reference.png.

## Rebuild

```powershell
python -B assets/models/poi-v4/abandoned-drill-site/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

## Differences from the concept

- Flat sage/sand family palette replaces painted wear and texture maps.
- Three solid splayed legs replace the reference's denser rail structure.
- The shelter has a fully open front and three simplified consoles.
- The portal follows the fixed west-side cave socket, separate from the main tower.
- Ground geology is supplied by the game; only the hopper's small ore spill is modeled.

# Crashed probe (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-5.803890228271484, -3.4742579460144043, -0.6513850092887878] to [4.107317924499512, 6.070752143859863, 4.361164093017578] studs; dimensions [9.911208, 9.54501, 5.012549].
- 3,832 triangles (budget 6,000), 28 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 2. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| PRB_Bands_Charcoal | 440 |
| PRB_Head_Sage | 440 |
| PRB_Dish_Steel | 280 |
| PRB_Handles_Yellow | 264 |
| PRB_Bolts_Bolts | 256 |
| PRB_Engine_Charcoal | 220 |
| PRB_Hull_Sand | 220 |
| PRB_Scorch_Basalt | 188 |
| PRB_Thrusters_Charcoal | 176 |
| PRB_WingCells_Solar | 132 |
| PRB_WingFrame_Charcoal | 132 |
| PRB_Bell_Steel | 120 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01
- `LootSpawns`: Loot_01

## Notes

A small sand survey probe lies nose-down in a scorch mark: sage sensor head with a glass eye dug into a regolith mound, charcoal frame bands and an orange stripe, an engine bell raised toward the cache, a sage hatch with yellow handles, the cyan beacon and a bent whip antenna. One solar wing is still on its arm, bent to the ground; the other lies snapped and folded behind. The dish is torn off and tipped against its mount front-left. Loot_01 (the supply cache) is front-right with its space clear.

## Rebuild

```powershell
python -B assets/models/poi-v4/crashed-probe/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

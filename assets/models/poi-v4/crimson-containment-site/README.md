# Crimson containment site (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-48.149494, -44.149494, -0.545716] to [47.371838, 46.149494, 22.145147] studs; dimensions [95.521332, 90.298988, 22.690863].
- 17,302 triangles (budget 18,000), 34 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 40. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| CCS_Shield_Charcoal | 4,772 |
| CCS_DeckGrates_Recess | 1,668 |
| CCS_Shelter_Charcoal | 1,448 |
| CCS_Shield_Yellow | 1,232 |
| CCS_Cases_Charcoal | 880 |
| CCS_DeckFrame_Charcoal | 792 |
| CCS_Shelter_Sage | 736 |
| CCS_Exposure_Basalt | 672 |
| CCS_Shield_Sand | 560 |
| CCS_DeckEdge_Yellow | 432 |
| CCS_Shield_Fasteners | 384 |
| CCS_Shelter_Sand | 328 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01, Entrance_02
- `EnemySpawns`: Enemy_01, Enemy_02, Enemy_03, Enemy_04
- `LootSpawns`: Loot_01, Loot_02, Loot_03

## Notes

Sixteen joined grate decks surround five basalt exposure rocks, crimson crystals and one small Neon mesh named exactly CenterVein_Crimson. Six sand shield walls stand on charcoal truss frames with yellow hardware; three are cracked and three lean. Two open-front shelters, two power cabinets, two cases, a fallen sampler and two entrance walks complete the site. All nine baseline sockets are preserved, including the three loot sockets. Loot_01's footprint and four-stud forward approach remain on clear ground. Sources: build.py; ../socket-baseline-2026-10-21.json; ../../../concepts/late-game-pois-2026-09-30/03-crimson-containment-site.png; docs/specs/poi-remodel.md. Native Studio acceptance is pending.

## Rebuild

```powershell
python -B assets/models/poi-v4/crimson-containment-site/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

## Differences from the concept

- The sixteen grate sections sit close to the terrain to keep every low baseline spawn socket clear; the concept's tall platform and stairs are reduced to level approach walks.
- Shield skins use flat sand/sage panels, broad chamfers and sparse hero bolts instead of textured concrete weathering; three walls have actual zigzag cracks and three lean.
- The observation and sampling shelters are open-front camp-family boxes with readable consoles, benches and cyan status strips.
- Five exposure rocks and a smaller crystal crown leave the fixed central loot socket accessible; the sampler lies beside that opening.
- The two approach walks follow the fixed diagonal entrances, with shields spaced to leave both routes open.
- Fine rubble, cabling and high-density truss hardware are simplified for the mobile budget; deck collisions use eight shallow support chords for sixteen visual sections.
- All three legacy loot sockets are retained because this assignment explicitly preserves every baseline socket.

# Broken ridge relay (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-38.954338, -38.161358, -0.295978] to [36.088284, 32.342358, 52.243778] studs; dimensions [75.042622, 70.503716, 52.539756].
- 17,344 triangles (budget 18,000), 40 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 27. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| RLY_Dish_Charcoal | 2,772 |
| RLY_Hardware_Yellow | 1,600 |
| RLY_DeckSlots_Recess | 1,524 |
| RLY_RailsPosts_Yellow | 1,440 |
| RLY_Dish_Steel | 1,192 |
| RLY_Fasteners_Metal | 672 |
| RLY_Shelter_Charcoal | 648 |
| RLY_DeckFrame_Charcoal | 636 |
| RLY_Dish_Sand | 572 |
| RLY_Shelter_Sand | 540 |
| RLY_Crates_Charcoal | 440 |
| RLY_DishBase_Charcoal | 396 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01, Entrance_02
- `EnemySpawns`: Enemy_01, Enemy_02, Enemy_03
- `LootSpawns`: Loot_01, Loot_02, Loot_03

## Notes

Large tilted lattice dish with missing sand panels on a charcoal gimbal and 15 x 15 x 7 plinth; open control shelter, console, two cabinets, fallen mast, six baseline service routes and a broken solar array. Layout source: assets/models/late-game-expedition-2026-09-30/broken-ridge-relay/markers-and-collision.json. Socket source: assets/models/poi-v4/socket-baseline-2026-10-21.json. All positions/yaws retained; Loot_01 is the supply cache.

## Rebuild

```powershell
python -B assets/models/poi-v4/broken-ridge-relay/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

## Differences from the concept

- Flat sand and sage panels, broad chamfers and selected bolts replace photoreal surface wear. Dish damage is expressed by missing panel sectors and exposed lattice.
- The original 15 x 15 x 7 pedestal, shelter and six named route locations are preserved. Walkway edges extend slightly to close the old one-stud junction gaps and support the original west exit socket.
- A rear service hatch and cache landing provide the required four-stud approach in front of the unchanged Loot_01 position/yaw. The shelter floor stays at 2.1; the small cache landing is at 2.3.
- One fallen mast and one broken solar wing replace the concept's larger peripheral equipment spread. The dish uses four structural rings and sixteen ribs to stay inside the mesh budget.
- All baseline socket positions and yaws, including the three loot sockets, are retained. Only Loot_01 is designated for the supply cache.
- Dish skin, railings, cables and small rock dressing are non-colliding details; the pedestal, gimbal, shelter, decks, cabinets, fallen mast and solar panel have collision boxes.
- Studio traversal and mobile acceptance remain unverified; this delivery is Blender/export validation only.

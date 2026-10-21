# Broken mass driver (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-55.75, -19.51, -0.378572] to [54.257244, 28.295042, 18.721649] studs; dimensions [110.007244, 47.805042, 19.100221].
- 16,596 triangles (budget 18,000), 27 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 40. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| MDR_Hardware_Yellow | 2,736 |
| MDR_Coils_Charcoal | 2,728 |
| MDR_Coils_Sand | 2,180 |
| MDR_DeckSlots_Recess | 1,272 |
| MDR_Track_Charcoal | 1,196 |
| MDR_DeckFrame_Charcoal | 1,088 |
| MDR_Coils_Sage | 968 |
| MDR_Loading_Charcoal | 552 |
| MDR_Sled_Charcoal | 548 |
| MDR_Fasteners_Metal | 512 |
| MDR_Track_Steel | 504 |
| MDR_DeckPlate_Steel | 336 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01, Entrance_02
- `EnemySpawns`: Enemy_01, Enemy_02, Enemy_03, Enemy_04
- `LootSpawns`: Loot_01, Loot_02, Loot_03

## Notes

Five coil arches with one fractured and leaning, twin steel rails on charcoal sleepers, a parked cargo sled, service trench and grate deck, loading slab with a four-pillar canopy, leaning control tower with stairs, two power cabinets, and pitched ramps at both original entrances. Layout source: assets/models/late-game-expedition-2026-09-30/broken-mass-driver/collision-proxies.json. Fixed sockets: assets/models/poi-v4/socket-baseline-2026-10-21.json. All positions and yaws are retained; Loot_01 is the cache.

## Rebuild

```powershell
python -B assets/models/poi-v4/broken-mass-driver/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

## Differences from the concept

- Flat camp-machine colours, broad chamfers, orange bands and selected bolts replace the concept's surface wear and fine damage. Five arches retain the original X positions; the last leans nine degrees and has a fractured crown.
- All baseline socket positions and yaws, including three loot sockets, are retained. Loot_01 remains the cache location on a 1.5-stud inspection landing with a clear +Y approach.
- The sled is parked in the next bay at X=-25 rather than over the cache approach. Rail tops are lowered to 1.3 studs so the inspection landing crosses them without a raised obstruction. The two rails remain continuous beneath that landing.
- Service deck, inner/outer trench walls, loading slab and both entrance ramps follow the old collider layout. Two end bridges and a cache bridge connect the deck across the service trench.
- Power cabinets move rearward to Y=24.5 to preserve clearance around Loot_03. The leaning tower uses a sealed cabin with an exterior service panel and stairs, rather than a fully furnished interior.
- Coil feet and uprights share conservative collision boxes. The fractured overhead crown, thin railings/cables, ground-level trench liner and scattered rocks are non-colliding dressing. Stairs use one pitched collision ramp plus a flat landing; both entrance ramps also use pitch.
- Studio traversal and mobile acceptance remain unverified; this delivery is Blender/export validation only.

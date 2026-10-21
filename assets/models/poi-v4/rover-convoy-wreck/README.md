# Rover convoy wreck (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-35.053425, -32.596741, -0.278188] to [44.661484, 24.720829, 23.110968] studs; dimensions [79.714909, 57.31757, 23.389156].
- 15,241 triangles (budget 18,000), 30 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 35. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| RVR_WheelsTire_Rubber | 2,708 |
| RVR_Rover_Steel | 1,816 |
| RVR_WheelsBolts_Steel | 1,628 |
| RVR_SpilledCrates_Charcoal | 1,320 |
| RVR_Rover_Charcoal | 1,205 |
| RVR_WheelsHub_Charcoal | 1,012 |
| RVR_Rover_Sage | 880 |
| RVR_Rover_Sand | 732 |
| RVR_Trailer_Charcoal | 592 |
| RVR_Rover_Orange | 504 |
| RVR_SpilledCrates_Sand | 324 |
| RVR_Interior_Charcoal | 308 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01
- `EnemySpawns`: Enemy_01, Enemy_02
- `LootSpawns`: Loot_01
- `ConsumableSpawns`: Consumable_01
- `AstronautSpawns`: Astronaut_01
- `OreRegions`: OreRegion_01
- `NarrativeProps`: NarrativeProp_01

## Notes

Six-wheel sand rover with sage skirts, charcoal chassis, orange stripe and dark windshield band. The hollow cabin floor is at 8.4 studs below Astronaut_01 at (0,-2.8,10), with a 22-degree dropped side-hatch ramp and raised upper leaf. One detached wheel, a trailer rolled onto its side, three spilled crates, a route beacon and skid marks. Every non-loot V3 socket is unchanged. Loot_01 is on clear ground at (-30,-8,2). Sources: build.py, ../socket-baseline-2026-10-21.json, ../../../concepts/poi-expansion-2026-09-20/wayfarer-convoy-06-reference.png.

## Rebuild

```powershell
python -B assets/models/poi-v4/rover-convoy-wreck/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

## Differences from the concept

- Flat sage/sand family panels replace the reference's painted wear and cracked texture.
- Six wheels remain on the rover; a seventh detached wheel provides the requested wreck dressing.
- The cabin is taller and its ramp longer to preserve the elevated rescue socket and a 22-degree slope.
- The trailer sits in the rear-right court to preserve the fixed enemy and consumable spawns.
- Interior seating and dashboard controls are simplified for the mobile mesh budget.
- The ground is supplied by terrain; skid marks are thin geometry rather than a baked ground texture.

# Crimson impact anomaly (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-49.418804, -36.955986, -0.898979] to [43.901131, 36.179825, 29.0] studs; dimensions [93.319935, 73.135811, 29.898979].
- 6,594 triangles (budget 18,000), 26 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 22. Optional cave objects: 2.

Largest objects:

| Object | Triangles |
|---|---:|
| CRM_Fragments_Basalt | 1,540 |
| CRM_RidgeShards_Crimson | 1,020 |
| CRM_SampleCase_Charcoal | 440 |
| CRM_CavePortal_Charcoal | 412 |
| CRM_Survey_Charcoal | 344 |
| CRM_ImpactRidges_Basalt | 280 |
| CRM_Crown_Crimson | 272 |
| CRM_CrystalRoots_CrimsonDark | 272 |
| CRM_Survey_Yellow | 224 |
| CRM_Survey_Sand | 212 |
| CRM_SurveyCableCollars_Metal | 184 |
| CRM_Fractures_Charcoal | 168 |

## Sockets (Blender coordinates, from the V3 baseline)

- `Entrances`: Entrance_01
- `EnemySpawns`: Enemy_01, Enemy_02
- `LootSpawns`: Loot_01
- `ConsumableSpawns`: Consumable_01
- `AstronautSpawns`: Astronaut_01
- `OreRegions`: OreRegion_01, OreRegion_02
- `NarrativeProps`: NarrativeProp_01
- `GameplaySockets`: ChamberCenter

## Notes

Six fractured basalt core lobes surround the open central ore court. A single Neon mesh named exactly CenterVein_Crimson forms the largest crown spike; other shards are separate. Ten broken impact ridges, spall, a survey tripod, sample case, warning beacon and optional west cave arch complete the site. All baseline sockets, including Loot_01, are preserved. Loot_01 has clear ground and four studs of approach in front. Sources: build.py; ../socket-baseline-2026-10-21.json; ../../../concepts/poi-expansion-2026-09-20/crimson-impact-09-reference.png; docs/specs/poi-remodel.md. Native Studio acceptance is pending.

## Rebuild

```powershell
python -B assets/models/poi-v4/crimson-impact-anomaly/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.

## Differences from the concept

- Rock surfaces use large flat basalt facets; photographic erosion, dust and texture maps are omitted.
- The meteor is fractured into an open horseshoe around the fixed central ore socket, instead of sealing the center with one solid boulder.
- The cave arch faces the baseline west entrance; the northeast rescue/cache court and southeast ore approach stay open.
- Survey hardware uses the camp family's sage/sand panels, charcoal feet, yellow fittings, orange stripes and cyan optics.
- Small scatter and crystal clusters are reduced and grouped by material for the mobile mesh budget.
- The arch is optional cave geometry; the main impact ring and core remain when that arch is omitted.

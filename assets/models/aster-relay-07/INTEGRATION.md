# Aster Relay 07: temporary POI replacement

The approved integration uses Aster's imported art at all five existing POI
locations. Four independent persistent templates retain their gameplay roles;
the Crimson role is instantiated twice. Each role can receive distinct art
later without replacing the others or changing the world-generation catalog.

## Installed source and Edit-mode checkpoint

Installed in the Game place (`114300851838412`) on 2026-09-20. The active
`ServerStorage.Assets.POIs` library contains exactly the four Aster-backed V3
templates below. Each contains 11 visual MeshParts and 30 collision proxies.
The seven previous templates were moved to
`ServerStorage.RetiredPOIs_PreAster_20260920`; the oversized native import was
retained separately as `AsterNativeImportSource`.

Four native Roblox model exports in this directory are now reusable repository
source, explicitly mapped by `default.project.json` to their corresponding
`ServerStorage.Assets.POIs` children:

- `CrashedCargoLander_V3.rbxm`
- `AbandonedDrillSite_V3.rbxm`
- `RoverConvoyWreck_V3.rbxm`
- `CrimsonImpactAnomaly_V3.rbxm`

The mesh and texture asset references are shared, while the four model files
and gameplay shells remain independent. Future Studio edits must be exported
back into the corresponding complete `.rbxm` source before rebuilding/syncing;
saving the place alone does not update these mapped files. The archives are
outside the active library and are not part of these four source exports.

The Blender-to-Roblox mapping is `(-x, z, y) * 2`. The art and colliders use
local offset `(-3, 0, 20)` for Cargo, Drill, and Crimson, and `(12, 0, 20)` for
Rover. The independent Rover offset keeps its existing enemy socket clear of
the cabin furniture. Placement roots, footprints, and socket transforms remain
unchanged.

Edit-mode verification passed 20 socket-volume clearance probes, rescue
overhead-ray checks, and doorway/floor probes for all four templates. Those
checks do not establish generated-world runtime behavior. Fresh Play,
generation regression, touch traversal, save, and publish evidence remain
pending at this checkpoint.

| Persistent template in `ServerStorage.Assets.POIs` | Placements | Footprint, studs | Preserved content |
| --- | ---: | --- | --- |
| `CrashedCargoLander_V3` | 1, level 2 | 82 x 62 | Two astronauts, one food spawn, one enemy |
| `AbandonedDrillSite_V3` | 1, level 3 | 88 x 68 | Two astronauts, one food spawn, one enemy, drill cave |
| `RoverConvoyWreck_V3` | 1, level 4 | 108 x 72 | One astronaut, one food spawn, two enemies |
| `CrimsonImpactAnomaly_V3` | 2, level 5 | 112 x 92 | Two enemies per placement; the first hosts the Crimson cave |

## Integration contract

- Replace each template's `Visuals` and deliberate `Collision`. Keep its
  `POIId`, `VariantId = "V3"`, `PrefabSchemaVersion = 1`, direct `PlacementRoot`
  PrimaryPart, footprint, and socket hierarchy. Use independent template
  instances even when the underlying mesh/texture asset IDs are shared.
- Preserve the exact existing socket transforms. All six standard folders
  remain: `Entrances`, `EnemySpawns`, `LootSpawns`, `ConsumableSpawns`,
  `AstronautSpawns`, and `OreRegions`, including unused markers. Retain existing
  optional `NarrativeProps` and `GameplaySockets` markers.
- Drill/Crimson `Entrance_01` represents cave projection, not the outpost's
  doorway. Moving its X/Z changes cave placement; changing Y/rotation does not
  align the cave. Drill `OreRegion_01` also anchors its legacy 56 x 24 x 56
  Cave region. Keep the visible building, colliders, and approaches clear of
  these seams.
- Visual MeshParts are anchored with collision, touch, and query disabled.
  Collision proxies are anchored, transparent, shadowless, collidable,
  queryable, and nontouching. Build floor/wall/stair proxies around the open
  entrance; neither old primitive hull colliders nor one solid building box
  provides usable interior access.
- Keep all visual and collision bounds inside the template's footprint plus
  10-stud apron and footprint-radius-plus-apron circle. Markers have the
  stricter footprint-radius bound. Do not import presentation terrain, cameras,
  lights, planning guides, executable content, or interaction objects.
- Retire all previous variants from the active POI library. Any retained
  backups must be outside `Assets.POIs`; inactive variants are still validated,
  and preferred-variant selection can otherwise retain old visuals.

`MapGenerationConfig.ASSET_SET_VERSION` advanced from 3 to 4 for the collision
and available-variant changes. `GENERATION_VERSION` remains 7 because the
placement/catalog semantics are preserved. Record a new repeatable manifest
digest; equality with the previous asset-set digest is not expected.

## Future independent art swaps

Replace only the selected role's `Visuals` and matching deliberate collision
under its existing `*_V3` shell. For example, updating `AbandonedDrillSite_V3`
later changes the drill expedition while the other Aster-backed roles remain.
Export the complete updated role template to its matching `.rbxm` file and
rebuild before considering the source change complete.
Changing `CrimsonImpactAnomaly_V3` changes both Crimson placements together.
Giving those two placements different art requires an explicit variant-selection
change; adding another variant alone does not randomize them.

Preserving footprint, root, sockets, collision, and variant set allows a pure
visual swap. Any later collision, socket, pivot, footprint, or available-variant
change requires another asset-set version bump and generation validation.

## Validation and evidence

Run against the Game place's actual authored assets and the mapped binary
sources. The checkpoint above confirms import and Edit-mode checks only;
record subsequent build, Play, save, and publish results separately.

In Studio Edit mode, validate the installed library:

```luau
return require(game.ServerScriptService.Server.Modules.WorldAssetTemplateInstaller).Validate()
```

With only the four role templates retained, expect 4 POI templates and 8
IndustrialDebris templates. A candidate can also be checked before installation
with `POIAssetRegistry.ValidateTemplate(poiId, model)`.

Focused cave/content and full manifest regressions use the current authored
library:

```luau
return require(game.ServerScriptService.Server.Tests.ChamberContentTests).Run()
```

```luau
return require(game.ServerScriptService.Server.Tests.MapGenerationTests).Run({ seedCount = 100 })
```

The manifest suite requires at least 100 seeds. For engine evidence, run two
fresh seed-104729 Plays, confirm matching new digests and `Ready`, all five
placements, five astronaut markers, three consumable markers, both cave paths,
and unobstructed outpost entrances/interiors. Check touch traversal and reveal
visibility. Once normal level publishers have completed and the world is Ready:

```luau
return require(game.ServerScriptService.Server.Tests.WorldGenerationReportTests).Run()
```

Registry and manifest validation do not prove physical doorway access or socket
clearance against the new collision proxies. Record those Play checks separately
from source/build results and from any save or publish operation.

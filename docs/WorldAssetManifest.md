# World Generation V3 Asset Manifest

This manifest records the playtest assets World Generation V3 can build today
and the exact seams for replacing them with final art. It does not assign or
invent Roblox asset IDs.

Status meanings:

- **Implemented** - constructed and consumed by the audited runtime path.
- **Playtest-ready** - coherent primitive art suitable for gameplay and visual
  QA, but not claimed as final art.
- **Needs final mesh** / **Needs final texture** - an artist may replace the
  primitive presentation while preserving its gameplay contract.
- **Needs audio** - an approved, licensed sound and/or a runtime consumer is
  still required. This does not imply that every Studio-authored `SoundId` is
  blank; authored Studio bindings are outside this source-only audit.
- **Optional polish** - safe to defer without breaking the gameplay contract.

Runtime evidence labels used below are intentionally strict:

- **Runtime-consumed** - a controller reads the named seam and attempts to use
  the asset during play.
- **Catalog-only** - the name is reserved in configuration, but no audited
  runtime code reads that catalog entry yet.
- **Studio binding TBD** - source identifies the lookup name, but the matching
  `Sound`/image/model and its asset ID or measured bounds are authored outside
  this repository and were not inspected for this documentation pass.

## Ownership and replacement policy

Persistent Studio-authored Models and MeshParts under `ServerStorage.Assets` are
now the production source of truth. `MapGenerationSystem` validates the active asset libraries
before any Terrain mutation, clones only selected templates, and never changes
or deletes the authored Models. The eight IndustrialDebris Models are
mandatory. The shipped place contains all six imported-rock categories with 46
valid sources in the audited asset set; individual missing, empty, duplicate,
or invalid rock sources are warned and skipped and never trigger primitive
fallback or source mutation. On 2026-08-13, an exact 21-Model allowlist of
retired primitive natural assets was removed from the live Studio Edit
DataModel after reference audit; the two required parent shells remain empty.
This is not yet a save/publish claim. A
POI remains valid when at least one complete registered variant exists, so
deleting only its preferred `*_V3` variant can deliberately fall back to an
older valid variant. A POI with no valid variant, or any malformed instance in
an active registry folder, fails closed; there is no silent primitive fallback.

`PrimitiveWorldAssetFactory.luau` remains only as the source for the explicit
one-time `WorldAssetTemplateInstaller.InstallMissing()` Studio Edit-mode tool.
The installer creates missing POI and IndustrialDebris Models, never overwrites
an existing Model, validates those active persistent templates, and rolls back
only Models it created if validation fails. It does not recreate primitive
natural rocks and is not called by world startup.

The active Game Edit place has seven POI variants, eight IndustrialDebris
templates, and the imported-rock library with 100 descendants. Its 21 legacy
primitive natural Models have been removed, while the empty `MapDecor.Rocks`
and `MapDecor.Landmarks` shells remain. Save or publish is still pending, so do
not describe that cleanup as persisted place state yet. Runtime clones under
`Workspace.GameMap.Generated` remain generated state; do not edit or save
those from Play mode.

The safe replacement seams are:

1. **POIs:** edit the persistent `*_V3` Model's `Visuals` and deliberate
   `Collision` directly. Preserve its identity, footprint, `PlacementRoot`,
   required folders, and consumed sockets unless the asset version and
   fixed-seed contract are intentionally changed.
2. **Industrial debris:** replace a persistent template's primitive `Visuals`
   with Parts or MeshParts while keeping its exact template name, `PlacementRoot`,
   `DecorFamily`, `CollisionClass`, `GroundPivotSchemaVersion`, collision
   folder, and family part budget.
3. **Imported rocks:** edit the categorized MeshParts or Models under
   `ServerStorage.Assets.Rocks`; preserve category paths and unique source names.
4. **Ore:** replace visuals inside the existing authored Large/Medium/Small
   resource models. Keep each Model name and its one direct
   `GameplayCollider`; the V3 manifest supplies class and geology metadata.
5. **Audio:** bind approved licensed/owned sounds to the runtime-consumed names
   in the final section. Do not treat a `DecorCatalog.AUDIO_HOOKS` name as live
   merely because it is cataloged; the integration matrix identifies the
   actual consumers. Source-controlled code does not assign new sound IDs.

Increment `ASSET_SET_VERSION` for a changed footprint, socket, collision, pivot,
or available variant set. Increment `GENERATION_VERSION` if placement selection
or manifest semantics change. A visual-only swap that preserves all placement
metadata should keep the manifest digest stable.

### Persistent editable hierarchy

```text
ServerStorage
`- Assets
   |- POIs
   |  |- CrashedCargoLander_V3
   |  |- AbandonedDrillSite_V3
   |  |- RoverConvoyWreck_V3
   |  `- CrimsonImpactAnomaly_V3
   |- Rocks                    # active imported natural-rock hierarchy
   |  |- Formation
   |  |  |- Formation_Low
   |  |  |- Formation_Medium
   |  |  `- Formation_Tall
   |  `- Loose
   |     |- Loose_Small
   |     |- Loose_Medium
   |     `- Loose_Upright
   `- MapDecor
      |- Rocks                 # required empty shell; 15 retired Models removed
      |- Landmarks             # required empty shell; 6 retired Models removed
      `- Debris                # 8 active IndustrialDebris Models
```

Three older authored `*_A` POI variants may remain in `POIs`, but selection is
never random: variants whose `VariantId` case-insensitively contains `v3` sort
first, then the lexicographically smallest asset name wins. Editing only an
`*_A` Model therefore does not change the generated world while its `*_V3`
sibling exists. Every inactive POI variant is still fully validated and can
abort startup if malformed. Backups, drafts, and disabled POI/debris variants
must live outside active `POIs` and `MapDecor.Debris` folders. Imported-rock
categories are recursively scanned for candidate Models and MeshParts; traversal
stops at each candidate root, so drafts should remain outside them because valid sources and duplicate names
participate in deterministic registration. The empty legacy hierarchy shells
`MapDecor.Rocks` and `MapDecor.Landmarks` are not registered.

Recommended edit loop:

1. Stop Play and work only in the Game place's Edit mode.
2. For a POI or IndustrialDebris prefab, clone the Model to `Workspace`, modify
   `Visuals` and deliberate collision geometry, then preserve its strict shell.
   For an imported rock, clone the source Model/MeshPart only as a work copy and
   preserve its category path and unique source name.
3. Return the exact canonical source Instance to its original ServerStorage
   folder and remove the Workspace work copy.
4. Start two fresh seed-`104729` generation-7 Plays. A schema mistake fails
   before Terrain is cleared; a visual-only edit should remain deterministic at
   the same source state. Compare against the accepted current generation-7
   digest when one is recorded; `6eaee2e5` is historical generation-3 evidence.
5. Save or publish the Game place. Rojo preserves these Studio-authored
   descendants through `$ignoreUnknownInstances`.

If a canonical POI or IndustrialDebris baseline is deliberately deleted, this
Edit-mode Command Bar call recreates only missing active templates and reports
every installed/skipped name:

```luau
return require(
	game.ServerScriptService.Server.Modules.WorldAssetTemplateInstaller
).InstallMissing()
```

It refuses Play mode and never overwrites an existing same-name Model.

### POI editing contract

Every active POI has this strict direct-child shell:

```text
<POIId>_<VariantId> [Archivable Model; PrimaryPart = PlacementRoot]
|- PlacementRoot [invisible BasePart]
|- Footprint [invisible BasePart]
|- Visuals [Folder; at least one BasePart]
|- Collision [Folder; at least one BasePart]
`- Sockets [Folder]
   |- Entrances
   |- EnemySpawns
   |- LootSpawns
   |- ConsumableSpawns
   |- AstronautSpawns
   |- OreRegions
   |- NarrativeProps [optional]
   `- GameplaySockets [optional]
```

Keep the Model's exact `PrefabSchemaVersion = 1`, `POIId`, and `VariantId`
attributes. `PlacementRoot` must remain its direct PrimaryPart. Root,
`Footprint`, and socket marker Parts must remain anchored, fully transparent,
noncolliding, nontouching, nonqueryable, and shadowless. Socket folders may
contain only leaf BaseParts with unique names; do not parent Attachments,
effects, geometry, or any other child under a marker. Scripts, LocalScripts,
ModuleScripts, `ProximityPrompt`s, and `ClickDetector`s are forbidden anywhere
inside a prefab, and every descendant must remain Archivable. The Model may
have no other direct children, `Sockets` may contain only the six standard
folders plus optional `NarrativeProps` and `GameplaySockets`, and optional
markers obey the same marker and bounds rules.

`Footprint.Size.X` and `.Z` must stay positive. Its X/Z center must remain
within 0.01 stud of `PlacementRoot`, and its horizontal axes must stay aligned
with the root. Every standard socket has two simultaneous horizontal bounds:
it may be at most 10 studs outside the oriented Footprint rectangle, and its
distance from `PlacementRoot` may not exceed half the Footprint diagonal. The
second radial rule can reject a marker that appears to fit the rectangular
apron. Drill `OreRegions.OreRegion_01` is stronger still: all rotated corners of
its complete 56 x 24 x 56 legacy Cave region must fit those bounds.

Within `Visuals`, every current part name is disposable. You may delete and
rebuild the cargo hull, drill machinery, rover wrecks, and the complete Crimson
laser/containment assembly. Gameplay does not look for names such as
`ContainmentFrame`, `ContainmentRing`, or `AnomalyCoreGlow`. Keep visible and
collision geometry inside the authored footprint plus its 10-stud Terrain
apron and inside the footprint-radius-plus-apron circle. The registry checks
all eight corners of every visual and collision BasePart against both limits.
Current footprints are 82 x 62 for Cargo, 88 x 68 for Drill, 108 x 72 for
Rover, and 112 x 92 for Crimson. Changing those sizes affects placement, route
clearance, pads, and deterministic transforms, so it requires an asset version
bump and the fixed-seed test matrix.

Every Visual BasePart must be anchored with `CanCollide`, `CanTouch`, and
`CanQuery` false. The `Collision` folder may be rebuilt and collider names or
the baseline count of three are not dependencies, but it must contain at least
one anchored, fully transparent, shadowless BasePart with `CanCollide = true`,
`CanQuery = true`, and `CanTouch = false`. These are hard registry checks. POI
publication preserves these authored physics settings; it does not normalize
them like decor publication does.

The cave seam is easy to misread: Drill and Crimson cave placement uses only
`Entrance_01`'s world X/Z position, the POI pivot, the host formation, and
configured chamber math. Its Y and rotation are ignored, and putting its X/Z
at `PlacementRoot` is invalid because the inward direction becomes degenerate.
Chamber yaw comes from the host formation rather than marker orientation. The
extra `GameplaySockets.ChamberCenter` marker is currently informational.
Moving the visible drill, containment lasers, or Crimson core does not move the
cave or Crimsonite. Move `Entrance_01` only when intentionally changing cave
projection and rerunning generation validation. If you move or remove the
Crimson containment/probe visuals, update `Collision.ProbeCollider` at the same
time or an invisible obstacle will stay behind. Update the west/east uplift
colliders only when moving their corresponding uplift visuals.

Enemy, loot, astronaut, and consumable content uses the socket positions (and
enemy spawns use the exact socket CFrame). Schema validation proves identity
and horizontal bounds, not that an artist-moved socket is above usable ground,
outside collision, or navigable. Treat vertical/socket changes as gameplay
changes and verify them in a fresh Play.

POI reveal gating currently controls BaseParts. Do not add enabled Lights,
Beams, ParticleEmitters, Trails, or Sounds to a later-level POI yet: they may be
visible or audible before its reveal. It stores/restores authored
`Transparency`, `CanCollide`, and `CanQuery`, but never gates `CanTouch`, so use
the explicit visual/collider physics rules above. Never author the runtime-only
attributes `WorldBandReady`, `WorldOriginalTransparency`,
`WorldOriginalCanCollide`, or `WorldOriginalCanQuery` on persistent templates.
The registry rejects those attributes anywhere in the Model. There is no
enforced MeshPart triangle budget; the documented 60-BasePart target still
needs normal art/performance judgment.

### IndustrialDebris and retired-reference contract

The strict shell below applies to the eight active IndustrialDebris Models. The
21 retired natural prefab names and nominal measurements remain documented only
as historical reference after their allowlisted live Edit removal; there are no
legacy Model instances left to edit. This shell does **not** apply to the active
imported-rock MeshParts/Models; their separate source contract is in **Natural
decor kit** below.

```text
<ExactCatalogTemplateName> [Archivable Model; PrimaryPart = PlacementRoot]
|- PlacementRoot [direct invisible BasePart]
|- Visuals [Folder; at least one BasePart]
`- Collision [Folder]
```

Keep the exact Model name and the exact `DecorFamily`, `CollisionClass`, and
`GroundPivotSchemaVersion = 1` attributes. Put every BasePart other than
`PlacementRoot` inside `Visuals` or `Collision`; stray geometry and embedded
scripts/prompts/click detectors are rejected, and every descendant must remain
Archivable. `PlacementRoot` is the ground
contact and rotation pivot. It must remain anchored, fully transparent,
noncolliding, nontouching, nonqueryable, shadowless, and have an identity
`PivotOffset`; keep +Y up and put it where the rock should meet Terrain. Save
the Model at canonical scale `1`. The active fixed IndustrialDebris layout uses
scale 1, an upward normal, and zero sink. Source catalog rows retain the retired
natural families' old scale/yaw/tilt/sink metadata for reference, but the 21
primitive Models were removed and production does not publish them.

`None` families require an empty `Collision` folder. `Simplified` and `Cover`
families require exactly one simple collider. The publisher makes visual Parts
anchored/noncolliding/nonqueryable and normalizes the collider, so visual
CanCollide settings are not gameplay collision. BasePart budgets are strict;
MeshPart triangles, texture memory, Lights, and particles are not yet budgeted
automatically. Do not leave Lights, Beams, ParticleEmitters, Trails, or Sounds
enabled in a persistent decor template: non-BasePart presentation is cloned as
authored and is not reveal-gated.

The active imported-rock planner now reserves conservative category envelopes
measured from each source pivot after maximum configured scale and tilt. A
future source that exceeds the documented category envelope can still overrun a
route, POI, ore node, camp path, or neighbor; update the envelope, bump/review
the asset version, and replay fixed seeds rather than assuming the new mesh is a
visual-only swap. A/B/C suffixes and `DecorCatalog.templateNames` apply only to
the legacy prefab rows below. Imported sources may use any unique name inside
the correct category; adding, removing, or renaming one changes the source
signature and deterministic selection domain.

### Generated geometry that is not an editable Model

| Generated content | Current authority | What can be edited today |
|---|---|---|
| `MajorFreshImpactCrater`, `CentralPeakCrater`, `OuterAnomalyCrater`, `ShallowCrater`, `FreshCrater`, `DegradedCrater`, `MeteoriteScatterZone`, `MajorEjectaFan`, `MajorEscarpment`, `LowRidge`, `FracturedRidge`, `EjectaStreak`, `MajorRille`, `Trench`, `SmallRille`, `CollapsedBasin`, and `Basin` | `FormationCatalog` plus `TerrainHeightmap` | Config/profile math only. These 17 archetypes produce 45 Smooth Terrain formations, not rock Models. |
| Craterlets A/B/C | `DecorCatalog.terrainStamp` plus `TerrainHeightmap` | Radius/depth/rim config only; they are Terrain stamps. |
| Drill excavation and Crimson chamber | `WorldManifestBuilderV3` plus `SubsurfaceCarver` | Configured carve dimensions and projection math. A decorative shell Model does not alter the Terrain carve. |
| Drill chamber debris arrangement | `projectIndustrialDebrisLayout()` | The eight persistent debris Models are editable; their two support and six prop transforms remain procedural. |
| Cave-resource, formation-resource, and decor sockets | Manifest data | Source/config math. Most are not persistent Instances. |
| Runtime POI clones, ore nodes, content markers, reveal effects, and diagnostics | Runtime publishers | Do not author them; edit their persistent source templates or config instead. |

## Editable V3 POIs

All four POI templates are primitive Models named `<POIId>_V3`, with
`VariantId = "V3"`. Visual parts are noninteractive; only deliberate invisible
colliders participate in movement and queries. Counts include the hidden
placement, footprint, and socket marker Parts. The footprint marker's authored
height is 0.5 stud; total rotated-model Y bounds have not been measured in
Studio and are explicitly TBD rather than inferred from individual Parts.

| Name | Status; current implementation; type | Dimensions | Material / palette | Collision | Part or triangle budget | Variants and placement rules | Required attachments / markers | Art direction | Replacement priority |
|---|---|---|---|---|---|---|---|---|---|
| `CrashedCargoLander_V3` | Playtest-ready; persistent editable primitive baseline | 82 x 0.5 x 62 footprint marker; complete model Y bounds **TBD - Studio measurement** | Metal, DiamondPlate, SmoothPlastic, and Neon; dark metal with orange/cyan accents | Three invisible boxes: hull, ramp, cargo | 40 current BaseParts; <=60 final runtime BaseParts; primitive triangles N/A; final-mesh triangles TBD by art review | One preferred `V3` variant; exactly one Level 2 placement; <=12-degree slope; >=160-stud POI spacing | No Attachment required. `PlacementRoot`, `Footprint`, and socket markers are Parts; exact sockets below | Damaged hull/nose, broken leg, open ramp, containers, fuel rack, antenna, beacon, hose, and impact trail | High |
| `AbandonedDrillSite_V3` | Playtest-ready; persistent editable primitive baseline | 88 x 0.5 x 68 footprint marker; complete model Y bounds **TBD - Studio measurement** | Metal, DiamondPlate, SmoothPlastic, Basalt, and Neon; dark industrial metal with orange/cyan accents | Three invisible boxes: drill base, mast, power box | 43 current BaseParts; <=60 final runtime BaseParts; primitive triangles N/A; final-mesh triangles TBD by art review | One preferred `V3` variant; exactly one Level 3 placement; <=12-degree slope; >=160-stud POI spacing | No Attachment required. `PlacementRoot`, `Footprint`, and socket markers are Parts; exact sockets below | Tall drill mast/head, power box, damaged floodlights, samples, cables, collapsed scaffold, and extraction debris | High |
| `RoverConvoyWreck_V3` | Playtest-ready; persistent editable primitive baseline | 108 x 0.5 x 72 footprint marker; complete model Y bounds **TBD - Studio measurement** | Metal, DiamondPlate, Rubber, and Neon; dark convoy metal with orange/cyan accents | Three invisible boxes: two rovers and cargo sled | 44 current BaseParts; <=60 final runtime BaseParts; primitive triangles N/A; final-mesh triangles TBD by art review | One preferred `V3` variant; exactly one Level 4 placement; <=12-degree slope; >=160-stud POI spacing | No Attachment required. `PlacementRoot`, `Footprint`, and socket markers are Parts; exact sockets below | Two distinct wrecked rovers, missing/detached wheels, cargo sled, crates, route marker, beacon, and failure trail | High |
| `CrimsonImpactAnomaly_V3` | Playtest-ready; persistent editable primitive baseline; needs final mesh/texture/effect polish | 112 x 0.5 x 92 footprint marker; complete model Y bounds **TBD - Studio measurement** | Basalt, Metal, DiamondPlate, and Neon; dark uplift with restrained orange and dominant crimson accents | Three invisible boxes: probe and two large uplift pieces | 47 current BaseParts; <=60 final runtime BaseParts; primitive triangles N/A; final-mesh triangles TBD by art review | One preferred `V3` variant; exactly two Level 5 placements; <=12-degree slope; >=200-stud POI spacing | No Attachment required. `PlacementRoot`, `Footprint`, and socket markers are Parts; exact sockets below | Shattered uplift ring, red fractures, failed probe/containment frame, research cases, warning beacon, and central glow | Highest |

`POICatalog.MAX_TOTAL` is five. `CrimsonImpactAnomaly` has
`minCount = maxCount = 2`; every other definition remains at
`minCount = maxCount = 1`. Mesh triangle budgets require an art review and are
intentionally not invented here.

### Required POI sockets

Every variant must retain the six standard socket folders even when a folder is
empty: `Entrances`, `EnemySpawns`, `LootSpawns`, `ConsumableSpawns`,
`AstronautSpawns`, and `OreRegions`. V3 primitives also publish
`NarrativeProps`; the drill and Crimson POIs publish `GameplaySockets` with a
`ChamberCenter` marker.

| POI | Must remain for current content | Present but not currently content-spawned |
|---|---|---|
| Cargo lander | At least one entrance (keep `Entrance_01`), `Enemy_01`, `Consumable_01`, `Astronaut_01` (`Astronaut_02` unused since 2026-11-14: one astronaut per site) | `Loot_01`, `OreRegion_01`, `NarrativeProp_01` |
| Drill site | `Entrance_01`, `Enemy_01`, `Consumable_01`, `Astronaut_01` (`Astronaut_02` unused since 2026-11-14), `OreRegion_01` | `Loot_01`, `NarrativeProp_01`, `ChamberCenter` |
| Rover convoy | At least one entrance (keep `Entrance_01`), `Enemy_01`, `Enemy_02`, `Consumable_01`, `Astronaut_01` | `Loot_01`, `OreRegion_01`, `NarrativeProp_01` |
| Crimson anomaly | `Entrance_01`, `Enemy_01`, `Enemy_02` | `Loot_01`, `Consumable_01`, `Astronaut_01`, `OreRegion_01`, `OreRegion_02`, `NarrativeProp_01`, `ChamberCenter` |

`POICatalog` currently consumes no Crimson consumable or astronaut socket, but
the primitive markers provide a stable future art/gameplay seam. Do not remove
any socket without checking both the catalog and content validator. Every
standard-folder marker, including a marker not currently content-spawned, is
still collected and checked during POI placement. Only `NarrativeProps` and
`GameplaySockets.ChamberCenter` are ignored by current gameplay placement; the
registry still enforces their marker physics, names, and footprint bounds.

## Natural decor kit

Natural surface clusters now publish from the imported rock library under
`ServerStorage.Assets.Rocks`. The 21 retired primitive natural templates listed
below were removed from live Edit state on 2026-08-13 after an exact reference
audit; only their empty `MapDecor.Rocks` and `MapDecor.Landmarks` shells remain.
No save or publish is claimed yet. Craterlets still define three deterministic Terrain
stamp profiles. The fixed Drill-chamber IndustrialDebris layout remains active
and uses eight persistent templates with procedural fixed transforms, scale 1,
an upward normal, and zero sink.

### Active imported-rock source contract

Each category is recursively scanned for candidate Models and MeshParts; valid
sources are sorted by name and then full path. A valid source is Archivable,
contains at least one MeshPart, contains no visible ordinary BasePart, and has no
script, prompt, or click-detector behavior. A Model may contain invisible helper
Parts, but publication forces every non-MeshPart BasePart invisible and
noninteractive. Source naming is intentionally open beyond uniqueness: imported
rocks do not need `_A/_B/_C` suffixes. Missing, empty, duplicate, or invalid
sources warn and skip; they never create visible primitive fallback geology.

The 2026-08-13 live Edit-place audit measured 46 valid sources, zero invalid
sources, and signature `843b7400`:

| Category | Source path below `Assets/Rocks` | Sources | Runtime use | Scale | Burial | Max tilt | Imported collision | Visual envelope radius |
|---|---|---:|---|---:|---:|---:|---|---:|
| `Formation_Low` | `Formation/Formation_Low` | 7 | Low shelves, ejecta/outcrop transitions, and lower supports | 0.85-1.25 | 15-30% | 18 deg | None | 24 |
| `Formation_Medium` | `Formation/Formation_Medium` | 3 | Ridge/crater-rim features and primary local silhouettes | 0.90-1.20 | 18-32% | 15 deg | Generated simplified proxy | 24 |
| `Formation_Tall` | `Formation/Formation_Tall` | 4 | Rare skyline, shield-approach, and major ridge landmarks | 0.90-1.15 | 18-35% | 10 deg | Generated cover proxy | 38 |
| `Loose_Small` | `Loose/Loose_Small` | 10 | Localized impact debris and fragments around larger features | 0.75-1.30 | 10-30% | 24 deg | None | 9.25 |
| `Loose_Medium` | `Loose/Loose_Medium` | 7 | Boulder fields, crater/ridge debris, and formation support | 0.80-1.25 | 12-25% | 22 deg | None | 10.75 |
| `Loose_Upright` | `Loose/Loose_Upright` | 15 | Sparse vertical accents at fractures, rims, and ridges | 0.85-1.15 | 12-22% | 12 deg | None | 14.25 |

These are source counts and conservative pivot-to-visible-envelope radii after
maximum configured scale and tilt, not runtime placement counts or collider
radii. Each accepted generation-5 Play must record its separately measured
placed and per-category counts.

Before burial, `ImportedRockPublisher` measures every aligned visible MeshPart
corner from the placement pivot. If the resulting radius exceeds the category
envelope, the clone is rejected and `VisualEnvelopeRejectedCount` increments;
accepted rocks record that measurement in `RockVisualFootprintRadius`.
`OverlapRejectedCount` has a different meaning: it increments only when
`RockFootprintRadius`--the pivot-aware full aligned-clone bounds radius scaled by
the category minimum-separation ratio--intersects the occupied-rock grid. Keep
the two metrics separate when deciding whether to revise an asset envelope or a
cluster's spacing.

The publisher consumes the exact `rockCategory` already stored in the manifest.
It does not derive a replacement category from `assetFamily`, and it never falls
back to another category. An unavailable requested category warns, records
`MissingCategory`, and skips that placement.

Family weight tables remain constrained catalog metadata, but procedural rock
assemblies do not roll a category independently from their role. The builder
consumes the deterministic ordinal recipe and stores that exact category in the
manifest:

| Family | Imported category weights |
|---|---|
| `RegolithBoulders` | `Loose_Medium 70`, `Loose_Small 30` |
| `BasaltShards` | `Loose_Small 70`, `Loose_Upright 30` |
| `EjectaSlabs` | `Formation_Low 65`, `Loose_Medium 35` |
| `MetallicMeteoriteFragments` | `Loose_Small 75`, `Loose_Medium 25` |
| `RidgeOutcrops` | `Formation_Medium 100` |
| `FractureOutcrops` | `Formation_Medium 75`, `Loose_Upright 25` |
| `CraterRimOutcrops` | `Formation_Medium 74`, `Formation_Low 26` |
| `RockfallClusters` | `Loose_Medium 55`, `Loose_Small 30`, `Formation_Low 15` |

`Formation_Tall` is deliberately absent from every generic family weight.
Loose debris remains localized inside meaningful formation-derived clusters
instead of uniformly scattering all categories.

Every natural surface placement stores digest-covered `rockCategory`,
`assemblyType`, and `assemblyRole` values. The required recipe prefixes are:

| Assembly type | Required deterministic prefix | Required roles |
|---|---|---|
| `CraterEjecta` | `Loose_Medium`, `Loose_Small`, `Loose_Small`, `Loose_Small` | `RimAnchor`, `EjectaFragment`, `OuterScatter`, `EjectaFragment` |
| `RidgeFeature` | `Formation_Medium`, `Loose_Medium`, `Loose_Small` | `Spine`, `Shoulder`, `Scree` |
| `LocalOutcrop` | `Formation_Low`, `Loose_Medium`, `Loose_Small`, `Loose_Small` | `OutcropCore`, `FootRock`, `ChipScatter`, `ChipScatter` |
| `BoulderField` | `Loose_Medium`, `Loose_Medium`, then four `Loose_Small` | `FieldAnchor`, `Satellite`, then four `SmallScatter` |
| `SightlineFormation` | Targeted once per map; when present, one `Formation_Tall` landmark, one `Formation_Medium` shoulder, and one lower core foot retaining an already-safe `Formation_Low` or `Loose_Medium` category | `Landmark`, `SightlineShoulder`, `SightlineCoreFoot` |

The generic recipes remain explicit for every optional ordinal as well. The
publisher consumes the exact manifest category without substitution. Required
cores publish first and may use controlled same-cluster overlap at the
configured `0.25` minimum visual-radius ratio. Required loose-rock cores from
neighboring clusters may use `0.15`; optional pieces and every cross-cluster
pair involving a formation or Tall rock retain ordinary rejection. The Sightline Tall root is
independently revalidated against the 38-stud Tall envelope, and each Sightline
candidate contains at least three placements. Crater ejecta still faces outward
with at most `+/-8` degrees of deterministic jitter.

Historical generation-5 evidence passed the representative `7/7` and focused
`6/6` lanes. A live seed-`104729` Play reached `Ready` with digest `08a4fcd0`, 45
formations, 126 deposits, 47 clusters, 158 published rocks, one Tall landmark,
and all five assemblies. Missing-category, surface, and visual-envelope
rejections were zero; overlap rejections were seven. `Playable` took 13.03
seconds, producing the configured over-10-second warning, and total time to
`Ready` was 18.26 seconds. This is structural and runtime evidence, not rendered
visual approval; human visual review remains pending.

Surface generation normally publishes at least one local cluster for every
formation. Optional local decoration may be omitted on any formation, including
POI and cave hosts, with the digest-marked reason
`ResourceClearanceOccluded`, `PlacementConstraints`, or
`SelectionConstraints`. The resource-clearance form is accepted only when a
complete resource-blind required prefix has an exact protected resource blocker;
its certificate stores the prefix in `witnessPlacements` and the first exact
blocking resource `sourceSocketId` in `witnessBlockerSourceSocketId`. Every
omitted formation publishes no surface cluster or decoration sockets. This is
manifest planning state, not a missing imported asset or publisher fallback,
and it does not alter resource selection, demand, positions, yields, or mining
rewards. Seven omissions and `0.16` of all formations are visual-quality
targets. Exceeding either target is reported and warns at runtime without
invalidating the map.

Omission validation reconstructs the deterministic maximum-party allocation
plus protected targeted resource sockets, resolves the recorded blocker, and
checks the witness root against the formation's exact configured decor-anchor
domain: its fallback domain or an authored edge-socket band. This check uses the
configured `0.01`-stud asset-position tolerance, which must remain below `0.1`
stud. The blocker may intersect any certified placement and is checked against
that placement ordinal's exact influence radius. Neither same-level decoration
nor another cluster in the witness family is required. The expected
Terrain-stamp families, all four generic assembly types, one Tall Sightline, and
surface decor in each reveal level are reported visual-quality targets. Every
rock that is actually emitted retains the complete configured
pivot-to-visible-envelope clearance for its selected category, including
visual-only `None` collision categories, and must pass its exact recipe,
geometry, reveal, Terrain-stamp, slope, band, route, camp, POI, resource, and
spacing checks. More than one Sightline remains invalid. An omission is never
permission to clip an emitted mesh into protected content or another placement.

Per-family budgets and the 690-900 global range are likewise visual-quality
targets during manifest planning. Ordinary density fill stops at those targets.
When a formation still needs required semantic coverage, generation may select
the minimum safe prefix beyond a family target or beyond 900, up to the
1,110-part surface ceiling that reserves 90 parts for `IndustrialDebris` inside
the 1,200-part combined hard ceiling. Only the target flags and warnings change;
asset-envelope, Terrain-stamp, slope, spacing, and hard-budget checks remain
mandatory.

Before Terrain is mutated, `ImportedRockPublisher.PreflightBudget` resolves the
same exact deterministic source that publication will choose for every surface
rock. It counts each source's BaseParts and the generated simplified collision
proxy, rejects a source above its family's per-placement budget, and enforces
420 imported instances and 1,110 exact imported published parts. The latter
leaves the configured 90-part `IndustrialDebris` reserve inside the 1,200-part
combined hard ceiling. These are publication budgets, so a future multi-part
source cannot silently pass a one-placement manifest estimate.

The final Terrain sampler supplies each placement's palette. Slate maps to RGB
`95,113,126`, Rock/default to `109,119,136`, and Basalt or CrackedLava to
`40,43,49`. A stable brightness multiplier from `0.94` through `1.06` tints
every MeshPart and child `SurfaceAppearance.Color`; MeshId, TextureID, and
authored surface maps remain intact.

Determinism does not depend on Explorer order. The registry records the sorted
source library in a source signature. The manifest's `RockAssemblyCategory`
stream chooses and digests the exact category; the publisher then resolves a
source only inside that category and derives source/transform/burial/tint from
`<worldSeed>:<clusterId>:<placementIndex>`. Publication lives at:

```text
Workspace.GameMap.Generated.Decor.ImportedRocks
`- Level_XX
   `- <DecorationClusterId>
      `- <generated selected asset>
```

A skipped placement records stable ID `L<LL>:<clusterId>:<NNN>` using a
zero-padded level and placement index, and exactly one of four reasons:
`MissingCategory`, `MissingSurface`, `VisualEnvelope`, or `Overlap`. Completed
level folders persist the records in `RejectedRockPlacementsJson` with
`RejectionRecordSchemaVersion = 1`. A completed level is reused only when
manifest digest, source signature, and rejection schema match; reuse decodes
and returns the same persisted records. Otherwise the publisher stages a
replacement and swaps only its owned `Level_XX` folder after success. It refuses
to replace unowned content.

### Studio placement-review overlays

The Studio-only `POIExclusionZones` mode draws each exact yawed POI footprint
and its conservative footprint-radius plus 14-stud-clearance disc.
`RockPlacementBounds` draws the actual published Model/MeshPart bounds and
labels category/source/terrain region. `RejectedRockPlacements` displays the
stable four-reason records with a 48-marker cap and a 32-stud applied-radius
cap. `TerrainRegionTypes` samples logical reveal-region identity and Terrain
material/palette at the center plus six 12-point rings, exactly 73 points. These
are non-colliding, non-queryable, signature-reused diagnostic instances and are
not authored asset inventory.

### Retired legacy references, active IndustrialDebris, and Terrain stamps

Every name in the `Templates` column below is an individual legacy or
IndustrialDebris prefab covered by its family row and the per-variant
measurements in **Decor authoring details**. Legacy natural entries are retired
reference names whose 21 live Model instances were removed; they are neither
editable persistent assets nor runtime sources. IndustrialDebris
remains active and editable; its current primitive triangle budget is N/A. A
replacement MeshPart's triangle budget is **TBD - art review and Studio
profiling**. Craterlets are procedural Terrain geometry, so mesh/texture,
triangle budget, and authored attachments are N/A. Active IndustrialDebris
templates require `PlacementRoot`, `Visuals`, and `Collision` instances, but no
Attachment. The table's Collision column is the prefab contract only; imported
category collision is specified above.

| Family | Templates | Count | Per-template primitive part budget | Full-map family cap | Collision | Status and art direction |
|---|---|---:|---:|---:|---|---|
| RegolithBoulders | `World_RegolithBoulder_A`, `_B`, `_C` | 3 | 3 | 162 | Simplified | Legacy reference only; runtime uses imported rocks |
| BasaltShards | `World_BasaltShard_A`, `_B`, `_C` | 3 | 3 | 132 | None | Legacy reference only; runtime uses imported rocks |
| EjectaSlabs | `World_EjectaSlab_A`, `_B`, `_C` | 3 | 3 | 100 | None | Legacy reference only; runtime uses imported rocks |
| MetallicMeteoriteFragments | `World_MetallicMeteoriteFragment_A`, `_B`, `_C` | 3 | 3 | 70 | None | Legacy reference only; runtime uses imported rocks |
| RidgeOutcrops | `World_RidgeOutcrop_A`, `_B` | 2 | 6 | 70 | Cover | Legacy reference only; runtime uses imported rocks |
| FractureOutcrops | `World_FractureOutcrop_A`, `_B` | 2 | 6 | 70 | Simplified | Legacy reference only; runtime uses imported rocks |
| CraterRimOutcrops | `World_CraterRimOutcrop_A`, `_B` | 2 | 6 | 72 | Simplified | Legacy reference only; runtime uses imported rocks |
| RockfallClusters | `World_RockfallCluster_A`, `_B`, `_C` | 3 | 12 | 108 | Simplified | Legacy reference only; runtime uses imported rocks |
| IndustrialDebris | `World_IndustrialDebris_Panel`, `_Tube`, `_Cable`, `_Crate`, `_Hull`, `_Light`, `_Track`, `_Beam` | 8 | 5 | 90 | None | Playtest-ready metal/orange/cyan debris vocabulary; final POI-matched mesh/texture recommended |
| Craterlets | `World_Craterlet_A`, `_B`, `_C` profile names | 3 terrain profiles | 0 | 0 | None | Implemented as manifest terrain stamps; optional surface-detail polish |

Catalog family caps remain deterministic placement-cost inputs even though
natural clusters now publish imported meshes with a separate measured part
budget. The 72/108 crater-rim and rockfall caps align with their 6/12-part
atomic placement costs while preserving their former combined allowance.
Combined imported rocks and IndustrialDebris fail above the 1,200-Part
hard cap. The target for Parts visible around a typical player is 180.
The current family caps total 874 planning parts. Regolith and Basalt retain the
additional semantic-core headroom required by complete assembly prefixes; the
measured imported-rock ceiling and 1,200-Part combined hard cap remain separate.

### Decor authoring details

Natural-family dimensions below record the nominal retired primitive geometry;
they do not describe imported runtime MeshParts or current Studio instances.
Only the IndustrialDebris row
remains an active prefab contract. Its templates require a direct
`PlacementRoot` PrimaryPart plus `Visuals` and `Collision` folders. `Actual` is
the measured baseline BasePart count excluding the transparent placement root;
`Allowed` is `DecorCatalog.primitivePartBudget`.

| Family | Nominal geometry | Materials / palette | Placement envelope | Actual / allowed parts | Replacement priority |
|---|---|---|---|---:|---|
| RegolithBoulders | A 5.8 x 4.2 x 5.1; B 6.8 x 3.8 x 4.7; C 5.1 x 5.5 x 4.8 | Slate body with Rock face; dark gray 91/94/101 and pale face 119/122/129 | Dark basin, meteorite scatter, highland pocket, or general terrain; 3-7 pieces in a 12-30-stud cluster; spacing >=5; slope <=24 degrees; sink 0.5-2.2; scale 0.55-1.65 | 3 / 3 | Medium |
| BasaltShards | A 2.55 x 5.65 x 2.7; B 2.8 x 6.8 x 2.7; C 3.05 x 7.95 x 2.7 | Basalt with Rock edge; near-black 42/47/54 and edge 67/72/80 | Basalt ridge/fracture, dark rille, or trench wall; 3-8 in 10-24 studs; spacing >=3.5; slope <=34; sink 0.25-1.4; scale 0.5-1.45 | 2 / 3 | Medium |
| EjectaSlabs | A 7 x 1.1 x 5.7; B 8 x 1.3 x 4.2; C 9 x 1.5 x 5.7 | Rock and Slate; pale gray 157/158/156 and highlight 190/189/181 | Pale ejecta, shallow scatter, or broken rim; 3-7 in 14-34 studs; spacing >=5; slope <=28; sink 0.35-1.25; scale 0.65-1.6 | 2 / 3 | Medium |
| MetallicMeteoriteFragments | A 4.6 x 3.55 x 4.3; B 5.4 x 4 x 3.5; C 6.2 x 4.45 x 4.3 | Slate shell with Metal face; 45/53/61 and 150/165/171 | CarbonaceousMeteoriteField, metallic boulder, or meteorite scatter; 3-6 in 10-25 studs; spacing >=4; slope <=25; sink 0.3-1.35; scale 0.55-1.4 | 2 / 3 | Medium |
| RidgeOutcrops | A 14 x 8 x 5; B 14 x 10 x 5; both use an 11.2 x 2.5 x 7 buried base | Basalt main/broken exposure in near-black and dark-edge colors; Rock buried base | Exposed ridge/highland faces; 1-3 in 16-34 studs; spacing >=10; slope <=30; sink 1.4-4; scale 0.8-1.5 | 4 / 6 | High |
| FractureOutcrops | A 10 x 8 x 5; B 10 x 10 x 5; both use an 8 x 2.5 x 7 base | Basalt main/broken exposure in the dark-edge color; Rock buried base | Rille/fracture pockets; 2-4 in 10-24 studs; spacing >=6; slope <=38; sink 0.8-2.8; scale 0.7-1.35 | 4 / 6 | High |
| CraterRimOutcrops | A 10 x 8 x 5; B 10 x 10 x 5; both use an 8 x 2.5 x 7 base | Basalt-material pale main exposure, dark basalt broken edge, and Rock-material pale buried base | Crater walls and broken rims; 2-4 in 12-28 studs; spacing >=7; slope <=32; sink 0.9-3; scale 0.75-1.45 | 4 / 6 | High |
| RockfallClusters | A/B/C collider envelopes 5.5/6.5/7.5 x 2.6 x 5.5/6.5/7.5, containing 8/9/10 wedges | Basalt | Ridge bases, deep fractures, crater walls, or escarpments; 4-10 in 14-32 studs; spacing >=3.5; slope <=36; sink 0.35-2; scale 0.55-1.45 | 9/10/11 / 12 | High |
| IndustrialDebris | Panel 5 x 0.6 x 3.5; Hull 7 x 0.6 x 4; Tube 1.1 x 1.1 x 6; Cable 1.1 x 1.1 x 8; Crate 4.3 x 3.4 x 4.3; Light 3.4 x 1.6 x 2; Track about 3 x 0.85 x 7; Beam is a five-part support gantry about 9 studs wide and 12.15 high, with two posts, a header, and two braces | Metal, DiamondPlate, SmoothPlastic, and Neon | Live path: one fixed Drill-chamber cluster at scale 1 with eight placements (Beam twice, then Light, Panel, Cable, Crate, Track, Tube) and no surface sink. Hull is installed/editable but not currently selected. The generic 4-10 / 10-30-stud / slope / sink / scale values are catalog capacity only. | 1-5 / 5 | High |
| Craterlets | A/B/C base radii 6/8/10, depths 1.4/1.8/2.2, rim heights 0.35/0.45/0.55, rim-blend ratios 0.38/0.35/0.32; runtime scale 0.65-1.45 | Samples the underlying Terrain material | General terrain, dark basin, or shallow ejecta; 1-3 stamps in 8-22 studs; spacing >=10; slope <=18; maximum 12 stamps map-wide | 0 / 0 | Implemented geometry; no mesh replacement |

Physical placement clears POI footprints by the 14-stud baseline plus its
influence radius, allocated deposit positions by 8, raid-route cores by 10, and
the central reserve by 10. Terrain stamps additionally keep their complete
influence disk clear of every height sample used by the rotated POI apron's
four-stud slope stencil. The catalog's
`CLUSTER_ROUTE_GAP_STUDS` and `STATION_CLEARANCE_STUDS` fields are currently
validated metadata, not additional planner checks. Normal-alignment tilt is
capped at 24 degrees. The priority column is the art handoff order; it does not
affect deterministic selection.

### Collision classes

| Class | Imported-rock publication | IndustrialDebris publication |
|---|---|---|
| `None` | MeshParts are anchored, noncolliding, nontouching, and nonqueryable; no proxy is created. Invisible helper Parts stay invisible and noninteractive. | Authored `Collision` descendants are removed. |
| `Simplified` | Exactly one invisible anchored proxy is generated from the selected clone's bounds at the configured `0.72` size ratio; it collides and queries but does not touch. | The template must author exactly one invisible anchored collider. Publication preserves its authored Size/CFrame and normalizes physics. |
| `Cover` | Exactly one invisible anchored proxy is generated at the `0.84` bounds ratio with at least five studs of height; it collides and queries but does not touch. | The template must author exactly one invisible anchored collider. The `0.84`/five-stud imported proxy settings do not resize the authored prefab collider. |

The three-stud tiny-prop collision/shadow suppression belongs to prefab
publication. Imported categories have their explicit collision assignment in
the active table above; Loose and Formation_Low remain `None`, while Medium and
Tall receive their one generated proxy.

## Resource visual families

The live mining path remains the authored resource library:

```text
ServerStorage.Assets.Resources
|- Metals
|  `- <AuthoredName>
|     |- <AuthoredName>_Node_Large
|     |- <AuthoredName>_Node_Medium
|     `- <AuthoredName>_Node_Small
`- Crystals
   `- <AuthoredName>
      `- ...same three stages
```

Every node stage must be an Archivable Model with one direct BasePart named
`GameplayCollider`. The collider becomes the PrimaryPart, is transparent,
colliding, and queryable. All detailed visual parts are anchored,
noncolliding, nontouching, and nonqueryable. Current code does not require a
model attachment; future `MiningVFX` or `Glint` attachments are optional polish
until a consumer is added.

The V3 primitive factory can also construct 27 class-oriented fallback/preview
models (`Ore_<Resource>_<Small|Standard|Rich>_A`), but
`includeFallbackOreTemplates` is intentionally `false` during startup. These
models are not a silent replacement for missing authored mining assets.

| Resource family | Category / authored name | Required silhouette and material read | Impact data | Status; current implementation; type | Authored dimensions / part or triangle budget |
|---|---|---|---|---|---|
| Coal | Metal / `Coal` | Matte rounded coal nodules in dark meteorite rock with restrained warm flecks | Rock | Existing authored runtime Models; primitive preview available but startup-disabled; final texture polish optional | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Iron | Metal / `Iron` | Broad blunt gunmetal plates with a secondary oxidized undertone | Metal | Existing authored runtime Models; primitive preview available but startup-disabled; final mesh/texture recommended | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Silver | Metal / `Silver` | Pale reflective blade-like seams and clean linear glints | Metal | Existing authored runtime Models; primitive preview available but startup-disabled; final mesh/texture recommended | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Bismuth | Metal / `Bismuth` | Stepped geometric terraces with restrained magenta/teal/violet iridescence | Metal | Existing authored runtime Models; primitive preview available but startup-disabled; final mesh/material recommended | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Gold | Metal / `Gold` | Warm branching seams and compact heavy nuggets | Metal | Existing authored runtime Models; primitive preview available but startup-disabled; final mesh/texture recommended | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Rosalite | Crystal / authored `Rosalight` | Short rose prisms or petal clusters with a pale core | Crystal | Existing authored runtime Models; primitive preview available but startup-disabled; naming alias must be preserved | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Veridite | Crystal / `Veridite` | Narrow green-teal needles and triangular spikes | Crystal | Existing authored runtime Models; primitive preview available but startup-disabled; final mesh recommended | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Lunacite | Crystal / `Lunacite` | Pale blue-white crescent plates or long flat blades readable in shadow | Crystal | Existing authored runtime Models; primitive preview available but startup-disabled; final mesh recommended | **TBD - measure every Large/Medium/Small authored Model in Studio** |
| Crimsonite | Crystal / `Crimsonite` | Deep-red branching spears, dark core, and restrained internal shimmer | Crystal | Existing authored runtime Models; primitive preview available but startup-disabled; final mesh/effect is highest priority | **TBD - measure every Large/Medium/Small authored Model in Studio** |

For each resource above, the exact authored material mix, visual BasePart count,
MeshPart triangle count, and total model bounds remain Studio-binding
measurements; source does not contain those Models. Their shared collision
contract is one direct transparent `GameplayCollider` Part, with detailed
visuals noncolliding/nontouching/nonqueryable. The three required authored
variants are Large, Medium, and Small. No Attachment is required. Placement is
formation/habitat-derived and follows the clearance/slope/standing-space rules
below. The per-resource silhouette row and the priority in **Resource art and
icon brief** are the art-direction and replacement contract.

### Three deposit classes

The manifest class controls the initial authored stage and multiplies all
configured drops. It does not require three new art families per resource.

| Class | Authored node stage | Primitive preview scale | Preview visible pieces | Preview BaseParts including hitbox | Collision |
|---|---|---:|---:|---:|---|
| Small | Small | 0.72x | 5 | 6 | One forgiving invisible `GameplayCollider` |
| Standard | Medium | 1.00x | 7 | 8 | One forgiving invisible `GameplayCollider` |
| Rich | Large | 1.35x | 10 | 11 | One forgiving invisible `GameplayCollider` |

The factory-built primitive preview uses a 7.5 x 4.2 x 7.5-stud Standard
hitbox, scaled with
the class. The authored runtime hitbox remains authoritative and should be
larger than the detailed cluster without blocking normal walking.

The resulting preview collider sizes are 5.4 x 3.024 x 5.4 for Small, 7.5 x
4.2 x 7.5 for Standard, and 10.125 x 5.67 x 10.125 for Rich. Each fallback
template requires a direct `GameplayCollider` PrimaryPart and a `Visuals`
folder; it has no required Attachment. Optional future `MiningVFX` or `Glint`
attachments must not become gameplay dependencies. The live authored mining
families are the runtime source of truth, and their exact dimensions and part
counts remain **TBD - measure in Studio before final-art acceptance**. Primitive
preview geometry has no MeshPart triangle budget (N/A); future replacement-mesh
triangle budgets are TBD after profiling.

Every selected resource clears the camp by 92 studs, routes by 10, POIs by 12
(whose local Terrain blend is 10 studs), decor by 8, and other deposits by 12;
it must be on an allowed
habitat, in its reveal band, at no more than 24 degrees slope, and provide at
least a five-stud standing radius. Approach count, burial, float, and exposure
limits are configured but remain Studio-QA measurements until the manifest
records collision-aware evidence.

### Resource art and icon brief

| Resource | Primitive material / color | Audio-impact family | Rare ambience | Icon and replacement brief | Priority |
|---|---|---|---|---|---|
| Coal | Slate nodules; RGB 49/52/57 | Rock | No | Keep a blunt dark coal cluster readable against regolith; existing icon remains authoritative, with final texture optional | Low |
| Iron | Metal nodules; RGB 180/94/47 | Metal | No | Broad oxidized gunmetal plates, not a generic gray rock; retain existing icon until a matching render is approved | Medium |
| Silver | Metal nodules; RGB 205/223/230 | Metal | No | Pale blade-like seams with one clean highlight; avoid relying on brightness alone | Medium |
| Bismuth | Metal nodules; RGB 156/92/204 | Metal | No | Stepped terraces with restrained magenta/teal/violet read; final material study required | Medium |
| Gold | Metal nodules; RGB 232/174/43 | Metal | No | Compact heavy nuggets and branching seams; preserve a warm silhouette distinct from Iron | Medium |
| Rosalite | Glass wedges at 0.16 transparency; RGB 236/105/164 | Crystal | Yes | Short rose prisms/petal cluster with pale core; preserve authored `Rosalight` alias | Medium |
| Veridite | Glass wedges at 0.16 transparency; RGB 57/196/119 | Crystal | Yes | Narrow green-teal needles and triangular spikes | Medium |
| Lunacite | Glass wedges at 0.16 transparency; RGB 64/170/224 | Crystal | Yes | Pale crescent plates or long flat blades that remain readable in shadow | High |
| Crimsonite | Neon wedges at 0.08 transparency; RGB 221/43/61 | Crystal | Yes | Deep-red branching spears with dark core and restrained internal shimmer; final mesh/effect and eventual matching icon are highest priority | Highest |

No new icon asset ID is assigned by V3. Existing authored UI presentation is
left in place; its exact image IDs, pixel dimensions, and asset-license state are
**TBD - inspect the Studio-authored UI**. Future replacements should be
transparent-background, silhouette-led renders of the approved authored node,
reviewed at compact-phone size before binding. UI collision, world placement,
BasePart/triangle budget, and required Attachments are N/A; variants are the
nine resource silhouettes and any locked/unavailable state supplied by the
existing UI.

## VFX and UI asset status

Mining VFX is client-local, pooled, and noncolliding. It requires the authored
`ReplicatedStorage.Shared.Assets.VFX.HitAtt` Attachment; that Attachment must
contain at least one disabled-capable `ParticleEmitter`, and every emitter must
have a nonnegative integer `EmitCount` attribute. The controller clones that
template into each of eight 0.05-stud invisible pooled anchor Parts and adds
generated Dust, Chips, and Sparks emitters. Four pooled `Highlight` instances
provide impact flashes. Ten local damage slots each reuse three thin,
noncolliding surface segments for bounded crack progression; they allocate no
per-frame work and clear on stage/final break or after ten seconds. Source uses
Roblox's built-in smoke/sparkle textures, so custom texture IDs and MeshPart
triangle budgets are N/A for the baseline.

| Name | Status; current implementation; type | Dimensions / material / collision | Part, particle, or variant budget and placement | Required attachments or runtime seam | Art direction | Replacement priority |
|---|---|---|---|---|---|---|
| Mining impact - Rock | Implemented; runtime-consumed pooled particle family; primitive VFX | 0.05-stud invisible anchor; resource-colored particles; no collision/touch/query | Eight shared effect slots; hit 7 dust/3 chips/0 sparks; break 16 dust/7 chips/0 sparks; Coal association; shown at validated impact within the 60-stud observer cap | Authored `HitAtt` is required; Rock scales each authored emitter by 0.85; sound seam is audited separately | Dry dusty fracture with minimal sparkle | Medium |
| Mining impact - Metal | Implemented; runtime-consumed pooled particle family; primitive VFX | Same anchor; resource-colored dust/chips/sparks; no collision/touch/query | Same eight shared slots; hit 4 dust/5 chips/2 sparks; break 8 dust/11 chips/4 sparks; Iron/Silver/Bismuth/Gold association | Authored `HitAtt` is required; Metal uses each authored emitter's base count; sound seam is audited separately | Dense chips and restrained sparks, not a shower | Medium |
| Mining impact - Crystal | Implemented; runtime-consumed pooled particle family; primitive VFX | Same anchor; resource-colored dust/chips/sparks; no collision/touch/query | Same eight shared slots; hit 2 dust/6 chips/3 sparks; break 5 dust/14 chips/6 sparks; Rosalite/Veridite/Lunacite/Crimsonite association | Authored `HitAtt` is required; Crystal scales each authored emitter by 0.8; sound seam is audited separately | Brittle colored fragments and a concise glint | High |
| Rich-deposit impact | Catalog-only; deposit-class metadata exists, but neither `DecorCatalog.AUDIO_HOOKS.RICH_DEPOSIT_IMPACT` nor a class-specific VFX profile has a runtime consumer | N/A - no effect asset is constructed | N/A current budget; intended Rich-class association and two audio variants | No current attachment or consumer; deposit class must be carried into the presentation path before hookup | Heavier compact confirmation, not a screen-filling burst | Medium |
| Deposit damage / break | Implemented playtest baseline; runtime-consumed pooled crack progression plus break burst; final crack texture/mesh polish remains artist-required | Three dark SmoothPlastic surface segments per active damage slot, 0.58/0.78/1.02 studs long x 0.055 x 0.018; no collision/touch/query/shadow | Ten shared slots; segments appear below 70%/42%/20% stage health, clear on `StageBreak`/`NodeBreak`, and expire after 10 s; stronger family particle counts still provide final exhaustion | No new asset ID or Attachment for cracks; `HitAtt` remains required for authored particles. Generic catalog hook `DepositBreak` is not consumed; family sound names are consumed separately | Subtle local dark branching read during damage, followed by clear fracture/exhaustion; replace primitive bars with authored crack treatment without changing thresholds | High |
| Rare crystal ambience | Catalog-only configuration; no audited client publisher/controller consumes `RARE_AMBIENCE` | N/A current asset dimensions/material/collision | Proposed caps only: 90-stud max, fade from 64, <=6 deposits and <=2 lights per client, 1.5 particles/s; four resource variants | No Attachment or runtime seam yet; named ambience sounds are catalog-only | Restrained Rosalite/Veridite/Lunacite ambience; Crimson may add sparse fragments/shimmer | High for Crimson; optional polish for others |
| Generator shield pulse | Implemented; runtime-consumed client primitive | Neon sphere grows from 24- to 168-stud diameter; noncolliding/nontouching/nonqueryable, shadowless | One temporary BasePart; 1.25 s; centered on `GeneratorMarker`; cyan/fog-derived color | No Attachment. Requires the authoritative `GeneratorMarker` BasePart and ready reveal state | Short readable shield pulse, no camera lock | Medium |
| Generator energy wave | Implemented; runtime-consumed client primitive | 16 Neon segments, each 1.5 studs high/thick; chord width and position expand from previous to new reveal radius; no collision/touch/query | 16 temporary BaseParts; 0.9 s; centered on `GeneratorMarker` | No Attachment; derives reveal radii from `WorldGeometry` | Thin outward frontier wave, bounded and mobile-safe | Medium |
| Generator fog/silhouette transition | Implemented; runtime-consumed local transparency animation | Reuses up to 128 current-config server-generated visual `FogBoundary` Parts across four grey fog layers; excludes the 32 player-only colliders and creates no rock-wall geometry or client geometry | Locally hides selected visual boundary Parts, then restores them over the final 1.5 s of a 2.5-s transition | Requires the generated `GameMap.FogBoundary` Folder with `MapRevealOwned = true`; no authored fog template or Attachment | Newly exposed Terrain silhouette resolves without an unskippable camera sequence | Medium |
| Generator reveal dust | Implemented; runtime-consumed generated particle burst | One invisible 1 x 1 x 1 anchor, one generated Attachment/emitter; no collision/touch/query | 20 particles, 0.63-0.9 s lifetime, 8-18 studs/s; one anchor Part; shares the three-second cleanup cap | Generated `RevealDust` Attachment; no authored attachment required | Subtle fog-colored dust/energy residue | Low |
| Generator reveal aggregate | Implemented baseline; runtime-consumed client presentation | 18 temporary BaseParts total: one pulse, 16 wave segments, one dust/audio anchor; primitive triangles N/A | Hard cleanup at <=3 s; up to 128 existing fog Parts are locally animated; one presentation at a time | Waits for `WorldRevealLevelReady<Level>`, target exploration radius, and owned fog; optional audio seam below | Brief pulse/retraction/silhouette sequence | Medium |
| Resource discovery notice | Implemented text UI; no new image/mesh asset | Existing authored toast dimensions/material are **TBD - Studio UI measurement**; world collision and triangle budget N/A | Nine one-line habitat-hint variants; first accepted local mining feedback per resource; player HUD placement | Uses replicated notice attributes and the existing toast queue; no Attachment. `AUDIO_HOOKS.ORE_DISCOVERY` is catalog-only and silent | Informative, concise, no permanent marker or large modal | Low |
| Resource UI icon | Existing authored UI presentation; V3 does not create or bind an icon | Pixel bounds, image IDs, and license state **TBD - inspect Studio-authored UI**; collision/triangle budget N/A | Nine resource reads plus existing UI states; HUD/inventory/crafting placement is owned by existing UI | No Attachment; no new V3 asset ID | Silhouette-led actual-node render if replaced; legible at compact-phone size | Medium |

The generator aggregate's pulse, wave, and dust are code-authored primitives;
there is no artist mesh to replace. Final texture/particle polish may preserve
the same counts and cleanup contract. The fog transition changes only
`LocalTransparencyModifier`, never the authoritative four-layer fog, touch
clearing, or player-containment geometry. There is no generated visible rock
wall.

## Named audio hooks and source binding status

The repository does not assign a new `SoundId`, but that is different from
proving every existing Studio `Sound` is blank. The audited lookup behavior is:

- Mining is **runtime-consumed** from `MiningConfig.PRESENTATION`, not from
  `DecorCatalog.AUDIO_HOOKS`. The controller looks first for a direct child
  named `SoundService.MiningSFX/<name>`, then for a direct child named
  `SoundService/<name>`. It clones any matching `Sound`, forces the clone to a
  one-shot, applies configured pitch variation, and parents spatial impacts to
  a temporary invisible anchor.
- Generator reveal is **runtime-consumed** through
  `DecorCatalog.VFX.REVEAL.AUDIO_HOOK`. Its controller recursively searches
  `SoundService` for `GeneratorReveal`, and only clones an Archivable `Sound`
  with a nonempty `SoundId`. It enforces 16/120-stud rolloff and one-shot play.
- `DecorCatalog.AUDIO_HOOKS` is a naming registry only in the audited code. No
  controller reads that table. Even the matching `GENERATOR_REVEAL` entry is
  catalog-only; the independently declared `VFX.REVEAL.AUDIO_HOOK` is the live
  seam.

Consequently, existing Studio binding IDs, durations, rolloff properties, and
license/ownership state are **TBD - inspect Studio** for live mining/reveal
lookups. For catalog-only entries, an asset ID is N/A until a consumer is
implemented. Every audio asset is a Roblox `Sound` or artist-required/approved
licensed recording; dimensions, materials, collision, BasePart/triangle budget,
and required Attachments are N/A. Temporary spatial anchor Parts are generated
by the controllers and are not authored audio assets.

### Audio integration matrix

| Requested asset | Catalog declaration | Actual runtime-consumed name / consumer | Status and source binding | Replacement priority |
|---|---|---|---|---|
| General rock mining | `AUDIO_HOOKS.ROCK_MINING = "GeneralRockMining"` - catalog-only | `MiningConfig.PRESENTATION.IMPACT_FAMILIES.Rock.HIT_SOUND_NAME = "rockHit"`; `MiningPresentationController` | Implemented lookup; matching Studio `SoundId`, license, and measured properties TBD. Missing node-hit audio may fall back through `ShellHit1`/`2`/`3` and `rockHit`. | Medium |
| Metal mining | `AUDIO_HOOKS.METAL_MINING = "MetalMining"` - catalog-only | Metal `HIT_SOUND_NAME = "IronHit"`; `MiningPresentationController` | Implemented lookup; matching Studio `SoundId`, license, and measured properties TBD. Generic node/default fallback remains available. | Medium |
| Crystal mining | `AUDIO_HOOKS.CRYSTAL_MINING = "CrystalMining"` - catalog-only | Crystal `HIT_SOUND_NAME = "CrystalHit"`; `MiningPresentationController` | Implemented lookup; matching Studio `SoundId`, license, and measured properties TBD. Generic node/default fallback remains available. | Medium |
| Rich-deposit impact | `AUDIO_HOOKS.RICH_DEPOSIT_IMPACT = "RichDepositImpact"` - catalog-only | None | Needs runtime hookup and approved audio; no source binding or current class-specific lookup. | Medium |
| Deposit break | `AUDIO_HOOKS.DEPOSIT_BREAK = "DepositBreak"` - catalog-only | Rock/Metal/Crystal `BREAK_SOUND_NAME = "ShellBreak"` / `"IronBreak"` / `"CrystalBreak"`; stage fallback `ShellBreak`; `MiningPresentationController` | Implemented family lookup; matching Studio IDs, licenses, and measured properties TBD. The generic `DepositBreak` name is not consumed. | High |
| Ore discovery | `AUDIO_HOOKS.ORE_DISCOVERY = "OreDiscovery"` - catalog-only | None; discovery currently publishes text attributes only | Needs runtime hookup and approved audio if the sting is retained; current discovery remains intentionally silent. | Low |
| Generator reveal | `AUDIO_HOOKS.GENERATOR_REVEAL = "GeneratorReveal"` - catalog-only | Independently, `VFX.REVEAL.AUDIO_HOOK = "GeneratorReveal"`; `GeneratorRevealPresentationController` | Implemented optional lookup; Studio `SoundId`, license, and measured duration TBD. Absence/non-Archivable/blank ID is handled silently. | High |
| Distant lunar rumble | `AUDIO_HOOKS.DISTANT_LUNAR_RUMBLE = "DistantLunarRumble"` - catalog-only | None | Needs runtime ambience system and approved audio; no source binding. | Optional polish |
| Drill-site machinery ambience | `AUDIO_HOOKS.DRILL_SITE_MACHINERY_AMBIENCE = "DrillSiteMachineryAmbience"` - catalog-only | None | Needs POI-distance consumer and approved loop; no source binding. | Medium |
| Crimson anomaly ambience | `AUDIO_HOOKS.CRIMSON_ANOMALY_AMBIENCE = "CrimsonAnomalyAmbience"` - catalog-only | None | Needs POI/deposit-distance consumer and approved loop; no source binding. | High |

### Audio production brief

Durations, ranges, and variant counts below are target art-direction values, not
measurements of uninspected Studio `Sound` instances.

| Asset / live lookup where applicable | Target duration | Loop | Emotional/function role | Loudness priority | Target spatial range | Variants | Placement / association |
|---|---:|---|---|---|---|---:|---|
| General rock mining / live `rockHit` | 0.20-0.45 s | No | Dry, low lunar stone impact | Medium | About 45 studs; actual template rolloff TBD | 3 target variations; current code pitch-varies one matching template | Coal and generic rock impacts |
| Metal mining / live `IronHit` | 0.18-0.40 s | No | Dense metallic pick strike without ringing fatigue | Medium | About 50 studs; actual template rolloff TBD | 3 target variations; current code pitch-varies one matching template | Iron, Silver, Bismuth, Gold impacts |
| Crystal mining / live `CrystalHit` | 0.25-0.55 s | No | Brittle mineral chime layered under impact | Medium | About 50 studs; actual template rolloff TBD | 3 target variations; current code pitch-varies one matching template | Rosalite, Veridite, Lunacite, Crimsonite impacts |
| Rich-deposit impact / proposed `RichDepositImpact` | 0.35-0.70 s | No | Heavier confirmation for a valuable large cluster | Medium-high | About 60 studs | 2 | Rich deposit class after class metadata reaches presentation |
| Deposit break / live `ShellBreak`, `IronBreak`, `CrystalBreak` | 0.70-1.20 s | No | Final fracture/exhaustion confirmation | High | About 70 studs; actual template rolloff TBD | 3 family reads; additional within-family variants optional | All stage/final deposit breaks |
| Ore discovery / proposed `OreDiscovery` | 0.80-1.50 s | No | Compact discovery sting, informative rather than triumphant | Medium | Nonspatial/UI | 2 | First discovery per resource if audio hookup is approved |
| Generator reveal / live optional `GeneratorReveal` | 1.50-3.00 s | No | Cyan energy expansion and newly opened frontier | High | 16-120 studs enforced by controller | 2 target variants; current lookup chooses one matching Sound | Generator level increase at `GeneratorMarker` |
| Distant lunar rumble / proposed `DistantLunarRumble` | 6-12 s | No; sparse one-shot | Distant hostile emptiness and geological unease | Low | 180-300 studs | 3 | General frontier ambience after a bounded scheduler exists |
| Drill-site machinery / proposed `DrillSiteMachineryAmbience` | 12-30 s | Yes | Failing industrial machinery, intermittent and lonely | Low-medium | About 90 studs | 1 clean loop plus optional clanks | Drill POI/chamber after distance-capped publisher exists |
| Crimson anomaly / proposed `CrimsonAnomalyAmbience` | 15-40 s | Yes | Sub-bass pressure and restrained crystalline pulse | Medium | About 120 studs | 1 clean loop plus optional pulses | Crimson POI/chamber after distance-capped publisher exists |

Loop seams must be clean, mining variants should be gain-matched, and spatial
ambience should fade before it masks raid, oxygen, generator, or interaction
cues.

## Final-art acceptance checklist

- The asset is owned/licensed and has no unreviewed Toolbox dependency.
- Names, pivots, attributes, folders, sockets, and required colliders match this
  manifest and the validator.
- Visual children do not collide, touch, or query; the interaction/collision
  proxy remains simple and intentional.
- POI footprint and approach stay usable by six players; ore remains easy to
  target with the compact-phone center crosshair.
- The asset reads under final cyan-graded lighting without relying on hue alone.
- Decor stays inside per-template, per-family, global, and typical-visibility
  budgets.
- Fixed seed `104729` keeps its digest for a visual-only swap. If the contract
  changes, versions and QA evidence are updated together.
- Final art is described as final only after Studio visual, collision, mobile,
  and performance checks pass.


## Expedition native assets (October 1)

Repository mappings add four canonical POI prefabs under
`ServerStorage.Assets.POIs`, four two-tier libraries under
`ReplicatedStorage.ExpeditionPOILODs`, five three-stage biome folders under
`ServerStorage.Assets.ExpeditionOutcrops`, and six food models under
`ServerStorage.Assets.ItemModels.WorldItems`. Files live in
`assets/models/expedition-runtime/native/`.

The four near prefabs contain 21/49/12/14 visual MeshParts and 77/16/51/56
independent collision parts, respectively: Habitat, Relay, Mass Driver,
Containment. Source contact rings are retained; gameplay markers are fitted to
native support surfaces, including two ground loot markers raised above voxel
Terrain. Habitat
floor proxies were reconstructed from the authored room geometry; seven
multi-material assemblies were split into fourteen texture-compatible meshes.
All nineteen native roots passed serialization round trips. Original import
models are preserved outside Workspace in `ServerStorage.ExpeditionImportedSources`.

Native server food/mining checks, three representative manifest/sampler seeds,
client LOD fixtures and actual Terrain skirt probes pass; see the integration
checkpoint for exact scope. Full combat, touch input, network streaming stress,
device performance and live publication are not established by these checks.

### Superseded by V4 art (2026-10-21)

All eight POI templates are being replaced by the V4 builds in
`assets/models/poi-v4/` ([brief](assets/poi-v4.md),
[spec](specs/poi-remodel.md)), installed into `ServerStorage.Assets.POIs` by
`tools/model-install/install_pois.luau` rather than by Rojo.
`default.project.json` no longer maps the eight POI RBXMs or the four
`ReplicatedStorage.ExpeditionPOILODs` libraries; both folders keep
`$ignoreUnknownInstances` so Studio-owned templates survive syncs. The files
under `assets/models/expedition-runtime/native/` stay in the repo as the
pre-V4 record. V4 keeps every V3 socket position
(`assets/models/poi-v4/socket-baseline-2026-10-21.json`) and ships no LOD
tiers (verify phone performance once the meshes are in Studio).

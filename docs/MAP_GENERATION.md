# Map Generation and POI Authoring

This document is the handoff contract for the seeded lunar map. Scripts remain
repo-owned through Rojo; POI models and map-decoration libraries are authored in
Studio under `ServerStorage.Assets`.

## Runtime overview

`MapGenerationSystem` runs once during server startup, before systems that read
ore, astronaut, consumable, or raid markers. It:

1. validates configuration, the authored map anchors, every POI prefab, and all
   configured POI content;
2. chooses the run seed and builds a deterministic manifest;
3. validates the sampled Terrain and POI slopes without changing the map;
4. writes the generator-owned Terrain region in center-out chunks;
5. raises the authored central camp onto its flat Terrain plateau as one rigid,
   rollback-safe group;
6. publishes POI clones and generated gameplay markers; and
7. sets `Workspace.GameMap.WorldGenerationState` to `Ready`.

Published servers choose a new seed for each run. A seed is not written to
player data.

## Reproducing a seed in Studio

1. Stop the current play session.
2. Select `Workspace.GameMap` in Studio.
3. Add or change the numeric `WorldSeedOverride` attribute to the integer seed
   you want to reproduce.
4. Start a fresh server play session.
5. Confirm the server output contains
   `[MapGenerationSystem] Ready seed=<seed> digest=<digest> ...`.

The override is honored only in Studio. If it is absent, or if the game is
running in a published server, the system chooses a new seed. An invalid Studio
override fails startup rather than silently choosing a different seed.

The following attributes are published on `Workspace.GameMap`:

| Attribute | Meaning |
|---|---|
| `WorldSeed` | Normalized integer seed used by this run. |
| `WorldGenerationVersion` | Version of the manifest and Terrain algorithm. |
| `WorldAssetSetVersion` | Version of the authored prefab/socket set. |
| `WorldManifestDigest` | Compact fingerprint of the generated manifest. |
| `WorldGenerationState` | `Loading`, `Ready`, or `Failed`. |
| `WorldGenerationSeconds` | Total startup generation time. |
| `WorldGenerationSlowestChunkSeconds` | Slowest individual Terrain chunk. |

The reproducibility key is the combination of world seed, generation version,
asset-set version, and the authored assets for that asset-set version. Matching
values should produce the same manifest digest and placements.

### Version rules

- Increment `GENERATION_VERSION` in
  `src/shared/Config/MapGenerationConfig.luau` when an algorithm or configuration
  semantic changes generated layout or Terrain for an existing seed.
- Increment `ASSET_SET_VERSION` when a prefab's placement contract changes,
  including its `Footprint`, sockets, or available variants.
- A visual-only replacement inside `Visuals` or `Collision` that preserves the
  placement footprint and every socket does not require a generation-version
  change. Record a new asset-set version if the collision change affects
  gameplay navigation or reproducibility.
- Never change an existing version's behavior and still describe it as the same
  reproducible world.

The digest fingerprints the manifest; it is not a hash of every mesh or texture
inside an authored model.

## Studio asset hierarchy

Create and save this hierarchy in the **game place**:

```text
ServerStorage
└── Assets
    ├── POIs
    │   ├── CrashedCargoLander_A
    │   ├── AbandonedDrillSite_A
    │   └── RoverConvoyWreck_A
    └── MapDecor
        ├── Rocks
        ├── Debris
        └── Landmarks
```

`ServerStorage` uses `$ignoreUnknownInstances` in `default.project.json`, so Rojo
preserves these Studio-authored instances. Do not add script source to these
models through Studio.

The game place's `MaterialService` also uses `$ignoreUnknownInstances`. Keep the
Studio-authored `LunarRegolith`, `LunarBasalt`, and `LunarEjecta`
`MaterialVariant` objects there, with overrides for Slate, Basalt, and Rock
respectively. Rojo sync preserves the variants and override state; a fresh build
still requires those authored instances to be present in the place used for
publishing.

The `POIs` folder may contain only registered POI Models. An unrelated Part,
Folder, or Model causes validation to fail. Every enabled POI definition needs
at least one valid variant.

## Exact prefab contract

Every POI variant is a Model with this direct-child structure:

```text
{POIId}_{VariantId} [Model; PrimaryPart = PlacementRoot]
├── PlacementRoot   [BasePart]
├── Footprint       [BasePart]
├── Visuals         [Folder]
│   └── ...at least one BasePart
├── Collision       [Folder]
│   └── ...at least one BasePart
└── Sockets         [Folder]
    ├── Entrances          [Folder]
    ├── EnemySpawns        [Folder]
    ├── LootSpawns         [Folder]
    ├── ConsumableSpawns   [Folder]
    ├── AstronautSpawns    [Folder]
    └── OreRegions         [Folder]
```

Required Model attributes:

| Attribute | Type | Example |
|---|---|---|
| `PrefabSchemaVersion` | Number | `1` |
| `POIId` | String | `CrashedCargoLander` |
| `VariantId` | String | `A` |

The Model name must be `{POIId}_{VariantId}` exactly, and the catalog's
`assetPrefix` must be `{POIId}_`. Variant IDs and Model names must be unique.

`PlacementRoot`, `Footprint`, and every socket marker must have:

- `Anchored = true`
- `Transparency = 1`
- `CanCollide = false`
- `CanTouch = false`
- `CanQuery = false`
- `CastShadow = false`
- `Archivable = true`

Keep `PlacementRoot` on the intended ground plane. Keep `Footprint` centered on
it in X/Z, aligned to the Model's forward direction, and sized to cover the full
gameplay footprint. The generator uses its X/Z size for spacing, map-edge, and
Terrain-pad calculations.

All descendants must be Archivable. Prefabs may not contain scripts,
`ProximityPrompt`s, or `ClickDetector`s. Runtime systems own interaction and
encounter behavior.

`Visuals` contains the rendered art. `Collision` contains deliberate gameplay
collision. The generator anchors all cloned BaseParts, but authored collision,
query, and transparency properties inside these two folders otherwise remain
meaningful.

## Socket contract

Every socket folder must exist even when its configured list is empty. Socket
folders may contain only direct BasePart children, and names must be unique
within that folder. A socket's CFrame controls both position and facing. Socket
centers must stay within the circular placement bound derived from `Footprint`
and within the configured Terrain apron around its rectangle. A configured ore
volume must also fit those bounds at its `OreRegions` socket; the manifest then
records that socket's true X/Z transform and facing.

| Folder | Meaning |
|---|---|
| `Entrances` | Sampled approach points checked for surface, reveal, slope, and POI-pad safety. They do not guarantee a complete path. At least one is required. |
| `EnemySpawns` | Exact enemy root/pivot spawn transforms. Place these at the intended HumanoidRootPart height. |
| `LootSpawns` | Spawn transforms referenced by reusable loot profiles. |
| `ConsumableSpawns` | World-consumable spawn transforms. |
| `AstronautSpawns` | Stranded-astronaut transforms; facing controls the spawned astronaut's facing. |
| `OreRegions` | Optional authored centers for a configured ore-region volume. |

The default placeholder socket names are:

| POI | Required sockets |
|---|---|
| `CrashedCargoLander_A` | `Entrances.Entrance_01`, `EnemySpawns.Enemy_01`, `ConsumableSpawns.Consumable_01`, `AstronautSpawns.Astronaut_01`, `AstronautSpawns.Astronaut_02` |
| `AbandonedDrillSite_A` | `Entrances.Entrance_01`, `EnemySpawns.Enemy_01`, `ConsumableSpawns.Consumable_01`, `AstronautSpawns.Astronaut_01`, `AstronautSpawns.Astronaut_02`, `OreRegions.OreRegion_01` |
| `RoverConvoyWreck_A` | `Entrances.Entrance_01`, `EnemySpawns.Enemy_01`, `EnemySpawns.Enemy_02`, `ConsumableSpawns.Consumable_01`, `AstronautSpawns.Astronaut_01` |

Content validation runs against every variant, not only the variant selected for
the current seed. A missing or duplicated configured socket fails before Terrain
is changed.

## Adding or editing POIs

POI placement and content data live in
`src/shared/Config/POICatalog.luau`. Terrain and global generation tuning live in
`src/shared/Config/MapGenerationConfig.luau`.

### Add a new variant

1. Duplicate an existing valid variant under `ServerStorage.Assets.POIs`.
2. Keep its `POIId` unchanged.
3. Rename the Model to the same configured prefix plus a new suffix, such as
   `CrashedCargoLander_B`.
4. Change its `VariantId` to `B`.
5. Preserve every socket referenced by the POI's content profile.
6. Adjust `Visuals`, `Collision`, `Footprint`, and sockets as needed.
7. Increment `ASSET_SET_VERSION` when the footprint, socket transforms, or
   variant set changes.

Validated variants are sorted by asset name and selected deterministically from
the POI's named seed stream. No placement-code edit is needed.

### Add a new POI type

Add its stable ID to `POICatalog.ORDER`, then add one definition and one content
profile:

```luau
-- Inside POICatalog
ORDER = { -- existing IDs first
	"ResearchOutpost",
},

DEFINITIONS = {
	ResearchOutpost = {
		assetPrefix = "ResearchOutpost_",
		enabled = true,
		minCount = 0,
		maxCount = 1,
		selectionWeight = 6,
		minimumRevealLevel = 3,
		maximumRevealLevel = 4,
		minimumSpacingStuds = 180,
		maximumSlopeDegrees = 10,
		contentProfileId = "ResearchOutpost",
	},
},

CONTENT_PROFILES = {
	ResearchOutpost = {
		encounterActivationRadiusStuds = 72,
		enemies = {
			{ socketName = "Enemy_01", enemyType = "SwordAlien" },
		},
		consumables = {
			{ socketName = "Consumable_01", itemType = "Food" },
		},
		astronauts = {},
		lootProfileIds = {},
	},
},
```

Then create at least one matching `ResearchOutpost_A` Model. Increase
`POICatalog.MAX_TOTAL` if the new minimum or desired optional capacity requires
it. Required `minCount` placements are satisfied first; remaining capacity uses
`selectionWeight` among enabled definitions below `maxCount`.

Enemy types and consumable types must already exist in `GameConfig`. Loot
profiles are reusable entries in `POICatalog.LOOT_PROFILES` and are referenced
from `contentProfile.lootProfileIds`. The supported loot `spawnKind` values are
`Consumable`, `LoadoutPickup`, and `WorldItem`; every profile names an existing
item type and one or more `LootSpawns` socket names.

### Replace a placeholder with final art

For the safest art-only handoff:

1. Keep the Model, its attributes, `PlacementRoot`, `Footprint`, `Sockets`, and
   PrimaryPart unchanged.
2. Replace children of `Visuals` with final rendered geometry.
3. Replace children of `Collision` with the intended simplified colliders.
4. Keep every descendant Archivable and keep scripts/prompts/detectors out.
5. Replay a fixed Studio seed and confirm the digest and POI transform are
   unchanged.

If final art requires a different footprint or socket location, make that
change explicitly and increment `ASSET_SET_VERSION`.

## Runtime output

On success, the generator publishes:

```text
Workspace.GameMap
├── Generated [MapGenerationOwned = true]
│   ├── POIs
│   │   └── {POIInstanceId} [Model]
│   └── Decor
├── OreRegions
├── AstronautSpawns
├── ConsumableSpawns
└── RaidSpawns
    └── Perimeter
```

Runtime POI Models expose `POIInstanceId`, `POIId`, `VariantId`, `AssetName`,
`RequiredGeneratorLevel`, `ContentProfileId`, `POISeed`, `EncounterState`, and
`LootState`. The cloned `Sockets` hierarchy remains available to encounter and
loot systems.

Generated astronaut and consumable markers carry their POI instance ID, socket
name, and required generator level. Ore-region markers carry `RegionId`,
`OreRegionType`, and `RequiredGeneratorLevel`. Existing six raid markers remain
the direction source and are vertically aligned to generated ground before raid
startup.

Do not manually edit runtime output during Play and expect it to persist. Edit
the Studio prefab or config source instead.

## Terrain ownership and failures

The generator owns only its grid-aligned Terrain box: the final reveal radius
plus the configured backing margin in X/Z, between configured bottom and top Y.
It writes that box in 4-stud voxels and never calls global `Terrain:Clear()`.

The authored Baseplate remains buried as a failure-safe floor. The 72-stud
central reserve is a flat Terrain plateau at `TERRAIN.BASE_SURFACE_Y`, blended
into the procedural surface across the configured central blend width. The
generator, shield visual, crafting stations, crafting camera/player marker, and
player spawns are translated upward together from
`CENTRAL_CAMP.AUTHORED_GROUND_Y`; their authored relative transforms and small
intentional generator-foot embed remain unchanged. Voxel writes apply the
configured surface offset so Roblox's smooth Terrain skin stays slightly above
placement roots instead of burying models by roughly half a voxel. POI pads and
all six raid corridors are flattened/blended by the same height sampler before
voxel writes.

All configuration, asset, content, manifest, and sampled-slope validation occurs
before Terrain mutation. Runtime publication is transactional. If generation
fails after Terrain writing begins, the system:

- sets `WorldGenerationState` to `Failed`;
- rolls back generated folders, markers, and raid-marker transforms;
- clears only the generator-owned Terrain region back to Air;
- restores the central camp's exact authored transforms;
- leaves the Baseplate and protected authored `GameMap` children intact; and
- raises an error that aborts later gameplay-system initialization.

Fix the first reported validation path and restart the server. Do not add a
silent prefab or flat-map fallback, because that would make the recorded seed
and manifest misleading.

## Testing

### Fixed-seed Play test

For each seed in `MAP_GENERATION.TESTS.REPRESENTATIVE_SEEDS`, set
`Workspace.GameMap.WorldSeedOverride`, start a fresh server, and verify:

- `WorldGenerationState` becomes `Ready`;
- the printed seed matches the override and repeated runs keep the same digest;
- the three POI blocks sit flush with Terrain and retain their socket hierarchy;
- the generator, Fabricator, Grinder, player spawns, and crafting markers sit on
  the central Terrain plateau without changing their relative layout;
- five astronaut, three consumable, and seven ore-region markers are present and
  level-gated, while exactly six authored raid direction markers are preserved;
- all five reveal levels reach their configured radii, ending at a 2,048-stud
  diameter;
- a fast-mode raid reaches generated ground and deploys above the surface; and
- server output contains no generation, pathfinding, encounter, or content
  errors.

The configured performance targets are under 15 seconds total in Studio and no
Terrain chunk above 0.1 seconds. These are warning targets, not reasons to
publish a partial map.

### Automated seed sweep

After Rojo has synced the game place and the Studio POI assets are present, run
this from Studio's **Server** Command Bar:

```luau
local report = require(game.ServerScriptService.Server.Tests.MapGenerationTests).Run()
print(report)
```

`Run()` defaults to `MAP_GENERATION.TESTS.SEED_SWEEP_COUNT` (250) seeds. It
reads the current prefab library and authored raid markers, then builds and
validates manifests and samplers without writing Terrain or publishing runtime
instances. It compares repeated manifests for the same seed, exercises
different-seed variation, and validates POI counts, spacing, reveal bands,
slopes, content totals, ore regions, and raid corridors. The runner errors on
the first failed invariant and returns a report only after the sweep succeeds.

After source changes, also run:

```powershell
stylua --check src
rojo build default.project.json --output tmp/map-generation-smoke.rbxlx
```

Delete or ignore the temporary build artifact; never commit generated packages
or test place files.

# POI supply caches

Status: **implemented** (2026-10-21): catalog, rules, server/client systems,
tests, chest model and installer are in; the chest mesh awaits the human's
Studio import ([supply-cache brief](../assets/supply-cache.md)). Approved by
the agent overnight (2026-10-21). The human asked for
POI content "that makes them worth going to, for example futuristic chests you
can open for loot" and told the agent not to wait for approval ("This is a 1
shot prompt, go!"). Revert in the morning if the call is wrong.

## Goal

Every point of interest hides one sealed **supply cache**: a chest in the
camp-machine style (sage body, sand lid, charcoal plinth on bolted feet,
yellow latches, cyan status strip). A player walks up, holds the prompt, the
lid swings open, loot spills out in front of it and the whole party earns
StarDust. One cache per site per run. Opening it is the reason to cross the
map to a wreck; the alien encounter at the site is the price.

## Today

- `POILootSystem` spawns loose items at `Sockets.LootSpawns` sockets once the
  site's reveal band is ready, independent of enemies and distance
  ([POILootSystem](../systems/POILootSystem.md)). Only the four expedition
  sites use it (a meal tray, a protein tin and a battery lying on the ground).
  The four original sites (cargo lander, drill site, rover convoy, Crimson
  anomaly) have an unused `Loot_01` socket.
- There is no container object, no prompt-driven reward and no StarDust
  reward outside rescues and settlement
  ([RunCurrencySystem](../systems/RunCurrencySystem.md)).

## Design

### The cache

- Model `ServerStorage.Assets.Caches.SupplyCache` (new folder; Studio-owned,
  installed by `tools/model-install/` from `assets/models/supply-cache/`).
  Contract: `Root` PrimaryPart at the base centre on the ground, a `Lid`
  group (every lid MeshPart carries the `AnimGroup = "Lid"` attribute and an
  `AnimPivot` Attachment on the rear hinge, same attribute names as the
  fabricator rig), a `Collision` box, a `PromptAnchor` Attachment on the
  front face, and a `StatusLight` PointLight under a Neon strip part. No
  scripts, no prompt in the template; the server adds the prompt.
- About 4.4 × 2.6 × 3.0 studs. Front is −Z. It sits on the ground where it
  spawns: the server raycasts down from the socket (socket height + 8 studs,
  32 studs deep, world collision only) and places the base on the hit.

### Where caches spawn

One per site, at `Sockets.LootSpawns.Loot_01`, which every current template
already has (`assets/models/poi-v4/socket-baseline-2026-10-21.json`). The
loose expedition loot moves *into* the cache; those sites no longer spawn
items on the ground, so `Loot_02`/`Loot_03` go unused until a later profile
needs them.

| Site | Cache | Guaranteed | Rolls | StarDust (party) |
|---|---|---|---|---|
| Cargo lander, drill site, rover convoy | `FieldCache` | 1 food (RationBar) | 2 from: ProteinTin, DriedFruitPouch, CrackerPack, NutrientPasteTube, Battery, Coal_Chunk, Iron_Chunk | 15 |
| Habitat, relay, mass driver | `ExpeditionCache` | ExpeditionMealTray, Battery | 2 from: ProteinTin, Lunar_MRE, Battery, Gold_Chunk, Bismuth_Chunk, Coal_Chunk | 30 |
| Crimson anomaly, Crimson containment | `CrimsonCache` | ExpeditionMealTray, Battery | 2 from: Crimsonite_Chunk, Lunacite_Chunk, Gold_Chunk, Battery, Lunar_MRE | 50 |

Rolls are weighted and drawn without replacement. Every item type must be a
registered consumable, world item or mining pickup (the same rule the
validator applies to loose loot today). No loadout tools: bracelets and
pickaxes stay crafting rewards.

### Opening

1. The server creates a `ProximityPrompt` on `PromptAnchor` when the cache
   spawns: `ActionText "Open"`, `ObjectText "Supply Cache"`,
   `HoldDuration 0.6`, `MaxActivationDistance 8`, `RequiresLineOfSight false`,
   `KeyboardKeyCode E`, `GamepadKeyCode ButtonX` (the fabricator console's
   keys). Touch gets the engine's built-in prompt button.
2. `Triggered(player)` is validated on the server: run active, player a living
   participant (`RunState.CanPlayerAct`), no cinematic, cache `Sealed`,
   character root within `MaxActivationDistance + 4` studs of the prompt,
   and a per-player 0.5 s trigger cooldown. Anything else is ignored
   silently (no error, no reply).
3. On success, in one frame: `CacheState = "Open"`, `CacheOpenedAt` (server
   time), `CacheOpenedByUserId`; prompt destroyed; loot rolled with a
   `Random` seeded from the run seed and the POI instance id (so a rejoin
   never re-rolls); items spawned through `WorldItemSystem.SpawnConsumable`
   / `SpawnItem` on an arc in front of the cache (radius 3.5 studs, 110°,
   0.15 s stagger so they don't overlap), each tagged with
   `POIInstanceId`, `CacheId`, `SocketName`; then
   `RunCurrencySystem.AwardParty(starDust)`. If world-item capacity is short,
   the remaining items are retried every 2 s until spawned; the cache still
   counts as open.
4. The cache never re-seals. A new run gets fresh caches because the whole
   `Generated.POIs` folder is rebuilt.

### Presentation (client)

`LootCacheController` (new, `src/client/Controllers/`) tracks caches by the
`LootCache` CollectionService tag:

- Sealed: status strip Neon cyan, `StatusLight` on, slow brightness pulse
  through one looping `TweenService` tween (no RenderStepped work).
- `CacheState` changes to `Open`: lid rotates about its `AnimPivot` by the
  configured angle over 0.45 s (Back/Out easing), strip turns to the sand
  colour, light off, one optional `OpenSFX` Sound under `Root` plays. Late
  joiners snap to the open pose. The server never moves the lid; visuals
  move only on the client.
- Reduced motion: the lid still opens (world feedback), the pulse is
  skipped.
- Mobile: the prompt is the engine prompt, so it works on touch without new
  UI. The lid never blocks the loot or the prompt.

## Server/client split

- Server: `LootCacheSystem` (new, `src/server/Systems/`, priority 90 so it
  initialises before `POILootSystem` at 91) owns template validation,
  `Spawn(cacheId, socket, context) -> BasePart?`, prompts, validation, rolls,
  item spawns, StarDust, attributes and cleanup when the run ends.
  `POILootSystem` gains `spawnKind = "Cache"` and calls `LootCacheSystem.Spawn`
  instead of a world-item spawn; its records treat the cache root as the
  spawned part.
- Shared pure rules: `CacheLootRules` (`src/shared/Modules/`):
  `ValidateDefinition`, `Roll(definition, random) -> { {spawnKind, itemType} }`,
  `ArcPositions(count, cframe, radius, degrees) -> { Vector3 }`. Tested
  offline.
- Client: `LootCacheController` as above.

## Remotes and validation

No new remotes. `ProximityPrompt.Triggered` fires on the server; the checks
in "Opening" step 2 run there. Loot and StarDust are server-created only.

## Data saved

None. StarDust goes through the existing pending-award path and settles at
run end.

## Config keys

New `src/shared/Config/CacheCatalog.luau`, exposed as `GameConfig.CACHES`:

- `TEMPLATE_FOLDER_NAME = "Caches"`, `TAG_NAME = "LootCache"`,
  `RUNTIME_FOLDER_NAME = "LootCaches"` (under `Workspace.Runtime`).
- `ATTRIBUTES`: `STATE = "CacheState"`, `OPENED_AT = "CacheOpenedAt"`,
  `OPENED_BY = "CacheOpenedByUserId"`, `CACHE_ID = "CacheId"`.
- `PROMPT`: `ACTION_TEXT`, `OBJECT_TEXT`, `HOLD_SECONDS = 0.6`,
  `MAX_DISTANCE_STUDS = 8`, `DISTANCE_PADDING_STUDS = 4`,
  `TRIGGER_COOLDOWN_SECONDS = 0.5`, `KEYBOARD_KEY = Enum.KeyCode.E`,
  `GAMEPAD_KEY = Enum.KeyCode.ButtonX`.
- `PLACEMENT`: `GROUND_RAY_UP_STUDS = 8`, `GROUND_RAY_DOWN_STUDS = 32`.
- `SPAWN`: `ARC_RADIUS_STUDS = 3.5`, `ARC_DEGREES = 110`,
  `HEIGHT_STUDS = 1.5`, `STAGGER_SECONDS = 0.15`, `RETRY_SECONDS = 2`.
- `LID`: `OPEN_DEGREES = 105`, `OPEN_SECONDS = 0.45`,
  `EASING = Enum.EasingStyle.Back`, `DIRECTION = Enum.EasingDirection.Out`,
  `GROUP_ATTRIBUTE = "AnimGroup"`, `GROUP_NAME = "Lid"`,
  `PIVOT_ATTACHMENT_NAME = "AnimPivot"`.
- `STATUS`: `STRIP_NAME = "StatusStrip"`, `LIGHT_NAME = "StatusLight"`,
  `SEALED_COLOR`, `OPEN_COLOR`, `PULSE_SECONDS = 1.6`, `PULSE_MIN`, `PULSE_MAX`,
  `OPEN_SOUND_NAME = "OpenSFX"`.
- `DEFINITIONS`: the three caches in the table above, each
  `{ displayName, templateName = "SupplyCache", starDust, guaranteed = {
  { spawnKind, itemType } }, rolls = { count = n, pool = { { spawnKind,
  itemType, weight } } } }`.

`POICatalog`: `LOOT_PROFILES.FieldCache / ExpeditionCache / CrimsonCache =
{ spawnKind = "Cache", cacheId = "<id>", socketNames = { "Loot_01" } }`;
`CONTENT_PROFILES.<site>.lootProfileIds` set per the table (the
`ExpeditionMeals/Protein/Battery` profiles are removed).
`POIContentValidator` accepts `spawnKind == "Cache"` when `cacheId` names a
`CACHES.DEFINITIONS` entry and validates every pool item type like loose loot.

## Tests

- `src/server/Tests/CacheLootRulesTests.luau`: definitions validate; a
  seeded roll is deterministic, respects `count`, never repeats a pool entry,
  always includes the guaranteed items; invalid pools (zero weight, unknown
  kind) are rejected; arc positions are evenly spread and in front of the
  cache. Added to the default list in
  `tools/expedition-integration/run-rules-tests.mjs`.
- `ExpeditionLootTests` updated for the new profiles (a cache profile with an
  unknown `cacheId` or an unregistered pool item fails validation).

## Playtest acceptance checks

1. Fast mode, `SkipOpening`, `JumpToDay:3`, teleport to a cargo lander: a
   sealed cache sits on the ground at the site with a pulsing cyan strip and
   an "Open" prompt within 8 studs.
2. Hold the prompt: the lid opens, three items appear in front without
   overlapping the cache, and every crewmate's pending StarDust rises by 15.
3. The prompt is gone; a second player cannot open it again; the items can be
   picked up, stored and eaten like any loose loot.
4. A client joining after the open sees the lid open and no prompt.
5. The expedition sites no longer spawn loose loot; their caches hold it.
6. Phone: the touch prompt button appears and holding it opens the cache.
7. Console: no new errors or warnings in a full day cycle, and none when the
   `Caches` folder is missing (the system warns once and skips caches).

# LootCacheSystem

## Purpose

Owns one sealed supply cache per POI instance for the current run. A valid
player opens it once, receives physical loot through WorldItemSystem, and
awards the party pending StarDust. Implements the
[approved supply-cache spec](../specs/poi-supply-caches.md). Sources:
[server](../../src/server/Systems/LootCacheSystem.luau),
[POI integration](../../src/server/Systems/POILootSystem.luau).

## Code

- [LootCacheSystem](../../src/server/Systems/LootCacheSystem.luau), priority
  90, validates each template once, grounds its Root at the socket yaw,
  creates the engine prompt, owns opening and delayed loot, and destroys
  caches/cancels pending tasks when the run leaves Active.
- [CacheLootRules](../../src/shared/Modules/CacheLootRules.luau) validates
  item definitions, rolls guaranteed items followed by weighted draws
  without replacement, and computes positions across a forward-facing arc.
- [LootCacheController](../../src/client/Controllers/LootCacheController.luau)
  tracks the tagged Root, pulses the optional StatusLight, rotates lid parts
  around their AnimPivot attachments with a tweened angle and client-only
  PivotTo, changes the strip color, and plays optional OpenSFX. Initial Open
  replicas snap without sound. ReducedHudMotion disables the pulse; lid
  feedback remains. Removal cancels tweens/connections and restores authored
  poses. Runtime cache models use Atomic streaming.
- [POIContentValidator](../../src/server/Modules/POIContentValidator.luau)
  validates cacheId, contents and LootSpawns sockets before runtime spawning.

## Remotes and data

No new remotes or saved cache data. The server validates a connected player,
active run, CanPlayerAct, no cinematic, Sealed state, a living character,
finite distance within 8 + 4 studs of PromptAnchor, and a per-player 0.5 s
cooldown. It claims Open without yielding before scheduling loot and calling
RunCurrencySystem.AwardParty. Source:
[LootCacheSystem](../../src/server/Systems/LootCacheSystem.luau).

The tagged Root carries CacheState, CacheId, POIInstanceId and SocketName;
opening adds CacheOpenedAt and CacheOpenedByUserId. GetState(root) and
GetOpenedCount() expose server state; the count resets on cleanup. Each loot
item receives POIInstanceId, CacheId and SocketName. The seed combines
GameMap.WorldSeed (fallback 0) with a stable POI instance ID hash. Capacity
failures retry the same owed item every 2 s without rerolling or re-awarding
currency. Rewards use the existing pending settlement path. Sources:
[server](../../src/server/Systems/LootCacheSystem.luau),
[currency](../../src/server/Systems/RunCurrencySystem.luau).

## Config

[CacheCatalog](../../src/shared/Config/CacheCatalog.luau), exposed through
[GameConfig.CACHES](../../src/shared/Config/GameConfig.luau), owns template,
tag/folder/attribute names, prompt controls and timing, grounding distances,
loot arc/stagger/retry values, lid animation and status light/color settings.
FieldCache guarantees RationBar and awards 15 StarDust; ExpeditionCache and
CrimsonCache guarantee ExpeditionMealTray plus Battery and award 30/50.
All make two pool draws. The spec leaves numeric weights, RGB values and
pulse brightness unspecified; current defaults use equal weights (1), cyan
(90,225,235), sand (203,191,161), and brightness 0.6–1.8. Sources:
[catalog](../../src/shared/Config/CacheCatalog.luau),
[spec](../specs/poi-supply-caches.md#config-keys).

Template contract: ServerStorage.Assets.Caches.SupplyCache must be an
Archivable Model with Root PrimaryPart, PromptAnchor Attachment, no scripts
and no authored prompts. StatusLight and Root.OpenSFX are optional. The
system warns once and disables caches when required template content is
missing or invalid. Source:
[template validation](../../src/server/Systems/LootCacheSystem.luau).

## Known issues

- Studio fast mode, 2026-10-21 (Claude): a stand-in `SupplyCache` template
  built from the Blender markers by `tools/model-install/install_cache.luau`
  (dev place, unsaved) spawned three Sealed caches with prompts at the cargo
  landers after `AddFuel` raised the generator to level 2. The `OpenCache`
  debug command ([StudioDebugHook](StudioDebugHook.md)) opened one through
  `LootCacheSystem.StudioOpenNearest(player)`, a Studio-and-fast-mode-only
  helper that runs the prompt's own `open` path: state Open, prompt removed,
  PendingStarDust 15, RationBar plus Battery and Coal_Chunk on the arc, light
  off and strip sand on the client, other caches untouched. (verify) The lid
  tween (client tweens do not step in a headless session), native grounding
  and hinge alignment of the imported chest ([brief](../assets/supply-cache.md)),
  sound, touch prompts, simultaneous players, streamed/late-joining clients,
  pickups and capacity recovery still need the
  [spec's acceptance checks](../specs/poi-supply-caches.md#playtest-acceptance-checks).
- Offline rule coverage is in
  [CacheLootRulesTests](../../src/server/Tests/CacheLootRulesTests.luau) and
  [ExpeditionLootTests](../../src/server/Tests/ExpeditionLootTests.luau), run by
  [the rules runner](../../tools/expedition-integration/run-rules-tests.mjs).
  These pure tests do not prove engine behavior.
- Missing templates disable caches until a new server starts; install the
  authored asset before starting a run. POILootSystem binds generated sites
  once at Init, matching the existing single-run server lifecycle. Sources:
  [cache init](../../src/server/Systems/LootCacheSystem.luau),
  [POI init](../../src/server/Systems/POILootSystem.luau).

## Blueprints and the Scanner (2026-11-17)

- The spawn context has an optional `poiId` (the site's `POICatalog` id, passed by
  [POILootSystem](POILootSystem.md)), and `OnOpened` callbacks now receive `(player, poiId)`.
  [BlueprintSystem](BlueprintSystem.md) uses it to grant a site's blueprint; the cache's loot
  roll and StarDust are unchanged.
- `GetSealedPositions()` returns the prompt position of every cache still Sealed, for the Scanner
  ([FieldItemSystem](FieldItemSystem.md)). Caches exist only once their site's generator level is
  reached. [LootCacheSystem.luau](../../src/server/Systems/LootCacheSystem.luau)

## Data Tapes (2026-11-18)

- [TapeSystem](TapeSystem.md) is a second listener on `OnOpened(player, poiId)`: the first cache
  opened at a site type gives the crew that site's Data Tape. The cache's loot, StarDust and the
  blueprint grant are unchanged. [TapeSystem.luau](../../src/server/Systems/TapeSystem.luau)

## Supply pods (2026-11-18)

- [SignalBeaconSystem](SignalBeaconSystem.md) lands a supply pod at camp after a beacon success:
  `LootCacheSystem.Spawn("SupplyPod", socket, { poiInstanceId = "SupplyPod_<n>", socketName =
  "SupplyPod" })` with an unparented socket part at the chosen spot, facing the generator.
- `CacheCatalog.DEFINITIONS.SupplyPod` is the one cache with no draws: 2 Coal Chunks and a Ration
  Bar, 0 StarDust. [CacheCatalog](../../src/shared/Config/CacheCatalog.luau)
- The system stamps the pod's Root with `SupplyPodLandedAt`.
- It opens like any cache:
  - the Scanner pings it;
  - it counts for the daily "Open a supply cache" quest;
  - `OnOpened` fires with no `poiId`, so no blueprint or tape;
  - it is cleared with the other caches when the run leaves Active.
- `CacheLootRulesTests` checks that the pod is the one cache with no draws.

## Draws gated by shield level (2026-11-20)

The human answered the Lava Tube cache question with 1A ([spec](../specs/exploration-phase-2.md#the-three-open-questions-from-the-build-answered-2026-11-20)). Sources:
[CacheLootRules](../../src/shared/Modules/CacheLootRules.luau),
[CacheCatalog](../../src/shared/Config/CacheCatalog.luau),
[LootCacheSystem](../../src/server/Systems/LootCacheSystem.luau),
[IndexRules](../../src/shared/Modules/IndexRules.luau).
- **`minimumLevel`** (optional, a positive integer) on a pool draw keeps it out of the pool while the
  shield is below that level. `CacheLootRules.Roll(definition, random, level)` now takes the level;
  `LootCacheSystem` reads `ShieldGenerator.GetLevel()` (loaded on first use) before it claims the
  cache, so a failure there leaves the cache sealed (review fix). `IsAvailableAt` refuses a gated draw for a non-finite level.
- **Validation:** `rolls.count` must not exceed the draws with no `minimumLevel`, so every roll is
  filled at level 1.
- **The Expedition cache's** Gold Chunk and Lunar MRE wait for level 4. Only the Lava Tube (level 3,
  sites flag) opens one below 4, so the other Expedition sites are unchanged.
- **The Index** counts a gated draw from `max(cache level, minimumLevel)`.
- **Tests:** `CacheLootRulesTests` (a gated draw never rolls below its level and does at it; bad
  `minimumLevel` values and too few ungated draws are refused; the Expedition cache gives no Gold or
  MRE at level 3); `IndexRulesTests` keeps Gold and Lunar MRE at 4 with the sites on.

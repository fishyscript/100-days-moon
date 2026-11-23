# OreSpawner

## Purpose

Owns deterministic resource-node publication and Large/Medium/Small mining stages, including placement, reveal eligibility and reward descriptions. [MiningSystem](MiningSystem.md) authorizes hits and creates ordinary drops. See [Resource Progression](../ResourceProgression.md) and [world authoring](../MAP_GENERATION.md). Source: [OreSpawner](../../src/server/Systems/OreSpawner.luau).

## Code

- [OreSpawner](../../src/server/Systems/OreSpawner.luau): validates/caches resource templates, prefers manifest deposits, falls back to authored randomized `OreRegions` when manifest deposits are unavailable, and registers the `ResourcePlacement` level publisher. Nodes live under `Workspace.Runtime.OreNodes`.
- [OrganicOreGeometry](../../src/shared/Modules/OrganicOreGeometry.luau) and [OrganicOrePlacement](../../src/shared/Modules/OrganicOrePlacement.luau) are used by the spawner's surface placement path. The spawner also fits chamber deposits using the configured surface normal/snap tolerances. Source: placement functions in [OreSpawner](../../src/server/Systems/OreSpawner.luau).
- [OreRevealController](../../src/client/Controllers/OreRevealController.luau) starts [OreRevealPresentation](../../src/client/Modules/OreRevealPresentation.luau) only for the configured place and enabled/Studio gates. The presentation tracks tagged models/descendants, blends authored mineral layers by distance and handles configured Lunacite emissive glow.

## Remotes and data

No remote is registered by the spawner or reveal controller. Server APIs resolve node targets/radius/position, estimate reward capacity and apply positive finite damage. A broken stage returns reward entries and a replacement target; final depletion removes tags/model and either schedules respawn or marks the region slot exhausted. Generator access and band readiness gate damage. Sources: [OreSpawner](../../src/server/Systems/OreSpawner.luau) and [MiningSystem](../../src/server/Systems/MiningSystem.luau).

Node attributes include identity/material, stage/health, required level, readiness and remaining material yield. `OreNode`/`MineableOre` tags support targeting; configured ore-reveal tags/attributes drive client presentation. These records are in-memory world state, with no persistence write in these modules. Source: `setNodeAttributes`, `ApplyRevealTag`, `TryDamage` in [OreSpawner](../../src/server/Systems/OreSpawner.luau).

## Config

`GameConfig.MINING` comes from [MiningConfig](../../src/shared/Config/MiningConfig.luau): stage health, placement attempts/spacing/retry/grounding, template names, resources, region pools/types, size weights, reward counts, drops and respawn settings. `NODE_RESPAWN_ENABLED` is currently false. The spawner also reads `MAP_GENERATION.TERRAIN`, `SUBSURFACE.CONTENT`, `CRAFTING.GRINDER.YIELD_BY_FORM`, `BRACELET_ONBOARDING.REQUIRED_COAL_ATTRIBUTE_NAME` and generator access settings. `ORE_REVEAL` controls place gates, tags/layers/colors, distance smoothing and glow. Sources: [spawner](../../src/server/Systems/OreSpawner.luau), [reveal controller](../../src/client/Controllers/OreRevealController.luau) and [GameConfig](../../src/shared/Config/GameConfig.luau).

## Infinite mode resupply (2026-11-05)

`OreSpawner.EnableResupply(seconds)` is called once when an infinite run passes day 100
([spec](../specs/infinite-mode.md)).
- Every node exhausted so far is rescheduled through `scheduleRespawn(region, seconds)`
  (`exhaustedCount` resets to 0).
- Every node depleted afterwards respawns after `INFINITE_MODE.ORE_RESPAWN_SECONDS`
  (120) instead of counting as exhausted.
- A region that isn't eligible yet drops the respawn, but its slot stays free, so
  `spawnAvailableNodes` fills it once the region opens.
- `NODE_RESPAWN_ENABLED` (off) still wins when set.
- Source: [OreSpawner](../../src/server/Systems/OreSpawner.luau),
  [InfiniteModeSystem](../../src/server/Systems/InfiniteModeSystem.luau).

## Known issues

- Settings step 9: [CrimsonPulseController](../../src/client/Controllers/CrimsonPulseController.luau)
  suppresses vein pulse lights in Performance Mode and skips their pulse work
  in its existing update callback; new tagged veins follow the same policy.
  Source ore/gameplay state is unchanged. See [HUD settings](HUDController.md#settings-applied-step-9).

- Placement failure schedules a retry rather than fabricating a node; verify actual deposit coverage and final capacity in Studio, especially on chamber surfaces. Source: `publishLevelResources` / placement retry in [OreSpawner](../../src/server/Systems/OreSpawner.luau).
- (verify) Streaming re-entry, mineral blending and Lunacite glow require target-place visual checks; this note is static source documentation.

## Transient nodes for meteor showers (2026-11-18)

[MeteorShowerSystem](MeteorShowerSystem.md) needs nodes outside the seeded manifest, so the
spawner has a third placement mode, `Transient`, beside `Deposit` and `LegacyRegion`.
- `SpawnTransientNode(material, size, groundPosition, yaw, tag?, ignore?)` makes one node at a
  point. It uses the manifest nodes' own path: a ground ray under the point, the
  `NODE_MIN_SPACING` check, `fitSurfacePlacement` and `isLifecyclePlacementClear`, then
  `createNode`. Characters in `ignore` neither stop the ray nor count as obstacles. A bad spot
  returns `nil` and a reason, never an error. `CanPlaceTransientNode` runs the same checks
  without spawning.
- The node gets its own region record, which is **not** in `regions`: it is never published,
  re-checked for eligibility, respawned (not even in infinite mode) or counted as exhausted, and
  it stays out of the manifest, the world-generation proofs, the allocator and save data.
- Its `NodeId` is the record's id (`Transient_<n>`), it carries `TransientNode = true`, and the
  optional tag (`MeteorOreNode`) is added to every stage model.
- Mining it out removes it as usual; `TryDamage` skips the respawn branch for it.
  `RemoveTransientNode(nodeId)` removes it early (the 150 s lifetime): a swing in flight then
  finds no target and is refused, so nothing drops.
- `isLifecyclePlacementClear` takes an optional list of extra exclusions for this.
- **Review fixes (2026-11-18):**
  - The transient path takes two ignore lists: `rayIgnore` (left out of the ground ray) and
    `obstacleIgnore` (left out of the footprint check). `SpawnTransientNode` passes no
    `obstacleIgnore`, so a character in the footprint blocks the node; `CanPlaceTransientNode`
    can ignore characters when a caller only asks whether the spot could take a node.
  - `GetTransientFootprintRadius(material, size)` and `GetDepositKeepouts(material, size)`:
    circles of `NODE_MIN_SPACING` plus both footprints around every manifest deposit's anchor.
    MeteorShowerSystem keeps meteor nodes out of them, so a used-up deposit's infinite-mode
    resupply is never blocked by a meteor node and doesn't warn "Could not place deterministic
    deposit" on every retry.
- Source: [OreSpawner](../../src/server/Systems/OreSpawner.luau). (verify) placement on real
  terrain in Play.

## Node lookups, flags and creation listeners (2026-11-20)

Added for the Burrower ambush ([BurrowerSystem](BurrowerSystem.md)).
- **`nodesById`** keeps every live node by NodeId. It's kept on creation, stage swaps, depletion and
  transient removal.
- **Lookups:** `GetNodeInfo(nodeId)`, `GetNodesNear(position, radius)` and `GetAllNodes()` return a
  `NodeInfo`: model, collider position, radius, material, sizes, `unmined`, level, placement mode,
  transient, opening coal, eligible. The last two walk every node, so they're for occasional
  queries.
- **`OnNodeCreated(callback)`** fires for each new node (not stage swaps). Callbacks must not yield.
- **`SetNodeFlag(nodeId, attribute, value, tag?)`** puts a mark on a rock. Every later stage's model
  carries it, re-applied in `setNodeAttributes` and `replaceNodeStage`. A nil value clears it.
- **`GetPickupItemTypes(material)`** returns the Fragment and Chunk item types.

Source: [OreSpawner](../../src/server/Systems/OreSpawner.luau).

## Site deposits (2026-11-20)

For the Lava Tube's ore pocket ([LavaTubeSystem](LavaTubeSystem.md), phase 2 step 5). Only used
with `ExplorationPhase2Config.SITES_ENABLED`; with it off nothing calls it.
- **`RegisterSiteDeposits(siteId, deposits)`** registers rocks at fixed positions inside a site,
  outside the world manifest, and returns their NodeIds. Each deposit gives its id, ore, deposit
  class, position, yaw and required level.
- **A `"Site"` placement mode** reuses the cave-chamber rocks' placement code with an upward normal.
  Site rocks:
  - skip the 12-stud spacing rule against their own site's rocks only (the overlap check still
    keeps them apart);
  - ignore Terrain under the floor collider when checking for overlap, and (since 2026-11-21) when
    snapping to the floor (`sitePlacementRaycastParams`, see below);
  - warn and retry if they can't be placed, instead of failing world generation;
  - carry a `SiteId` attribute and `NodeInfo.siteId`.
- Otherwise they are ordinary deposits: the same level gate, mining, infinite-mode resupply and
  meteor keep-outs.

### Site rocks snap to the floor, not Terrain (2026-11-21)

- **Bug:** on seed 350273735, Terrain poked 0.01–0.08 studs above the Lava Tube's `FloorChamber` at
  `Ore_01`, `Ore_03` and `Ore_05`. The snap ray landed on Terrain and took its normal (0.81 at
  `Ore_05`). The tilted rock then failed the clearance check, every 5 seconds for the whole run, so
  `LavaTubeStatus` read `rocks=3/6` even at level 3, with a warning per rock per retry. Found in the
  pre-publish smoke run with the phase 2 flags on (Studio, game place, solo, fast mode).
- **Fix:** site rocks snap with `sitePlacementRaycastParams`, the placement ray's filter plus
  `Workspace.Terrain`. Cave-chamber and surface rocks still snap to Terrain.
- **Studio, same seed after the fix:** `rocks=6/6`, every rock upright (`UpVector.Y` 1.000) with
  its base at the floor's top (y 32.95), and no placement warnings.
- There is still no offline test: OreSpawner's placement needs the real Workspace.

Source: [OreSpawner](../../src/server/Systems/OreSpawner.luau).

## Guidance position (2026-11-23)

`setNodeAttributes` also sets `GuidancePosition` (`MINING.GUIDANCE_POSITION_ATTRIBUTE_NAME`), the
gameplay collider's position, on every node and again on each stage swap. Under streaming a far
node's Model replicates without parts and its pivot reads wrong on the client; tutorial guidance
uses this instead. See
[FoundationUIController](FoundationUIController.md#store-ore-stores-only-a-store-prompt-the-right-ore-2026-11-23).
Source: [OreSpawner](../../src/server/Systems/OreSpawner.luau).

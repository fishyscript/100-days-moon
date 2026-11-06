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

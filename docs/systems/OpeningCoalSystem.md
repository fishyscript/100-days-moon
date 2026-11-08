# Required opening coal recovery

## Purpose

Recover required opening resource drops while the crew still has unfunded first-bracelet demand. [OpeningCoalSystem](../../src/server/Systems/OpeningCoalSystem.luau) tracks registered drop identities, rather than respawning every missing world item. Related resource reference: [ResourceProgression](../ResourceProgression.md).

## Code

- [OpeningCoalSystem](../../src/server/Systems/OpeningCoalSystem.luau): priority 66; `SpawnDrop` registers `nodeId/stage/index`, spawns through WorldItemSystem, and binds destruction tracking. A configured loop audits required drops only during active runs with unfunded bracelet demand.
- [OpeningCoalRules](../../src/shared/Modules/OpeningCoalRules.luau): generation-checked `Missing`, `Present`, and `Processed` state transitions prevent late destruction callbacks from retiring a replacement.
- [BraceletOnboardingSystem](BraceletOnboardingSystem.md) supplies demand; [WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau) supplies required-item spawn/root/lock/destroy APIs; [RunState](RunState.md) supplies the active-run gate.

## Remotes and data

No direct remotes or persistence in [OpeningCoalSystem](../../src/server/Systems/OpeningCoalSystem.luau). Items carry `SourceOreNodeId`, `OpeningCoalDropId`, and `OpeningRequiredCoal`; `OpeningCoalProcessed` controls whether destruction retires the identity permanently. [Rules](../../src/shared/Modules/OpeningCoalRules.luau) bind one generation per replacement.

The [system](../../src/server/Systems/OpeningCoalSystem.luau) treats missing roots, nonfinite positions, below-terrain or buried items as lost, while dragged/locked items are exempt. It retires/destroys the previous physical item before respawning a missing identity at raycast ground near its original drop position, requiring a suitable ground normal. Processed identities are not respawned.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `WORLD_ITEMS.OPENING_COAL_RECOVERY`: interval, ground ray height/depth, buried margin, minimum ground normal. The [system](../../src/server/Systems/OpeningCoalSystem.luau) also reads `MAP_GENERATION.TERRAIN.BOTTOM_Y` and `MINING.DROP_HEIGHT` (the latter exposed from [MiningConfig](../../src/shared/Config/MiningConfig.luau)).

## Known issues

- (verify) Processing must set `OpeningCoalProcessed` before destruction; otherwise [rules](../../src/shared/Modules/OpeningCoalRules.luau) retain the drop as missing and eligible for recovery. Check the consumer integration when changing grinder/item cleanup.
- (verify) Buried terrain cases, failed initial spawn, late destruction callbacks, and stopping once demand is funded need gameplay tests. Source inspection does not establish resource reachability in generated maps.

## Buried check uses Terrain only (2026-11-08)

`isLost` now finds the ground for its buried test with a Terrain-only ray. Previously
the ray stopped at any solid part, so coal under the grinder hood or a rock overhang
read as buried and was respawned at its original drop point: the "teleports back"
report. `groundRay`, which excludes world items and characters, is still used to place
respawns. Details are in [GrinderSystem](GrinderSystem.md#carried-coal-no-longer-snaps-back-2026-11-08).
The item-protection tests pass. **(verify)** Coal left under the grinder hood with the
generator off stays put.

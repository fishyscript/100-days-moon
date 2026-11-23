# Required opening coal recovery

## Purpose

Recover required opening resource drops while the crew still has unfunded first-bracelet demand. [OpeningCoalSystem](../../src/server/Systems/OpeningCoalSystem.luau) tracks registered drop identities, rather than respawning every missing world item. Related resource reference: [ResourceProgression](../ResourceProgression.md).

## Code

- [OpeningCoalSystem](../../src/server/Systems/OpeningCoalSystem.luau): priority 66; `SpawnDrop` registers `nodeId/stage/index`, spawns through WorldItemSystem, and binds destruction tracking. A configured loop audits required drops only during active runs with unfunded bracelet demand.
- [OpeningCoalRules](../../src/shared/Modules/OpeningCoalRules.luau): generation-checked `Missing`, `Present`, `Held` (in a bracelet, since 2026-11-22) and `Processed` state transitions prevent late destruction callbacks from retiring a replacement.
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

## Crew coal in a bracelet (2026-11-22)

- **Why:** a bracelet couldn't hold crew coal while any crewmate still lacked a bracelet, so in a
  party the first bracelet "didn't work" on day 1 (human playtest; spec
  [bracelet-crew-coal](../specs/bracelet-crew-coal.md), option B approved by the human).
- **Ledger:** [OpeningCoalRules](../../src/shared/Modules/OpeningCoalRules.luau) adds `Held`. `Hold`
  (Present of the bound generation → Held) and `Release` (Held → Present, next generation). Recovery
  binds only `Missing` entries, so a held piece is never respawned.
- **Store:** WorldItemSystem marks a piece taken into a bracelet `State = "Stored"` before destroying
  it. The piece's Destroying handler holds it instead of retiring it. `settleStored` does the same
  on demand (from `IsHeldDrop` and the recovery loop), so a deferred Destroying signal can't leave the
  ledger behind; a late handler is a no-op through the generation guard.
- **Restore:** `RestoreHeldDrop(identity, spawn)` runs SackSystem's normal spawn, then releases the
  entry and binds the new piece (same `OpeningCoalDropId`, `OpeningRequiredCoal`). A failed spawn
  leaves it held and the bracelet keeps the entry.
- **Tests:** OpeningCoalRulesTests (34); [run-item-protection-tests.mjs](../../tools/onboarding/run-item-protection-tests.mjs)
  (54) runs the real system, the WorldItemSystem snapshot and the SackSystem restore, feed and fuel
  code: store → no respawn, failed drop stays held, drop keeps the identity and stays unburnable, a
  lost dropped piece is recovered once, a death spill restores it, a deferred Destroying signal, and
  the funded case. After the full review it runs the real `takeRecordForStorage`, invokes the late
  Destroying handler directly, and covers `SpillContents`, `TakeRejoinSnapshot` (disconnect spill),
  `ReleaseRejoinSnapshot` and the drop's cap bypass (65 checks).
- **Studio** (solo): a mined crew coal piece stored through the real `SackRequest`, no live copy while
  stored, one piece with the same identity after `DropLast`. Unpaid demand needs two players (verify).

## Coal past the playable area (QA hotfix 3, 2026-11-23)

`isLost` also counts a required coal piece beyond the current level's reveal radius (the player
boundary after the opening; level from the `GeneratorMarker`'s `Level`, clamped) as lost, so coal
thrown over the boundary respawns instead of staying out of reach. See
[RunOpeningSystem](RunOpeningSystem.md#pickaxe-thrown-out-of-the-camp-qa-hotfix-3-2026-11-23).

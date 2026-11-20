# MiningSystem

## Purpose

Authorizes pickaxe strikes on ordinary ore and buried supplies, then sends authoritative impact feedback. Client prediction provides immediate presentation while server validation controls damage/rewards. See [OreSpawner](OreSpawner.md), [OutcropSystem](OutcropSystem.md) and [Resource Progression](../ResourceProgression.md). Source: [MiningSystem](../../src/server/Systems/MiningSystem.luau).

## Code

- [MiningSystem](../../src/server/Systems/MiningSystem.luau) routes targets to the relevant node system, calculates equipped pickaxe damage with the class multiplier, reserves shared swing cooldown and spawns returned ordinary ore rewards. Opening-required coal drops route through `OpeningCoalSystem`; successful ordinary drop creation records onboarding/tutorial progress.
- [MiningPresentationController](../../src/client/Controllers/MiningPresentationController.luau) owns local target/impact highlights, pooled particle effects, authored/fallback sounds, haptics, camera/HUD pulses and first-resource discovery attributes. Sequence tracking avoids replaying an already predicted ordinary hit; stronger confirmed breaks may add effects. Observer impacts are distance capped.
- [ToolSwingCooldown](../../src/server/Modules/ToolSwingCooldown.luau), [UpgradeCatalog](../../src/shared/Modules/UpgradeCatalog.luau), [ExpeditionClassState](../../src/server/Modules/ExpeditionClassState.luau) and [Network](../../src/shared/Modules/Network.luau) are the server cooldown, equipment/class and packet dependencies used by [MiningSystem](../../src/server/Systems/MiningSystem.luau).
- Touch hold-to-mine: holding the mobile action button with a pickaxe repeats swings through the same held-mining path and cadence as desktop. It continues across ore layers and targets like a desktop hold, and stops on release/cancel, the button or its ancestors hiding, tool change, crafting, the Roblox menu, text focus, death or respawn. A tap on a world item still picks it up. Server cooldown is unchanged ([InteractionController](../../src/client/Controllers/InteractionController.luau); QA I15, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)). (verify) Not yet played on a real touch device.
- Ore health bars (2026-11-05, release list item 10):
  [OreHealthBarController](../../src/client/Controllers/OreHealthBarController.luau) puts
  the alien health bar over the ore under a pickaxe's crosshair, and over any ore hit in
  the last 3 s (anyone's hit). It is labelled with the ore type in capitals (`COAL`) and
  shows the current layer's `Health / MaxHealth`.
  - The bar is [WorldHealthBar](../../src/client/UI/WorldHealthBar.luau), shared with the
    alien bars, so the size, colors and motion match
    ([spec](../specs/enemy-health-bars.md#ore-bars-2026-11-05)).
  - Display only: it reads the attributes OreSpawner and OutcropSystem replicate on
    `OreNode` models. Buried Supplies outcrops carry the tag too, so they get a
    `BURIED SUPPLIES` bar.
  - The aim comes from `MiningPresentationController.GetTarget()` and
    `OnTargetChanged(listener)`, added for this. Listeners run after the highlight and
    HUD update, so a failing listener can't leave the highlight stale.
  - A broken layer is a new model with the same `NodeId`, so recent hits are keyed by
    `NodeId`. A new model under a `NodeId` that is still bound, or that left within 0.5 s,
    counts as a hit (the breaking hit never lowers the old model's `Health`), and a bar
    that was up moves to the new layer without a fade.
  - Outcrops break in place: OutcropSystem swaps the rock and resets `Stage`, `Health`
    and `MaxHealth`. One `AttributeChanged` listener per node covers all three; a `Stage`
    change counts as a hit and re-measures the bar. `Depleted` and `Spent` are final.
  - Bars are built only for aimed or recently hit nodes, sit above the highest drawn
    part (the invisible `GameplayCollider` is taller than the rock), and are destroyed
    2 s after they hide. While only the collider has streamed in, each poll measures
    again until the rock arrives.
  - Tests: [offline runner](../../tools/hud/run-ore-health-bar-tests.mjs) (87 checks, 18
    mutants caught) and the [target hook runner](../../tools/vfx/run-mining-target-tests.mjs)
    (12). In Studio Play the coal and Buried Supplies bars showed the right label and
    ratio, aiming alone kept the bar up, and a real pickaxe swing (55 to 50) moved it.
  - (verify): phone and tablet sizes; Studio can't simulate touch.
- `OnHitAccepted(callback(player, oreType))` fires after every accepted hit, including `StudioMineNode`. [IndexSystem](IndexSystem.md) subscribes to it (added 2026-11-03). [Server](../../src/server/Systems/MiningSystem.luau).

## Remotes and data

`StudioMineNode(player, node)` is gated on `RunService:IsStudio()` and
`StudioFastMode`. It shares `reserveMiningSwing`, `resolveTargetNode` and
`applyAcceptedHit` with normal requests, preserving action/tool/drag/cooldown,
node eligibility, capacity, class damage, drops and observations. It bypasses
the client request-rate and aim/LOS/reach/cone checks and returns the replacement
stage model. Normal requests still reserve before aim validation. See
[StudioDebugHook](StudioDebugHook.md) for coal delivery and pending Studio
regression checks. Source: [MiningSystem](../../src/server/Systems/MiningSystem.luau).

[Network](../../src/shared/Modules/Network.luau) defines `MiningRequest {sequence:uint16, target:Instance, hitPosition:Vector3}`. The [server handler](../../src/server/Systems/MiningSystem.luau) checks request rate, active/alive action eligibility, equipped pickaxe, absence of dragging, cooldown, finite position, known workspace node, server raycast line of sight, surface reach, forward cone and reward capacity. A center-ray retry handles camera/head parallax while retaining server raycasts.

`MiningFeedback` goes to the striker with sequence, accepted/reason, impact kind, node ID, optional replacement target, position/normal, health ratio and ore type. `MiningImpact` sends the impact fields to everyone except the striker. Damage and ordinary world drops are server-owned; client discovery attributes/effects do not grant rewards. Sources: [Network](../../src/shared/Modules/Network.luau), [server](../../src/server/Systems/MiningSystem.luau), [presentation](../../src/client/Controllers/MiningPresentationController.luau).

## Config

`MINING` supplies validation values (`REQUEST_WINDOW_SECONDS`, `MAX_REQUESTS_PER_SECOND`, `SERVER_COOLDOWN_GRACE_SECONDS`, `REACH`, `HIT_CONE_DEGREES`, ray padding) and drop offsets; actual equipped damage/cooldown come through `UpgradeCatalog`. `MINING.PRESENTATION` supplies pools, visuals, prediction timeout, audio, observer distance and haptics; `MINING.ORE_HEALTH_BAR` supplies the ore bar's tag, attribute names, recent-hit window (3 s), range (60 studs), hysteresis, poll, height margin, release delay and layer handoff window; resources/discovery read `MINING.RESOURCES`, `MAP_GENERATION.RESOURCES.DEFINITIONS/DISCOVERY`, `CRAFTING.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX` and `AUDIO.COMBAT`. Sources: [MiningConfig](../../src/shared/Config/MiningConfig.luau), [GameConfig](../../src/shared/Config/GameConfig.luau), [server](../../src/server/Systems/MiningSystem.luau), [client](../../src/client/Controllers/MiningPresentationController.luau).

## Known issues

- Settings step 9: [MiningPresentationController](../../src/client/Controllers/MiningPresentationController.luau)
  scales authored bursts and procedural dust/chips/sparks at emission through
  [GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau). Damage and
  hit acknowledgement are unchanged; CameraShake uses the shared camera gate.
  See [HUD settings](HUDController.md#settings-applied-step-9).

- Ordinary reward creation warns on individual failed spawns after node damage; unlike [OutcropSystem](OutcropSystem.md), this drop loop does not roll the stage back. Verify capacity-pressure behavior if changing world-item limits. Source: `spawnDrops` / `handleMiningRequest` in [MiningSystem](../../src/server/Systems/MiningSystem.luau).
- (verify) Prediction reconciliation, authored audio permissions and touch targeting require runtime acceptance; none was performed for this note.

## Node depleted listeners (2026-11-18)

`MiningSystem.OnNodeDepleted(callback(player, nodeId, oreType))` fires after an accepted hit that
mines a node out (`DamageResult.destroyed`), after the `OnHitAccepted` listeners, each guarded
by `xpcall`. [MeteorShowerSystem](MeteorShowerSystem.md) uses it to log `MeteorNodeMined`
against the miner and to free the node's slot. Meteor nodes are ordinary OreSpawner nodes (see
[OreSpawner](OreSpawner.md#transient-nodes-for-meteor-showers-2026-11-18)), so hits, drops,
the quest `MineHit` count and Index discovery need no change. Source:
[MiningSystem](../../src/server/Systems/MiningSystem.luau).

## Node hit listeners (2026-11-20)

`MiningSystem.OnNodeHit(callback(player, nodeId))` fires after every accepted hit on a node,
before the hit-accepted and node-depleted callbacks, guarded by `xpcall`. On the hit that mines a
rock out, the node is already gone from OreSpawner. [BurrowerSystem](BurrowerSystem.md) sets off
occupied rocks from it. Source: [MiningSystem](../../src/server/Systems/MiningSystem.luau).

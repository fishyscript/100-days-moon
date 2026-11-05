# MapRevealSystem

## Purpose

Owns the server exploration boundary and its growth when generator levels become ready. Client presentation shows the frontier, proximity guidance and a brief expansion wave. See [world contract](../MAP_GENERATION.md) and [MapGenerationSystem](MapGenerationSystem.md). Source: [MapRevealSystem](../../src/server/Systems/MapRevealSystem.luau).

## Code

- [MapRevealSystem](../../src/server/Systems/MapRevealSystem.luau): hides authored `RevealRegions`/`MapBoundaries`, builds a player collision ring, queues upgrades until `MapGenerationSystem.IsLevelReady`, and periodically corrects alive players outside the boundary. During opening confinement it uses the smaller first-level physical shield radius.
- [LevelBoundaryRules](../../src/server/Modules/LevelBoundaryRules.luau) computes an inward horizontal correction while preserving height and removes outward horizontal velocity. [GeneratorRevealRules](../../src/shared/Modules/GeneratorRevealRules.luau) supplies ring geometry; [WorldGeometry](../../src/shared/Modules/WorldGeometry.luau) derives physical shield radii and separate exploration radii from config.
- [RevealBoundaryController](../../src/client/Controllers/RevealBoundaryController.luau), [RevealBoundaryRules](../../src/shared/Modules/RevealBoundaryRules.luau) and [RevealBoundarySurface](../../src/client/Modules/RevealBoundarySurface.luau): accept only ready, increasing exploration radii; display a ground-sampled local arc/dust and viewport-scaled warning. Underground cameras suppress the surface line while retaining guidance.
- [GeneratorRevealPresentationController](../../src/client/Controllers/GeneratorRevealPresentationController.luau) listens to the boundary controller's local `OnExpanded` event and creates a temporary ground-sampled energy wave, dust and an optional authored Sound clone. Character removal/run end cancels it.

## Remotes and data

No request remote is registered by these modules. Server state comes from generator level events, map readiness and opening/run attributes. The ring publishes `ExplorationCenter`/`ExplorationRadius` on `GeneratorMarker`; map attributes publish reveal hints and their revision. Client warning display requires `RunParticipant`, a living character and enabled tutorial guidance. `OnExpanded(center, fromRadius, targetRadius)` is a local event, not a network packet. Sources: [server](../../src/server/Systems/MapRevealSystem.luau), [boundary client](../../src/client/Controllers/RevealBoundaryController.luau) and [wave client](../../src/client/Controllers/GeneratorRevealPresentationController.luau).

## Config

`MAP_REVEAL` controls diameter endpoints/overrides, ring segments/height/sink/overlap, `BOUNDARY_COLLIDER`, `PLAYER_BOUNDARY`, notice text and `PRESENTATION`. Opening barriers read `RUN_OPENING.CONFINEMENT`; collision setup reads `ENEMIES.PLAYER_COLLISION_GROUP_NAME`. Client effects additionally read `MAP_GENERATION.ATTRIBUTES`, `MAP_GENERATION.DECOR.VFX.REVEAL`, `HUD.REMAINING` and tutorial guidance settings. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau), [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau) and the linked code above.

## Known issues

- The boundary notice now shows only at the wall: `PRESENTATION.WARNING_DISTANCE_STUDS`
  went from 28 to 6, and hysteresis from 5 to 2. Keep the distance above both
  safe insets, or a server-corrected player gets no notice. The copy now
  depends on level instead of distance: the final field says `Field Boundary —
  Turn Back`, because it can't grow, and `CONTACT_DISTANCE_STUDS` is gone.
  Sources: [controller](../../src/client/Controllers/RevealBoundaryController.luau),
  [rules tests](../../src/server/Tests/RevealBoundaryRulesTests.luau),
  [controller tests](../../tools/hud/notification-controller-tests.mjs).

- Settings step 9: [boundary presentation](../../src/client/Controllers/RevealBoundaryController.luau)
  suppresses and clears decorative boundary dust in Performance Mode while
  retaining warnings and boundary lines. [Generator reveal presentation](../../src/client/Controllers/GeneratorRevealPresentationController.luau)
  scales its dust burst at emission. Both restore normal behavior on the next
  eligible effect after switching off. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Touch warning fit, cave transitions, high-speed boundary correction and overlapping opening/upgrade transitions need Play testing. Code inspection does not establish their visual acceptance.
- Expansion audio plays only when the configured hook resolves to an archivable Sound with a nonempty asset ID; verify the authored sound and permissions in the target place. Source: [createAudioAndDust](../../src/client/Controllers/GeneratorRevealPresentationController.luau).

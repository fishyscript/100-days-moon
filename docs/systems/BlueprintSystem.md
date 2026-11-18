# BlueprintSystem

## Purpose

Owns the blueprints a crew has found this run. Opening any supply cache at a blueprint's site
type unlocks its recipe for the whole crew until the run ends. Built 2026-11-17 from the
[exploration-content spec](../specs/exploration-content.md) (phase 1, recipes only).
[BlueprintSystem.luau](../../src/server/Systems/BlueprintSystem.luau)

## Code

- Server: [BlueprintSystem.luau](../../src/server/Systems/BlueprintSystem.luau), priority 92.
  It listens to `LootCacheSystem.OnOpened(player, poiId)` and registers
  `CraftingSystem.RegisterBlueprintGate`.
- Shared: [BlueprintRules.luau](../../src/shared/Modules/BlueprintRules.luau) holds the pure
  rules: site to blueprint, grant once, recipe gating, reset, config validation at load.
- Client: [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau)
  reads the Workspace attributes for the menu ([FabricatorMenu](FabricatorMenu.md)).

## How it works

- **Instant unlock, not a pickup.** The first cache a crew opens at the site type grants the
  blueprint; later caches there grant nothing. The cache's own loot and StarDust are unchanged.
  Chosen over a physical blueprint item because it needs no extra touch step and nothing to carry.
- **Crew notice.** Every participant gets `CACHES.BLUEPRINTS.NOTICE_FORMAT` through
  [FieldNotice](../../src/server/Modules/FieldNotice.luau) (player attributes, the oxygen hint's
  pattern), shown by [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) as a HUD
  notice.
- **Per run.** The set is cleared whenever the run state leaves Active.
- **Server check.** `CraftingSystem.TryCraft` refuses a blueprint recipe with
  `CraftingResultReason.BlueprintRequired` until the gate says it is found. With no gate
  registered the recipe stays locked.
- **Analytics.** `BlueprintFound` (`AnalyticsConfig.EVENTS`) is logged once per blueprint per run
  against the opener, through `GameAnalytics.LogCustom`: value is the day; fields are the
  blueprint id, the day band and the party size.

## Remotes and data

No remote and nothing saved. Workspace attributes `BlueprintFound_<id>` mirror the set for the
menu; the server never reads them back.

## Config

[CacheCatalog](../../src/shared/Config/CacheCatalog.luau) `BLUEPRINTS`: attribute prefix, notice
format, order, and per blueprint `recipeId`, `siteType` (a `POICatalog` id) and `siteName`. A
recipe names its blueprint with `requiresBlueprint`
([GameConfig](../../src/shared/Config/GameConfig.luau) `CRAFTING.RECIPES`). Load fails if a
recipe's generator level differs from its site's `minimumRevealLevel`, so moving the Flare to a
future Crashed Probe means changing both.

## Tests

[BlueprintRulesTests](../../src/server/Tests/BlueprintRulesTests.luau) (153 checks, default rules
run) and the blueprint cases in
[run-crafting-tests](../../tools/bug-reports/run-crafting-tests.mjs), which run the real
`TryCraft` behind the gate.

## Known issues

- (verify) Nothing here has run in Studio. Check with two clients that one player's cache unlocks
  the recipe for both, that the notice shows, and that a new run starts locked. `OpenCache`
  ([StudioDebugHook](StudioDebugHook.md)) opens the nearest sealed cache through the real path.
- The Flare's blueprint is at the Crashed Cargo Lander because the spec's Crashed Probe site does
  not exist yet.

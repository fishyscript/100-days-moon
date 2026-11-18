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
recipe's generator level differs from its site's `minimumRevealLevel`; `CRASHED_PROBE.ENABLED`
changes both together for the Flare (below).

## Tests

[BlueprintRulesTests](../../src/server/Tests/BlueprintRulesTests.luau) (153 checks, default rules
run) and the blueprint cases in
[run-crafting-tests](../../tools/bug-reports/run-crafting-tests.mjs), which run the real
`TryCraft` behind the gate.

## Known issues

- (verify) Nothing here has run in Studio. Check with two clients that one player's cache unlocks
  the recipe for both, that the notice shows, and that a new run starts locked. `OpenCache`
  ([StudioDebugHook](StudioDebugHook.md)) opens the nearest sealed cache through the real path.
- The Flare's blueprint stays at the Crashed Cargo Lander (level 2) while the Crashed Probe is
  off, the default; it moves to the Probe when `CRASHED_PROBE.ENABLED` is turned on (below).

## The Flare moves to the Crashed Probe (2026-11-18)

- **Off by default.** `CRASHED_PROBE.ENABLED` ([CrashedProbeConfig](../../src/shared/Config/CrashedProbeConfig.luau)) is false until level 1's
  starter rock core is reserved before the Probe is placed ([MapGenerationSystem](MapGenerationSystem.md#the-crashed-probe-2026-11-18)).
  With it false, [CacheCatalog](../../src/shared/Config/CacheCatalog.luau) keeps the Flare at the
  Crashed Cargo Lander, and the Flare recipe's literal in
  [GameConfig](../../src/shared/Config/GameConfig.luau) stays level 2 (the flag sets it to 1 just
  before the table freezes), so the game plays as before. The rest of this section is what
  turning it on does. The tests below check both states: the default run and
  `node tools/expedition-integration/run-rules-tests.mjs --probe on` (the stock fixture in
  `run-crafting-tests.mjs` takes `--probe on` too), which turn the flag on in their bundles
  only.
- `CACHES.BLUEPRINTS.DEFINITIONS.Flare.siteType` is `CrashedProbe` (site name "the Crashed
  Probe"), the new level-1 site ([MapGenerationSystem](MapGenerationSystem.md)). The Crashed
  Cargo Lander holds no blueprint now.
- The Flare recipe's `requiredShieldLevel` is 1 (was 2), as the site-level rule requires. It
  still costs 1 Rosalite and has a stock of 6 per crew member.
- **Day-1 Rosalite.** Rosalite deposits start in the level-2 region, so the Probe's cache
  (`ProbeCache`) guarantees one Rosalite Fragment: one refined unit, one Flare
  ([POILootSystem](POILootSystem.md)). More comes from the level-2 region and meteor showers,
  as before. The allocator's per-player Rosalite demand is still 1; only its level changed.
- **Fabricator menu.** Level 1 now has five cards (bracelet, knife, oxygen, hammer, Flare) and
  level 2 four. The Rosalite chip shows on level 1 only once the blueprint is found or the
  crew holds Rosalite, so level 1 shows at most three chips. Before the bracelet only the T1
  bracelet shows, as before. (verify) The UI artist should check five level-1 cards on an
  844 x 390 phone.
- Tests changed with it: `BlueprintRulesTests` (Flare at the Probe, level 1),
  `FabricatorMenuRulesTests` and `FabricatorMenuViewTests` (five level-1 cards; only the Flare,
  Med Gel and Scanner may show the fallback icon), `UpgradeCatalogTests` (a recipe may use a
  later region's material when its own blueprint site guarantees enough of it),
  `MeteorShowerRulesTests` (level 2's meteor Rosalite is the level-1 Flare's material), and the
  blueprint cases in [run-crafting-tests](../../tools/bug-reports/run-crafting-tests.mjs) (the
  Flare is blueprint-locked at level 1; with the Probe off it is level-locked first, as before,
  and Med Gel now checks the same order).

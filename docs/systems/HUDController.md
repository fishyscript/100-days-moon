# HUD (new game HUD)

## Purpose

Owns the artist's Studio-authored `StarterGui.HUD` at runtime
(`PlayerGui.HUD`). It decides which pieces of the new HUD may show, based on
the run's opening stage, and hides the whole HUD during cinematics, the
crafting menu and the end of a run. Spec:
[specs/new-game-hud.md](../specs/new-game-hud.md).

## Code

- [HUDController](../../src/client/Controllers/HUDController.luau): finds
  `PlayerGui.HUD`, computes the stage and hide conditions, and exposes
  `GetRoot`, `GetStage`, `IsGroupVisible`, `RegisterPiece(group, piece)` and
  a `Changed` event for the view modules added in later build steps. A
  piece stays hidden until a view registers it, so the artist's placeholder
  content never shows. Only the 4 decorative `Main.Line` images are wired
  (build step 1).
- [HUDConfig](../../src/shared/Config/HUDConfig.luau): names, attributes,
  stage → visible groups, spectating and crafting-output group lists, and
  `LEGACY_ENABLED` flags for the old HUD pieces.
- `HUD` itself is not in Rojo (`StarterGui` keeps unknown instances,
  `default.project.json:486`). A copy for history is in
  [assets/ui/HUD.rbxm](../../assets/ui/HUD.rbxm) (saved 2026-10-18 from
  Studio).

## Stages and hide conditions

| Stage | When | Groups allowed |
|---|---|---|
| Opening | `Workspace.RunOpeningPhase` Blackout / CollectPickaxes / FirstContact | hotbar, notifications, drop, itemName |
| RestorePower | RestoreGenerator | + vitals |
| Full | NormalRun, or no phase and `GeneratorMarker.StartupPowerRestored` (same fallback as `RunOpeningPresentationRules.ShouldShowOperationalHud`) | + day, crewmates, hints, buttons, lines |

On top of that:
- **Spectating:** `RunParticipant == true` and `IsAlive ~= true`. Hides
  the hotbar, vitals, hints, drop and itemName groups.
- **Whole HUD hidden** while any of these hold:
  - a cinematic is active: `Workspace.RaidCinematicActive`, or player
    `RaidCutsceneActive` / `GeneratorConstructionCameraActive`;
  - the crafting menu is open: `CraftingActive` or
    `CraftingPresentationActive`, unless `CraftingOutputInteractionActive`
    is set, in which case only the hotbar, notifications and hints show;
  - the run has ended: `RunState` is Won/Lost, or player
    `HUDRunRecapVisible`, which `FoundationUIClient` sets while the recap
    shows.

`CraftingFlowController` leaves `HUD` out of its layer suppression and
restore; HUDController owns `HUD.Enabled` (`isManagedHudLayer`).

## Old HUD flags

`HUDConfig.LEGACY_ENABLED` gates each old piece at its owner. As of build
step 1, only these are off:
- `ENEMY_TARGET`: `EnemyHUDController` render/show is gated. Targeting
  logic and its API stay.
- `DAMAGE_FLASH`: `DamageOverlayGui` is disabled and the flash call is
  gated in `VitalsHUDController`. The CombatDamage overlay is left out of
  the Foundation mount.

The rest are turned off as their replacements land (spec build steps 2–7).

## Studio state

On 2026-10-18 the following changes were made in the Game place:
- `HUD.ResetOnSpawn` was set to false.
- The crewmate row's `InfoH` `LayoutOrder`s were set to 1–6.
- One Settings `Template` row was deleted and the other hidden.
- `StarterGui.GameHUD.Enabled` was set back to true. It had been off, which
  hid the touch buttons, sprint, spectate and results.

## Known issues

- (verify) Not yet checked at phone and tablet sizes. Nothing visible
  changes in step 1 apart from the lines in the Full stage.
- The `tools/onboarding/run-oxygen-refill-tests.mjs` harness also fails on
  unchanged `HEAD` (a missing test stub), as reported in the Codex step-1
  run. It isn't related to the HUD.

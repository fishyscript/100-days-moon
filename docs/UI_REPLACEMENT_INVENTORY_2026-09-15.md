# Game UI replacement inventory

Inspected September 15, 2026. Game place: **114300851838412**. Fabricator excluded. No game source or authored Studio UI was changed; the inspection Play session was stopped afterward.

This is an inventory of active presentation paths, not a claim that every conditional screen was visually exercised. It combines Play-mode PlayerGui inspection, screenshots of the opening HUD, runtime world prompts, and controller/component source. The client, shared UI, loading, and Studio UI files inspected matched the Rojo-served checkout. Live config confirmed that full helmet HUD presentation is disabled.

## Replacement scope: 20 UI families

| # | UI family | Included states and elements | Source |
|---|---|---|---|
| 1 | Loading screen | Boot/protocol animation, loading status, ready handoff, fallback background | `src/loading/LoadingScreen.luau`, `src/loading/init.client.luau` |
| 2 | Player vitals | Health, oxygen, hunger radial meters and their values | `src/client/Controllers/VitalsHUDController.luau`, `GameHUD.Status` |
| 3 | Day display | Small current-day panel and animated day transition | `SurvivalHUDController`, `GameHUD.DayPanel`, `MoonHUD.Root.DayTransition` |
| 4 | Generator status | Runtime world SurfaceGui, level, fuel/progress display, active/inactive state | `SurvivalHUDController.createGeneratorSurface`, `GeneratorStatusBillboard` |
| 5 | Hotbar and bracelet capacity | Item slots, equipped/occupied states, key numbers, item names, storage count/capacity | `HotbarController`, `VisualSystem.SetHotbarSlotState` |
| 6 | Cursor-lock control | Locked/unlocked button and keyboard/mouse hint | `CameraModeController.createTemporaryToggle`, `CursorLockGui` |
| 7 | Mobile action controls | Contextual interact/pickup/mine/melee/fire/insert/eat/use/recharge/drop states; charge text; sprint, store, drop-last/drop-item controls | `InteractionController`, `MobileActionButton`, `SprintController`, `MeleeController`, `RangedWeaponController` |
| 8 | Desktop/gamepad action hints | Store-in-bracelet, eat/use/recharge, drop item/drop-last key and controller prompts | `InteractionController`, `FoundationApp.DropActionHint` |
| 9 | Item information | Inspect prompt, item name/description card, connector/arm graphic, touch close interaction | `src/client/UI/ItemInfoOverlay.luau` |
| 10 | Aiming and target feedback | Active center reticle/crosshair proxy, interaction target indication, mining-ready/impact feedback | `HelmetVisorHUDController`, `CrosshairOverlay` |
| 11 | Enemy target HUD | Enemy name and health bar/value when targeting a hostile | `EnemyHUDController`, `GameHUD.EnemyTargetPanel` |
| 12 | Survival warning banners | Low/depleted oxygen and low/empty hunger states | `VitalsHUDController`, `VisualSystem.SetOxygenWarning`, `VisualSystem.SetHungerWarning` |
| 13 | Damage feedback | Damage flash and directional hit indicators | `DamageOverlayGui`, `CombatDamageController`, `CombatDamageOverlay` |
| 14 | Opening and raid status strips | Restore-power, preparation, first contact, active raid/enemies remaining, clear cues | `FoundationApp.OpeningPhaseStrip`, `RunOpeningPresentationRules` |
| 15 | Adaptive/world guidance | Instruction pills, edge arrows, interact pulses, target highlights, raid-area marker and distance | `AdaptiveGuidance`, `RaidGuidanceController` |
| 16 | Field manual | Help/Guide Me button, field-manual panel, scrollable sections, close action | `FoundationApp.FieldManualButton`, `FieldManualPanel` |
| 17 | Notifications and completion feedback | Personal opening notices, onboarding completion toast, rescue/store/delivery success and error messages, bracelet-full feedback | `FoundationApp.PersonalNoticeToast`, `CompletionToast`, `AstronautController`, `GameHUD.ActionFeedback` |
| 18 | Astronaut rescue UI | Rescue interaction prompt and temporary overhead speech | `RescueSystem`: `RescuePrompt`, `RescueSpeech` |
| 19 | Spectating | Teammate name, previous/next buttons, no-teammate state | `SpectateController`, `GameHUD.SpectateControls` |
| 20 | Run end and recap | Win/loss reveal; recap stats; StarDust earned/balance; crew-ready count; syncing/retry status; return countdown and Ready for Lobby | `SurvivalHUDController`, `VisualSystem.ShowResult`, `FoundationApp.RunRecap` |

The generator's edit-mode screen panel is a source for the runtime world display; it is not a separate replacement screen. Mobile tool actions share one contextual button, so old Swing/Fire/Mine instances must not be counted as independent active controls.

## Effects consistency review

### Player feedback to carry into the action-hint redesign

- The right-click drop hint overlaps the bottom-left Status/vitals cluster. Reserve space around the current vitals bounds when replacing desktop/gamepad action hints (family 8).
- The `F` pickup and `E` eat prompts are oversized. Reduce their visual footprint and check desktop and phone layouts while replacing contextual actions/hints (families 7-8).
- These are deferred redesign requirements; the generator/restart change does not alter these prompts.

`ScreenEffect` provides scanlines/static and VHS-style decoration, with an imported `VisualsManager.lua` LocalScript still present in Studio. `RaidCutsceneOverlay` supplies black fades, vignette, and an input blocker. Review visual intensity/layering alongside the new HUD; these do not need new menu layouts. Decorative SurfaceGuis on fuel cells and the astronaut model are world/model artwork, not player menu screens.

## Excluded from the current replacement count

- Fabricator: `ResourceMatrixHologramUI`, `CraftingFlowGui`, and its crafting flow are explicitly out of scope.
- Retired `MoonHUD.Root.VitalStack` and disabled full helmet telemetry/side panels. The active reticle is included in item 10. `VISOR.HUD.PRESENTATION_ENABLED` is currently false.
- Retired ordered tutorial checklist, old mission-gated TutorialGuidance, step/save toasts, raid training card, multiline emergency transmission, and oversized `GameHUD.RaidAlert`. Current FoundationApp either no longer mounts these or explicitly passes `visible = false`.
- Retired click animation and `HitEffectOverlay`; `GameHUD.Click` is a hidden compatibility template.
- Lobby rejoin card, abandon confirmation, and pending recap are lobby-only paths. Party screens and class shop are outside this Game-place inventory.
- Developer Freecam/diagnostics, Roblox CoreGui, and default movement controls are not custom game UI redesign targets. The game's default-style rescue prompt is included because it is part of the rescue flow.
- No active custom minimap, standalone inventory window, settings screen, or revive shop was found in the inspected game UI paths. These would be new features rather than replacements.

## Evidence and limits

Play-mode PlayerGui included `FoundationHUD`, `ItemInfoOverlay`, `CursorLockGui`, `CrosshairOverlay`, `RaidGuidance`, `GeneratorStatusBillboard`, and `RaidCutsceneOverlay` in addition to authored roots. Opening screenshots confirmed the restyled runtime hotbar, opening objective/instruction pills, directional guidance, crosshair, and cursor-lock button. The runtime contains rescue prompts on spawned astronauts.

The opening intentionally hides operational vitals/day UI until power is restored. Source confirms their later visibility gates. Loading had completed before the first capture. Conditional damage, low-vitals, combat, rescue speech, spectating, completion and end-of-run states were traced but not forced. The field manual is mounted through React; automated clicking was blocked by Studio's CoreGui hit-test, so its full panel was inspected in source only.

Several items share `Foundation/Components`, `Theme`, and `VisualSystem`. Reusable artwork and consistent component styling can cover multiple families while preserving their current data and interaction logic. Shared Foundation styling also needs care because the same components serve lobby UI.

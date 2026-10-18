# Touch action buttons implementation — 2026-10-18

Implemented the approved [touch specification](../specs/touch-action-buttons.md)
in source, with no Studio calls, commit or push. The implementation brief at
`tmp/codex-briefs/touch-action-buttons.md` explicitly excluded Studio and commits.

## Changed files

| File | Reason |
|---|---|
| [src/client/UI/MobileActionButton.luau](../../src/client/UI/MobileActionButton.luau) | Clone artist artwork into existing controls; drive states, labels, icons and text fallback; retain placement/visibility. |
| [src/client/UI/VisualSystem.luau](../../src/client/UI/VisualSystem.luau) | Expose label/state wrappers and remove the obsolete Sprint style wrapper. |
| [src/client/UI/LunarControls.luau](../../src/client/UI/LunarControls.luau) | Remove unused action drawing, state and icon helpers; retain layout. |
| [src/shared/Config/HUDConfig.luau](../../src/shared/Config/HUDConfig.luau) | Centralize touch copy, icons, colors, opacity, label caps, notices, Jump and tween settings. |
| [src/shared/Config/GameConfig.luau](../../src/shared/Config/GameConfig.luau) | Delete unused action colors/assets; retain placement settings and lobby-used Sprint configuration. |
| [src/shared/UI/TouchActionPresentation.luau](../../src/shared/UI/TouchActionPresentation.luau) | Add pure Title Case, icon, look and structured blocked/advisory presentation rules. |
| [src/client/Controllers/InteractionController.luau](../../src/client/Controllers/InteractionController.luau) | Use structured primary/Store presentation and deduplicated touch notices while preserving action dispatch. |
| [src/shared/UI/HUDNotificationSources.luau](../../src/shared/UI/HUDNotificationSources.luau) | Add separately keyed touch Problem notices once per changed source/reason. |
| [src/client/Controllers/SprintController.luau](../../src/client/Controllers/SprintController.luau) | Use Sprint icon/label with Ready, On and NotReady states. |
| [src/client/Controllers/TouchJumpController.luau](../../src/client/Controllers/TouchJumpController.luau) | Add Game-only custom Jump, native suppression/rebinding and held-input lifecycle. |
| [tools/hud/run-touch-buttons-tests.mjs](../../tools/hud/run-touch-buttons-tests.mjs) | Run production modules with the established offline Luau CLI/engine-double harness. |
| [tools/hud/touch-buttons-tests.luau](../../tools/hud/touch-buttons-tests.luau) | Test rules, icons, states, notification deduplication, rendered template properties and fallback. |
| [tools/hud/touch-jump-tests.luau](../../tools/hud/touch-jump-tests.luau) | Test real Jump/Sprint controllers, input/packet behavior, lifecycle and control-update ordering. |
| [tools/onboarding/touch-presentation-fixture.mjs](../../tools/onboarding/touch-presentation-fixture.mjs) | Share production presentation/config module loading across extraction harnesses. |
| [tools/onboarding/run-bracelet-interaction-tests.mjs](../../tools/onboarding/run-bracelet-interaction-tests.mjs) | Exercise structured presentation, notices and existing action/packet behavior. |
| [tools/onboarding/bracelet-interaction-fixture.luau](../../tools/onboarding/bracelet-interaction-fixture.luau) | Update structured-result expectations while retaining carry and packet assertions. |
| [tools/onboarding/run-first-raid-actions-tests.mjs](../../tools/onboarding/run-first-raid-actions-tests.mjs) | Load production presentation rules and adapt structured-label assertions. |
| [tools/bug-reports/run-crafting-action-tests.mjs](../../tools/bug-reports/run-crafting-action-tests.mjs) | Load production touch presentation without weakening crafting activation checks. |
| [docs/systems/HUDController.md](../../docs/systems/HUDController.md) | Document template rendering, notices, custom Jump and native verification boundary. |
| [docs/systems/SprintSystem.md](../../docs/systems/SprintSystem.md) | Document Game Sprint appearance and unchanged control contract. |
| [docs/systems/WorldItemSystem.md](../../docs/systems/WorldItemSystem.md) | Document structured touch refusal/advisory presentation. |
| [docs/session-log.md](../../docs/session-log.md) | Record implementation state, evidence, next steps and no-commit handoff. |
| [docs/qa/touch-action-buttons-2026-10-18.md](../../docs/qa/touch-action-buttons-2026-10-18.md) | Collect file reasons, config keys, test output and manual acceptance gaps. |

## Configuration

All new visual values/copy live in [HUDConfig](../../src/shared/Config/HUDConfig.luau):

- `TOUCH_BUTTONS.TEMPLATE_NAME`, `DEFAULT_LABEL`, `BLOCKED_LABEL`,
  `LABELS`, `LABEL_OVERRIDES`: authored template and Title Case copy.
- `TOUCH_BUTTONS.ICONS`, `LABEL_ICONS`: approved action assets, sharing
  the original `HOTBAR.ITEM_ICONS` values for tools/bracelet.
- `TOUCH_BUTTONS.STATES.{Ready,NotReady,Blocked,Pressed,On}`: fill/icon/label
  colors and transparency, plus scale.
- `TOUCH_BUTTONS.TEXT_MIN_SIZE`, `PRIMARY_TEXT_MAX_SIZE`,
  `SECONDARY_TEXT_MAX_SIZE`, `FALLBACK_FONT`, `FALLBACK_WARNING`,
  `LAYER_OFFSETS`: text caps, usable fallback and artwork order.
- `TOUCH_BUTTONS.NOTIFICATION.{KEY_PREFIX,LIFETIME_SECONDS}`: separate
  `touch-action:` source keys with a 4-second lifetime.
- `TOUCH_BUTTONS.JUMP`: `TEMPLATE_NAME`, `BUTTON_NAME`, `RING_IMAGE`,
  `Z_INDEX_OFFSET`, `DISPLAY_ORDER_OFFSET`, `PRESS_SCALE`, `IDLE_SCALE`,
  `LABEL`, `FILL_READY_TRANSPARENCY`, `FILL_PRESSED_TRANSPARENCY`,
  `LABEL_READY_COLOR`, `LABEL_PRESSED_COLOR`, `LABEL_READY_TRANSPARENCY`,
  `TWEEN_TIME`, `TWEEN_EASING_STYLE`, `TWEEN_EASING_DIRECTION`,
  `FALLBACK_WARNING`.
- `MOTION.TOUCH_BUTTON_COLOR` (0.13 seconds, Quad Out) and
  `MOTION.TOUCH_BUTTON_SCALE` (0.16 seconds, Back Out).

Removed unused action styles/assets from [GameConfig](../../src/shared/Config/GameConfig.luau).
Retained its layout values and lobby-used Sprint image/settings; no lobby source changed.

## Implementation adjustments and remaining acceptance

- Game startup already discovers every controller under `src/client/Controllers`;
  the new controller uses that existing path, with no startup-file edit. Source:
  [TouchJumpController](../../src/client/Controllers/TouchJumpController.luau).
- Jump retains the requested Heartbeat repeat and additionally asserts held intent
  in PreSimulation. Roblox's [reference ControlModule](https://github.com/Roblox/avatar/blob/main/ReferenceBodyCreator/StarterPlayerScripts/PlayerModule/ControlModule/init.lua#L343)
  overwrites `Humanoid.Jump` from native controller flags during its render update;
  [PreSimulation](https://create.roblox.com/docs/reference/engine/classes/RunService#PreSimulation)
  ensures custom intent reaches physics after that write. Both subscriptions exist
  only during a hold, share the same guard, allocate nothing per tick and disconnect
  together. This is an implementation adjustment to make the specified behavior
  compatible with default controls. Sources: [controller](../../src/client/Controllers/TouchJumpController.luau),
  [ordering regression](../../tools/hud/touch-jump-tests.luau).
- Codex first also stopped and refused holds while the Guide or Settings
  panel was open. Claude removed that in review (2026-10-18), because players
  move with panels open ([new-game-hud spec](../specs/new-game-hud.md), Q17).
  Only Roblox's own menu (`GuiService.MenuOpened`) stops a held jump. Source:
  [Jump controller](../../src/client/Controllers/TouchJumpController.luau),
  [test](../../tools/hud/touch-jump-tests.luau).
- Missing action templates warn once and retain plain-text controls. Missing Jump
  templates warn once and retain native Jump until the template appears; this
  fail-safe avoids leaving a phone without a jump control. Sources:
  [button view](../../src/client/UI/MobileActionButton.luau),
  [Jump controller](../../src/client/Controllers/TouchJumpController.luau).
- `run-drag-acceptance-tests.mjs` needed no edits and still passes its original
  behavior checks. First-raid and crafting fixtures needed the new structured
  presentation loader. Sources: runners listed below.
- Native phone 844×390 and tablet 1024×768 appearance, actual touch hit-testing,
  authored asset/template presence, held-jump feel, seating/death/crafting behavior
  and low-gravity jump height remain **(verify)**. No Studio validation was
  performed because the brief forbids it. Keep the specification's manual
  acceptance checklist for the next authorized Studio session.

## Verification

Independent other-model review identified the native-control ordering issue
described above; the fix and its regression test passed focused re-review with
no remaining blocker found. This is source/offline review, not Studio approval.
Sources: [controller](../../src/client/Controllers/TouchJumpController.luau),
[ordering/lifecycle tests](../../tools/hud/touch-jump-tests.luau), this session's
read-only review.

42/44 requested suites passed.
The two failures below were reproduced before implementation and were left
unchanged as instructed. Full machine-readable output is local at
`tmp/hud/touch-regression-results.json`; the PASS lines below are captured runner
output, not native Roblox proof. Luau compilation at `-O0` and `-O1` passed for
all ten changed/new production Luau files. `stylua src`, `stylua --check src`,
and `git diff --check` passed. Sources: named runners, the source files above,
and this session's command outputs.

### [tools/hud/run-crew-health-tests.mjs](../../tools/hud/run-crew-health-tests.mjs)

```text
PASS: 23 crew server health lifecycle assertions (offline)
```

### [tools/hud/run-crewmates-tests.mjs](../../tools/hud/run-crewmates-tests.mjs)

```text
PASS 140 crewmates view/controller checks (production modules, offline engine doubles)
```

### [tools/hud/run-day-tests.mjs](../../tools/hud/run-day-tests.mjs)

```text
PASS 247 HUD day checks
PASS 12 day duration, raid-after-day wait and generator UI rule checks
```

### [tools/hud/run-hints-tests.mjs](../../tools/hud/run-hints-tests.mjs)

```text
PASS 317 HUD hint checks
```

### [tools/hud/run-hotbar-tests.mjs](../../tools/hud/run-hotbar-tests.mjs)

```text
PASS 499 offline HUD hotbar lifecycle, geometry, preview, shared attribute, display, and input assertions
```

### [tools/hud/run-motion-tests.mjs](../../tools/hud/run-motion-tests.mjs)

```text
PASS 92 HUD motion assertions
PASS HUD motion event-only / strict source contracts
PASS 247 HUD day checks
PASS 12 day duration, raid-after-day wait and generator UI rule checks
PASS 204 HUD notification queue/view checks
PASS 267 notification source copy, key, kind, lifetime and reason-code assertions
PASS 31 notification controller source, rescue bonus, boundary lifecycle and discovery checks
PASS notification Foundation source hooks, map lifecycle, raid updates, training, and adaptive objective
PASS 499 offline HUD hotbar lifecycle, geometry, preview, shared attribute, display, and input assertions
PASS 1001 HUD vitals checks
PASS 317 HUD hint checks
PASS 410 HUD panel checks
PASS 140 crewmates view/controller checks (production modules, offline engine doubles)
PASS HUD motion view integration
```

### [tools/hud/run-notification-source-tests.mjs](../../tools/hud/run-notification-source-tests.mjs)

```text
PASS 267 notification source copy, key, kind, lifetime and reason-code assertions
```

### [tools/hud/run-notification-tests.mjs](../../tools/hud/run-notification-tests.mjs)

```text
PASS 204 HUD notification queue/view checks
PASS 267 notification source copy, key, kind, lifetime and reason-code assertions
PASS 31 notification controller source, rescue bonus, boundary lifecycle and discovery checks
PASS notification Foundation source hooks, map lifecycle, raid updates, training, and adaptive objective
```

### [tools/hud/run-panels-tests.mjs](../../tools/hud/run-panels-tests.mjs)

```text
PASS 410 HUD panel checks
```

### [tools/hud/run-settings-client-tests.mjs](../../tools/hud/run-settings-client-tests.mjs)

```text
PASS 60 settings client assertions (production module, offline engine doubles)
```

### [tools/hud/run-settings-effects-tests.mjs](../../tools/hud/run-settings-effects-tests.mjs)

```text
PASS 82 audio settings assertions
PASS 507 settings graphics assertions
PASS particle integration: 8 actual emission expressions across five controllers
PASS 27 settings camera assertions
PASS camera integration: all six trigger paths retain the shared gate
PASS 667 settings-effects assertions (offline production behavior and integration contracts)
```

### [tools/hud/run-touch-buttons-tests.mjs](../../tools/hud/run-touch-buttons-tests.mjs)

```text
PASS 40 touch action presentation checks
PASS 11 touch notification deduplication checks
PASS 30 touch template rendering checks
PASS 87 touch Jump production lifecycle checks
PASS 22 touch Sprint production state and handler checks
```

### [tools/hud/run-vitals-tests.mjs](../../tools/hud/run-vitals-tests.mjs)

```text
PASS 1001 HUD vitals checks
```

### [tools/onboarding/run-bracelet-interaction-tests.mjs](../../tools/onboarding/run-bracelet-interaction-tests.mjs)

```text
PASS 23 bracelet client acquisition, action presentation and packet checks
PASS 67 total bracelet and QA I16 eligibility checks
PASS 104 total structured touch presentation and notification checks
```

### [tools/onboarding/run-class-shop-zoom-tests.mjs](../../tools/onboarding/run-class-shop-zoom-tests.mjs)

```text
PASS	27	class shop zoom bounds, pinch, input scope and cleanup checks
```

### [tools/onboarding/run-day-order-tests.mjs](../../tools/onboarding/run-day-order-tests.mjs)

```text
PASS 12 day duration, raid-after-day wait and generator UI rule checks
```

### [tools/onboarding/run-drag-acceptance-tests.mjs](../../tools/onboarding/run-drag-acceptance-tests.mjs)

```text
PASS 277 accepted drag pose, input, packet, and pickup feedback assertions
```

### [tools/onboarding/run-equipment-tests.mjs](../../tools/onboarding/run-equipment-tests.mjs)

```text
PASS 9 starter equipment transaction checks
```

### [tools/onboarding/run-first-grab-tests.mjs](../../tools/onboarding/run-first-grab-tests.mjs)

```text
PASS 15 first-grab clearance and ownership assertions
```

### [tools/onboarding/run-first-raid-actions-tests.mjs](../../tools/onboarding/run-first-raid-actions-tests.mjs)

```text
PASS	48	first tutorial raid action checks
```

### [tools/onboarding/run-fuel-intake-tests.mjs](../../tools/onboarding/run-fuel-intake-tests.mjs)

```text
PASS 104 generator intake geometry and configuration cases
```

### [tools/onboarding/run-generator-upgrade-tests.mjs](../../tools/onboarding/run-generator-upgrade-tests.mjs)

```text
KNOWN BASELINE FAILURE (exit 1)
Error: Missing source boundary local function getStartedAt(
```

### [tools/onboarding/run-item-protection-tests.mjs](../../tools/onboarding/run-item-protection-tests.mjs)

```text
PASS 27 production item protection and Coal recovery checks
```

### [tools/onboarding/run-loading-typing-tests.mjs](../../tools/onboarding/run-loading-typing-tests.mjs)

```text
PASS	18	loading typing audio checks
```

### [tools/onboarding/run-pickup-selection-tests.mjs](../../tools/onboarding/run-pickup-selection-tests.mjs)

```text
PASS 110 actual item selection, pile skips, touch, ownership, and collision isolation assertions
```

### [tools/onboarding/run-placement-tests.mjs](../../tools/onboarding/run-placement-tests.mjs)

```text
KNOWN BASELINE FAILURE (exit 1)
C:/Users/sreek/100-days-moon/tmp/onboarding-overhaul-20261009/placement-tests.luau:424: attempt to index nil with '_pickupRaycastFilter'
```

### [tools/onboarding/run-presentation-tests.mjs](../../tools/onboarding/run-presentation-tests.mjs)

```text
[RunOpeningPresentationRulesTests] Passed 32 presentation cases
[OpeningLessonRulesTests] Passed 19 lesson/card cases
PASS refined material notices: snapshot, coalescing, shared throttle, spending, rejoin, cleanup
```

### [tools/onboarding/run-server-rules-tests.mjs](../../tools/onboarding/run-server-rules-tests.mjs)

```text
[RunOpeningRulesTests] Passed 96 cases
```

### [tools/onboarding/run-server-runtime-tests.mjs](../../tools/onboarding/run-server-runtime-tests.mjs)

```text
RunOpeningSystem actual-source runtime fixture PASS	44
Actual-source ground recovery/rejoin checks PASS	5
Initial generator spawn actual-source checks PASS	27
Initial generator spawn terrain/obstacle checks PASS	4
First pickup actual-source gate checks PASS	7
```

### [tools/onboarding/run-survival-tests.mjs](../../tools/onboarding/run-survival-tests.mjs)

```text
Actual-source survival/damage/day fixture PASS	37
Actual-source recovery/class-kit fixture PASS	4
Actual-source character removal checks PASS	3
Actual-source oxygen discovery hint fixture PASS	36
```

### [tools/onboarding/run-terrain-clearance-tests.mjs](../../tools/onboarding/run-terrain-clearance-tests.mjs)

```text
PASS 14 terrain clearance, bounded recovery, wall, and throw assertions
```

### [tools/bug-reports/run-camera-tests.mjs](../../tools/bug-reports/run-camera-tests.mjs)

```text
PASS 31 camera visibility checks (offline; native visual QA required)
```

### [tools/bug-reports/run-crafting-action-tests.mjs](../../tools/bug-reports/run-crafting-action-tests.mjs)

```text
Crafting action server PASS: actual Loadout getters, recharge/consume/store entry points and bounded authorization
Crafting touch actions PASS: real spare pickup/recharge, Drop/Store bindings, exact EndDrag and PC Store/Drop keys
```

### [tools/bug-reports/run-crafting-tests.mjs](../../tools/bug-reports/run-crafting-tests.mjs)

```text
Crafting outputs PASS: gates, cost transaction, item cap, full inventory, equipment, recovery, previews
Crafting lifecycle PASS: grab releases slot without completing interaction
Crafting server lifecycle PASS: reveal, ready, grab, failed equip, drop/store/use/destruction, listener cleanup and rapid outputs
Crafting action server PASS: actual Loadout getters, recharge/consume/store entry points and bounded authorization
Crafting touch actions PASS: real spare pickup/recharge, Drop/Store bindings, exact EndDrag and PC Store/Drop keys
Crafting touch layers PASS: real TouchGui/GameHUD suppression, managed HUD menu/output/close/cinematic/late binding, real mobile visibility, primary/Store/Drop, restricted exception and movement lock
Crafting stock PASS: 377 transaction cases, 12 recipes x crew 1/2/6, failures, final-unit race, replication, frozen crew and paid restoration
Crafting client lifecycle PASS: both feedback orders, failed equip, equip/use/store/drop, stale IDs and exact drag revisions
CraftingStockTests PASS	38
[CraftingOutputRulesTests] Passed 21 output-lifecycle cases
CraftingOutputRulesTests PASS	21
```

### [tools/bug-reports/run-crafting-touch-layer-tests.mjs](../../tools/bug-reports/run-crafting-touch-layer-tests.mjs)

```text
Crafting touch layers PASS: real TouchGui/GameHUD suppression, managed HUD menu/output/close/cinematic/late binding, real mobile visibility, primary/Store/Drop, restricted exception and movement lock
```

### [tools/bug-reports/run-fuel-tests.mjs](../../tools/bug-reports/run-fuel-tests.mjs)

```text
Fuel rejection PASS: 14 drop/throw/hover/priority/cooldown/conservation cases
Fuel predicate PASS: 40 actual predicate/public API/consumption assertions
Fuel release PASS: 11 actual OnItemReleased suppression/continuation assertions
Fuel opening delivery PASS: 20 actual intake/release conservation and lesson assertions
Fuel transaction PASS: 17 actual AddFuel startup-versus-restart assertions
Shield damage PASS: 21 actual DamageShield consumption assertions
```

### [tools/bug-reports/run-grinder-tests.mjs](../../tools/bug-reports/run-grinder-tests.mjs)

```text
PASS 16 grinder geometry and clearance assertions
PASS 3 rotated authored collider envelope assertions
PASS 237 grinder transaction, queue and material conservation assertions
PASS 5 real grinder drag authorization assertions
PASS 8 real drop resolver assertions with deterministic physics doubles
PASS 4 real grinder decorative-query setup assertions
PASS 20 real authored spawn/corpse/astronaut restore assertions
```

### [tools/bug-reports/run-lobby-queue-tests.mjs](../../tools/bug-reports/run-lobby-queue-tests.mjs)

```text
PartyQueueSystem PASS	52
```

### [tools/bug-reports/run-profile-mock-readiness-tests.mjs](../../tools/bug-reports/run-profile-mock-readiness-tests.mjs)

```text
PASS profile mock readiness (25 assertions)
```

### [tools/bug-reports/run-tool-audio-tests.mjs](../../tools/bug-reports/run-tool-audio-tests.mjs)

```text
PASS	17	pickaxe contact audio checks (animation/network doubles)
```

### [tools/qa/run-enemy-hud-selection-tests.mjs](../../tools/qa/run-enemy-hud-selection-tests.mjs)

```text
EnemyHUDSelectionTests PASS	29
```

### [tools/hud/notification-controller-tests.mjs](../../tools/hud/notification-controller-tests.mjs)

```text
PASS 31 notification controller source, rescue bonus, boundary lifecycle and discovery checks
```

### [tools/hud/notification-foundation-tests.mjs](../../tools/hud/notification-foundation-tests.mjs)

```text
PASS notification Foundation source hooks, map lifecycle, raid updates, training, and adaptive objective
```

### [tools/expedition-integration/run-rules-tests.mjs](../../tools/expedition-integration/run-rules-tests.mjs)

```text
RifleBatteryCraftingTests PASS	9
ExpeditionIntegrationTests PASS	70
ExpeditionLootTests PASS	2
POIExpansionTests PASS	1860
[UpgradeCatalogTests] Passed 41 progression cases and 8 recipe cases
UpgradeCatalogTests PASS	41
OutcropRulesTests PASS	2248
OutcropRewardTests PASS	10
OutcropFoodTests PASS	24
OutcropPlacementTests PASS	303
OutcropManifestTests PASS	4159
POILODRulesTests PASS	11
```


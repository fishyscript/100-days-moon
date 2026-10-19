# End-of-run results QA — 2026-10-18

Source implementation and offline verification; **no Studio, commit or push**. Links under `tmp/` are local working files (gitignored), kept for the session that produced them. Requirements: [brief](../../tmp/codex-briefs/end-of-run-results.md), [approved spec](../specs/end-of-run-results.md), [design system](../ui/hud-design-system.md).

## Files changed

- [src/client/UI/HUD/HUDResults.luau](../../src/client/UI/HUD/HUDResults.luau) — New artist-template results view, lifecycle, formatting, sizing, motion and countdown.
- [src/shared/UI/Foundation/RunRecapStore.luau](../../src/shared/UI/Foundation/RunRecapStore.luau) — Accepted snapshot store and the once-per-recap ready sender.
- [src/shared/UI/Foundation/FoundationUIClient.luau](../../src/shared/UI/Foundation/FoundationUIClient.luau) — Publish validated game snapshots; clear game recap on restart/cleanup; preserve revision checks.
- [src/client/Controllers/HUDController.luau](../../src/client/Controllers/HUDController.luau) — Start results and own ScreenGui/Main visibility separately.
- [src/shared/Config/HUDConfig.luau](../../src/shared/Config/HUDConfig.luau) — RESULTS copy, appearance, sizing and four results motion keys.
- [src/shared/UI/Foundation/FoundationApp.luau](../../src/shared/UI/Foundation/FoundationApp.luau) — Remove game React recap and its polling; preserve recap blockers and lobby controls.
- [src/shared/UI/Foundation/MoonViews.luau](../../src/shared/UI/Foundation/MoonViews.luau) — Rename surviving shared renderer to PendingRecap; retain its lobby behavior.
- [src/shared/Config/FoundationConfig.luau](../../src/shared/Config/FoundationConfig.luau) — Remove unused HUD.RUN_RECAP sizing.
- [src/client/Controllers/SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau) — Remove result reveal and hard binding; hide the optional retired instance.
- [src/client/UI/VisualSystem.luau](../../src/client/UI/VisualSystem.luau) — Remove unused result reveal/layout/timing/colors.
- [src/client/UI/MoonRuntime.luau](../../src/client/UI/MoonRuntime.luau) — Remove unused Result styling.
- [tools/hud/run-results-tests.mjs](../../tools/hud/run-results-tests.mjs) — Run complete production modules and ownership/retirement contracts with existing Luau CLI.
- [tools/hud/results-tests.luau](../../tools/hud/results-tests.luau) — Deterministic view/store/controller behavior and Foundation revision-handler tests.
- [tools/hud/crewmates-tests.luau](../../tools/hud/crewmates-tests.luau) — Stub the additional results view while retaining all crew assertions.
- [tools/hud/day-tests.luau](../../tools/hud/day-tests.luau) — Stub the additional results view while retaining all day assertions.
- [tools/hud/hints-tests.luau](../../tools/hud/hints-tests.luau) — Stub the additional results view while retaining all hint assertions.
- [tools/hud/motion-tests.luau](../../tools/hud/motion-tests.luau) — Stub the additional results view in existing controller motion tests.
- [tools/hud/notification-tests.luau](../../tools/hud/notification-tests.luau) — Stub the additional results view while retaining all notification assertions.
- [tools/hud/panels-tests.luau](../../tools/hud/panels-tests.luau) — Stub the additional results view while retaining all panel assertions.
- [docs/systems/HUDController.md](../../docs/systems/HUDController.md) — Document results ownership, lifecycle and the manual QA boundary.
- [docs/session-log.md](../../docs/session-log.md) — Record source/offline completion and remaining native acceptance.
- [docs/qa/end-of-run-results-2026-10-18.md](../../docs/qa/end-of-run-results-2026-10-18.md) — This scoped implementation and verification report.

## Config

Source: [HUDConfig](../../src/shared/Config/HUDConfig.luau). No server config or packet layout changed.

- `RESULTS.BANNER_SECONDS=2`, `COUNTDOWN_SECONDS=1`; countdown uses `Workspace:GetServerTimeNow()`, ceil and zero clamp.
- `HEIGHT_SCALE=0.55`, `MIN_HEIGHT=340`, `MAX_HEIGHT_SCALE=0.9`, `TEXT_MIN_SIZE=11`: formula gives 594 / 422.4 / 340 px at 1920×1080 / 1024×768 / 844×390.
- `DIM_TRANSPARENCY=0.45`, `DISABLED_ALPHA=0.5`, `MARK_GAP_PIXELS=4`, `DIM_ZINDEX=20`, `CONTENT_ZINDEX=21`; `GOOD_COLOR=(93,255,5)`, `PROBLEM_COLOR=(255,75,75)`.
- Names/diagnostics: `DIM_NAME`, `BANNER_NAME`, `PANEL_NAME`, `ROW_NAME_FORMAT`, `MISSING_WARNING`.
- Copy/formats: `RETRY_MESSAGE`, `BANNER_WON/LOST`, `TITLE_WON/LOST`, `SUBTITLE_WON/LOST`, `SAVING`, `RETRYING`, `READY`, `WAITING`, `CREW`, `STATUS`, `PENDING_VALUE`, `EARNED_FORMAT`, `MINUTES_FORMAT`, `HOURS_FORMAT`, `ROWS`.
- `MOTION.RESULTS_DIM`: 0.25 s Quad Out. `RESULTS_BANNER_OUT`: 0.15 s Quad In within the two-second hold. `RESULTS_PANEL`: 0.3 s Back Out from 0.85 scale. `RESULTS_ROW`: 0.15 s Quad Out with 0.05 s stagger.

## Decisions and boundaries

- The explicit brief allows a once-per-second countdown without digit rolling; that option is used. The brief’s exact height formula takes precedence over the spec’s illustrative 450 px tablet row. Sources: [brief](../../tmp/codex-briefs/end-of-run-results.md), [view](../../src/client/UI/HUD/HUDResults.luau).
- Reduced motion finishes animation immediately, including delayed rows; the banner still has its two-second reading hold. Source: [view](../../src/client/UI/HUD/HUDResults.luau), [tests](../../tools/hud/results-tests.luau).
- The old recap renderer and `useRecapReveal` also serve the lobby. The renderer is renamed `PendingRecap`, while the helper and lobby behavior stay. Removing them would violate the no-lobby-change boundary. Sources: [MoonViews](../../src/shared/UI/Foundation/MoonViews.luau), [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau).
- No server, network packet, asset, dependency or spec edits. `SurvivalHUDController` hides any remaining legacy ResultOverlay without requiring it. Studio deletion remains for Claude. Sources: scoped working-tree diff, [SurvivalHUDController](../../src/client/Controllers/SurvivalHUDController.luau).
- Actual phone/tablet/desktop rendering, clipping at the 11 px floor, dot geometry, full-size touch targets, cursor access and tap/click behavior remain **(verify)**. Save the authored templates and exercise Won/Lost, Saving/Retrying/Ready/Waiting, solo/party, resize and reduced motion in the intended dev place when Studio work is authorized. Return/teleport and live console behavior also remain **(verify)**. Offline doubles do not establish native behavior. Source: [spec acceptance](../specs/end-of-run-results.md#acceptance-checks).

## Verification

- Required command set: **46/48 suites passed**. Only the two failures named in the brief remain: `run-generator-upgrade-tests.mjs` cannot find the old `local function getStartedAt(` source boundary; `run-placement-tests.mjs` fails on missing `_pickupRaycastFilter`. Neither harness was changed. Sources: [runner manifest/results](../../tmp/hud/results-regression/summary.json), [generator log](../../tmp/hud/results-regression/run-generator-upgrade-tests.mjs.log), [placement log](../../tmp/hud/results-regression/run-placement-tests.mjs.log).
- Results suite: 131 assertions plus ownership/retirement source checks; complete production view/store/controller with engine doubles and extracted production revision handler. Includes early/late snapshot timing, state labels, countdown, single ready, crew/retry, formatting, viewport sizing, dot geometry, Main restore, reduced motion, repeat runs, root replacement, missing-template repair and cleanup. Source: [runner](../../tools/hud/run-results-tests.mjs), [fixture](../../tools/hud/results-tests.luau).
- All 11 changed production Luau files compile with the installed Luau compiler at O0 and O1. Targeted `luau-lsp analyze` with fresh Rojo 7.7 sourcemap reports no diagnostics in HUDResults, RunRecapStore, HUDController or FoundationUIClient; pre-existing DecorCatalog dependency diagnostics prevent a repository-wide type-clean claim. Sources: [sourcemap](../../tmp/hud/results-sourcemap.json), [type output](../../tmp/results-typecheck-fresh.txt).
- `stylua src`, `stylua --check src`, and `git diff --check` pass. The installed pinned StyLua 2.5.2 directory was placed first in process PATH because the Rokit shim failed to locate its executable. No dependency pins changed. Source: closeout commands and [pinned tools](../../rokit.toml).
- Separate-model read-only review (GPT-6.1 Sol, 2026-10-18): no actionable findings, no deferred minors; source ready for the planned Studio acceptance. Reviewer independently passed the 124-assertion version; seven subsequent assertions added coverage for disabled activation, dot placement, late snapshots and zero/million formatting without production changes. The initial Astra reviewer was unavailable at capacity. Source: Codex review handoff for this task; review disposition is also in [session log](../session-log.md).
- Review boundary ruling: native art/text/touch, ordering against other ScreenGuis, and live save/teleport require the prohibited Studio/live work and remain (verify); shipping without that acceptance risks obscured/clipped controls or native input problems. Full suite verification is the implementer’s 46/48 run, not a second reviewer run. Sources: [brief](../../tmp/codex-briefs/end-of-run-results.md), [spec](../specs/end-of-run-results.md), [test manifest](../../tmp/hud/results-regression/summary.json).

<details>
<summary>Every required suite (exit status)</summary>

```text
PASS node tools/hud/notification-controller-tests.mjs
PASS node tools/hud/notification-foundation-tests.mjs
PASS node tools/hud/run-crew-health-tests.mjs
PASS node tools/hud/run-crewmates-tests.mjs
PASS node tools/hud/run-day-tests.mjs
PASS node tools/hud/run-hints-tests.mjs
PASS node tools/hud/run-hotbar-tests.mjs
PASS node tools/hud/run-motion-tests.mjs
PASS node tools/hud/run-notification-source-tests.mjs
PASS node tools/hud/run-notification-tests.mjs
PASS node tools/hud/run-panels-tests.mjs
PASS node tools/hud/run-results-tests.mjs
PASS node tools/hud/run-settings-client-tests.mjs
PASS node tools/hud/run-settings-effects-tests.mjs
PASS node tools/hud/run-touch-buttons-tests.mjs
PASS node tools/hud/run-vitals-tests.mjs
PASS node tools/hud/settings-audio-tests.mjs
PASS node tools/hud/settings-camera-tests.mjs
PASS node tools/hud/settings-graphics-tests.mjs
PASS node tools/onboarding/run-bracelet-interaction-tests.mjs
PASS node tools/onboarding/run-class-shop-zoom-tests.mjs
PASS node tools/onboarding/run-day-order-tests.mjs
PASS node tools/onboarding/run-drag-acceptance-tests.mjs
PASS node tools/onboarding/run-equipment-tests.mjs
PASS node tools/onboarding/run-first-grab-tests.mjs
PASS node tools/onboarding/run-first-raid-actions-tests.mjs
PASS node tools/onboarding/run-fuel-intake-tests.mjs
KNOWN FAIL node tools/onboarding/run-generator-upgrade-tests.mjs
PASS node tools/onboarding/run-item-protection-tests.mjs
PASS node tools/onboarding/run-loading-typing-tests.mjs
PASS node tools/onboarding/run-pickup-selection-tests.mjs
KNOWN FAIL node tools/onboarding/run-placement-tests.mjs
PASS node tools/onboarding/run-presentation-tests.mjs
PASS node tools/onboarding/run-server-rules-tests.mjs
PASS node tools/onboarding/run-server-runtime-tests.mjs
PASS node tools/onboarding/run-survival-tests.mjs
PASS node tools/onboarding/run-terrain-clearance-tests.mjs
PASS node tools/bug-reports/run-camera-tests.mjs
PASS node tools/bug-reports/run-crafting-action-tests.mjs
PASS node tools/bug-reports/run-crafting-tests.mjs
PASS node tools/bug-reports/run-crafting-touch-layer-tests.mjs
PASS node tools/bug-reports/run-fuel-tests.mjs
PASS node tools/bug-reports/run-grinder-tests.mjs
PASS node tools/bug-reports/run-lobby-queue-tests.mjs
PASS node tools/bug-reports/run-profile-mock-readiness-tests.mjs
PASS node tools/bug-reports/run-tool-audio-tests.mjs
PASS node tools/qa/run-enemy-hud-selection-tests.mjs
PASS node tools/expedition-integration/run-rules-tests.mjs
```

</details>

<details>
<summary>PASS lines (deduplicated from runner output)</summary>

```text
PASS 31 notification controller source, rescue bonus, boundary lifecycle and discovery checks
PASS notification Foundation source hooks, map lifecycle, raid updates, training, and adaptive objective
PASS: 23 crew server health lifecycle assertions (offline)
PASS 140 crewmates view/controller checks (production modules, offline engine doubles)
PASS 247 HUD day checks
PASS 12 day duration, raid-after-day wait and generator UI rule checks
PASS 317 HUD hint checks
PASS 499 offline HUD hotbar lifecycle, geometry, preview, shared attribute, display, and input assertions
PASS 92 HUD motion assertions
PASS HUD motion event-only / strict source contracts
PASS 204 HUD notification queue/view checks
PASS 267 notification source copy, key, kind, lifetime and reason-code assertions
PASS 1001 HUD vitals checks
PASS 410 HUD panel checks
PASS HUD motion view integration
PASS results Foundation revision validation, wrap-around, hidden reset, lobby isolation and ready ownership
PASS HUD results production state, formatting, countdown, ready, visibility, sizing, motion and lifecycle (131 assertions)
PASS results single packet owner, retired game presentation, retained recap blockers and lobby contracts
PASS 60 settings client assertions (production module, offline engine doubles)
PASS 82 audio settings assertions
PASS 507 settings graphics assertions
PASS particle integration: 8 actual emission expressions across five controllers
PASS 27 settings camera assertions
PASS camera integration: all six trigger paths retain the shared gate
PASS 667 settings-effects assertions (offline production behavior and integration contracts)
PASS 40 touch action presentation checks
PASS 11 touch notification deduplication checks
PASS 30 touch template rendering checks
PASS 86 touch Jump production lifecycle checks
PASS 22 touch Sprint production state and handler checks
PASS 23 bracelet client acquisition, action presentation and packet checks
PASS 67 total bracelet and QA I16 eligibility checks
PASS 104 total structured touch presentation and notification checks
PASS 27 class shop zoom bounds, pinch, input scope and cleanup checks
PASS 277 accepted drag pose, input, packet, and pickup feedback assertions
PASS 9 starter equipment transaction checks
PASS 15 first-grab clearance and ownership assertions
PASS 48 first tutorial raid action checks
PASS 104 generator intake geometry and configuration cases
PASS 27 production item protection and Coal recovery checks
PASS 18 loading typing audio checks
PASS 110 actual item selection, pile skips, touch, ownership, and collision isolation assertions
PASS refined material notices: snapshot, coalescing, shared throttle, spending, rejoin, cleanup
RunOpeningSystem actual-source runtime fixture PASS 44
Actual-source ground recovery/rejoin checks PASS 5
Initial generator spawn actual-source checks PASS 27
Initial generator spawn terrain/obstacle checks PASS 4
First pickup actual-source gate checks PASS 7
Actual-source survival/damage/day fixture PASS 37
Actual-source recovery/class-kit fixture PASS 4
Actual-source character removal checks PASS 3
Actual-source oxygen discovery hint fixture PASS 36
PASS 14 terrain clearance, bounded recovery, wall, and throw assertions
PASS 31 camera visibility checks (offline; native visual QA required)
Crafting action server PASS: actual Loadout getters, recharge/consume/store entry points and bounded authorization
Crafting touch actions PASS: real spare pickup/recharge, Drop/Store bindings, exact EndDrag and PC Store/Drop keys
Crafting outputs PASS: gates, cost transaction, item cap, full inventory, equipment, recovery, previews
Crafting lifecycle PASS: grab releases slot without completing interaction
Crafting server lifecycle PASS: reveal, ready, grab, failed equip, drop/store/use/destruction, listener cleanup and rapid outputs
Crafting touch layers PASS: real TouchGui/GameHUD suppression, managed HUD menu/output/close/cinematic/late binding, real mobile visibility, primary/Store/Drop, restricted exception and movement lock
Crafting stock PASS: 377 transaction cases, 12 recipes x crew 1/2/6, failures, final-unit race, replication, frozen crew and paid restoration
Crafting client lifecycle PASS: both feedback orders, failed equip, equip/use/store/drop, stale IDs and exact drag revisions
CraftingStockTests PASS 38
CraftingOutputRulesTests PASS 21
Fuel rejection PASS: 14 drop/throw/hover/priority/cooldown/conservation cases
Fuel predicate PASS: 40 actual predicate/public API/consumption assertions
Fuel release PASS: 11 actual OnItemReleased suppression/continuation assertions
Fuel opening delivery PASS: 20 actual intake/release conservation and lesson assertions
Fuel transaction PASS: 17 actual AddFuel startup-versus-restart assertions
Shield damage PASS: 21 actual DamageShield consumption assertions
PASS 16 grinder geometry and clearance assertions
PASS 3 rotated authored collider envelope assertions
PASS 237 grinder transaction, queue and material conservation assertions
PASS 5 real grinder drag authorization assertions
PASS 8 real drop resolver assertions with deterministic physics doubles
PASS 4 real grinder decorative-query setup assertions
PASS 20 real authored spawn/corpse/astronaut restore assertions
PartyQueueSystem PASS 52
PASS profile mock readiness (25 assertions)
PASS 17 pickaxe contact audio checks (animation/network doubles)
EnemyHUDSelectionTests PASS 29
RifleBatteryCraftingTests PASS 9
ExpeditionIntegrationTests PASS 70
ExpeditionLootTests PASS 2
POIExpansionTests PASS 1860
UpgradeCatalogTests PASS 41
OutcropRulesTests PASS 2248
OutcropRewardTests PASS 10
OutcropFoodTests PASS 24
OutcropPlacementTests PASS 303
OutcropManifestTests PASS 4159
POILODRulesTests PASS 11
```

</details>

## Studio playtest (Claude)

Studio Play in the Game place (114300851838412), 2026-10-18. Devices: desktop,
then the Device Simulator's iPad 6th Generation (1023×767) and iPhone 17 Pro
landscape (750×382).

**How the states were driven.** The run was ended by setting `workspace.RunState`
from the server context. Recap snapshots were hand-encoded and fired on the live
`ReplicatedStorage.ByteNetReliable`, using the field order and packet ids from
the live `BytenetStorage` namespace. A freshly required `FoundationNetwork` in
the MCP context starts a second ByteNet and creates a duplicate
`ByteNetReliable` that the client never listens on. That is why the first test
packet never arrived.

**Checked:**

| Device | States | Measured |
|---|---|---|
| Desktop | Lost and Won banner then panel; Saving; Ready in a party of 2; Waiting | Two mouse clicks on Return to Lobby sent exactly one `RunRecapReady` (counted on the live remote). Cursor free with the system pointer in a won run. Rows 20 px, all equal. |
| iPad 6th gen | Lost, Saving | Panel 421.9 px (0.55 × 767). Rows 20 px, all equal. Subtitle 14.7 px. |
| iPhone 17 Pro | Lost, Retrying (red dot, disabled button); Won, Ready in a party of 3 | Panel 340 px. Smallest text 12 px. "Crew Ready 1/3", countdown ticking. |

The console showed nothing from the results view, the camera controller or the
visor, and no missing-template warning. The warnings left (opening audio ids,
map generation timing, the UIBlox FoundationProvider notice, an asset-type
mismatch on `203785492`) appear without these changes too.

**Fixed in this pass:**
- **Cursor.** Before the fix, a won run left the mouse locked at the center
  (`LockCenter`, icon hidden) under the panel, so desktop players couldn't
  click Return to Lobby. `ReturnB.Modal` didn't override the controller. Added
  `CameraModeController.SetResultsOpen`, a claim separate from HUDPanels.
  Sources: [camera](../../src/client/Controllers/CameraModeController.luau),
  [view](../../src/client/UI/HUD/HUDResults.luau).
- **Reticle.** In a won run the visor reticle sat at screen center over the
  stats, on phone and on desktop until the mouse moved. It now hides once
  `RunState` is Won or Lost, and desktop gets the system pointer. Source:
  [HelmetVisorHUDController](../../src/client/Controllers/HelmetVisorHUDController.luau).
- **Row text.** Each row was TextScaled on its own, so "Astronauts Rescued"
  rendered smaller than the other rows. All rows are now capped at
  `RESULTS.ROW_TEXT_SCALE` × panel height. A first value of 0.058 still let it
  shrink on the phone, where the label fits up to about 0.052, so the value is
  now 0.049. Source: [config](../../src/shared/Config/HUDConfig.luau).
- **Viewport.** Layout read the camera viewport but wrote the size as a
  fraction of the ScreenGui. A session with a 1×1 viewport and an 800×600
  ScreenGui shrank the panel to under 1 px. Layout now measures the ScreenGui
  only.
- **Retired overlay.** Removed `StarterGui.GameHUD.ResultOverlay` (a Frame with
  `ResultLabel` and a gradient, no references) in Studio under an undo
  recording. It's gone for good once the place is saved.

**Tests.** The results harness now has 165 assertions, covering cursor claim
timing and one row size per viewport. The hints fixture covers "results keep
the cursor free when HUDPanels closes". Full suite: 46/48, with the same two
known failures. A separate read-only Codex review (extra high effort) of these
fixes found nothing actionable. Its runs: results 165, hints 319, panels 410,
motion 92 plus integration suites.

**The art "that didn't load" was a Studio session problem.** In the first
session the arrows (`83328097324165`), stat row (`124443291870397`) and close
bar (`132072706382037`) never reached `IsLoaded`. After Studio restarted,
every visible HUD image loaded. The exceptions were Guide sections 4–7, which
are scrolled out of view and use the same image as the loaded sections 1–3.
The results panel matched the Figma draft with the original assets.

All three are approved Images uploaded the same day, so the first session
probably cached failed fetches. No asset ids changed. Copies at 700 px were
prepared but not uploaded.

**Studio rendering.** When the Studio window was minimized, the client ran
Heartbeat but not RenderStepped. Tweens stalled (the panel pop sat at 0.85),
and screenshots timed out. That was environment-only. With the window visible,
the panel pops to full size.

**Still (verify):**
- A real touch tap on a phone. The simulator doesn't turn MCP mouse events
  into taps; hit testing shows no Active object above `ReturnB`.
- Solo and party return, and the live teleport, with the real settlement flow.

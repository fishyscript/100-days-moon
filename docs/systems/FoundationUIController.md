# Game Foundation UI

## Purpose

Mount the shared React Foundation UI for the survival game, hydrating profile/tutorial/recap data and wiring server commands. The [game adapter](../../src/client/Controllers/FoundationUIController.luau) selects `"Game"`; [LobbyFoundationUIController](LobbyFoundationUIController.md) selects `"Lobby"`. Related UI history: [UI_BATCH1_IMPLEMENTATION](../UI_BATCH1_IMPLEMENTATION_2026-09-15.md) and [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [FoundationUIController](../../src/client/Controllers/FoundationUIController.luau): priority 35; calls `FoundationUIClient.Mount` and retains its cleanup callback.
- [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau): creates root/overlay ScreenGuis, mounts React, listens to snapshots, tracks uint16 revisions, gates tutorial sync behind loading exit, and cleans packet listeners/roots on owner or GUI destruction.
- [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) composes place-specific presentation using shared components/theme; [CombatDamageOverlay](../../src/shared/UI/Foundation/CombatDamageOverlay.luau), [CombatDamageStore](../../src/shared/UI/Foundation/CombatDamageStore.luau), [RaidCutsceneOverlay](../../src/shared/UI/Foundation/RaidCutsceneOverlay.luau), and [RaidCutsceneStore](../../src/shared/UI/Foundation/RaidCutsceneStore.luau) support combat/cutscene presentation.
- Server counterparts: [PlayerDataSystem](PlayerDataSystem.md), [TutorialProgressSystem](TutorialProgressSystem.md), [RunSettlementSystem](RunSettlementSystem.md), and [LobbyRejoinSystem](LobbyRejoinSystem.md).

## Remotes and data

[FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) consumes `ProfileSnapshot`, `TutorialSnapshot`, `RunRecapSnapshot`, `PendingRunRecapSnapshot`, and `RejoinSnapshot` from [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau). Callback commands send settings, tutorial actions, recap-ready, pending-recap acknowledgement, or rejoin intent; only server systems can mutate saved progress/rewards. Profile/settings Sync runs at mount. Game tutorial Sync waits for loading exit and retries after authorization/participant attributes become eligible.

The [client](../../src/shared/UI/Foundation/FoundationUIClient.luau) mirrors tutorial status/replay/entry attributes, suppresses initial-hydration completion effects, and plays authored completion sounds/haptics for later progress. The React/packet snapshot state is local memory; saved reduced motion and progress live in [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau).

## Config

The [adapter](../../src/client/Controllers/FoundationUIController.luau) reads no config directly. [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) reads `FOUNDATION.HUD` names/audio/haptics/loading polling, `FOUNDATION.TUTORIAL` version/attributes/sync cooldown, `AUDIO.TUTORIAL`, HUD loading/crosshair display orders, and raid-cutscene display order from [GameConfig](../../src/shared/Config/GameConfig.luau) / [FoundationConfig](../../src/shared/Config/FoundationConfig.luau). [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) additionally consumes responsive/guidance/theme/UI settings for its individual views.

## Known issues

- (verify) Mobile layout, loading-to-tutorial timing, reduced motion, recap interaction, and overlay layering require current client testing. This note establishes mount/network ownership only.
- [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) rejects a second root mount; cleanup depends on owner/GUI lifetime, so any remount changes must preserve listener teardown.
- Field Manual cue: once per client session, after the loading screen exits (`loadingComplete` from [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau)), the "?" button pulses three times (`FIELD_MANUAL.ATTENTION_PULSE_*` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau)). It stops when the button is tapped or the manual opens, and is skipped with reduced motion. This points players at the manual, which already lists the mission goals (QA I38, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

## Tutorial presentation verification (2026-10-20)

Implementation of the user brief dated 2026-10-20: remove first-contact raid markers, add matching chevrons over loose onboarding coal, and use neutral white interaction highlights. No cue IDs, objectives, telemetry behavior, notifications, progression, remotes, saved data, or server authority were changed. Sources: [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau), [RaidGuidanceRules](../../src/shared/Modules/RaidGuidanceRules.luau), and the configuration changes listed below. No commit or Studio changes were made.

### Files changed

| File | Change |
| --- | --- |
| [RaidGuidanceController](../../src/client/Controllers/RaidGuidanceController.luau) | Remove first-contact compact/title/raycast paths; retain later-raid projection. |
| [RaidGuidanceRules](../../src/shared/Modules/RaidGuidanceRules.luau) | Reject first contact in every state; simplify `ShouldShow` to four arguments and one boolean. |
| [RaidGuidanceRulesTests](../../src/server/Tests/RaidGuidanceRulesTests.luau) | Cover every first-contact state and retain later-raid distance/state cases. |
| [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau) | Share chevron art/nudge, add capped coal arrows and fallback, and read the white token for highlights/pulse. |
| [FoundationConfig](../../src/shared/Config/FoundationConfig.luau) | Add cue-gated target-arrow settings. |
| [GameConfig](../../src/shared/Config/GameConfig.luau) | Add interaction color token, update six color fields, remove two dead raid keys. |
| [MiningConfig](../../src/shared/Config/MiningConfig.luau) | Make the mining target highlight white. |
| [HighlightStyleTests](../../src/server/Tests/HighlightStyleTests.luau) | Compare RGB channels for neutral colors and preserved state/ore colors. |
| [Rules runner](../../tools/expedition-integration/run-rules-tests.mjs) | Give offline vectors value equality/type identity and colors real R/G/B fields. |
| [Guidance runner](../../tools/onboarding/run-guidance-target-tests.mjs) | Include production arrow-component checks with the existing target tests. |
| [Arrow runner](../../tools/onboarding/run-target-arrow-tests.mjs) | Load the complete production component and real configs/rules under engine doubles. |
| [Arrow fixture](../../tools/onboarding/target-arrow-fixture.mjs) | Exercise gating, caps, bounds, scaling, invalidation, highlights, fallback, cleanup, and reduced motion. |
| [Foundation UI note](FoundationUIController.md) | Record implementation, audit, commands/results, and native gaps. |
| [RaidDirector note](RaidDirector.md) | Replace obsolete first-contact guidance behavior and record verification. |
| [Session log](../session-log.md) | Append a continuation-ready status and remaining checks. |

### Arrow settings and lifecycle

Under `FOUNDATION.TUTORIAL.HINTS.TARGET_ARROWS` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau):

| Key | Value | Reason |
| --- | --- | --- |
| `CUE_IDS` | `{ BraceletCollectCoal = true }` | Restrict the new presentation to loose-coal onboarding. |
| `MAX_TARGETS` | `6` | Limit clutter and projection cost; choose nearest pieces on each target refresh. |
| `LIFT_STUDS` | `0.35` | Separate the cue from the visual bounds of small fragments. |
| `GAP_PIXELS` | `8` | Keep the tip above the piece even at maximum nudge. |
| `SIZE_PIXELS` | `44` | Match the existing edge-chevron art and its desktop scaling. |

The shared `Chevron` draws the existing white arms, soft shadow and green dot, and owns the existing 4 px / 0.6 s looping nudge. Reduced motion creates no nudge tween. `TargetArrows` caches bounding-box offsets at refresh, then projects moving part/model bounds with `WorldToScreenPoint` minus the host's `AbsolutePosition`. It uses one render connection for all arrows and delegates the existing `EdgeChevron` fallback projection through that same connection. It allocates no tables or Instances in the render callback. Source: [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau).

The arrow callback checks the same loose-world-item predicate every frame, hiding items on grab, grinder claim, destruction, or removal from Workspace before the next 0.25 s refresh removes them from the target list. Only front-facing points inside the viewport show arrows; when none are visible the existing edge chevron points at the nearest remaining selected target. Cue changes, blocking, guide-off, and unmount dispose of the layer and its projection connection. Existing piece Highlights remain. Sources: [component](../../src/shared/UI/Foundation/AdaptiveGuidance.luau), [58-check production fixture](../../tools/onboarding/target-arrow-fixture.mjs).

### Highlight audit

All changed colors are `#FFFFFF`; transparencies, depth modes and gameplay behavior are unchanged. Literal config colors are retained for text-slicing harnesses and checked against `GameConfig.INTERACTION_HIGHLIGHT.COLOR` by [HighlightStyleTests](../../src/server/Tests/HighlightStyleTests.luau). The component fixture also checks actual Highlight colors/opacities and mine-button pulse color.

| Candidate | Outcome and reason |
| --- | --- |
| Adaptive non-fuel target Highlight | Changed fill/outline to the shared token. [Component](../../src/shared/UI/Foundation/AdaptiveGuidance.luau). |
| Adaptive mine-button `InteractPulse` UIStroke | Changed to the shared token. [Component](../../src/shared/UI/Foundation/AdaptiveGuidance.luau). |
| `WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_FILL_COLOR` / `_OUTLINE_COLOR` | Changed to white; item-hover guidance. [Config](../../src/shared/Config/GameConfig.luau). |
| `MiningConfig.PRESENTATION.TARGET_COLOR` | Changed to white; mining target selection. [Config](../../src/shared/Config/MiningConfig.luau). |
| `CRAFTING.GRINDER.ACTIVE_COLOR` | Changed to white; grindable-item intake guidance. [Config](../../src/shared/Config/GameConfig.luau). |
| `CRAFTING.OUTPUT.HIGHLIGHT_FILL_COLOR` / `HIGHLIGHT_OUTLINE_COLOR` | Changed to white; crafted-output reveal. Server consumer unchanged. [Config](../../src/shared/Config/GameConfig.luau). |
| `CRAFTING.MENU.PREVIEW.LOCKED_FILL_COLOR` | Changed to white; preview tint/highlight. Claude-owned consumer unchanged. [Config](../../src/shared/Config/GameConfig.luau). |
| `WORLD_ITEMS.DESKTOP_HIGHLIGHT_*` drag colors | Kept: already white. [Config](../../src/shared/Config/GameConfig.luau). |
| `TutorialGuidance` target Highlight and cursor-ring UIStroke | **White** (Claude, same day): both read `GameConfig.INTERACTION_HIGHLIGHT.COLOR`. The module is legacy and not mounted by `FoundationApp`; its caption badges keep the old style. [Source](../../src/shared/UI/Foundation/TutorialGuidance.luau). |
| Tutorial fuel / emergency fuel highlights | Kept orange/yellow: fuel meaning, explicitly excluded. [Foundation config](../../src/shared/Config/FoundationConfig.luau), [opening config](../../src/shared/Config/GameConfig.luau). |
| Generator intake / enemy hit / red-green statuses | Kept: distinct state meaning; color tests cover intake, enemy hit/health and Foundation status colors. [Config](../../src/shared/Config/GameConfig.luau). |
| Mining impact pulses, including blue Lunacite | Kept all nine ore colors; material identity, not selection. [Consumer](../../src/client/Controllers/MiningPresentationController.luau), [config](../../src/shared/Config/MiningConfig.luau). |
| Later-raid marker | Kept amber and existing Moon shell/glyph; explicitly retained. [Controller](../../src/client/Controllers/RaidGuidanceController.luau). |
| Shared Foundation active-row strokes, MoonUIConfig/Theme, lobby class UI | Kept: existing screen styling, outside interaction-highlight scope. [Components](../../src/shared/UI/Foundation/Components.luau), [Theme](../../src/shared/UI/Foundation/Theme.luau), [MoonUIConfig](../../src/shared/Config/MoonUIConfig.luau). |
| Shield visuals and enemy presentation | Left unchanged; gameplay/state presentation, explicitly excluded. [ShieldGenerator note](ShieldGenerator.md), [EnemySystem note](EnemySystem.md). |

Audit searches covered client/shared `Highlight`, `SelectionBox`, fill/outline assignments, accent uses and UIStroke creation after Graphify queries. No client/shared `SelectionBox` candidate was found. The two removed raid config keys have no remaining source/tool reads. Source checks: `git grep -n -e 'SelectionBox' -e 'FillColor =' -e 'OutlineColor =' -- src/client src/shared` and `git grep -n -e 'FIRST_CONTACT_VISIBLE_SCALE' -e 'FIRST_CONTACT_LABEL_TEXT' -- src tools` (the latter returned no matches).

### Offline commands and results

The wider sweep passed 43 of 48 commands. All specifically requested acceptance runners pass. Five supplementary failures reproduce against HEAD when the changed production files are supplied from `git show HEAD:<file>` in memory; no working-tree files were reverted. Four lack `Color3.new` in their pre-existing doubles; the generator-upgrade runner's end boundary, `local function readEnabled(`, no longer exists in CampConstructionController (`getStartedAt` itself is unchanged). These harnesses were left unchanged here; all five were repaired later the same day with harness-only fixes (see the [session log](../session-log.md)). Evidence: local `tmp/guidance-presentation/regressions.json`, `baseline-regressions.json`; executable test sources are linked above.

| Command | Result |
| --- | --- |
| `node tools/bug-reports/run-camera-tests.mjs` | PASS |
| `node tools/bug-reports/run-crafting-tests.mjs` | PASS |
| `node tools/bug-reports/run-fuel-tests.mjs` | PASS |
| `node tools/bug-reports/run-lobby-queue-tests.mjs` | PASS |
| `node tools/class-shop/run-controller-tests.mjs` | FAIL, same on HEAD: double lacks `Color3.new` |
| `node tools/class-shop/run-profile-tests.mjs` | FAIL, same on HEAD: double lacks `Color3.new` |
| `node tools/class-shop/run-rules-tests.mjs` | PASS |
| `node tools/expedition-integration/run-bracelet-onboarding-tests.mjs` | PASS |
| `node tools/expedition-integration/run-opening-coal-yield-tests.mjs` | PASS |
| `node tools/expedition-integration/run-rules-tests.mjs` | PASS |
| `node tools/fabricator-menu/run-tests.mjs` | PASS |
| `node tools/hud/notification-controller-tests.mjs` | PASS |
| `node tools/hud/notification-foundation-tests.mjs` | PASS |
| `node tools/hud/run-aim-marker-tests.mjs` | PASS |
| `node tools/hud/run-banner-tests.mjs` | PASS |
| `node tools/hud/run-crew-health-tests.mjs` | PASS |
| `node tools/hud/run-crewmates-tests.mjs` | PASS |
| `node tools/hud/run-day-tests.mjs` | PASS |
| `node tools/hud/run-generator-panel-tests.mjs` | PASS |
| `node tools/hud/run-hints-tests.mjs` | PASS |
| `node tools/hud/run-hotbar-tests.mjs` | PASS |
| `node tools/hud/run-motion-tests.mjs` | PASS |
| `node tools/hud/run-notification-source-tests.mjs` | PASS |
| `node tools/hud/run-notification-tests.mjs` | PASS |
| `node tools/hud/run-panels-tests.mjs` | PASS |
| `node tools/hud/run-results-tests.mjs` | PASS |
| `node tools/hud/run-settings-client-tests.mjs` | FAIL, same on HEAD: double lacks `Color3.new` |
| `node tools/hud/run-touch-buttons-tests.mjs` | FAIL, same on HEAD: double lacks `Color3.new` |
| `node tools/hud/run-vitals-tests.mjs` | PASS |
| `node tools/hud/settings-audio-tests.mjs` | PASS |
| `node tools/hud/settings-graphics-tests.mjs` | PASS |
| `node tools/onboarding/run-bracelet-interaction-tests.mjs` | PASS |
| `node tools/onboarding/run-class-shop-zoom-tests.mjs` | PASS |
| `node tools/onboarding/run-drag-acceptance-tests.mjs` | PASS |
| `node tools/onboarding/run-fuel-intake-tests.mjs` | PASS |
| `node tools/onboarding/run-generator-upgrade-tests.mjs` | FAIL, same on HEAD: missing `readEnabled` end boundary (the runner's message named `getStartedAt`) |
| `node tools/onboarding/run-guidance-target-tests.mjs` | PASS |
| `node tools/onboarding/run-loading-screen-tests.mjs` | PASS |
| `node tools/onboarding/run-pickup-selection-tests.mjs` | PASS |
| `node tools/onboarding/run-presentation-tests.mjs` | PASS |
| `node tools/onboarding/run-server-rules-tests.mjs` | PASS |
| `node tools/onboarding/run-server-runtime-tests.mjs` | PASS |
| `node tools/onboarding/run-survival-tests.mjs` | PASS |
| `node tools/world-generation/run-recovery-tests.mjs` | PASS |
| `node tools/expedition-integration/run-rules-tests.mjs RaidGuidanceRulesTests HighlightStyleTests OpeningCueArbiterTests` | PASS |
| `node tools/onboarding/run-target-arrow-tests.mjs` | PASS |
| `python tools/model-install/test_build_camp_install_spec.py` | PASS |
| `python tools/model-install/test_build_generator_install_spec.py` | PASS |
| `node tools/expedition-integration/run-rules-tests.mjs RaidGuidanceRulesTests` | PASS, 25 cases |
| `node tools/expedition-integration/run-rules-tests.mjs HighlightStyleTests` | PASS, 29 cases |
| `node tools/onboarding/run-target-arrow-tests.mjs --baseline` | Expected failure: HEAD does not mount coal arrows |

The combined rules invocation passes 25 raid / 29 style / 396 cue cases; guidance tests pass 17 visibility / 6 pending-coal / 58 full-component arrow checks. Test doubles do not establish native rendering, asset appearance, input or physics acceptance. Sources: [rules runner](../../tools/expedition-integration/run-rules-tests.mjs), [guidance runner](../../tools/onboarding/run-guidance-target-tests.mjs).

Formatting and analysis commands (Rokit-pinned Rojo 7.7.0 / StyLua 2.5.2 and installed luau-lsp 1.68.1 were invoked by executable path because this shell's shims returned no output):

```text
stylua --check src/client/Controllers/RaidGuidanceController.luau src/shared/Modules/RaidGuidanceRules.luau src/shared/Config/GameConfig.luau src/shared/Config/MiningConfig.luau src/shared/Config/FoundationConfig.luau src/shared/UI/Foundation/AdaptiveGuidance.luau src/server/Tests/RaidGuidanceRulesTests.luau src/server/Tests/HighlightStyleTests.luau
rojo sourcemap default.project.json --output tmp/guidance-presentation/sourcemap.json
luau-lsp analyze --platform roblox --sourcemap tmp/guidance-presentation/sourcemap.json --definitions tmp/class-menu-flow/globalTypes.d.luau src/shared/UI/Foundation/AdaptiveGuidance.luau src/client/Controllers/RaidGuidanceController.luau src/shared/Modules/RaidGuidanceRules.luau src/shared/Config/GameConfig.luau src/shared/Config/FoundationConfig.luau src/shared/Config/MiningConfig.luau src/server/Tests/RaidGuidanceRulesTests.luau src/server/Tests/HighlightStyleTests.luau
git diff --check
```

StyLua, fresh sourcemap generation and whitespace checks pass. Strict analysis has **no new diagnostics in touched files**. One pre-existing AdaptiveGuidance diagnostic remains on the unchanged telemetry-effect dependency table (`string` versus `boolean`, formerly line 999); dependency diagnostics also remain in DecorCatalog, Theme and HUDNotificationSources. Whole-dependency analysis therefore exits nonzero. Sources: local `tmp/guidance-presentation/analyze-before.txt` / `analyze-final.txt`, [component](../../src/shared/UI/Foundation/AdaptiveGuidance.luau), and the [analysis setup](FabricatorMenu.md#verification-and-remaining-acceptance). A separate read-only model review reported no actionable findings.

### Remaining native acceptance

(verify) Phone/tablet/desktop visibility and overlap of six coal arrows, bright terrain contrast, model bounds in real physics, screen-safe insets, camera movement, pickup/grind timing, and reduced motion. (verify) No first-contact raid marker through every state, and unchanged later-raid distance hysteresis/edge clamping. Studio editing and playtesting were excluded by the user; no live/published claim is made. Acceptance sources: the 2026-10-20 user brief and the offline scope above.

## Landing cinematic config migration (2026-10-25)

The shared cutscene overlay and portal read `RAIDS.PRESENTATION.CUTSCENE`, including in the lobby. `RaidCutsceneStore` and the overlay remain available for construction and raid camera leases. Sources: [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau), [overlay](../../src/shared/UI/Foundation/RaidCutsceneOverlay.luau). Lobby mounting and generator-construction restoration in Studio are (verify).

## Tutorial overhaul Part 1 (2026-11-08)

Part 1 of [tutorial-overhaul](../specs/tutorial-overhaul.md), approved in chat on 2026-11-08. It is client only: no remotes, saved data or server code changed. Sources: [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau), [GuidanceTrailRules](../../src/shared/Modules/GuidanceTrailRules.luau), [HUDNotificationSources](../../src/shared/UI/HUDNotificationSources.luau), [HUDNotifications](../../src/shared/UI/HUDNotifications.luau), [HUDNotificationView](../../src/client/UI/HUD/HUDNotificationView.luau), `FOUNDATION.TUTORIAL.GUIDANCE_STYLE` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau), and `NOTIFICATIONS` in [HUDConfig](../../src/shared/Config/HUDConfig.luau).

- **One tutorial colour.** `GUIDANCE_STYLE.COLOR` (`#FFD43B`) is used for:
  - target highlights: fill transparency 0.7, and an outline that pulses from 0 to 0.6 and back over 1.1 s (a looping tween, off with reduced motion);
  - the arrows over targets and the edge chevron's arms;
  - the ground trail;
  - the Mine button pulse.

  The alien body no longer has its own orange. The raid marker ([GuidanceChevron](../../src/client/UI/GuidanceChevron.luau)) keeps the white `EDGE_CHEVRON_STYLE`. While the target list holds the same instances, its highlights stay in place across the 0.25 s refresh, so the pulse doesn't restart.
- **An arrow on every targeted step.** `TargetArrows` now runs for every cue whose presentation isn't `None`: pickaxes, alien body, generator intake, coal vein, loose coal, grinder, fabricator, bracelet and the context hints. Loose world items still drop out when grabbed or claimed. Other targets (ore nodes, stations, the intake, attachments) stay while they're in Workspace. `HINTS.TARGET_ARROWS.CUE_IDS` is gone.
- **The edge chevron shows at once.** The arrows' fallback chevron shows as soon as no target is on screen. The pickaxe and alien-body steps had no chevron before. A target that can't carry an arrow (no Model, BasePart or Attachment to measure) still gets the chevron through `TargetArrows`' `fallback`. During a respawn, the arrow list keeps its given order instead of coming back empty.
- **Ground trail.** `GroundTrail` keeps a pool of 12 dashes in a client-only `Workspace.AdaptiveGuidanceTrail` folder. Every `TRAIL_REFRESH_SECONDS` (0.25) it places each dash with one downward ray, then moves them all with one `BulkMoveTo`. Rays skip characters, carried items, the trail and the target. `GuidanceTrailRules.Layout` spaces the dashes at fixed distances from the target, so they stay put while the player walks along the line. The trail shows only beyond `TRAIL_MIN_DISTANCE_STUDS` (12) and fades over the last `TRAIL_FADE_STUDS` (8) before the target's footprint. The spec said Beams; flat neon Parts aligned to the ground normal were used instead, so lying flat doesn't depend on attachment axes.
- **Step cards.** The objective pill is the step card:
  - Its copy is a verb and a count, three words at most (`NOTIFICATIONS.COPY.OBJECTIVE_*`, e.g. "Mine Coal 1/3").
  - A new opening step pops a copy of the pill at the screen centre (`NOTIFICATIONS.SPOTLIGHT`: up to 1.7× and never wider than 0.9 of the HUD, held 1.2 s, then a 0.3 s glide into its slot). New pills wait until it lands, with their clocks paused. Reduced motion skips the pop. Context hints ("Mine Ore", "Refine Ore", "Craft Gear") come and go with distance, so they stay ordinary pills.
  - A count change on the same step bumps the pill in place (`HUDNotifications.Update`).
  - A finished step shows "<step> ✅" with `ui_confirm` for `STEP_DONE_SECONDS` (0.7 s) before the next card. A step counts as finished when the next one is later in `HUDNotificationSources`' opening order (grabbing a pickaxe counts even while the crew is still collecting), or when the player leaves "Equip Bracelet" with the bracelet on. If a blocker (crafting, a personal notice, a raid) cuts the 0.7 s short, the next card is shown fresh when guidance resumes.

**Not done in this part:**
- the step-card icons and the small full sentence under the card, which need art and a layout from the UI artist;
- quiet guidance for returning players after `FULL_GUIDANCE_RUNS`, which needs Part 2's saved run counter. Until then, every player with Guide Me on gets full guidance.

**Checks (offline):**
- `node tools/onboarding/run-guidance-target-tests.mjs`: 149 arrow, trail, pulse and chevron checks against the production component.
- `node tools/hud/run-notification-tests.mjs`: 384 view checks, including the spotlight and the timer hold; 335 source checks; and the Foundation objective sequence with React-style effect cleanups.
- A reviewer subagent read the diff and found 8 issues and 3 smaller ones, all fixed with tests. A second pass confirmed the fixes and found 4 small items, which are also fixed. Among them, the edge chevron now prefers the current cue target over the cached arrow order.
- `node tools/onboarding/verify.mjs`, every `tools/hud/run-*.mjs` and `tools/expedition-integration/run-rules-tests.mjs` pass.
- luau-lsp is clean on the changed files, except a pre-existing `TouchAction` diagnostic in HUDNotificationSources.

**Studio playtest (2026-11-08, dev game place 114300851838412):** solo, with `StudioFastMode`. Studio was headless (a 1×1 client viewport), so there were no screenshots, input or client tweens. The opening was driven with `SkipIntro`, `SkipOpening:RestoreGenerator`, `SkipOpening` and `DeliverCoal:3`, and a server guard kept oxygen and health full. A client probe logged every change to the card and the guidance marks:
- **Grab a Pickaxe:** yellow highlight on the pickaxe, 1 arrow, the trail and the card. Claiming it showed "Grab a Pickaxe ✅".
- **Fight the Aliens:** popped as a centre card, and its row showed after 1.8 s. A raid pill that arrived meanwhile appeared afterwards.
- **Carry Alien Body:** highlights, 3 arrows and a 9-dash trail on the three bodies. The card popped once the HUD came back (see the headless note below), and the "raid-survived" pill was held until it landed.
- **Mine Coal 0/3:** popped after the construction scene. The ore node got its highlight, arrow and a 12-dash trail.
- **Coal delivery:** while the coal notices blocked guidance, the card held. It then showed "Mine Coal 1/3 ✅" and popped "Craft Bracelet", with the fabricator highlighted and arrowed.
- **Raids:** guidance paused during a raid and came back after it.
- **Trail on real terrain:** 45 studs from the fabricator, 8 dashes sat exactly 0.06 studs above the ground hit, tilted with the slope (look Y −0.17 to 0.20), started 4.5 studs ahead of the player at 4-stud spacing, and faded near the target.
- **Console:** no errors from this code.
- **Headless only:** `GeneratorConstructionCameraActive` stays true because the construction camera ends on a client tween, so the whole HUD stays hidden and the card can't update. Clearing the attribute on the client let the queued step show. Real play doesn't hit this.

**Still (verify) with a visible screen:** the pulsing outline and the card's pop and glide motion, its position and layering on phone, tablet and desktop, the ✅ glyph in the artist's font, the confirm sound, and how the trail looks.

## Tutorial overhaul Part 2 (2026-11-08)

Part 2 of [tutorial-overhaul](../specs/tutorial-overhaul.md) ("Day 1 lessons" and "Returning players"), started in chat on 2026-11-08 ("Start Part 2"). Sources: [DayOneLessonRules](../../src/shared/Modules/DayOneLessonRules.luau), [DayOneLessons](../../src/shared/UI/Foundation/DayOneLessons.luau), [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau), [OpeningCueArbiter](../../src/shared/Modules/OpeningCueArbiter.luau), [HUDNotificationSources](../../src/shared/UI/HUDNotificationSources.luau), [GuidancePayoffs](../../src/shared/UI/GuidancePayoffs.luau), [LessonPayoffController](../../src/client/Controllers/LessonPayoffController.luau), `FOUNDATION.TUTORIAL.DAY_ONE_LESSONS` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau), and the lesson copy in `NOTIFICATIONS.COPY` in [HUDConfig](../../src/shared/Config/HUDConfig.luau).

- **The lessons.** Once the bracelet is on (`OpeningBraceletAcquired`, or `SackCapacity > 0`) and Guide Me is on, `DayOneLessons` polls replicated state every 0.25 s and runs `DayOneLessonRules`:

  | Lesson | Card | Done when | Payoff |
  |---|---|---|---|
  | StoreOre | "Store Ore 0/2" | `SackOreCount` ≥ 2 (mined ore only; see below) | "Carry More per Trip", bracelet slot bump |
  | FuelGenerator | "Fuel the Generator" | a `GeneratorFuelBurst` packet (anyone's delivery) | "Fuel Keeps the Shield Up", shield pulse, fuel bar flash |
  | DomeAir | "Step Outside", then "Return to Shield" | `IsInsideShield` false, then true | "Air Drains Outside", then "The Shield Is Your Air", oxygen bar flash |
  | GeneratorLevel | "Fill the Generator" | marker `Level` ≥ 2 | "New Area Unlocked", camera turns toward the new edge |
  | OxygenCapacity | "Craft Oxygen Capacity" | `OxygenCapacityTier` > 0 | "Explore Farther", oxygen bar flash |
  | RaidWarning | none | a raid starts (`RaidState` Warning to Intermission) | "Aliens Attack Every 2 Days — Defend the Shield!" |

  The copy says "Shield", not "dome", because every other HUD string does.
- **Flow.** A lesson whose action already happened when it comes up is skipped silently (two stored items, level 2, an oxygen tier). Actions still count while the lessons are paused (a blocking screen, a raid, or oxygen at the low-warning ratio), but the payoff waits until nothing pauses them. With Guide Me off, the lessons stop until it is back on. A finished card shows its done mark with the full count ("Store Ore 2/2 ✅") and `ui_confirm`. 0.7 s later the payoff pops at the centre as a timed "Good" notice, and its HUD and world effects fire through `GuidancePayoffs`. The next card comes `PAYOFF_SECONDS` (4) after the payoff.
- **The raid lesson's payoff shows after the raid.** Guidance is blocked from the raid warning on (`raidInterrupting` in FoundationApp), so the payoff waits for the raid to end rather than covering the raid banner. The spec placed it at the warning.
- **Marks only on a stall.** A lesson's highlight, arrow, trail and chevron show only after `HINTS.NO_PROGRESS_SECONDS` (12) on the same card and count. Targets: a loose grindable piece within 80 studs (else the nearest ore node) for StoreOre, the generator for fuel, level and the way back in, the fabricator for oxygen. "Step Outside" has no target.
- **Saving.** When every lesson is done, the client sends `TutorialCommand` action `CompleteDayOneLessons` (7). It sends again every `COMPLETE_RETRY_SECONDS` (5) until the saved bit arrives, at most `COMPLETE_MAX_SENDS` (3) times a run. [TutorialProgressSystem](TutorialProgressSystem.md) checks its own state before saving the `DAY_ONE_LESSONS_DONE_BIT`. A player with that bit never sees the lessons again. The lessons wait until the server has published the saved mask (the attribute is unset until the profile loads), so a returning player never sees them while loading. Leaving mid-run restarts the lessons on rejoin, skipping what is already true.
- **Pending payoffs.** A payoff waits in a queue drained by the 0.25 s loop: it shows after the done mark, waits out a pause that starts in the meantime, and is dropped if Guide Me is turned off. If a pause (low oxygen) cleared a finished lesson's card, the card doesn't pop again before its payoff.
- **Returning players.** The server counts each run once per player and publishes `FoundationTutorialFullGuidance`: true while the runs started before this one are under `FULL_GUIDANCE_RUNS` (2), and unset (treated as full) until the run is counted. On a later run, opening steps keep their card but don't pop at the centre, and their marks show only on a stall. Lessons always pop, since they run once per player.
- **Payoff effects.**
  - The bracelet slot (hotbar slot 2) and the oxygen bar's icon play the `ATTENTION` scale bump, and the oxygen fill flashes the tutorial colour (skipped while the bar is low).
  - The generator panel's fuel bar flashes the tutorial colour (`GeneratorStatusPanel:Flash`).
  - The shield gets a client-only `Highlight` in the tutorial colour for `DOME_PULSE_SECONDS`.
  - Level 2 turns the camera with `CameraModeController.TryFocusMoment` toward the exploration edge in the direction the player looks, for `REVEAL_FOCUS_SECONDS` (2.5). Any input ends it. It respects reduced motion, crafting and the other focus-moment guards. This is a turn, not the spec's fly-over sweep.
  - Reduced motion skips every pulse.

**Checks (offline, 2026-11-08):**
- `node tools/expedition-integration/run-rules-tests.mjs DayOneLessonRulesTests`: 55 checks of the lesson state machine, the lessons bit and the run counter (also in the default rules run and `verify.mjs`).
- `node tools/onboarding/run-day-one-lessons-tests.mjs` (new, in `verify.mjs`): 29 checks of the production `DayOneLessons` hook with the real config and rules. It covers the done-mark delay, a held payoff, Guide Me off, the last payoff before the save, and save retries.
- `node tools/onboarding/run-target-arrow-tests.mjs`: 165 checks, including marks only on a stall for lessons and for returning players (driven by the server attribute).
- The notification source (436) and Foundation objective harnesses cover the lesson cards, payoffs, done marks, the held card and quiet-mode pops. The hotbar (646), vitals (1016) and generator panel (32) harnesses cover the payoff pulses.
- `node tools/onboarding/verify.mjs`, every `tools/hud/run-*.mjs` and the full rules run pass.
- luau-lsp shows no new diagnostics on the changed files.
- **Reviews:** a fresh reviewer found no save corruption. It did find that lessons could start before a rejoining player's data loaded, that the save was never retried, that payoffs fired after Guide Me went off, and that settled runs alone left early leavers on full guidance. A second pass confirmed those were fixed. It also found the last payoff could be lost when the save landed first; the save now waits for it.

**Studio playtest (2026-11-08, dev game place 114300851838412):** solo, `StudioFastMode`, two Play sessions, merged at `2cd3562` and then `b75adf5`. A server guard kept oxygen and health full, and a client probe logged every change to the card, the payoff pill, the centre pop, guidance marks, the shield pulse, the camera type and the raid state. The HUD was visible this time.
- **Stand-ins:** the bracelet (`OpeningBraceletAcquired`), the stored count (`SackCapacity`/`SackCount`) and the oxygen tier were set on the server, because crafting and storing need input. Fuel went in through the real intake with the new `DeliverFuel` hook command ([StudioDebugHook](StudioDebugHook.md)), since `AddFuel` skips the intake and its `GeneratorFuelBurst`. The player was moved out of the shield and back with `PivotTo`, and the generator was raised with `AddFuel`. Raid aliens were killed through the `Enemy` tag.
- **The first session found three bugs, all fixed in `b75adf5`:**
  - "Refine Ore" took the card in the gap between lessons and wiped "Store Ore 2/2 ✅".
  - A payoff held by a raid came out with the next card and a second payoff on its heels.
  - A raid emptied the generator, so the shield went down and `IsInsideShield` read false with the player inside, which counted as stepping outside.
- **Second session, every lesson in order:**
  - "Store Ore 0/2" popped after "Mine Coal 0/3 ✅" (the bracelet ends the coal step).
  - "Store Ore 1/2", then "Store Ore 2/2 ✅", then "Carry More per Trip" 0.7 s later. "Fuel the Generator" popped 4.1 s after the payoff, with no hint in between.
  - A real delivery gave "Fuel the Generator ✅", then "Fuel Keeps the Shield Up" with the shield highlight for about 1.6 s.
  - "Step Outside ✅", then "Air Drains Outside". "Return to Shield" came after the gap, then "Return to Shield ✅" and "The Shield Is Your Air".
  - A cadence raid then paused the lessons. Once it cleared, "Fill the Generator" popped. After 12 s without progress it got its highlight and the edge chevron (the generator was off screen).
  - Level 2 gave "Fill the Generator ✅", then "New Area Unlocked" with the camera turn (`Scriptable` for 2.6 s). The level-up's own notice paused the lessons for about 4 s, so the payoff came 4.1 s after the ✅, and the ✅ card stayed up until the next card replaced it.
  - The oxygen tier was set just as a cadence raid began. The payoff waited for the raid, then showed "Craft Oxygen Capacity ✅" and "Explore Farther".
  - The raid lesson waited for the next raid, as designed. After it cleared, "Aliens Attack Every 2 Days — Defend the Shield!" showed, without the centre pop, because another raid's cinematic hid the HUD in the same moment.
  - The server then saved the lessons bit: the mask went from 5645 to 7693. The run counter was 1 on this fresh Studio profile, so full guidance was on.
- **Console:** nothing from this code. One ByteNet read error on the client most likely came from the probe loading a second copy of the network module (verify). The asset `HttpError: Timedout` lines are the known Studio HTTP stall.
- **Still (verify):** the pulses, pop and glide on a visible phone, tablet and desktop screen; the shield highlight seen from inside the dome; storing and crafting through real input; and a returning profile's quiet third run (Studio didn't keep the profile between Play sessions, so the counter restarted).

## Tutorial overhaul Part 3 (2026-11-14)

Part 3 of [tutorial-overhaul](../specs/tutorial-overhaul.md) ("always a next goal"), started
in chat on 2026-11-14 ("Build Part 3"). It is client only: no remotes or saved data.

**Sources:**
- [GoalLadderRules](../../src/shared/Modules/GoalLadderRules.luau): the ladder, the idle
  clock and the tap reveal.
- [GoalLadder](../../src/shared/UI/Foundation/GoalLadder.luau): the hook that polls
  replicated state every 0.25 s.
- [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau): the target, the
  marks gate and the tap.
- [OpeningCueArbiter](../../src/shared/Modules/OpeningCueArbiter.luau): the goal cue.
- [HUDNotificationSources](../../src/shared/UI/HUDNotificationSources.luau): goal copy and
  ranking.
- [HUDNotifications](../../src/shared/UI/HUDNotifications.luau) and
  [HUDNotificationView](../../src/client/UI/HUD/HUDNotificationView.luau): tappable pills.
- Config: `FOUNDATION.TUTORIAL.GOAL_LADDER` in
  [FoundationConfig](../../src/shared/Config/FoundationConfig.luau), and `COPY.GOAL_*` and
  `NOTIFICATIONS.TAP` in [HUDConfig](../../src/shared/Config/HUDConfig.luau).

**What it does:**
- **The goal line.** Once the bracelet is on and the Day 1 lessons are done (the saved bit,
  or `DayOneLessons`' new `finished` flag this run), the objective pill shows the first
  unmet goal, quietly, with no centre pop. Reaching a goal shows "<goal> ✅", then the next
  one. Goal steps are `GOAL:<id>`, ranked after every opening step and lesson.
- **Cue priority:** pickaxe, then the bracelet steps, then lessons, then the goal line,
  then station hints, which no longer show while a goal is up. A raid hides the goal cue;
  low oxygen keeps it, without marks.
- **Marks.** They come from `GoalLadderRules.MarksAllowed`:
  - after 60 s without progress;
  - or for 20 s after a tap.

  Progress is a new goal, a stored item, a pickup, or a delivery within 30 studs. Pauses
  (raid, low oxygen, a menu) hold the clock. The target is the generator intake when the
  player carries fuel or has items in the bracelet, otherwise loose ore or an ore node.
  There is none for rescue goals, or once the generator is at its top level and takes no
  fuel.
- **Tap.** `HUDNotifications.SetActivated("objective", ...)` marks the row tappable; the view
  adds an invisible `TapButton` (`NOTIFICATIONS.TAP`) over the pill. AdaptiveGuidance sets
  it only while the goal cue has a target, and clears it otherwise.

**Checks (offline, 2026-11-14):**
- `GoalLadderRulesTests` (91, in the rules run and `verify.mjs`): the ladder, every goal
  reachable, the idle clock, pickups versus holding, pauses, the tap reveal.
- `OpeningCueArbiterTests` (471): goal-cue priority against the bracelet steps, lessons,
  station hints, raids, low oxygen and Guide Me.
- Target arrows (191): no marks until idle or tapped, an arrow to ore, nothing for a
  rescue or a full generator, and tappable only with a target.
- Notification view (390): the tap button, its hit area, removal and Activate. Sources
  (471): goal copy, steps and ranking.
- The full `verify.mjs`, every `tools/hud/run-*.mjs` and the full rules run pass. Harnesses
  that load HUDNotificationSources got a `GoalLadderRules` module or stub.
- luau-lsp is clean on the changed files, except the existing TouchAction diagnostic.
- **Review:** a fresh reviewer found two real bugs, both fixed with tests:
  - day goals pointed at a top-level generator that refuses fuel;
  - the idle clock ran before the bracelet and during raids and menus, so marks popped on
    the moment the line came back.

  Smaller fixes from the same review: holding an item no longer keeps the clock at zero;
  low oxygen keeps the line (no repeat chime); rescue and full-generator goals aren't
  tappable.

**Studio playtest (2026-11-14, dev game place 114300851838412):** solo, `StudioFastMode`,
two Play sessions. A server guard kept health full and killed raid aliens. The lessons bit
and the bracelet were set on the server.
- **First goal and idle marks:** "Reach Generator Lv 3" showed at once with its tap button
  and no marks. About 60 s later the highlight, arrow and a 4-dash trail landed on an ore
  node. A raid in between hid the marks and the tap.
- **Goal progress:** with `AddFuel` to level 3, "Reach Generator Lv 3 ✅" showed, then
  "Survive to Day 10" 0.7 s later, with no pop. `JumpToDay:10` gave "Survive to Day 10 ✅",
  then "Rescue an Astronaut", which had no marks over 100 s.
- **After the review fixes:** at generator level 5 and Day 30 (one rescue set),
  "Survive to Day 50" showed with no tap button and no marks over 75 s, a raid included.
- **Headless artifact (known from Part 1):** on the second run the pill stayed on "Fight
  the Aliens" until `GeneratorConstructionCameraActive` was cleared on the client.
- **Console:** nothing from this code.

**Still (verify):**
- how the pill and the tap feel on a phone, tablet and desktop with a visible screen;
- a real tap: a headless Studio can't click, so only the button's existence and the
  offline Activate path are tested;
- gamepad access to the reveal;
- whether 60 s is the right idle time in a normal-speed run (days are 120 s there, not 30 s);
- the ladder's goals and wording, which are the human's call.

## Smoother ground trail (2026-11-14)

Asked in chat on 2026-11-14: "can you make the yellow line thing smoother? it updates too
slow. ensure it's smooth but doesn't sacrifice performance."

- **Before:** `GroundTrail` in
  [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau) relaid the dashes
  every `TRAIL_REFRESH_SECONDS` (0.25 s), so the line turned in steps as the player moved.
  The arrows and chevrons were already per-frame.
- **Now:**
  - A RenderStepped connection lays the trail out on any frame where the player or the
    target has moved more than `GUIDANCE_STYLE.TRAIL_MOVE_EPSILON_STUDS`. A still frame
    costs two position reads.
  - The ray filter (characters and carried items, the costly part) is rebuilt on the
    0.25 s loop, which also forces a layout.
  - [GuidanceTrailRules](../../src/shared/Modules/GuidanceTrailRules.luau) fades the
    player-end dash in and out over `TRAIL_EDGE_FADE_STUDS`. When the trail is capped, it
    fades the far-end dash by the same amount, so dashes never pop at either end.
- **Tests:** [target-arrow-fixture](../../tools/onboarding/target-arrow-fixture.mjs), 203
  checks:
  - a still frame doesn't relay;
  - a move relays on the next frame and turns the dashes;
  - a move below the epsilon doesn't relay;
  - the end fades add up to one dash.
- **(verify)** How it feels in Studio and on a phone. No trail came up during the
  2026-11-14 session's 90 s window.

## Rescue lesson and raid warning (2026-11-14)

From the approved [astronaut-tutorial-and-raid-warning](../specs/astronaut-tutorial-and-raid-warning.md).

- **Lesson order:** StoreOre → FuelGenerator → DomeAir → GeneratorLevel → OxygenCapacity →
  **RescueAstronaut** → RaidWarning
  ([DayOneLessonRules](../../src/shared/Modules/DayOneLessonRules.luau)).
- **Cards:**
  - "Rescue the Astronaut" (step `RescueAstronaut`);
  - "Carry Them Inside" (step `ReturnAstronaut`), once the tutorial astronaut is no longer
    `Stranded`.

  The tutorial astronaut's delivery by anyone (Workspace
  `RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME`) pays off with "Rescues Make Days Pass Faster".
  Another astronaut delivered first doesn't count. The existing delivery notice already
  shows the rescue Coins ("+15 Coins" since the 2026-11-22 economy rebalance).
- **Skips:** the lesson is skipped when the tutorial astronaut was already delivered, or
  when there is no tutorial astronaut this run.
- **Server check:** `TutorialRules.CanCompleteDayOneLessons` now also needs that rescue (or
  no tutorial astronaut), checked by
  [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau).
- **Marks:** `DAY_ONE_LESSONS.MARKS_AT_ONCE_STEPS` gives both steps their highlight, arrow
  and trail at once, not after a stall.
  - [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau)
    `findTutorialAstronaut` finds the tagged `CarryableAstronaut` model.
  - The carry step targets the astronaut while it lies free, and the generator while it is
    dragged or stored. `OpeningCueArbiter` takes that as `lessonTargetKind`, and its
    `TargetKind` gains `"Astronaut"`.
  - Only the tutorial astronaut is ever marked; the goal line's rescue goal still has no
    marks.
- **Raid warning lesson:** the RaidWarning lesson also pays off on the day before a raid
  (`RaidCyclesUntilNext == 0`), so the tip comes before the danger.
- **Tests:**
  - `DayOneLessonRulesTests` (66);
  - `OpeningCueArbiterTests` (494);
  - the DayOneLessons hook (38);
  - target arrows (216);
  - notification sources (498).
- **Studio (2026-11-14, dev game place, solo, `StudioFastMode`):**
  - 7 astronauts spawned; the tutorial one (CrashedCargoLander_03) is at level 2, 171 studs
    out, Persistent.
  - After the oxygen tank, "Rescue the Astronaut" showed at once with an 11-dash trail and
    the highlight on that astronaut.
  - With the astronaut's state changed on the client only (prompts don't respond in a
    locked Studio): lying free gave "Carry Them Inside" on the astronaut; dragged moved the
    marks to the generator intake.
  - Delivery gave "Carry Them Inside ✅", the payoff, the raid tip, then "Reach Generator
    Lv 3".
- **(verify)**
  - a real hold on the Rescue prompt, carrying it home, and two players;
  - the oxygen T1 round trip;
  - how it reads on a phone.

## Store Ore counts ore only (2026-11-21)

- **Bug (human's playtest):** the Store Ore card started at 1/2. Every class starts with a
  `RationBar` (`ClassConfig` `startingItems`), and `SackSystem.TryGrantStartingItem` puts it in the
  bracelet the moment the bracelet gives it room, so `SackCount` was already 1.
- **Fix:** `SackSystem` also publishes `SackOreCount` (mined ore pickups only) and `SackFuelCount`
  (anything that fuels the generator: ore and corpses), named in `GameConfig.SACK`. The lesson
  reads `SackOreCount` (`DayOneLessons`, `FoundationConfig` `SACK_ORE_COUNT_ATTRIBUTE_NAME`); the
  adaptive guidance's "carrying fuel, go to the generator" check reads `SackFuelCount`, so a
  ration no longer points it at the generator. `SackCount` still drives the bracelet UI.
- **Checked:** `tools/onboarding/run-day-one-lessons-tests.mjs` (a ration alone shows 0/2).

## Store Ore: stores only, a store prompt, the right ore (2026-11-23)

- **Asked** (human, chat, 2026-11-23): fix the "Store ore 0/2" step; 7 of about 20 QA testers were
  confused there and one was stuck. Reports: nothing says to hold out the bracelet and press F, the
  arrow points at treasure or iron, the objective changes right after picking up ore, the marker
  only shows next to the ore, and the final step is bugged.
- **Causes found** (Studio, game dev place, solo, fast mode; code read):
  - The arrow took the nearest `OreNode` of any kind (`findOreToGather`). Under streaming
    (`StreamingMinRadius` 64) far nodes replicate as Models without parts, and their pivot read about
    42 studs away, nearer than the real ore (104–136 studs). So the arrow went to locked Bismuth or
    Crimsonite and to Buried Supplies outcrops (the "treasure"), and only moved to the right rock once
    the player stood next to it. Only 6 Coal and 1 Iron node were open on day 1.
  - Picking up a piece made it `Dragged`, so it stopped counting as loose and the arrow jumped to
    another rock (go mine) while the card still read "Store Ore n/2". Nothing said how to store.
    Most likely what testers read as "the objective changes after pickup"; no code path changes
    the step itself on pickup (read-only audit, 2026-11-23).
  - The count was the bracelet's current ore level (`SackOreCount`), not stores: dropping or
    feeding ore took progress back.
- **Fix:**
  - `DayOneLessonRules` counts rises in `SackOreCount` while the lesson is up (`stores`,
    `lastStored`, `GetStoreCount`); a bad reading keeps the last one. A bracelet already holding
    two ore when the lessons start still skips the lesson (a rejoin).
  - While the player carries ore on this card, `AdaptiveGuidance` hides the world marks and the card
    reads how to store it (`HUDNotificationSources.Objective`'s `storeHint`, copy
    `OBJECTIVE_STORE_*` in `HUDConfig`): keyboard "Hold out your bracelet and press F to store
    (n/2)", then "Press F to store (n/2)" with the bracelet out; touch "Tap your bracelet, then tap
    Store (n/2)", then "Tap Store (n/2)". Same step, so the card changes in place without a pop.
    Gamepad keeps the plain card: there is no gamepad store binding.
  - The ore target (`isMineableOre`) takes only `MINING.RESOURCES` ore types with `WorldBandReady`,
    health and yield left. `getWorldPosition` uses a model's `GuidancePosition` attribute when it
    has no `PrimaryPart` (streamed out); [OreSpawner](OreSpawner.md) publishes it. The goal line's
    ore target uses the same helper.
- **Checks:** `DayOneLessonRulesTests` (store cases), all 64 default rules suites,
  `run-notification-source-tests` (store-hint copy), `notification-foundation-tests`, every
  `tools/onboarding` runner, `run-target-arrow-tests` with nearer decoys (locked ore, an outcrop,
  spent rock, a streamed-out node); removing the `GuidancePosition` fallback fails that case.
- **Studio** (game dev place, fast mode): every ore node had `GuidancePosition` (197/197); the
  arrow, trail and highlight went to the open Iron node 74 studs away; a client-side carried probe
  showed the keyboard and touch prompts (Galaxy A06 emulation, 705×339: one line, fits) and the
  card went back to "Store Ore 0/2" when it was gone.
- **Not verified:** a real drag and F press counting 1/2 then 2/2 in Play (mining by simulated
  input didn't land headless; the count is rules-tested), a real phone, a phone with low memory
  where the open ore is streamed out (the arrow then relies on `GuidancePosition`).
- **Final step, found but not changed** (read-only audit, 2026-11-23; needs a decision): the last
  lesson, RaidWarning, has no card and finishes only when the raid warning starts
  (`RaidCyclesUntilNext == 0`, first on day 3, `DayOneLessons.observe`). Until then the screen shows
  no card and the goal line waits (`lessons.finished`), and `CompleteDayOneLessons` isn't sent, so
  a run that ends first repeats all seven lessons next run. The client also stops after three
  sends (`COMPLETE_MAX_SENDS`) even if the server refused. The marks still wait for a 12 s stall
  on this card (`HINTS.NO_PROGRESS_SECONDS`), unchanged.

## Ore lessons in small steps (2026-11-23)

- **Asked** (human, chat, 2026-11-23): "change the store two ore to more steps? have it say mine ore,
  then pick up ore, and then fuel generator"; with storing kept as one step (option B of
  [day-one-ore-steps](../specs/day-one-ore-steps.md)).
- **Now:** Mine Ore → Pick Up Ore → Store Ore (one piece, no count on the card) → Fuel the Generator,
  then the rest as before (`DayOneLessonRules.ORDER`, nine lessons).
  - Mine Ore: a new loose ore piece whose `SpawnSourceUserId` is the player (counted while the step
    is current, even in its gap before the card shows), or ore in hand, or a store.
  - Pick Up Ore: carrying an ore piece, or a store (PC can store straight off the ground).
  - Store Ore: one store while the ore steps are up (`STORE_ORE_COUNT` 1); the carrying prompt from
    `7709c71` stays. Ore already in the bracelet when a step starts skips the ore steps.
  - Mine Ore and Pick Up Ore wait `QUICK_PAYOFF_SECONDS` (1) before the next card, not 2.5.
  - Arrows: Mine Ore → nearest open ore rock; Pick Up Ore → the player's own loose piece, else
    `findOreToGather`. Marks keep the 12 s stall rule.
  - `DayOneLessons` scans the world's ore pieces only while Mine Ore or Pick Up Ore is current.
- **Fixed on the way:** the objective card effect was keyed on text only. The "Mine Ore" context
  hint and the Mine Ore lesson card share their text, so the lesson card kept the hint's step: no
  pop and no done mark. It is keyed on step too now (test in `notification-foundation-tests`).
- **Checks:** `DayOneLessonRulesTests` (88: order, rises only, direct store, gap drop, NaN, skips),
  the DayOneLessons hook runner (fake ore pieces), notification source and foundation tests, guidance
  and arrow runners, all 65 rules suites. Studio (game dev place, a client-side probe for the dropped
  and carried piece, the server's `SackOreCount` for the store): Mine Ore (arrow on an open Iron rock
  after the stall) → Mine Ore ✅ → Pick Up Ore → Pick Up Ore ✅ → "Hold out your bracelet and press F to
  store" → Fuel the Generator. Quick review: the direct-store stall, the gap baseline and the scan
  cost, all fixed. **Not verified:** a real mine and pickup with the pickaxe, and on a phone.

## Oxygen tank after the first fuel (2026-11-25)

From spec [starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md), decision A1. The funnel lost 35% of players before their first oxygen tank.

- **New lesson order:** MineOre, PickUpOre, StoreOre, FuelGenerator, **OxygenCapacity**, DomeAir,
  GeneratorLevel, RescueAstronaut, RaidWarning (`DayOneLessonRules.ORDER`).
- **The bracelet is a starter item**, so the opening's coal-for-bracelet steps are gone. The lessons
  start right after the generator restart.
- **Oxygen lesson arrow** (`DayOneLessonRules.GetOxygenTarget`, used by `AdaptiveGuidance`):
  - First, ore of the first material the crew still lacks for `OxygenCapacityUpgradeT1` (Iron 1 +
    Coal 1, in `FABRICATOR_MATERIAL_ORDER`). That is a loose piece first, then a rock.
  - Then the grinder, while the player carries a piece of a lacking material.
  - Then the fabricator, once the recipe is paid.
- **Starter ore:** [StarterOreSystem](StarterOreSystem.md) puts that ore within 64 studs of the
  generator.
- **Checks:** `DayOneLessonRulesTests`, the day-one-lessons hook runner, and the guidance-arrow runners.
- **Not verified:** the arrow on a real run from Mine Ore to the fabricator; a phone.

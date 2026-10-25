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

# Session log

Every agent appends an entry when it finishes a task. Newest at the bottom.

Format: `## YYYY-MM-DD · <agent>` followed by what changed and open issues.

## 2026-10-17 · Claude Code

- Set up the shared AI workflow: `CLAUDE.md` imports `AGENTS.md`, Graphify
  wired into Claude Code and Codex, this docs structure added.
- Open: `docs/systems/` notes not written yet.


## 2026-10-17 · Codex

- Wrote 66 source-grounded notes in [systems/](systems/README.md), each with Purpose, Code, Remotes and data, Config, and Known issues. Grouped server systems, their controllers, and shared rules/helpers; lobby systems have separate notes. The complete list is in [00-index.md](00-index.md#systems).
- Covered all 51 game server systems, 41 game client controllers, 6 lobby server systems, and 8 lobby controllers; also linked lobby bootstraps, support modules, UI templates, and test sources. Added related-note links to DESIGN, CLASS_INTEGRATION, CRAFTING_BALANCE, FOUNDATION_GATE, MAP_GENERATION, WorldGenerationV3, WorldGenerationQA, ResourceProgression, OnboardingCombatQA, ITEM_MODELS, RANGED_WEAPONS, and RAID_TEMPORARY_ASSETS.
- Validation: source review and independent note review; exact section order, local source/note links, and inventory coverage checked. This was documentation work; no Studio/live acceptance, code/config edits, or commit.
- Open questions (verify): reconcile older opening/equipment descriptions in [FOUNDATION_GATE](FOUNDATION_GATE.md) and [CLASS_INTEGRATION](CLASS_INTEGRATION.md) against [RunOpeningSystem](systems/RunOpeningSystem.md) and [ClassSystem](systems/ClassSystem.md); confirm delayed-band food spawning in [ConsumableSpawner](systems/ConsumableSpawner.md); confirm brightness restoration in [WorldLightingSystem](systems/WorldLightingSystem.md), reward-spawn failure expectations in [MiningSystem](systems/MiningSystem.md), and retained alternate lobby UI ownership in [LobbyPartyQueueSystem](systems/LobbyPartyQueueSystem.md). Per-note authored asset, mobile, persistence, teleport, and audio checks remain (verify).

## 2026-10-17 · Claude Code (workflow setup wrap-up)

- Changed:
  - Rewrote `AGENTS.md` for the new workflow: session log read first, both
    Studio MCPs (official `Roblox_Studio` default, community `robloxstudio`
    kept for the human's job), agents commit their own work (no human review
    gate), UI artist owns layouts and agents only add tweens/polish,
    `/wrap-up` checklist.
  - `CLAUDE.md`: imports `AGENTS.md`, Graphify rules, and "Codex first,
    Claude as fallback" routing through 2026-10-25.
  - Graphify: graph covers `src/` only via `.graphifyignore`, scanned from
    the repo root (`graphify-out/.graphify_root`), rebuilt by the git hook
    on code commits. Wired into Claude Code and Codex.
  - Git LFS now tracks `*.blend`, `*.fbx`, `*.glb`; the 239 existing files
    were converted (`49b0066`) and pushed to
    `origin/codex/lobby-roster-balance-20261008`.
  - Codex history (153 sessions, incl. 24 archived) exported to
    `C:\Users\sreek\AI-Archive\Codex`; export scripts and steps in
    `tools/ai-archive/README.md`.
  - Added `.claude/skills/wrap-up/` and the docs structure (`00-index.md`,
    `systems/`, `decisions/`, `specs/`, `assets/`, `backlog.md`).
- Status: workflow setup is done. No game code changed this session. Four
  commits since the push are unpushed (`c8d735f`..this wrap-up).
- Next:
  1. Fix QA issues from the latest QA test. The human gave the QA Discord
     thread to Codex (in their own Codex chat) for a summary and priority
     list. Get that list, save it as `docs/qa/<date>-qa-test.md`, then work
     through it: Codex implements, Claude playtests and reviews, commit per
     fix. Needs `rojo serve` and the dev place open in Studio with Rojo
     connected.
  2. When the ChatGPT export zip arrives, convert it with `convoviz` into
     `C:\Users\sreek\AI-Archive\ChatGPT`.
  3. Oct 19–20: Codex distills `AI-Archive` into cited notes in `docs/`
     (prompt in the human's workflow guide).
  4. Oct 26: re-run the Codex export (`tools/ai-archive/README.md`) and
     fold anything new into `docs/`.
- Open questions:
  - Human to set up the claude.ai Project (upload `docs/00-index.md` and
    `docs/DESIGN.md`) and finish the Claude memory import.
  - Graphify parses Luau with a plain Lua grammar; 251 files are only
    partly mapped, so confirm graph answers in source.
  - Codex system notes still carry `(verify)` items (see the Codex entry
    above).

## 2026-10-17 · Claude Code (QA fixes, Batches 1–2)

- Source: Codex's QA review of the Oct 12–13 test
  (`C:\Users\sreek\AI-Archive\qa\2026-10-17-moon-review\qa-review.html`),
  turned into [qa/2026-10-17-qa-test.md](qa/2026-10-17-qa-test.md).
- Checkpointed the earlier uncommitted work as six commits by effort
  (`35bf8f7`..`a805a7d`), grouped by Codex in `tmp/checkpoint-groups.md`.
  Shared files went whole to their main owner, so only the full series
  builds. Held back: empty `docs/Start.md` and stale
  `src/server/Tests/CraftingWorldChecks.luau` (asserts 9 Iron; current is 10).
- Codex model tiers added to `CLAUDE.md` (`212c963`): easier jobs on
  `gpt-6.1-sol` medium, larger on the `gpt-6-astra` ultra default.
- Fixed and committed: I12 class-shop cursor trap (`8063e0b`, reproduced
  and re-verified in lobby Play); I02/I03 opening cue copy (`de0806e`);
  I08 hunger notice auto-hide/tap dismiss (`32968cf`, verified in Play
  with client-side hunger values); I15 touch hold-to-mine (`a0afe3e`,
  fixture tests only).
- Investigated (source only, `25ed508`): I17/I18 melee, I19 first-raid
  fuel timing, I14/I16 pickup. Findings in `tools/qa/`. I35 sprint icon
  confirmed as reading like a third arm (needs art).
- Status: Batch 1 code done except I06, I37, I38 (not started).
  Batch 2 reproductions for melee, raid timing and pickup not run in Play.
- Next:
  1. Touch-check I15 on a phone or Studio's device emulator.
  2. Add Studio-only melee diagnostics (client acquisition stage, server
     rejection reason, health delta), then play First Contact up close.
  3. Measure I19 with `tools/qa/raid-timing-probe.server.luau` in a
     normal-speed run with the generator left unfuelled.
  4. Batch 1 wave 2: I37 food restore value, I06 machine labels, I38
     loading objectives.
  5. Specs for Batch 3 (I19 first raid first).
- Open questions / gotchas:
  - Studio MCP `execute_luau` gets its own module cache: `require` of a
    server System returns a fresh, empty copy. Probes must read replicated
    attributes/instances. `_G` persists between execute calls.
  - Simulated mouse input can't pitch the first-person camera far (low
    sensitivity), so playing the opening through MCP input is impractical.
  - Lobby: the class prompt doesn't show when zoomed fully into first
    person (verify).
  - Rojo must be connected in both Studios (game 34872, lobby 34873);
    it was disconnected at the start of this session.

## 2026-10-17 · Claude Code (QA playtest with diagnostics)

- Added Studio-only melee diagnostics (`eb24ae4`): Workspace attribute
  `QA_MeleeDiagnostics = true` in Studio prints `[MeleeDiag]` lines per
  swing. Compact raid sampler in `tools/qa/raid-timing-sampler.server.luau`.
- Human played one solo run in the phone emulator with both running.
  Results are in [qa/2026-10-17-qa-test.md](qa/2026-10-17-qa-test.md) (I17, I18, I19):
  - Melee: all 10 sent swings accepted at 2.0–3.8 studs; one close swing
    in the raid never sent (`HeadRay NoSurface`). HUD always showed the
    hit enemy.
  - First raid: timeline matches source (first enemy 256.6 s after Day 1).
    Three SwordAliens drained 38.6 % shield fuel in 8 s through shield
    hits (`shieldDamageRawUnits = 3`, `attackCooldownSeconds = 1.6`); the
    player died 13 s after the shield fell, from enemy damage.
- Status: I15 hold-to-mine result not yet reported by the human.
- Next: I19 spec (shield-hit fuel cost vs first recurring raid), a fix
  for the head-ray no-send (I17), Batch 1 wave 2 (I06, I37, I38).

## 2026-10-17 · Claude Code (melee fix, first-raid spec, Batch 1 wave 2)

- I15: touch hold-to-mine stopped after each ore layer in the human's
  playtest; fixed so a touch hold survives target changes (`3b64300`).
  Human to re-check next playtest.
- I17: shared `MeleeHitRules` falls back to the target's box face when
  both head rays miss and the head is inside the target box; reach/cone
  still apply (`51f51f6`). Unit-tested; Studio re-check pending.
- I19: proposed spec [specs/first-raid-shield-pressure.md](specs/first-raid-shield-pressure.md)
  (`30df536`), recommending a level-1 enemy shield-damage multiplier of
  0.35. **Awaiting approval.**
- I37 food restore text (`dc7c278`); I06 fabricator prompt and
  Coal/Carbon Core inspect text (`399543b`); I38 Field Manual button pulse
  after loading (`8bdba76`). All checked in Play. A Codex I38 version
  that replaced the manual's copy with the loading lines was rejected
  (kept in `tmp/qa-rejected/`).
- Needs people: grinder and Organic Processor have no prompt, so a
  visible station label needs the UI artist (I06). Sprint icon art (I35).
- Next: human playtest (hold-to-mine re-check, close-range melee with
  diagnostics, wave 2 at phone size); implement the I19 spec once
  approved; then pickup fixes (I14/I16) from `tools/qa/pickup-findings.md`.
- I19 option A implemented after approval (`0f757db`): level-1 enemy
  shield damage x0.35. Spec acceptance checks corrected (an untouched
  generator still runs dry at ~250 s; documented as a known limit).
  Measurement waits for the next human playtest.

## 2026-10-17 · Claude Code (class shop camera and motion)

- Second QA playtest: I15 hold-to-mine and I17 melee confirmed by the
  human and logs; raid numbers lost when Play stopped, so the sampler now
  prints to the console (`5c4e2a8`).
- Lobby class shop: spec [specs/class-shop-camera-and-motion.md](specs/class-shop-camera-and-motion.md)
  approved and built (`b48c020`). Front, waist-up NPC framing; local
  character and best-day tag hidden while open; staggered Back-overshoot
  reveal and per-action feedback, all in `ClassMenuConfig.MOTION`.
  Verified at desktop size in lobby Play.
- Next: human checks the shop's feel at phone and tablet sizes and says
  what to tune; then back to QA (pickup I14/I16 fixes from
  `tools/qa/pickup-findings.md`; re-measure the first raid with the
  printing sampler).

## 2026-10-18 · Claude Code (overnight QA run, morning report)

Unattended `/loop` run from 22:40 to about 00:20, managing Codex. Queue and
log: [qa/overnight-2026-10-17.md](qa/overnight-2026-10-17.md). Nothing
pushed or published. Every commit passed its tests; the game place loads
with no new errors after all of them (last checked about 00:15).

**Committed fixes**
- `358a219` Rescue message says `+25 COINS` (amount from config).
- `06f8dcf` I18: health bar shows the enemy you actually hit.
- `cd38439` Melee close-range fallback no longer ignores walls inside the
  enemy's box (Codex review finding on yesterday's fix).
- `33ccb87` I14/I16: refused pickups/stores say why (BRACELET FULL,
  EQUIP A BRACELET FIRST, MOVE CLOSER…); new carries say CARRYING <item>.
- `55232b8` Touch: enemy taps keep their buffered pickaxe swing (review
  finding on hold-to-mine).
- `1d70c7d` I16: labels match the server: ALREADY CLAIMED, CARRY TO
  GRINDER, REQUIRES <family> TIER n.
- `594e61e` + `9e0aa42` I16: pickup aim looks past items you can't take,
  including claimed starter pickaxes (second review finding).
- `f807666` I05/I21: refined-material notices with totals, totals on the
  fabricator prompt, one-per-run oxygen upgrade hint, tank size in the
  upgrade's inspect text.

**Specs written** (`a0da853`; need your OK unless noted)
- [consistent-pickup-controls](specs/consistent-pickup-controls.md): E/Q
  controls, quick-click latch, touch drop button. **Needs your decision.**
- [pile-targeting](specs/pile-targeting.md): phase 1 done; phase 2
  (cycling UI) needs the artist.
- [materials-and-oxygen-discovery](specs/materials-and-oxygen-discovery.md):
  implemented under your blanket approval.
- [raid-pacing-measurement](specs/raid-pacing-measurement.md): a
  measurement plan for solo/2/4-player runs. **Needs a decision on when.**

**Reviews:** [review-2026-10-17](../tools/qa/review-2026-10-17.md) (2
medium, fixed) and [review-2026-10-17-overnight](../tools/qa/review-2026-10-17-overnight.md)
(1 medium, fixed).

**Needs you in Studio (none of this was played by a person overnight)**
1. Phone emulator: pickup refusal/carry notices, ALREADY CLAIMED / CARRY
   TO GRINDER labels, refined-material notice and fabricator totals, the
   oxygen hint at low oxygen, all fitting on screen. Notices now also show
   while holding crafted output (gate moved from the crafting session to
   the crafting menu); check they don't cover the output view.
2. Health bar after hitting one of two close aliens (I18).
3. Class shop feel at phone and tablet sizes (`b48c020`).
4. Re-measure the first raid (sampler now prints `[I19]` lines to the
   console).

**Status:** overnight queue done. **Next:** your Studio pass above, the
controls spec decision, then the raid pacing measurement.

**Gotchas from the night**
- The Codex forwarding agent sometimes returns before Codex finishes, and
  one job was orphaned with no edits for 40 minutes. Passing `--background`
  in the brief makes it a detached job that reports when done. Two dead
  entries (`task-mvcya2o3-m1cqdw`, `task-mvd804c8-eqc399`) stay in
  `codex-companion status`; `cancel` errors on them.
- Test fixtures that extract source regions (drag acceptance, crafting
  action, pickup selection) need stubs when a new helper is called inside
  an extracted function.

## 2026-10-18 · Claude Code (wrap-up)

- Changed: see the two entries above (QA fixes Oct 17, class shop, and the
  overnight run). This wrap-up only adds system-note lines for the
  overnight changes (`docs/systems/MeleeSystem.md`, `WorldItemSystem.md`,
  `RescueSystem.md`) and tidies `docs/qa/overnight-2026-10-17.md`.
- Status: all work is committed; nothing is unfinished in the tree. No
  Codex jobs are running. Two dead entries, `task-mvcya2o3-m1cqdw` and
  `task-mvd804c8-eqc399`, still show as running in `codex-companion status`
  and can't be cancelled; ignore them. Held, untracked on purpose: empty
  `docs/Start.md` and the stale probe `src/server/Tests/CraftingWorldChecks.luau`.
- Next:
  1. Human Studio pass from the morning report above: phone-size check of
     the new notices, labels and fabricator totals (and whether notices
     cover the crafted-output view), the I18 health bar, class shop at
     phone/tablet sizes, and a first-raid re-measure with the printing
     sampler (`tools/qa/raid-timing-sampler.server.luau`).
  2. Decide on [consistent-pickup-controls](specs/consistent-pickup-controls.md)
     and when to run [raid-pacing-measurement](specs/raid-pacing-measurement.md).
  3. Remaining QA backlog in [qa/2026-10-17-qa-test.md](qa/2026-10-17-qa-test.md):
     artist items (I06 grinder/processor labels, I35 sprint icon, I09, I10,
     I01), I13 third-person experiment, parked items.
- Open questions: whether to delete `docs/Start.md` and fix or archive
  `CraftingWorldChecks.luau` (asserts 9 Iron; current recipes need 10)
  (verify); whether any overnight copy should change.


## 2026-10-18 · Claude Code (new game HUD, item icons, Figma workflow)

- **Spec:** [specs/new-game-hud.md](specs/new-game-hud.md), approved with
  Title Case notification copy, plus the agreed motion plan (`102759a`,
  `86c0653`, `a616ca5`). The artist's HUD is the Studio-authored
  `StarterGui.HUD`, not `GameHUD`; a history copy is in
  `assets/ui/HUD.rbxm`.
- **Built**, in 11 steps, mostly by Codex, with Claude reviewing,
  fixing and playtesting each:
  - root `6ec69ab`, hotbar `01177c8`, vitals `f208f4a`, day counter `7c0c511`
  - notifications `b74175c`, hints `49ee18a`, panels `00171a5`
  - settings saved to the profile `4bc5c00`, settings applied `528c4a5`
  - crewmates and server health mirror `ef13448`, motion `21a418d`

  Old HUD pieces are turned off by `HUDConfig.LEGACY_ENABLED` flags, not
  deleted. Full detail is in
  [systems/HUDController.md](systems/HUDController.md).
- **After human feedback:**
  - The day digits were too far apart; they now fit the label's rendered
    width.
  - The hotbar shows flat item icons in the artist's style instead of 3D
    renders (`ab54c98`, generator `tools/ui/item_icons.py`).
- **Docs:** design system and Figma workflow in [ui/](ui/hud-design-system.md)
  (`f685063`).
- **Status:** all committed, nothing pushed.
  - Every `tools/hud` runner and the onboarding, crafting and profile
    suites pass.
  - Desktop-size Studio checks were done step by step.
  - `StarterGui.GameHUD.Enabled` was found off again and turned back on
    (it holds the touch buttons, sprint, spectate and results). The human
    needs to save the place.
- **Next steps:**
  1. The human authorizes the Figma connector and answers the open
     questions in [ui/figma-workflow.md](ui/figma-workflow.md): artist
     source files, the font name, and the review path.
  2. Then draft the touch action buttons first.
- **Still (verify):**
  - phone and tablet sizes for everything
  - a 2–3 player crewmates test
  - settings persistence on real servers (Studio uses a mock store)
  - the drop hint with a real held item
  - Camera Shake feel and audio balance
- **Release note:** publish the game and lobby together, because the
  settings packet layout changed.
- **Gotchas:**
  - The Codex forwarder failed three times on shell quoting. Telling it to
    write the brief to a file fixed it.
  - A stalled Studio viewport freezes tweens and screenshots, so don't
    mistake that for a code bug.
  - `upload_image` takes `http://localhost` URLs, so serve files with
    `python -m http.server`.

## 2026-10-18 — Claude (Opus 5.5): deleted the old HUD

- **What changed:** the human asked to delete all deprecated UI ("Yes, you
  do it all").
  - The old GameHUD pieces, `MoonHUD` and `DamageOverlayGui` are deleted in
    Studio.
  - Their Rojo mappings and scripts are removed.
  - Every code path that only drove them is deleted, including
    `HUDConfig.LEGACY_ENABLED`. About 3,000 lines are gone across 20+
    files.
  - Details: [systems/HUDController.md](systems/HUDController.md#old-hud-removed-2026-10-18).
- **Bug fixed:** HUDPanels re-bound itself in a loop at startup, which
  caused a burst of re-entrancy warnings.
- **Docs:** the Figma decisions (Inter font, no artist source, reviews go to
  the human) are recorded in [ui/figma-workflow.md](ui/figma-workflow.md).
- **Status:** committed, not pushed.
  - 44 of 46 suites pass. Placement and generator-upgrade also fail on the
    code before this cleanup.
  - Playtest: no errors and no re-entrancy warnings.
  - The human needs to save the place so the Studio deletions stick.
- **Next steps:**
  1. Start the Figma design-system page (Inter) and check in with the
     human.
  2. A new enemy target panel and damage indicator need designs.
  3. Phone and tablet checks are still (verify).
- **Open questions:** none.
- **Follow-up candidates:**
  - FoundationApp still has the retired `TutorialChecklist` component.
  - The unused field-manual and opening-strip keys in `FoundationConfig`.
  - The server still delays raids by the old day-transition duration
    (`DayTransitionRules`); the new HUD's digit roll is shorter.

## 2026-10-18 — Codex: touch action buttons

- **Changed:** implemented the approved [touch action spec](specs/touch-action-buttons.md):
  artist template action controls, config-driven state/icon/Title Case labels,
  short Blocked labels with deduplicated touch notices, Sprint states, and a
  Game-only custom Jump controller. Existing action dispatch/packets, placement
  and action visibility remain intact. Sources and per-file reasons are in the
  [implementation report](qa/touch-action-buttons-2026-10-18.md).
- **Review adjustment:** Jump retains Heartbeat repetition and also asserts held
  intent before physics so Roblox's render-time control update cannot clear it.
  Both callbacks exist only while held. Only Roblox's own menu stops a hold;
  see Claude's review below for the Guide/Settings change. Sources: [controller](../src/client/Controllers/TouchJumpController.luau),
  [lifecycle/order tests](../tools/hud/touch-jump-tests.luau).
- **Status:** source implementation and offline verification complete; no commit,
  push or Studio work, as explicitly required by
  `tmp/codex-briefs/touch-action-buttons.md`. Required suite results and all PASS
  lines are in the [report](qa/touch-action-buttons-2026-10-18.md): 42/44 suites
  pass; placement and generator-upgrade reproduce the two known baseline
  failures and remain untouched. Changed production Luau compiles at O0/O1;
  formatting and whitespace checks pass. Unrelated untracked `docs/Start.md` and
  `src/server/Tests/CraftingWorldChecks.luau` remain untouched.
- **Next:** when Studio work is authorized, run the spec's phone/tablet acceptance
  states, native touch/hold input, seated/dead/crafting visibility and shield
  low-gravity checks. These remain **(verify)**; offline fakes do not establish
  rendered or physical behavior. Save the authored templates in the intended
  dev place before testing (verify).
- **Open questions:** none for this implementation. Tablet rescaling and unrelated
  HUD text sizing remain outside this brief, as recorded in the approved spec.

## 2026-10-18 — Claude (Opus 5.5): touch buttons review and playtest

- **Before the build, in Studio and assets:**
  - Uploaded the six action icons and the dashed Jump ring
    (`tools/ui/item_icons.py`) to Roblox.
  - Built the hidden templates `HUD.TouchButtonTemplate` and
    `HUD.JumpButtonTemplate` in the artist's `StarterGui.HUD`. They're
    Studio-only, so the human needs to save the place.
- **Review fix:**
  - Codex's Jump refused to jump while the Guide or Settings panel was open.
  - That conflicts with "players can move with a panel open"
    ([new-game-hud spec](specs/new-game-hud.md), Q17), so Claude removed the
    check. Only Roblox's own menu stops a held jump.
  - Test updated: `tools/hud/touch-jump-tests.luau`.
- **Tests:** 45 of 47 suites pass. Placement and generator-upgrade fail the
  same way on the old code.
- **Playtest:** done with the Studio Device Simulator.
  - **iPhone 17 Pro (749×381):** touch is on. Roblox's jump button is
    invisible and non-interactable, but still anchors the layout. Ours sits
    exactly on it at (654, 233) at 70 px. Sprint sits left of it at
    (572, 236). The icons rendered once Roblox finished processing the new
    uploads.
  - **iPad 6th Generation (1023×767):** the default and our Jump are both
    at (853, 499) at 120 px. Sprint is at (771, 527).
  - No new console errors or warnings.
- **Not checked:**
  - The primary button in real play: the simulated drag didn't turn the
    first-person camera onto an item. Its states and labels are covered by
    `tools/hud/run-touch-buttons-tests.mjs`.
  - Holding Jump on a real touch device, and low gravity outside the shield.
- **Next:** the next screen from [ui/figma-workflow.md](ui/figma-workflow.md),
  end-of-run results.

## 2026-10-18 — Codex: end-of-run results

- **Changed:** implemented the approved artist results templates with a two-second
  Won/Lost banner, five recap stats, save/retry/ready/waiting states, party readiness,
  server-time countdown, phone sizing and reduced motion. Foundation keeps packet
  revision ownership; a small store owns the single ready send. HUDController
  keeps Main hidden while enabling the results siblings. Removed the old game
  React recap/result reveal; preserved the lobby PendingRunRecap behavior.
  Sources: [approved spec](specs/end-of-run-results.md),
  [system note](systems/HUDController.md#end-of-run-results-2026-10-18),
  [per-file QA report](qa/end-of-run-results-2026-10-18.md).
- **Status:** source/offline implementation complete. Separate-model read-only
  review found no actionable issues; formatting is clean. New results tests pass
  131 assertions plus source/revision contracts. Required suite run: 46/48 passing, with only the brief's known
  placement and generator-upgrade failures. No Studio, commit or push, per
  Claude's implementation brief.
  The spec and server/packet sources remain unchanged; pre-existing untracked
  `docs/Start.md` and `src/server/Tests/CraftingWorldChecks.luau` are untouched.
- **Next:** when Studio work is authorized, verify all result states at desktop,
  tablet and phone sizes; native tap/click, text/dot fitting, layer order, reduced
  motion and solo/party return. Save the authored templates and delete the retired
  GameHUD.ResultOverlay instance. These checks and live teleport/console acceptance
  remain **(verify)**. Source: [QA boundaries](qa/end-of-run-results-2026-10-18.md#decisions-and-boundaries).
- **Open questions:** none for the scoped source implementation. The brief's exact
  height formula is used (tablet 422.4 px), and its simple countdown option replaces
  digit rolling. Sources: [spec](specs/end-of-run-results.md),
  [QA decisions](qa/end-of-run-results-2026-10-18.md#decisions-and-boundaries).

## 2026-10-18 — Claude: results review and Studio playtest

- **Changed:**
  - Reviewed Codex's results build and playtested it in Studio on desktop,
    iPad 6th gen and iPhone 17 Pro.
  - Fixed the cursor. In a won run the mouse stayed locked at the center under
    the panel; the fix is a new `CameraModeController.SetResultsOpen` claim.
  - The visor reticle now hides once `RunState` is Won or Lost. It had sat on
    the stats.
  - All stat rows share one text size (`HUDConfig.RESULTS.ROW_TEXT_SCALE` =
    0.049).
  - Panel height is measured from the HUD ScreenGui.
  - Removed the retired `GameHUD.ResultOverlay` in Studio.
  - Tests updated: the results harness now has 165 assertions, plus a check in
    the hints fixture.

  Sources: [QA report](qa/end-of-run-results-2026-10-18.md#studio-playtest-claude),
  [system note](systems/HUDController.md#end-of-run-results-2026-10-18).
- **Status:** done and committed. Codex (extra high) reviewed these fixes
  read-only and found nothing actionable. Verified in Studio:
  - Lost and Won
  - Saving, Retrying, Ready (party) and Waiting
  - one ready packet per press
  - phone text at 12 px or more

  The artist art loads; an earlier "never loads" reading came from a stale
  Studio session. No asset ids changed.
- **Next:**
  - Save the place, so the `ResultOverlay` removal sticks. After that the
    tolerance code in `SurvivalHUDController.bindGameHUD` can go.
  - Check a real phone tap and the live return and teleport in a real run end.
  - Move to the next screen in [ui/figma-workflow.md](ui/figma-workflow.md).
- **Open questions:** none.

## 2026-10-18 — Claude: Stranded Excavator 05 POI model (live Blender)

- **Changed:**
  - Connected the new MCP for Blender workflow: Blender 4.4.3, add-on
    protocol 13, port 9876. The Poly Haven, Sketchfab and Poly Pizza
    libraries and all `generate_3d` providers are switched off.
  - Built the one late-game POI concept that had no model, the Stranded
    Excavator, live in Blender. Each stage was checked with solid, material
    and EEVEE views before the next began. It uses the Frontier Utility
    palette and 1 unit = 1 stud.
  - Added the brief [assets/stranded-excavator-05.md](assets/stranded-excavator-05.md)
    and the model folder `assets/models/stranded-excavator-05/`: editable
    .blend, build and export scripts, near, dressing and collision exports,
    four renders and `mesh-report.json`.
  - Restyled it after the user asked for "less like it was made up of parts in
    studio" and "a bit more cartoony". v2 keeps the layout and palette:
    - Live Bevel modifiers with harden normals round every edge.
    - The bay, windows, door and vents are rounded boolean cuts.
    - Stripes are painted onto faces instead of glued-on plates.
    - The boom is curved, and the treads, railings and pins are chunky.

    The export now applies modifiers, keeps custom normals and maps each face
    into its own palette tile. v1's render is kept as `preview-v1-blocky.png`.
  - The user said v2 "doesn't really look right". The rounding sat on a
    realistic design, with thin realistic details, a boom smoothed into an
    arch and a muted palette.
  - Built a v3 sample of the cab, arm and bucket in a stylized chunky
    hard-surface direction, keeping the palette: `sample_v3.py`, collection
    `Sample_v3` in the .blend. It has one-segment chamfers, a kinked boom with
    inset two-tone panels, fat hydraulics, a bigger cab with octagonal windows,
    and a faceted bucket. The A/B renders against v2 are
    `compare-v2-vs-v3-front.png` and `compare-v2-vs-v3-side.png`.

  Sources: `assets/models/stranded-excavator-05/README.md`,
  `assets/models/stranded-excavator-05/mesh-report.json`.
  - The user rejected v3 ("ew no") and asked for "a bit more realistic".
    Built a realistic sample of the cab, arm and bucket: `sample_real.py`,
    collection `Sample_Real`. It has:
    - a boom welded from convex sections with flanges, pin bosses and a
      forked tip;
    - side link and H-link, and cylinders with pipes and rod eyes;
    - hose runs with clamps;
    - a bucket with adapters, tips, side cutters, ribs and runners;
    - a guarded cab with inset glass;
    - flat-shaded plate with small bevels.

    It also has a weathered Cycles preview (`set_weathered`). Renders:
    `real-flat-vs-weathered-front.png` and `real-flat-vs-weathered-close.png`.
- **Status:** the exports in the folder are still v2: 32,926 near triangles,
  verified. The realistic sample waits on the user's verdict. It costs about
  33.5k triangles for the cab, arm and bucket alone. The weathered preview is
  only a weak first pass.

  Sample_Real is visible in the saved .blend; v2 and Sample_v3 are excluded,
  and you toggle them in the outliner. The kit gained `Mesh(flat=True)` and
  `use_self` on boolean cuts. No Studio, script or world-generation changes.
- **Next:**
  - If the realistic direction is approved:
    - Cut the triangle cost: fewer cylinder sides, drop washers, simpler
      hoses, or bake small details into normal maps.
    - Decide on textures: flat palette, Roblox materials, or baked
      SurfaceAppearance maps.
    - Rebuild the whole excavator in `build_excavator.py`, then re-export and
      update the README and brief.
  - Get the user's art approval.
  - Make LOD1 and LOD2. They matter more now that the near model is 33k.
  - Import into Studio. Check the scale against the 12.0 × 7.4 bay door, and
    check that Roblox keeps the custom normals. Then
    add the POI contract from [WorldAssetManifest.md](WorldAssetManifest.md):
    `PlacementRoot`, sockets and collision.
- **Open questions:**
  - The bay holds no loot or astronaut yet. What should be salvaged there?
  - Which shield level, 4 or 5? The concept set proposes both.
  - Known risk: the first `look` capture after launching Blender crashed it
    once, inside the NVIDIA driver (`nvoglv64.dll`, RTX 4060). Later captures
    worked. Save before the first capture.

## 2026-10-19 — Claude: HUD readability, aim marker, item tag and info card

- **Changed** (human request: Claude does it, no Codex):
  - **Hunger:** drains slower. Full to empty is 900 s walking (was 600 s),
    and sprinting doubles the drain instead of tripling it.
  - **Notifications:** bigger (1.4x, 22 px minimum; a phone pill was about
    8 px). Timed notices now queue instead of evicting each other, so the
    post-raid burst reads one by one. Clocks start when a notice shows and
    pause while the HUD is hidden, each notice gets enough time to read it,
    and problems go first.
  - **Left key hints:** 1.5x on PC.
  - **Center marker:** not a crosshair any more. A brush dot, and a ring that
    opens and breathes over usable things, tinted green when ready and red
    when blocked. Hit and refusal marks flash. The old teal visor brackets
    are hidden.
  - **Item tag:** pops in above the marker with the item name. Keyboard
    players also get the keys ("[E] Pick Up   [C] Info"), which fixes the
    missing pickup hint for the starting pickaxe and crafted items.
  - **Info card:** redone in the new style. Touch players get "Tap for Info";
    gamepad players a "[Y] Info" pill.
  - Removed the dead old reticle, info and target-label config.

  Sources: [HUD readability pass](systems/HUDController.md#readability-pass-2026-10-19),
  [marker, tag and card](systems/HelmetPresentation.md#aim-marker-item-tag-and-info-card-2026-10-19),
  [hunger](systems/HungerSystem.md#config).
- **Status:** done and committed. Studio check on desktop and iPhone 17 Pro:
  - the pickaxe tag, prompt, ring and info card
  - the idle dot
  - notification and hint sizes
  - a clean console

  Tests: the notification store and view tests were rewritten for the queue,
  the new aim marker suite passes 44 assertions, and the full suite is 46/48
  (the two known failures). Per the request, no Codex: Claude reviewed its own diff.
- **Next:**
  - Play through a real first raid to feel the queued notification burst.
  - Check melee and ranged hit marks and the mining ready tint in play.
  - Tune hunger by feel.
- **Open questions:** whether the hunger rate and marker sizes feel right.

## 2026-10-19 — Claude: smaller ring, smoother pulse, bigger notifications

- **Changed** (human request):
  - The aim ring is smaller: 36 px (was 44).
  - The breathing is smoother: 1.4 s each way up to 1.06x (was 0.85 s and
    1.1x).
  - Mining and hit kicks ease out and back over 0.27 s instead of snapping
    (`HUDConfig.RETICLE.MOTION.PULSE`).
  - Top notifications are 1.5x their size from the readability pass: 2.1x the
    artist's size, 33 px minimum.

  Sources: [marker](systems/HelmetPresentation.md#aim-marker-item-tag-and-info-card-2026-10-19),
  [notifications](systems/HUDController.md#readability-pass-2026-10-19).
- **Status:** done and committed. Checked in Studio:
  - desktop 1364×768: ring 36 px, notification pill 33 px with 30 px text
  - iPhone 17 Pro: pill 33 px with 33 px text, clear of the marker

  Tests: aim marker 47 assertions; notification suites pass.
- **Next:** see the readability pass entry above (a real first raid, combat
  hit marks, hunger by feel).

## 2026-10-19 — Claude: Brush Title loading screen, first-contact copy, notification dot, ring clearance

- **Changed** (human request: Claude does it, no Codex):
  - **Loading screen:** the old "Mission Control" typed-line screen is gone.
    The new one is the **Brush Title** (concept A of three Figma references;
    the human picked A). Two brush lines draw out, then "100 DAYS / ON THE
    MOON" rises over a starfield. A tip is styled like a HUD notification: it
    types, then its green dot bounces in. A brush progress line reads
    "Landing the Shuttle… N%". The exit fades. All motion is engine tweens,
    and reduced motion makes it instant. The bootstrap is unchanged.
  - **First contact copy:** the tutorial said "Defend the Shield!" before any
    shield exists. First contact now says "Fight Off the Aliens!" everywhere
    it showed (HUD objective, cue instruction, opening strip, raid count).
    Later raids still say Defend the Shield.
  - **Notifications:** smaller, 1.75x the artist's size with a 27 px minimum
    (was 2.1x and 33 px). The dot now waits until the text has typed, then
    grows from its center with a Bounce Out tween. A retype hides it again,
    and a Problem blink waits for the pop.
  - **Aim ring:** while a hit mark shows, the ring opens about 1.43x, just
    past the ticks, and closes as the mark fades. The two no longer overlap.
    The scale is derived from where the strokes sit in the art
    (`RETICLE.ART_RADII`).

  Sources:
  [LoadingScreen](systems/LoadingScreen.md),
  [RunOpeningSystem](systems/RunOpeningSystem.md#code),
  [notifications](systems/HUDController.md#readability-pass-2026-10-19),
  [aim marker](systems/HelmetPresentation.md#aim-marker-item-tag-and-info-card-2026-10-19).
- **Status:** done and committed. Studio checks:
  - **Loading screen**, on desktop 1202×641 and iPhone 17 Pro landscape
    749×381: it fits and hands off to the game.
  - **Notification dot**, traced live on a fresh notice: scale 0 through
    all 22 typed characters, then a bounce that lands at 1.0 about 0.4 s
    later.
  - **Ring clearance**: before/after side by side in a live client.

  The console was clean for these modules.

  Tests:
  - new loading screen suite: 209 assertions plus source checks
  - notification view: 317 checks
  - aim marker: 54 assertions
  - presentation and notification source suites pass

  Full suite: 51 of 55 runners pass. Of the 4 failures:
  - `run-generator-upgrade-tests` and `run-placement-tests` are already
    known.
  - `class-shop/run-rules-tests` fails because its fixture lacks
    `FOUNDATION.SETTINGS` for ProfileTemplate.
  - `expedition-integration/run-crafting-discovery-tests` fails because its
    fixture lacks a `HUDNotificationSources` stub.

  The last two also fail at 0f73403, from before this session, so they are
  not from this work.
- **Next:**
  - Play a real first contact to see the new copy, and a melee or ranged
    hit to see the ring open in combat.
  - See a slow device load to watch the tips rotate.
  - Fix the two stale test fixtures above.
- **Open questions:**
  - The old loading screen played "typeSound" while typing. The new one is
    silent, like the HUD. Does the human want a sound back?
  - Do 1.75x notifications feel right?

## 2026-10-19 — Claude: /clean-prompt skill

- **Changed:** added `.claude/skills/clean-prompt/SKILL.md`. It turns
  jumbled notes into short, paste-ready Claude Code prompts: one per
  task, with a reading limit, Codex job size, cheapest check and stop
  point. It doesn't restate AGENTS.md or CLAUDE.md.
- **Status:** done. One dry run on sample notes (sprint bug, raid tuning,
  rescue-helper feature) gave three prompts. Its review found these gaps,
  now fixed: raid work was sized as an easier Codex job, the
  spec-first wording contradicted the no-restating rule, and nothing said
  how to mark parallel prompts. The fixed version has not been re-run.
- **Next:** use it on real notes and tighten whatever it gets wrong.
- **Open questions:** the prompts can tell a small job to skip `DESIGN.md`
  and the index, which overrides AGENTS.md's read-first list. Is that OK?

## 2026-10-19 — Claude (Codex implemented): remove the Organic Processor and carbon

- **Changed:** removed the resource processor and carbon from the game, at
  the human's request (playtest notes, prompt 5). No food replacement was
  added; better food sources come later with POIs.
  - Deleted `OrganicProcessorSystem`, `CarbonMeteoriteSystem`,
    `OrganicProcessorRules`, `OrganicProcessorTests`, and the two system
    notes.
  - Removed `GameConfig.ORGANIC_PROCESSOR`, including `CARBON_METEORITES`,
    the `CarbonCore` item text, and `CarbonCore` from `GameTypes`.
  - Reworded the Coal and `Lunar_MRE` info text.
  - Removed the carbon branches from `MiningSystem` and the processor
    filter from `InteractionController`.
  - Updated the tests and onboarding fixtures, plus `DESIGN.md`,
    `HungerSystem.md`, the index and other notes that linked to the
    removed systems.
  - Kept `Lunar_MRE`: the class food kit still grants it. Also kept the
    V2 ore-region validation, which the legacy runtime publishers still
    use, and the `CarbonaceousMeteoriteField` terrain habitat names.
  - Studio, Game place 114300851838412, edit mode, with undo recorded:
    removed `Workspace.GameMap.CraftArea.Organic_Processor` and
    `ServerStorage.Assets.Resources.Organics`, which held only
    `Carbon_Meteorite`.
- **Saved data:** nothing depended on either. `CarbonCore` couldn't be
  stored in a bracelet, and processor state lasted only for the run
  (removed source). Hunger still gets food from recovered foods, buried
  supplies, POI loot and the class food kit.
- **Status:** code done and committed.
  - The rules tests and the onboarding item-protection (23) and
    pickup-selection (106) tests pass. The search for leftovers finds only
    historical docs and the habitat names.
  - In Play, every system initialized with 0 errors, and the CraftArea
    holds only the Grinder and Fabricator.
  - **Not verified:** a full day. The opening (pickaxes, first contact,
    generator restore) needs real player input, and `execute_luau` gets
    its own module copy, so it can't drive `DayCycle`.
- **Next:**
  - **The human must save the Game place in Studio** so the two
    instance removals persist.
  - Play through Day 1 to day 2 and watch the console.
  - The fabricator-menu build was waiting on this removal and can start
    now.
- **Open questions:** should `Lunar_MRE` stay, given it now comes only
  from the class food kit?

## 2026-10-19 — Claude (Codex implemented the bugs): tutorial arrow and coal counter (night prompt A)

- **Changed** (playtest notes, prompt A; run unattended overnight):
  - **Arrow stayed up at the grinder.** The guidance arrow's occlusion ray
    stopped on loose WorldItems (most likely the coal the player carries)
    and aimed at the grinder's low pivot. It now excludes WorldItems, skips
    nearly transparent parts and also tests the model's bounding-box center
    (`AdaptiveGuidance.targetIsInView`, `FoundationConfig HINTS.OCCLUSION_*`).
  - **Coal counter lagged the grinder.** "COAL n/3" counted only refined
    coal, credited 2 s per piece after processing. It now adds coal the
    grinder has claimed for this player (`GrinderContributorUserId`, not yet
    `OpeningCoalProcessed`), so each piece counts as it goes in and the
    third moves the step on to the fabricator
    (`OpeningLessonRules.GetPendingCoalYield`; `ResolveStep` checks the coal
    total before "carrying"). Pieces in the grinder no longer count as loose
    drops.
  - **Arrow restyle** (Claude): the cyan ring with a thin chevron is now a
    heavy white chevron with a soft shadow and the notification's green dot
    at its tail. It nudges toward the target on a looping tween (off under
    reduced motion). Config: `HINTS.EDGE_CHEVRON_STYLE`.

  Sources: [BraceletOnboardingSystem](systems/BraceletOnboardingSystem.md#code),
  `src/shared/UI/Foundation/AdaptiveGuidance.luau`.
- **Calls made without the human** (each can be reverted alone):
  - Occlusion fix: transparent-part skip and bounding-box test, both in
    `targetIsInView`.
  - Counting pending grinder coal, and moving to the fabricator before
    processing finishes (crafting may fail for a few seconds while the
    grinder works).
  - The arrow design (white chevron, shadow, green dot, nudge).
- **Status:** committed. Tests: rules suites (11) pass, guidance visibility
  17 checks, pending-coal 6 checks, OpeningLessonRules 29, cue tests 396,
  notification-foundation source test.
  - Studio (Game place, Play): the new arrow renders on desktop 1202×641;
    before/after shots in `docs/qa/2026-10-19-night/A-arrow-*.jpg`. Those
    were taken by placing the live chevron by hand, since no cue showed it
    in the opening.
  - **Not verified in play:** the two repros (arrow at the grinder, counter
    per piece) and the phone size. The coal steps need dragging items, and
    MCP mouse clicks start and end the drag at once, so the run couldn't get
    past "Carry the Alien Body to the Generator". The pickaxe and first
    contact (aliens killed by a server script) were passed.
- **Studio-side changes to keep:** none.
- **Next:** play the coal steps on a phone: look at the grinder while
  carrying coal (arrow hides), drop three pieces (3/3 at the third).
- **Open questions:** should the arrow say how far the target is?

## 2026-10-19 — Claude (Codex implemented): loading-screen shooting stars (night prompt D)

- **Changed** (playtest notes, prompt D; run unattended overnight): the two
  brush lines above and below the loading title still draw out from their
  centers, then turn into shooting stars. Each shrinks to a streak with a
  fading tail (UIGradient) and crosses the title band in 0.9 s with a
  slight drop, then pauses 2.7 s and goes again. The top one flies left to
  right, the bottom one right to left, half a cycle later. Reduced motion
  keeps the old still lines. The loops stop on exit and on destroy. Config:
  `HUD.LOADING_SCREEN.SHOOTING_STARS` and `MOTION.SHOOTING_STAR_*`. Source:
  [LoadingScreen](systems/LoadingScreen.md#code).
- **Calls made without the human:** streak length (35% of the line),
  timings, opposite directions, and keeping the intro draw before the loop.
- **Status:** committed. `run-loading-screen-tests.mjs` passes (238
  assertions plus source checks). Studio, Game place Play:
  - A real launch played the new screen and handed off to the game (the
    loading GUI was gone and the run reached CollectPickaxes).
  - A second copy of the view, mounted with slowed timings so a screenshot
    could catch a streak, showed the streaks on desktop 1202×641 and in a
    749×381 phone-size frame
    (`docs/qa/2026-10-19-night/D-loading-*.jpg`; "before" is the old
    still lines). The real timings were traced live: streaks cross about
    250→940 px on desktop.
- **Studio-side changes to keep:** none.
- **Next:** watch a real slow load on a phone.
- **Open questions:** speed and pause length are guesses; tune by eye.

## 2026-10-19 — Claude (Codex implemented): New Day and raid-intro banners (night prompt B)

- **Changed** (playtest notes, prompt B; run unattended overnight): one
  banner component, [HUDBanner](../src/client/UI/HUD/HUDBanner.luau), in
  the new HUD style: a Heavy white title with a soft shadow, a brush line
  that draws out under it, and a subtitle led by the notification dot.
  - **New Day:** "Day N" / "A New Day Begins" with a green accent, at each
    day start and at normal Day 1. It never replays on join; skipped days
    (rescue bonus) show only the latest.
  - **Raid intro:** "The Aliens Are Attacking!" with a red accent. The
    subtitle is "Defend the Shield!", or "Fight Off the Aliens!" for first
    contact (matches a6d68d2). It shows when the raid cutscene reaches its
    first UFO shot (`RaidCutsceneController` now sets
    `HUDBannerRaidShotId`), or when the raid goes Active if this client gets
    no cutscene. A raid banner replaces a day banner.
  - Its own ScreenGui, marked `RaidCutsceneOverlay` so it shows during the
    cinematic; nothing in it takes input. Reduced motion shows it
    instantly. Pure rules in `HUDBannerRules`; config `HUDConfig.BANNER`.
  - Claude's polish after review: the subtitle hugs its dot, and short
    titles get a full-width brush line.

  Sources: [HUDController § Banners](systems/HUDController.md),
  [DayCycle](systems/DayCycle.md), [RaidUFOPresentationSystem](systems/RaidUFOPresentationSystem.md).
- **Calls made without the human:** the copy ("A New Day Begins", "The
  Aliens Are Attacking!"), green/red accents, position at 30% of screen
  height, hold times (day 2.6 s; raid until the camera returns, 4 s max),
  showing Day 1, and the raid-beats-day rule.
- **Status:** committed. Tests: banner rules 25 and view 29 checks;
  notification, day, motion, results, panels, hints, crewmates and the
  rules suites pass.
  - Studio, Game place Play, desktop 1202×641: the day banner and the later
    raid banner showed with the right copy, driven by setting the
    replicated `CurrentDay` / `RaidState` attributes locally on the client
    (`docs/qa/2026-10-19-night/B-*.jpg`). In a real run, the first-contact
    banner fired with "Fight Off the Aliens!" (its labels were present
    after first contact). No console errors from the banner.
  - **Not verified:** the real raid cutscene timing (no raid after first
    contact was reached), and phone and tablet screenshots. By the config,
    a 749×381 phone gets the 30 px title and 16 px subtitle floors.
  - **Day 1→2 check left over from dce1705: still not done.** The run
    could not reach Normal Run: carrying the alien body needs a held click
    and walking at the same time, which the Studio MCP can't do. Then the
    character ran out of oxygen and the run was lost. No errors appeared
    up to RestoreGenerator.
  - The Codex job started and stopped Play in Studio itself without taking
    `.git/studio-lock`.
- **Studio-side changes to keep:** none. (`StudioFastMode` was set on
  Workspace in edit for the test and removed again.)
- **Pre-existing:** "Maximum re-entrancy depth (80) exceeded calling
  task.defer" from `HUDController` (line 201/202) and `TouchJumpController`
  at startup. It was there before this change.
- **Next:** play through a day boundary into a real raid on a phone. Check
  that the raid banner lands on the first UFO shot, and play the day 1→2
  check.
- **Open questions:** should Day 1 get the banner, or only later days?

## 2026-10-19 — Claude (Codex implemented): generator status panel restyle (night prompt C)

- **Changed** (playtest notes, prompt C; run unattended overnight): the
  shield generator's in-world status panel is rebuilt in code in the new
  HUD style. The old one was the Studio `GameHUD.GeneratorPanel` dressed
  by `LunarHUDPresentation`.
  - Same information, same rounding: level, mode (Fuel / Startup /
    Recharge), percent, a progress bar, and the shield status.
  - Look: a dark plate edged top and bottom by the HUD's brush line, Heavy
    white text in Title Case ("Generator", "Lv 02", "Shield Online"), a
    rounded bar (green when online, white while charging, red when
    offline), and the notification dot in green or red before the status.
  - The bar eases 0.25 s and the level pops on change (instant under
    reduced motion). The orbit, anchor and HologramReveal behaviour are
    unchanged.
  - Removed `LunarHUDPresentation.luau` (nothing else used it) and its
    generator art references. `GameHUD.GeneratorPanel` is no longer read
    and may be missing.
  - New: `src/client/UI/GeneratorStatusPanel.luau`,
    `src/shared/Modules/GeneratorPanelRules.luau`, config
    `GameConfig.HUD.GENERATOR_BILLBOARD.STYLE`.

  Source: [ShieldGenerator § Status panel restyle](systems/ShieldGenerator.md).
- **Calls made without the human:**
  - The design. Claude replaced Codex's first version, a stretched
    squiggle backing that read as a blob, plus a hairline bar that didn't
    show.
  - Deleting `LunarHUDPresentation`.
  - Title Case copy instead of the old ALL CAPS.
- **Status:** committed. Tests: 57 rules and 27 view/motion checks, plus
  the HUD and rules suites. Studio, Game place Play:
  - setting the marker attributes locally updated the live panel's labels
    ("Lv 02", "72%", "Shield Online")
  - before/after shots of the panel content
    (`docs/qa/2026-10-19-night/C-generator-*.jpg`)
- **Not verified:** the panel on the real generator in the world, at phone,
  tablet and desktop sizes. Studio screen captures in Play don't show the
  3D view, and the run never reached a powered generator. Because it is a
  SurfaceGui in the world, screen size changes only how far away it reads,
  not its layout. After the last shot, the caption was nudged to stop
  "Recharge" touching the bar; that nudge hasn't been seen.
- **Model swap:** the panel orbits the runtime generator's bounds, so the
  generator-model session's MK1–MK5 swap doesn't affect it.
- **Studio-side changes to keep:** none. `StarterGui.GameHUD.GeneratorPanel`
  can be deleted by the UI artist later; the code no longer needs it.
- **Next:** look at it on the real generator, close up and from the edge of
  the dome, on a phone.
- **Open questions:** should the panel stay in the world, or move to the
  HUD?

## 2026-10-19 — Claude: night code track wrap-up (prompts A–D)

- **Done and committed, one commit each:**
  - A `d8a50ce`: tutorial arrow fix, coal counter, arrow restyle
  - D `4fcb527`: loading-screen shooting stars
  - B `4e645e7`: New Day and raid-intro banners
  - C `7db4121`: generator panel restyle

  Each one's entry above lists the calls made without the human.
- **Status, by what still needs a human playtest:**
  - A: the two repros in play (arrow hides at the grinder; counter goes
    1/2/3 per piece) and the phone size.
  - B: the raid banner landing on the real first UFO shot, phone and tablet
    sizes, and the day 1→2 check from dce1705.
  - C: the panel on the real generator in the world.
  - D: a real slow load on a phone.
- **Blocker for unattended playtests:** past RestoreGenerator, the opening
  needs carrying an item, which takes a held click while walking. The Studio
  MCP runs input calls one after another, so it can't do both. Pickup
  (aim, then E) and first contact (aliens killed by a server script) work.
  A small Studio-only debug hook to finish the opening would unblock
  future night runs (needs the human's OK).
- **Next steps:**
  1. Play one run on a phone through the coal steps, a day boundary and a
     raid. That covers every "not verified" item above.
  2. Tune the timings by eye: shooting stars, banner hold, arrow nudge.
- **Open questions:** collected in each entry above (Day 1 banner, arrow
  distance label, panel in the world or on the HUD, star speed).

## 2026-10-20 — Claude (workflow: Codex implemented, Claude agents reviewed): Studio debug hook

- **Changed** (human approved the spec in chat and asked for it built
  tonight, on ultracode): built
  [StudioDebugHook](systems/StudioDebugHook.md) from the
  [approved spec](specs/studio-opening-skip.md).
  - A Studio-only server System, driven by Workspace attributes:
    `SkipOpening`, `SkipOpening:RestoreGenerator`, `EndDay`,
    `JumpToDay:<n>`, `StartRaid[:<index>]`.
  - It goes through the real paths: ground pickaxe pickup, crediting
    `EnemySystem.Damage` kills, a real drag and release of each fuel corpse
    onto the intake, and the real DayCycle loop and RaidDirector `startRaid`.
  - Gated on `IsStudio()` plus `StudioFastMode`, with no remotes.
  - Small gated helpers on DayCycle and RaidDirector, plus a read-only
    `ShieldGenerator.GetFuelIntakeCFrame`.
  - Parser and offline runtime tests are in the default rules runner.
  - A short "Studio debug hook" section in AGENTS.md.
- **How it was built:** a workflow.
  - 5 readers mapped the real code, finding 72 places where the spec didn't
    match it.
  - Codex implemented, and corrected the spec where the code disagreed.
    Real corpse pickup, not a teleport. Fuel only until level 1. Rejections
    also bump the revision.
  - 5 reviewers each looked for one kind of problem, and 3 skeptics checked
    each finding. Two rounds confirmed 4 + 4 findings; all fixed.
  - Claude trimmed the AGENTS.md section.
- **Calls made without the human:** the spec's open questions were taken as
  recommended. That means no `DeliverCoal`, fast-mode raid timings, and
  ground pickaxes consumed.
- **Status:** committed. Tests: parser 83, offline runtime 97, all rules
  suites, and StyLua.
  - Studio run: see
    [StudioDebugHook § Studio check](systems/StudioDebugHook.md#studio-check-claude-2026-10-20).
    SkipOpening, EndDay, JumpToDay:20, StartRaid and the rejections all
    worked.
  - Two night-run checks are now closed:
    - **day 1→2 from `dce1705`:** real boundaries crossed with a clean
      console
    - **B's banners:** "Day 2 / A New Day Begins" and the raid-intro banner
      on a hook-started raid
  - **Still open:**
    - A's coal counter per piece. The nearest coal node was about 100
      studs from the grinder, so it needs a carry the MCP can't do. A
      `DeliverCoal` verb (spec open question 2) would close it.
    - Screenshots: Studio screen captures timed out all night.
    - Which trigger fired the raid banner.
    - Phone sizes.
- **Studio-side changes to keep:** none. `StudioFastMode` was removed from
  Workspace in edit after testing.
- **Next:** decide on `DeliverCoal`, then use it to close A's repros.
- **Open questions:** Team Test `IsStudio()` behaviour (verify).

## 2026-10-20 — Claude (+ Codex): shield generator remake, MK1–MK5 (night step 1)

- **Changed:**
  - New shield generator models for all five levels, built in headless
    Blender by Codex from generated reference images. Each level has its
    own folder, build script, FBX/GLB/blend export, `pivots.json`
    (animatable parts) and comparison against its references.
    Brief: [shield-generator](assets/shield-generator.md).
  - How the look was chosen (human, 2026-10-19): the human turned down a
    first Blender sample, then asked for six-view reference images that
    "could look like in Studio and not super AI". They approved MK1's
    views, then a five-level lineup after asking for "more dramatic"
    steps, and asked that MK4's core be as big and bright as MK3's.
  - `tools/model-install/`: an install tool (Codex) that turns the
    human's native FBX imports into the five templates. It keeps the
    `GeneratorRoot` contract, backs up the old templates, swaps
    `GameMap.Generator.Visual`, and writes animation pivots. It can
    restore and verify.
  - [ShieldGenerator](systems/ShieldGenerator.md#models-remake-in-progress-2026-10-20)
    now has a Models section.
- **Calls made without the human** (the overnight plan delegated approval
  stops; each one can be reverted on its own):
  - MK1 depth follows the master and side views, not the square top view.
    That overrides the human's earlier "square footprint" pick, which I
    had recommended. Side IoU went from 0.67 to 0.94.
  - Sizes: MK1 is 10 studs wide and 8.85 tall; the old one was 11.8 tall.
    MK2–MK5 heights keep the lineup's ratios: 9.67, 11.03, 12.15 and
    18.08 studs. Each build script has one `MODEL_SCALE`.
  - Accepted MK2 and MK3 as built.
  - MK4: ran one fix pass and accepted it, because the master view
    improved from 0.69 to 0.82. Its front and side views got worse: the
    references disagree on how its rings sit.
  - MK5: rejected its fix pass (the master view went from 0.82 to 0.73)
    and rebuilt the earlier version (`mk5/rejected-fixpass/`).
  - Fixed one bug in the install-spec builder myself: grouped parts may
    each describe their own motion.
  - Committed only the curated files. These stay on disk, untracked:
    intermediate passes, masks, render and beauty frames, and the
    image-generation attempts.
- **Status:** models done; **not in Studio**.
  - Script import isn't possible. `AssetImportService` isn't exposed to
    the MCP. Meshes made from an EditableMesh have no MeshId, so they
    aren't saved with the place (checked in Studio).
  - The install tool's stand-in mode was not run in Studio. Its command is
    43–125 KB and has to be pasted whole. A temporary synced module in
    `src/` was blocked.
  - Charging/upgrading with the new art and the in-game screenshot are
    still to do.
- **Studio-side changes to keep:** none. A temporary preview folder
  (`Workspace._TmpGenPreview_Claude`) was created and deleted in edit.
- **Next:**
  1. **Human:** native File → Import 3D of the five FBX files, with the
     settings in `tools/model-install/README.md`.
  2. **Agent:** run `python -B tools/model-install/build_generator_install_spec.py`,
     then the generated install command. Playtest fuel and upgrades
     (`StudioDebugHook` can skip the opening), and take an in-game
     screenshot.
  3. Export the templates as `.rbxm` into the repo, like the other native
     assets.
- **Open questions:**
  - Is MK1 at 8.85 studs tall too short next to the old 11.8?
  - Should MK4's rings follow the front view rather than the master?
  - Should concept PNGs move to Git LFS? This commit adds about 50 MB of
    reference views.

## 2026-10-20 — Claude: lobby place recovered from a game Rojo sync

- **Changed:**
  - The lobby place (92212675925524) had been synced from the game's Rojo
    (`default.project.json`, port 34872). That gave block avatars
    (`LoadCharacterAppearance=false`). It also left a stale pre-`22b6436`
    game `LoadingScreen` in `ReplicatedFirst`, which hit nil at line 78 on
    the removed loading lines.
  - In Studio, I moved 21 game-only instances into
    `ServerStorage.GameSyncLeftovers_20261020` and set
    `LoadCharacterAppearance` back to true, as one undo step.
  - [lobby.project.json](../lobby.project.json) now sets
    `LoadCharacterAppearance = true` and clears `ReplicatedFirst`, so a
    lobby re-sync fixes both.
  - Notes are in [LobbyRuntime](systems/LobbyRuntime.md).
- **Status:** done. A lobby playtest loaded the avatar (2 accessories,
  2 clothing) with no LoadingScreen error. The remaining asset warnings
  are the user's fedora texture (128154785) and 203785492, which was in
  the original log and isn't in the repo.
- **Next:** the human saves or publishes the lobby place. Delete the
  quarantine folder once nothing is missing.
- **Open questions:** the game project's `$ignoreUnknownInstances: false`
  on ServerScriptService, StarterPlayerScripts and StarterCharacterScripts
  would have deleted any Studio-only lobby scripts there. The lobby's
  StarterCharacterScripts is now empty. If it used to hold something,
  restore it from version history (verify).

## 2026-10-20 — Claude (workflow: Codex implemented, Claude agents reviewed): DeliverCoal on the Studio debug hook

- **Changed** (human approved in chat: "Yes, add a DeliverCoal command to
  the debug hook ... and use it to test the coal counter"):
  - `DeliverCoal` and `DeliverCoal:<n>` (1–10 pieces) on
    [StudioDebugHook](systems/StudioDebugHook.md). For each piece it takes a
    loose coal piece, or mines one through a new gated
    `MiningSystem.StudioMineNode`. That uses the same accepted-hit code as a
    `MiningRequest`, skipping only the aim and reach checks.
  - It carries the piece through the real `TryBeginDrag`/`EndDrag` to the
    grinder's open front, using a new read-only
    `GrinderSystem.GetCaptureCFrame`. It then waits for the grinder's own
    claim and processing, and pauses 1 s.
  - `MiningSystem`'s request handler was split into
    `reserveMiningSwing`/`resolveTargetNode`/`applyAcceptedHit`, keeping
    the same check order and reject reasons.
  - Spec addendum: [studio-opening-skip.md](specs/studio-opening-skip.md).
  - Built by a workflow: 3 code readers, a Codex build, two review rounds
    (4 reviewers, 3 skeptics per finding), 3 + 4 confirmed findings fixed.
    The fixes were the carry stand point at the tray's open front, plus
    test gaps found by mutation checks.
- **Calls made without the human:**
  - piece cap 10, gap 1 s, carry standoff 6 studs
  - mining one piece per delivered piece, rather than leaving loose
    pieces on the ground
- **Status:** committed. Tests: rules runner (parser 103, hook runtime
  546), grinder 293, first-raid actions 88, opening-coal yield 48,
  bracelet onboarding 61, guidance targets 23, all passing; StyLua clean.
  - Studio: coal 0→1→3→4 through three real mine-carry-grind cycles, and
    the step moved to Craft Bracelet. See
    [StudioDebugHook § DeliverCoal Studio check](systems/StudioDebugHook.md#delivercoal-studio-check-claude-2026-10-20).
- **Finding (A's coal counter, not fixed):** the guidance step lags
  2–3 s after each refine. `FoundationApp` blocks AdaptiveGuidance while a
  personal notice shows, and "+N Coal Refined" is one. So even with
  pending coal counted (`d8a50ce`), the objective can stay on the old step
  until the notice clears. This most likely explains the human's "still
  says pick up loose pieces after the third". Proposed fix: keep guidance
  updating during refined-material notices. Waiting on the human.
- **Studio-side changes to keep (human must save the Game place):**
  - Play failed in `RaidDirector.Init`: "Spawn_04 must be above
    sufficiently flat navigable ground". Raw imported models at the
    Workspace root (Fabricator 1300 studs wide, Grinder,
    Shield_Generator_MK1–MK5, all with `RBX_ReimportId`), left by the
    model session, sat over the raid spawn markers.
  - Claude moved them to `ServerStorage.ImportLeftovers_20261020` (one
    undo step). Save to keep that, or delete the folder once the model
    session confirms nothing needs them.
  - `StudioFastMode` was removed after testing.
- **Other errors seen, not this change:** the client's
  `FabricatorMenuView:167` raises "Enum.Font.Unknown can't be passed to
  TextService:GetTextSize()" during CraftingUIController init (fabricator
  menu work, `859a700`).
- **Next:** decide on the guidance-block fix for the coal counter. Fix
  the FabricatorMenuView font error (fabricator menu session).

## 2026-10-20 — Claude: tutorial guidance no longer freezes during "+N Coal Refined" notices

- **Changed** (human: "keep the tutorial guidance updating while a
  refined-material notice is showing, then retest the coal counter with
  DeliverCoal"):
  - [FoundationApp](../src/shared/UI/Foundation/FoundationApp.luau)
    paused AdaptiveGuidance whenever a personal opening notice was active
    (`blocked = adaptiveBlocked or personalNoticeVisible`). That pause is
    left over from the old HUD; the notice text is no longer drawn
    anywhere.
  - Refined-material notices now enter that queue with
    `blocksGuidance = false`. Queue order, display time,
    `primaryNoticeBusy` and `FoundationPrimaryNoticeVisible` are
    unchanged, and every other personal notice still pauses guidance.
  - Source: [BraceletOnboardingSystem note](systems/BraceletOnboardingSystem.md).
- **Status:** committed.
  - Tests: `run-drag-acceptance-tests` 286 (new checks: the hook's flag,
    and the production `blocked` expression), plus notification-foundation,
    presentation, notification and guidance-target runners. Both
    mutations (the old expression, and refined notices blocking) are
    caught. Codex reviewed it: production change clean; its one test gap
    is fixed.
  - Studio, Game place, `SkipOpening` then `DeliverCoal:3` on day 1 with
    no raid: coal 1→3. The objective became "Craft a Tier 1 Storage
    Bracelet!" while "+2 Coal Refined (3 Total)" was still showing, about
    1.3 s after coal reached 3 (the HUD row swap). Before this, it stayed
    on "Mine Coal…" until the notice cleared.
  - An earlier attempt was confounded: fast mode had reached day 4, with
    a raid active, and raids pause guidance by design. `DeliverCoal`
    also returns `MachinesNotReady` for about 2 s right after
    `SkipOpening`.
- **Not verified:** the "Coal n/3" text. It only shows while loose
  pieces lie on the ground or one is carried, and `DeliverCoal` leaves
  none. That needs a hand playtest: mine a node that drops several
  pieces, then carry them in one by one.
- **Studio-side changes to keep:** none new. The
  `ServerStorage.ImportLeftovers_20261020` quarantine from the
  DeliverCoal entry still needs a save to persist.
- **Next:** a phone playtest of the coal steps with several loose pieces.

## 2026-10-20 — Claude (+ Codex): fabricator, grinder, arm animation and fabricator menu (night steps 2–4)

- **Changed:**
  - Remade fabricator (arm rig, 20 animated groups) and ore grinder models,
    from reference images in the generator's style (`bcdd150`, `1574e6a`;
    briefs [fabricator](assets/fabricator.md), [grinder](assets/grinder.md)).
  - Craft arm animation: `FabricatorArmRig` + `FabricatorArmController`; the
    server stamps `CraftAnimStartedAt` / `CraftAnimSeconds` (`cb42a3b`,
    [spec](specs/fabricator-arm-animation.md)).
  - Camp machine installer in `tools/model-install/` and the 100× native
    import scale fix (`3272071`). The human imported both FBX files and ran it.
  - Fabricator menu: rules (`3e8dfa9`), camera and item preview (`a709506`),
    view and motion (`859a700`), FontFace crash fix (`f6daced`). The human
    rejected three Codex reference directions ("they all look really bland"),
    so Claude designed the screen in Figma; the human approved it ("Approved.
    Build this menu in the game and fix the camera and UI loading.").
    Codex built it in code as `FabricatorMenuLayout` with filters and a status
    pill (`29d99a2`). Notes: [FabricatorMenu](systems/FabricatorMenu.md).
  - Camera bug ("the camera is inside the crafting part"): `FabricatorMarker`
    looks at the machine, but the code treated its LookVector as the machine's
    front, so the camera went behind it and the visibility guard pulled it into
    the body. `GetMarkerDirection` reverses it (`29d99a2`).
  - Playtest fixes (`911f155`): the arm controller cached absolute rest poses
    before map generation lifts the camp ~29.5 studs, so a craft left the arms
    underground; rests are now pivot-relative. Menu camera distance 11–14
    studs so the whole machine shows like the design; desktop details body
    ends at the footer so the shared-materials hint isn't clipped.
- **Calls made without the human:** accepted the fabricator and grinder
  reference sets and their fix passes; Rifle Battery uses the bracelet icon
  and locks show plain `LV n` (Codex; neither Recharge icon nor 🔒 glyph was
  checked); camera distance 11–14 (the design shows the whole machine, the
  approved spec said fit the item); moved the hand-copied
  `StarterGui.FabricatorUI` to `ServerStorage.ModelBackups.FabricatorUI_ClassUICopy_2026_10_20`.
- **Status:** done and playtested on the desktop-size Studio viewport
  (1202×608), fast mode + `SkipOpening` + `DeliverCoal:2`: the menu builds and
  opens, the camera sits on the marker side (dot 0.998), Craft makes the T1
  bracelet, the arms animate and return to rest, and there are no crafting,
  menu or arm errors. Then, with the human switching Studio's device
  emulator: phone matched the approved frame after moving the material dot
  next to its value (`cb4b373`); tablet (4:3) hid the machine behind the
  panels, fixed by scaling metrics by the tighter dimension and stepping the
  camera back on narrower screens (see [FabricatorMenu](systems/FabricatorMenu.md)).
  **Not checked:** real touch input, gamepad, reduced motion, sounds.
  Tests: rules, fabricator-menu, crafting and discovery runners pass;
  24 arm-controller runtime checks, 30 camera checks.
- **Studio-side changes:** saved by the human after the camp install. Since
  then only `Workspace.StudioFastMode = true` (Studio-only flag) was set in
  Edit. Opening the prompt in tests needs the camera turned toward the console;
  each `execute_luau` makes the MCP reset the camera to Custom, which can
  close the menu.
- **Next:**
  1. Spec step 5: retire the hologram fallback.
  2. A real Rifle Battery icon and a lock glyph that renders in Inter.
  3. A touch playtest on a real phone.
- **Open questions:**
  - About 84 MB of untracked image-generation attempts sit in
    `assets/concepts/fabricator-2026-10-19/`, `grinder-2026-10-19/` and the
    rejected A/B/C menu mockups. Keep them out of git, or delete them?
  - Pre-existing warnings seen in every Play: `GeneratorAmbienceController`
    can't find `GeneratorVisualAnchor`, and HUDController line 202 re-entrancy
    (code-track's HUD work).

## 2026-10-20 — Claude (+ Codex): retire the hologram crafting UI (fabricator menu spec step 5)

- **Changed:**
  - `CraftingUIController` lost its legacy `ResourceMatrixHologramUI` path
    and the build-failure fallback to it (2,506 → ~500 lines). If
    `FabricatorUI` fails to build or bind, it now cleans up, warns once and
    sends Exit for every session it is put in.
  - `CraftingFlowController` lost the hologram-only branches (hologram
    lookup, SurfaceGui `AlwaysOnTop`, ScreenGui parallax); the flow's exit
    button now shows only in the Output stage.
  - `CraftingFlowSystem` (server) gates sessions on
    `GameMap.Cams.FabricatorMarker` instead of `CraftingUIMarker`.
  - `TutorialGuidance` focus now targets the menu (`CraftB` when the
    recipe's row is selected, else the row); it had found nothing since the
    menu rebuild.
  - Removed unused `GameConfig.CRAFTING` keys; kept the flow/sound keys,
    `OPEN_GLITCH_KEYFRAMES` (generator billboard) and `PREVIEW` minus
    `PADDING` (hotbar item viewports).
  - Camp installer builder/verifier no longer use `CraftingUIMarker`; the
    recorded `camp-install-spec.json` is unchanged so its `specId` still
    matches the installed folder.
  - Tests retargeted (init routing, guidance targeting, exit presenter,
    discovery naming via `FabricatorMenuRules`). Docs:
    [FabricatorMenu](systems/FabricatorMenu.md#hologram-retired-2026-10-20),
    [CraftingFlowSystem](systems/CraftingFlowSystem.md),
    [CraftingSystem](systems/CraftingSystem.md), DESIGN crafting lines,
    spec step 5 marked done.
- **Process:** Codex did the first pass and stalled mid-job (no output for
  30+ minutes, process gone); Claude finished the config audit, tests and
  docs.
- **Status:** done. Rules, fabricator-menu (558/292/47/5), crafting and
  discovery suites pass; `stylua src` clean; strict `luau-lsp` shows no
  diagnostics in the two controllers or the server system. Studio playtest
  (fast mode, `SkipOpening`, `DeliverCoal:2`): the menu opens, crafts the
  T1 bracelet, shows the Output-stage exit, and Q cleans up. The first
  playtest caught `HotbarItemPreview` reading the removed `CRAFTING.PREVIEW`
  (HUDController init failed); restored before commit.
- **Studio-side, for the human:** delete `StarterGui.ResourceMatrixHologramUI`
  and `GameMap.Cams.CraftingUIMarker` (dev place, then published);
  `GameMap.CraftArea.DisplayPlane` is probably the hologram's screen
  (verify). Agents made no Studio edits.
- **Next:**
  1. Human deletes the Studio leftovers above.
  2. Tutorial guidance focus on the menu was tested offline only; check it
     in a real tutorial run.
  3. A real Rifle Battery icon, a lock glyph, and a phone touch playtest
     (carried over).


## 2026-10-20 - Codex - Raid banner typewriter

- **Changed:** raid-only grapheme reveal on the existing title/shadow pair,
  synchronized left-to-right brush clipping, followed by subtitle fade/dot bounce;
  configured at 30 graphemes/second with Linear/Out brush easing. Added cancellation,
  repeat, Unicode and day-regression coverage. Sources:
  [HUDBanner](../src/client/UI/HUD/HUDBanner.luau),
  [HUDConfig](../src/shared/Config/HUDConfig.luau),
  [view tests](../tools/hud/banner-view-tests.luau),
  [HUD note](systems/HUDController.md#raid-title-typing-2026-10-20).
- **Status:** committed after Claude's review. Review change: a banner that fades
  out mid-typing keeps the text typed so far instead of jumping to the full title.
  Studio playtest (dev place, fast mode): the first-contact and a later raid
  banner typed in grapheme by grapheme with the underline drawing left to
  right; a fast-mode shot that ended mid-typing froze the text while fading;
  Day banners stayed centre-out.
  Banner runner passes 25 rules/251 view checks; crewmates, day, hints, motion,
  notification, panels and results runners pass. Touched-file StyLua passes.
  Fresh-sourcemap strict analysis has no new HUDBanner diagnostics; seven existing
  enum lookup diagnostics remain, confirmed against HEAD with the same setup.
- **Next:** (verify) native phone/tablet/desktop rendering, crisp glyphs, brush
  clipping and raid camera synchronization. Announcement rules and the other
  job's guidance/config/onboarding/server-test files were untouched.

## 2026-10-20 - Codex - Tutorial arrows and neutral interaction highlights

- **Changed:** first-contact raid guidance removed in every state; later raids keep their existing marker/hysteresis. Added up to six shared-style chevrons over selected-node loose coal, with immediate state invalidation, one render connection, existing edge fallback and reduced-motion cleanup. Interaction/guidance colors specified in the user brief are white; state colors are preserved. Sources and per-file summaries: [Foundation UI verification](systems/FoundationUIController.md#tutorial-presentation-verification-2026-10-20), [raid note](systems/RaidDirector.md#guidance-presentation-2026-10-20).
- **Status:** implementation and all named offline acceptance runners pass; 25 raid / 29 color / 396 cue cases and 58 production-arrow cases. Touched-file formatting passes and fresh-sourcemap strict analysis has no new diagnostics (one existing AdaptiveGuidance telemetry dependency diagnostic remains). Separate read-only review found no actionable issues; Claude reviewed the diff and re-ran the suites. Committed. Studio playtest: no raid marker in any first-contact state (before, it showed from Cinematic to Cleared); four stand-in coal pieces (client-side WorldItems on the selected node) each got a down chevron and a white highlight; a destroyed or grabbed piece lost its arrow within two frames; carrying one switched the step to the grinder and the arrows unmounted.
- **Open issues:** wider sweep is 43/48; class-shop controller/profile, HUD settings-client/touch-buttons, and onboarding generator-upgrade harnesses also fail against HEAD. Full commands/reasons are in the linked verification note. Claude then pointed the legacy, unmounted TutorialGuidance target Highlight and focus-ring stroke at the same white token (its caption badges keep the old style). HUDBanner/HUDConfig/banner tests and Fabricator/Crafting-owned files were untouched.
- **Next:** (verify) native phone/tablet/desktop arrows, moving bounds, pickup/grind cleanup, reduced motion, absence of all first-contact markers, and later-raid clamping. Repair the pre-existing harness doubles/extraction separately. Tutorial steps, objectives, telemetry, notifications and progression remain unchanged.

## 2026-10-20 - Codex - Approved fabricator HUD rebuild

- **Changed:** replaced paper/class-shop art with configured HUD primitives and
  existing pills/brushes; added phone/tablet/desktop interpolation, safe scroll
  padding, centered cards and tween ownership, automatic descriptions, bounded
  names, inline input hints, and matching Output exit/notification surfaces.
  Preserved rules outputs, controller API/packets, tutorial names, selection,
  filters and server authority. Sources and verification:
  [FabricatorMenu](systems/FabricatorMenu.md),
  [approved spec](specs/fabricator-hud-menu.md).
- **Status:** committed after Claude's review and a Studio playtest. Review
  changes: the Output-stage exit moved off the HUD hotbar (bottom-right on
  desktop/gamepad, above the hotbar on touch), Title Case keeps "of"/"to"
  lower case, and a selected locked/out-of-stock row stays readable. Studio
  (1365×768, plus 844×390 and 1024×768 by resizing `FabricatorUI.Main`): menu
  opens in the approved style, borders whole, filters on one line, E crafts,
  `[Q] Exit` shows in the Output stage and Q exits; no fabricator errors.
  Offline: 675 view / 280 controller / 47 init / 41 flow / 934 layout-motion
  checks plus rules, crafting, discovery and guidance runners.
- **Next:** (verify) real touch and gamepad input, hover feedback, reduced
  motion and sounds, a real phone's safe insets; the Lunar Bracelet T3 icon
  draws nothing visible (art). Unrelated touch-buttons and generator-upgrade
  harness failures predate this change.

## 2026-10-20 - Claude - Offline harness repair

- **Changed:** test harnesses only; no product code. Config tables these
  harnesses load now build colors with `Color3.new` (the GameConfig.HUD
  generator billboard and the FoundationConfig edge chevron), so the engine
  doubles in [run-touch-buttons-tests.mjs](../tools/hud/run-touch-buttons-tests.mjs),
  [settings-client-tests.luau](../tools/hud/settings-client-tests.luau) and
  [profile-tests.luau](../tools/class-shop/profile-tests.luau) (shared by the
  class-shop controller runner) gained `Color3.new`.
  [run-generator-upgrade-tests.mjs](../tools/onboarding/run-generator-upgrade-tests.mjs)
  slices `getStartedAt` through `getStage` up to whichever function follows,
  instead of ending at the removed `readEnabled`. Its boundary error now names
  the marker that is actually missing; it used to blame `getStartedAt`, which
  misled earlier notes. [run-placement-tests.mjs](../tools/onboarding/run-placement-tests.mjs)
  gained the `InteractionController._pickupRaycastFilter` table the client
  raycast filter has read since `594e61e`.
- **Status:** done. All 58 `tools/**/run-*.mjs` runners pass offline (each run
  as `node <runner>` from the repo root, after the fixes below): the five
  that failed on HEAD, plus placement, which
  [HUDController](systems/HUDController.md) had also recorded as failing. No
  product bug was exposed; every failure was a stale double or source
  boundary. Corrected the failure notes in
  [FoundationUIController](systems/FoundationUIController.md),
  [FabricatorMenu](systems/FabricatorMenu.md) and HUDController.
- **Next:** nothing for these harnesses. Text-slicing runners still break when
  a sliced function's neighbour is renamed; ending a slice at the next
  function, as the generator-upgrade helper does, avoids that.

## 2026-10-21 - Codex - POI supply caches

- **Changed:** implemented the [approved supply-cache spec](specs/poi-supply-caches.md):
  shared catalog and pure roll/arc rules, server-owned prompts/opening/party
  rewards/capacity retries/cleanup, and tagged client lid/status presentation.
  All eight POI types now select one cache at Loot_01. Enemy, consumable and
  astronaut tables were preserved; GameConfig gained only the CacheCatalog
  require and CACHES export. Sources:
  [LootCacheSystem](systems/LootCacheSystem.md),
  [POILootSystem](systems/POILootSystem.md).
- **Status:** source implementation complete, uncommitted as requested. No
  Studio actions. The named rules command passes CacheLootRulesTests 863,
  ExpeditionLootTests 33 and POIExpansionTests 1860; the full default
  [rules runner](../tools/expedition-integration/run-rules-tests.mjs) also
  passes, including the updated battery guarantee check. Temporary offline
  [lifecycle tests](../tmp/supply-caches/run-runtime-tests.mjs) pass 41 checks
  against production server/client source. StyLua passes all touched Luau;
  the shared catalogs were checked without reformatting. New server/client
  files and shared rules have no diagnostics with a fresh sourcemap; 92
  unique dependency diagnostics match an isolated HEAD baseline. Evidence:
  [typecheck output](../tmp/supply-caches/typecheck-fresh.txt),
  [baseline](../tmp/supply-caches/typecheck-baseline.txt).
  Independent read-only review found no actionable defects.
- **Next:** (verify) install/confirm the Studio-owned SupplyCache template,
  then run the [native acceptance checks](specs/poi-supply-caches.md#playtest-acceptance-checks),
  including touch, grounding/hinges, two-player opening, late joins and real
  capacity recovery. The authored asset and native behavior remain unverified.
- **Decisions:** unspecified weights default to 1 per pool item; cyan/sand
  colors and pulse brightness live in [CacheCatalog](../src/shared/Config/CacheCatalog.luau).
  The existing [RifleBatteryCraftingTests](../src/server/Tests/RifleBatteryCraftingTests.luau)
  assertion now follows the guaranteed battery inside ExpeditionCache.

## 2026-10-21 - Claude - Overnight: V4 POI art, supply caches, three alien types

- **Changed (one-shot delegation, the human asleep):** three specs written and
  approved by the agent ([poi-remodel](specs/poi-remodel.md),
  [poi-supply-caches](specs/poi-supply-caches.md),
  [alien-rigs](specs/alien-rigs.md)), then implemented.
  - **POI art V4:** a Blender kit (`assets/models/poi-kit/poi_kit.py`,
    `build_common.py`) and eight site builds in `assets/models/poi-v4/`
    in the camp-machine style; every V3 socket kept
    (`socket-baseline-2026-10-21.json`); FBX/GLB exported with round-trip
    checks. Numbers per site in the [poi-v4 brief](assets/poi-v4.md).
    Claude built the cargo lander; Codex built the other seven from brief
    files. Installer: `tools/model-install/build_poi_install_spec.py`,
    `install/verify/restore_pois.luau` (Codex, reviewed); Rojo no longer
    maps the POI or `ExpeditionPOILODs` RBXMs
    ([WorldAssetManifest](WorldAssetManifest.md#superseded-by-v4-art-2026-10-21)).
  - **Supply caches:** [LootCacheSystem](systems/LootCacheSystem.md),
    `CacheCatalog`, `CacheLootRules`, `LootCacheController`, cache spawn
    kind in [POILootSystem](systems/POILootSystem.md), the chest model
    (`assets/models/supply-cache/`, [brief](assets/supply-cache.md)) and its
    installer. Codex implemented the systems; Claude reviewed and fixed the
    client tween target.
  - **Aliens:** Scythe/Brute/Lancer rigs (`assets/models/aliens/`,
    [brief](assets/aliens.md)), `BruteAlien` type and raid schedule in
    `GameConfig`, `AuthoredPart` equipment with a `Muzzle` for the rifle in
    `EnemyFactory`, Brute sockets in `POICatalog`, the rig installer, and
    notes in [EnemySystem](systems/EnemySystem.md) and
    [RaidDirector](systems/RaidDirector.md).
  - **Studio hook:** `AddFuel:<n>` and `OpenCache` commands
    ([StudioDebugHook](systems/StudioDebugHook.md)).
  - Docs: [DESIGN.md](DESIGN.md) (POI/cache paragraph, Brute, raid table,
    rig note), [MAP_GENERATION](MAP_GENERATION.md#poi-prefab-contract),
    [POIEncounterSystem](systems/POIEncounterSystem.md) (no LOD tiers),
    installer README sections for enemies, cache and POIs, index.
- **Status:** committed in six focused commits; **nothing is in Studio
  yet**. Offline: all 20 rules suites pass (`run-rules-tests.mjs`, incl.
  CacheLootRulesTests 863, StudioDebugCommandRulesTests 127, hook runtime
  546, ExpeditionIntegrationTests 72); POI builder tests 9/9; `stylua`
  clean; `luau-lsp` shows no diagnostics in touched files (the two in
  `RifleBatteryCraftingTests` lines 16/20 predate this work). Studio fast
  mode with **stand-in** rigs and cache (dev place, unsaved): no
  EnemyFactory/EnemySystem/LootCacheSystem warnings at init; Sword and
  Rifle aliens animate on the new rigs, the Lancer fires from the cannon
  muzzle, a Brute deploys in Escalation wave 3 and attacks the shield;
  `AddFuel:150` reaches generator level 2; three caches spawn Sealed;
  `OpenCache` opens one (state Open, prompt removed, 15 StarDust pending,
  RationBar + Battery + Coal_Chunk on the arc, light off, strip sand).
  POI installer dry runs in Edit mode: cargo lander inline spec and the
  chunked two-site spec (Crimson anomaly, mass driver) all install,
  verify PASS and restore cleanly; the original V3 templates are back in
  place and the loader folder is removed. The dev place still holds the
  unsaved enemy and cache stand-ins
  (`EnemyRigInstaller = Enemies_2026_10_21_v1`,
  `SupplyCacheInstaller = SupplyCache_2026_10_21_v1`; originals in
  `ServerStorage.ModelBackups.Enemies_Pre2026_10_21`).
- **Next (human, morning):** 1. In the dev place, File → Import 3D each FBX
  with separate named MeshParts, no merging, studs, no rig:
  `assets/models/aliens/Alien_Scythe.fbx`, `Alien_Brute.fbx`,
  `Alien_Lancer.fbx` (top-level Models `Alien_Scythe`, `Alien_Brute`,
  `Alien_Lancer`), `assets/models/supply-cache/SupplyCache.fbx`
  (`SupplyCache`), and `assets/models/poi-v4/<slug>/<POIId>.fbx` (Models
  named `<POIId>`). 2. Set `MODE = "import"` in `install_enemies.luau` and
  `install_cache.luau`, rebuild all three specs, then run the commands in
  `tools/model-install/out/manifest.json` order (enemies, cache, then the
  POI loader, install, verify, cleanup). 3. Save the place; the stand-ins
  are replaced by the installs. 4. Playtest the spec acceptance checks:
  touch prompt on a cache, lid tween, Brute melee on a player, walk every
  POI entrance/ramp, Crimson pulse, phone/tablet/desktop views.
- **Open (verify):** lid tween and sounds (client tweens do not step in a
  headless session); Brute damage on players and corpse carry; Brute
  pathing at 3-stud agent radius; phone frame time with near-only POI art;
  retained Studio LOD children; raid balance with Brutes; the imported mesh
  fits (0.05-stud gate) and the Rifle's authored muzzle aim; whether the
  reused Sword clips read well on the Brute.
- **Decisions:** V4 keeps variant `V3` and every socket so generation code
  is untouched; caches replace the loose expedition loot profiles
  (`ExpeditionMeals/Protein/Battery`) and the Battery guarantee moves into
  `ExpeditionCache`; Brutes replace one Sword per late wave so totals are
  unchanged; renders committed are `sheet.png` and `beauty-three-quarter.png`
  only; `tools/model-install/out/` stays untracked. Codex jobs ran from
  brief files in `tmp/codex-briefs/` (not committed).

## 2026-10-24 - Claude - Real meshes for aliens, cache and POIs in the dev place

- **Changed:** the human asked the agent to do the Studio import itself.
  `AssetService:CreateAssetAsync` is gated ("not available yet") both from
  the Studio MCP and from a local plugin, so the twelve FBX files were
  uploaded as group-owned Model assets with the new
  [upload_fbx_open_cloud.py](../tools/model-install/upload_fbx_open_cloud.py)
  (the human ran it with a group API key; IDs in
  `tools/model-install/uploaded-assets.json`). The agent inserted them,
  then ran the enemy, cache and POI installers in `import` mode
  (`install_enemies.luau` and `install_cache.luau` now default to it).
  Two installer fixes: `normalizeImportScale` accepts any uniform scale,
  because Open Cloud shrinks big sites to fit the 2048-stud MeshPart limit;
  `install_pois.luau` stages in ServerStorage and waits for Box collision
  fidelity, which Studio applies late and drops when set on an unparented
  clone. Docs: [installer README](../tools/model-install/README.md#upload-through-open-cloud),
  asset briefs for [aliens](assets/aliens.md),
  [supply cache](assets/supply-cache.md) and [POIs](assets/poi-v4.md) with
  the asset IDs.
- **Status:** done in the dev place (Team Create; the human should confirm
  it is saved). `verify_enemies`, `verify_cache` and `verify_pois` all
  PASS; originals are in `ServerStorage.ModelBackups`. Fast-mode playtest,
  seed 104729: generation Ready, all 16 POI placements use the mesh art,
  three mesh caches spawn Sealed and `OpenCache` opens one, Sword, Rifle
  and Brute aliens spawn on the mesh rigs with their weapons (Brute in wave
  2 of the day-95 raid). No EnemyFactory, POI registry or LootCacheSystem
  warnings. Builder tests 33/33.
- **Next / open (verify):** look at the sites and aliens on a rendering
  client in daylight; walk entrances and ramps; the cache lid swing and
  sound; Brute melee on players; phone frame time with near-only POI art.
  The playtest logged repeated "Maximum re-entrancy depth (80) exceeded
  calling task.defer" from `HUDController.luau` line 202 (and
  `TouchJumpController`, `HUDVitals.structureChanged`); the test's guard set
  MaxHealth to 100000 every half second, which probably caused the vitals
  rebuild, but it was not confirmed.

## 2026-10-24/25 - Claude (Codex for references and builds) - Alien models and animations remade

- **Changed:** the human asked to "remake the models and animations for the
  aliens, please make references with codex, then build those references 1 to
  1 in blender". [Spec](specs/alien-remake.md). Codex's image tool made the
  lineup, masters, orthographic T-pose turnarounds and key-pose sheets
  (`assets/concepts/aliens-2026-10-24/`, LFS). A new Blender kit
  (`assets/models/aliens-v2/kit/`) builds 15-segment R15 rigs from those
  references; after two rejected methods (coarse lofts, boxy voxel hulls) the
  surface path (bone-aligned dense loft, colour-family paint, raised plates)
  built the Scythe, Brute and Lancer. Clips idle/walk/attack/jump/fall (+
  Lancer toolHold) were fitted to the pose references, the Scythe walk was
  grounded (`scythe/ground_walk.py`), all clips resampled to 60 fps
  (`kit/resample_clips.py`), and the exporter tolerance loosened (1° / 0.01
  studs; 0.05° made 14 MB clips). The enemy installer and spec builder read
  `alien-rig-2`; the uploader handles Animation assets and re-uploads changed
  sources by hash. The human uploaded 3 models + 16 clips through Open Cloud;
  `GameConfig.ENEMIES` now uses the new clip IDs, `Fire` marker for the
  Lancer, and R15 weapon limbs; `EnemyCombatTests` updated. Details and IDs:
  [aliens brief](assets/aliens.md), [EnemySystem](systems/EnemySystem.md).
- **Status:** done in the dev place (Team Create; save to persist). Silhouette
  IoU vs T-pose references 0.83-0.90 front/side, 0.67-0.77 top; key-pose IoU
  0.60-0.86 (Lancer side aim 0.48). Offline: exported poses match Blender
  exactly under Roblox's Motor6D rule; rules suite 20/20; installer builder
  tests pass; kit tests 28 pass in Blender. Studio: `verify_enemies` PASS,
  `EnemyCombatTests` PASS, day-95 raid shows all three on R15 rigs with only
  their own tracks, attacks cycling, Lancer firing, 14-joint ragdoll corpses,
  no enemy warnings.
- **Next / open (verify):** look at the aliens on a rendering client in
  daylight and on phone/tablet/desktop; Brute melee damage on players; Lancer
  bolt origin mid-clip; corpse carry with the bigger bodies; whether the
  lower-IoU key poses read well in motion. The models follow the references
  but are not pixel-identical to the generated art.

## 2026-10-25 - Claude (Codex for the screen edges) - Calmer alien walks; red screen-edge warning

- **Changed:** the human said the aliens' arms "cross each other on every
  step" (tutorial Scythes) and that damage no longer shows. Walks:
  [kit/calm_walk_arms.py](../assets/models/aliens-v2/kit/calm_walk_arms.py)
  holds each arm in its idle carry raised slightly forward with a small
  counter-swing against the legs and less waist twist, for all three aliens;
  legs, stride and foot contact unchanged. Damage: the 2026-10-18 HUD cleanup
  (166f2e0) had deleted the old damage overlay; the new
  [ScreenEdgeController](systems/ScreenEdgeController.md) flashes red screen
  edges on any local health drop and pulses them at or below 25% oxygen.
- **Status:** screen edges done and checked in Studio on desktop (flash,
  fade, low-oxygen pulse, clearing). Walks rebuilt (both feet still plant,
  slide under 0.1 studs/s), uploaded by the human and wired into
  `GameConfig.ENEMIES` in 721055f (Scythe 75257029772599, Brute
  71111409977382, Lancer 127141903599974); a day-95 fast-mode raid played
  all three new walks with no load errors.
- **Next / open (verify):** how the calmer walks read on a rendering client;
  the edge warning on phone/tablet and from real server damage (enemy hits,
  falls, suffocation).


## 2026-10-25 - Claude (Codex review) - VFX skill added to the workflow

- **Changed:** the human asked to add https://github.com/adnvli/vfxskill to
  the workflow. It is vendored at `f17b9a6` (MIT) as the project skill
  [roblox-vfx-animation](../.claude/skills/roblox-vfx-animation/SKILL.md),
  with [PROJECT.md](../.claude/skills/roblox-vfx-animation/PROJECT.md)
  overriding its paths and its install-through-MCP step (hard rule 1). Its
  player, builder and capture modules are now repo files:
  [VFXEmit](../src/shared/Modules/VFXEmit.luau) (strict port, in-place
  schedule compaction, `GraphicsQuality` burst scaling, caps in
  `GameConfig.VFX_EMIT`), [VFXBuild](../src/shared/Modules/VFXBuild.luau)
  and [VFXCapture](../src/shared/Modules/VFXCapture.luau). Templates go in
  the existing `ReplicatedStorage.Shared.Assets.VFX`. `AGENTS.md` points at
  the skill; `/clean-prompt` has a VFX task type. Note:
  [VFXEmit](systems/VFXEmit.md).
- **Status:** done offline. luau-lsp and StyLua clean, rules suite 21/21,
  VFXEmit harness 28/28 (including three upstream bugs Codex found, fixed
  here). Studio read-only check: `Shared.Assets.VFX`, `Lighting.Bloom` and
  `Lighting.RaidBloom` exist in the dev place. No game code uses VFXEmit
  yet.
- **Next / open (verify):** the first real effect through the skill, once
  this branch is served to Studio: confirm VFXCapture screenshots work and
  the `:Clone()` re-require trick picks up Rojo edits; how heavy Moon
  debris and dust should read (particle `Acceleration` ignores low
  gravity).


## 2026-10-25 - Claude (Codex review) - Scythe run cycle and edge-first chop

- **Changed:** after playing the calmer walk, the human said the tutorial
  Scythe should look like it is running. The legs moved unnaturally, the
  head swung and nodded each step, the arms barely moved, the back was
  rigid, the hips swayed, and the attack swung the blade down flat instead
  of edge-first. Both clips are now procedural, written with the new
  [kit/gait.py](../assets/models/aliens-v2/kit/gait.py), which places limbs
  and the head in world terms. The [run](../assets/models/aliens-v2/scythe/author_run.py)
  replaces the `walk` clip: 0.65 s cycle at 12 studs/s, chest lean 34° with
  a flex at each landing, the head fixed in the world, no sideways sway,
  heel-strike to toe-off feet, knee drive and pumping arms. The
  [chop](../assets/models/aliens-v2/scythe/author_attack.py) keeps the blade
  side facing the forearm's sweep the whole way, so the tip and crimson
  inner edge lead; `Strike` stays at 0.50 s. New helpers:
  `kit/dump_meshes.py` and `kit/preview_video.py` (MP4/still previews).
  Details: [aliens brief](assets/aliens.md#scythe-run-and-chop-2026-10-25).
- **Status:** clips authored and passing the kit export
  (`anims/walk-report.json`: foot slide 0.044 studs/s average;
  `anims/attack-report.json`: marker at 0.50 s). The Codex review found that
  the blade arm's upper arm followed the blade's roll, so the elbow's bend
  axis drifted 15-28°. `Body.arm` now builds a fixed hinge plus a forearm
  twist (the run's elbows stay exact hinges; the attack's do too outside
  its idle blends). It also added guards for degenerate limb inputs and
  fixed the preview video's lights. Previews rendered to
  `tmp/scythe-anim-preview/` (not committed). The human uploaded both
  clips; `GameConfig.ENEMIES.SwordAlien` now uses walk 83376480029221 and
  attack 112208216679368. In a fast-mode day-95 raid in Studio, the
  Scythes played EnemyWalk (0.65 s, looped) and EnemyAttack (1.15 s) from
  those IDs, with no enemy or animation errors in the console. No in-game
  screenshot: the first-person camera controller overrides a scripted
  camera.
- **Next / open (verify):** judge the run and chop at full speed in game.
  The Brute and Lancer walks are still reference-fitted and may want the
  same treatment.


## 2026-10-25 - Claude - Raid landing effect (Test_RaidDropLanding)

- **Changed:** the human asked for `Test_RaidDropLanding`, a candidate
  replacement for the temporary `RaidDropFX`: aliens landing once per raid,
  seen from camp 50-80 studs away, with a sky glow, a streak, an impact
  flash, a dust column, a ground ring and about 3 s of hanging dust, in
  sickly green, grey regolith dust and black. It was the first real effect
  built with the [roblox-vfx-animation](../.claude/skills/roblox-vfx-animation/PROJECT.md)
  skill. The human approved the impact beat, then the full landing. The
  template is `ReplicatedStorage.Shared.Assets.VFX.Test_RaidDropLanding` in
  the Game place (Team Create; Studio-owned, not in Rojo): 30 emitters,
  2 trails, 1 light, about 384 particles, 5 s total. Its 11 textures were
  drawn in headless Blender; the job and final PNGs are in
  [assets/vfx/Test_RaidDropLanding/](../assets/vfx/Test_RaidDropLanding/),
  and the job redraws them byte for byte. Brief:
  [assets/test-raid-drop-landing.md](assets/test-raid-drop-landing.md).
  Wiring spec drafted: [specs/raid-landing-fx.md](specs/raid-landing-fx.md).
  [RAID_TEMPORARY_ASSETS](RAID_TEMPORARY_ASSETS.md) notes the candidate.
- **Found while capturing:**
  - VFXCapture's slow-motion rescales trail lifetimes and kills segments
    already drawn. Capture streaks with one constant `setTimeScale` set
    before the trail starts.
  - The place's Atmosphere (Density 0.58, Haze 1.7) fogs particles at camp
    distance: blacks go navy, pale greens go mint.
  - `Capture.aim` puts the camera below the target for a positive `angleY`;
    pass it negative.
  - Camp captures need the shield dome's 29 hex emitters off. They were
    disabled for the captures and restored, along with the dome's
    transparency and `ShowDevelopmentGui`.
- **Status:** look settled; no game code changed. The human uploaded the
  11 textures under group 751477154 (all moderated "Approved"). The upload
  script could not resolve image IDs, so they were read in Studio with
  `InsertService:LoadAsset(decalId)`. The template's 30 emitters and 2
  trails now use the uploaded image IDs, and no `vfx-preview` address is
  left in the place. All 11 preload with Success, and captures at 1.25 s
  and 2.4 s match the preview look. IDs: the
  [brief](assets/test-raid-drop-landing.md#textures-and-uploads).
- **Next:** once the spec is approved, rename the template to `RaidLanding`,
  save an `.rbxm` backup, and wire it.
- **Open (verify):** the spec's four questions (UFO carriers, first contact,
  Moon weight of the rocks, other groups); the look on a phone; full-speed
  timing in a real raid.


## 2026-10-25 - Claude (Codex implementation) - Raid landing wired in

- **Changed:** the human approved [specs/raid-landing-fx.md](specs/raid-landing-fx.md)
  with the recommended answers: keep the authored sky point, give first
  contact the landing too, make the rocks floatier, keep `RaidDropFX` for
  every other group. Codex implemented it; Claude reviewed and fixed one
  bug. Every raid's first drop (wave 1, group 1, first attempt) is published
  as kind `Landing` with a 2 s lead (1.5 s in Studio fast mode) and a facing
  toward the shield. The client plays
  `Shared.Assets.VFX.RaidLanding` through VFXEmit at `RaidDropAt - ImpactTime`
  and fires the drop sound, a 0.6 camera kick, interference and lighting at
  the drop, without `RaidDropFX`. Late or broken payloads fall back to the
  ordinary drop. Files: [RaidLandingRules](../src/shared/Modules/RaidLandingRules.luau)
  (new), [RaidArrival](../src/server/Modules/RaidArrival.luau),
  [RaidDirector](../src/server/Systems/RaidDirector.luau),
  [RaidPresentationController](../src/client/Controllers/RaidPresentationController.luau),
  `GameConfig.RAIDS` (`LANDING`, `PRESENTATION.LANDING`, two attributes),
  [tests](../src/server/Tests/RaidLandingRulesTests.luau). Notes:
  [RaidDirector](systems/RaidDirector.md#raid-landing-presentation-2026-10-25),
  [VFXEmit](systems/VFXEmit.md).
- **Review fix:** Codex stored a `landingUsed` flag on the raid definition.
  The opening raid's definition is shared, so first contact would never land
  again if it ran a second time on the same server. The landing is now keyed
  to wave 1 / attempt 1 of each raid run.
- **Studio template:** renamed `Test_RaidDropLanding` to `RaidLanding`, set
  `ImpactTime = 1.18`, and made the rocks floatier (gravity -8, Speed 18-32
  in a 60° cone, 10 rocks; a 40° cone bunched them into dark blobs).
- **Status:** stylua clean; rules suite 22/22 reports pass (52 new landing
  cases); luau-lsp shows no new errors in the touched files (the one
  RaidArrival error is the existing `xpcall` line). Fast-mode playtest
  (`SkipOpening`, `StartRaid`, raid 2): the first drop was `Landing` with a
  1.48 s lead and a facing toward the shield; the client started
  `RaidLanding` 1.175 s before the drop and removed it 5.0 s later; the
  wave-2 drop was `Group` and cloned `RaidDropFX` on time; no landing,
  VFXEmit or raid warnings. `StudioFastMode` cleared afterwards.
- **Open (verify):** the landing on screen in a real raid at full speed
  (no in-play screenshot: the player camera does not face the drop); first
  contact's landing (it ran during `SkipOpening` before the logger was on);
  late join, cancellation mid-landing, the other fronts, slopes, phone
  performance and CameraShake off. The human chose to skip the `.rbxm`
  backup of `RaidLanding` for now; the template lives only in the place file.


## 2026-10-25 - Claude (Codex implementation) - Every raid drop lands; RaidDropFX retired

- **Changed:** the human asked to remove the UFO carriers and the old drop
  VFX, use the landing instead, and play it whenever aliens spawn. Spec
  [raid-landing-cinematic.md](specs/raid-landing-cinematic.md) approved with
  the recommended answers; this is its step 1 (sections 1-2). Every drop
  publish (every group, retries, shield re-publishes) is now a `Landing` with
  the landing lead; `RaidLandingRules.IsLandingPublish` and the per-raid
  `landing` flag are gone. `RaidDropFX` is removed: placeholder JSON, its
  `default.project.json` mapping, the clone path and config
  (`DROP_FX_NAME`, `DROP_PARTICLE_*`, `PRESENTATION.CAMERA_IMPACT_STRENGTH`);
  `DROP_EFFECT_LIFETIME_SECONDS` is now `DROP_SOUND_LIFETIME_SECONDS`. A drop
  whose landing cannot play keeps its sound, camera kick, interference and
  lighting. Claude deleted the now-unmanaged `RaidDropFX` instance from the
  place. Notes: [RaidDirector](systems/RaidDirector.md),
  [RAID_TEMPORARY_ASSETS](RAID_TEMPORARY_ASSETS.md).
- **Status:** stylua clean; rules suite 22/22 (47 landing cases); no new
  luau-lsp errors (Codex report). Fast-mode playtest, `StartRaid:4`
  (Escalation, 3 waves): 5 drops across both fronts, all `Landing` with a
  1.49-1.50 s lead; each `RaidLanding` started 1.17 s before its drop; no
  `RaidDropFX`.
- **Next:** step 2, remove the UFO carriers and add the landing cinematic
  (brief `tmp/codex-briefs/raid-landing-step2.md`).


## 2026-10-25 - Claude (Codex implementation) - UFO carriers removed; landing cinematic

- **Changed:** step 2 of [raid-landing-cinematic.md](specs/raid-landing-cinematic.md).
  The raid UFO carriers are gone: `RaidUFOSystem` became the generic
  [RaidCutsceneSystem](systems/RaidCutsceneSystem.md); the carrier
  controller, motion rules, tests, config and `UFO_*` sound keys were deleted;
  `UFO.CUTSCENE` moved to `RAIDS.PRESENTATION.CUTSCENE` with every reader
  (HUD, camera, hotbar, melee, ranged, interaction, Foundation overlay, HUD test
  mocks). Each raid now opens with one landing shot: the server publishes
  wave 1's first drop for the cinematic's impact time, the landing plays
  inside the cinematic, and the first group spawns into the dust when
  control returns (production 8.6 s; impact at 6.05 s). New pure
  `RaidCutsceneShotRules` and offline runtime tests. Claude deleted the
  Studio UFO model and its three sounds (IDs in
  [RAID_TEMPORARY_ASSETS](RAID_TEMPORARY_ASSETS.md)); DESIGN.md's raid
  section describes the landing intro.
- **Review fixes (Claude):**
  - Codex deleted the priority-2 UFO bootstrap with the carrier code, so the
    cutscene state root appeared only after map generation and the client
    disabled the cinematic ("Missing owned raid cutscene state root"). Added
    `RaidCutscenePresentationSystem` (priority 2) to create it at start.
  - The approved camera-toward-camp shot put the camera past or inside the
    camp on near fronts (first contact about 34 studs out, level 1 at 70):
    the generator and dome hid the impact. The shot now turns 60° off the
    camp axis, tries both sides and raises the camera until the view is clear,
    and the cinematic's first drop faces the camera. Spec updated.
- **Status:** stylua clean; rules suite 26/26 reports (shot rules 69 cases);
  Codex: no new luau-lsp errors in game or lobby maps; HUD hotbar,
  responsive, banner and settings runners pass. Fast-mode playtests: first
  contact and a level-1 OuterPressure raid each played the cinematic with
  the scripted side camera, started the landing in `Cinematic` 1.17 s before
  impact and spawned the first alien as the flag cleared. Frames from the
  recurring shot show the dome at the edge and the landing in open ground.
- **Open (verify):** the full-speed 8.6 s intro; other fronts and slopes;
  late join and cancellation mid-intro; generator construction and lobby;
  phone performance, reduced motion, CameraShake off. Other branches
  (worktrees) still carry the old UFO code, which needs the deleted
  `UFOSmall` model if ever served to Studio. `tools/hud/responsive-tests.luau`
  (untracked, from other work) was migrated in the working tree but is not
  committed.

## 2026-10-25 - Claude - Shield collapse effect built; wiring spec drafted

- **Changed:** the human asked for a shield-failure effect built with the
  [roblox-vfx-animation](../.claude/skills/roblox-vfx-animation/PROJECT.md)
  skill, approving it beat by beat: flicker, then crack and shatter, then the
  full effect. `ShieldCollapse` lives in `ReplicatedStorage.Shared.Assets.VFX`
  in the Game place (Studio-owned): three weakening dome stutters with the
  generator core sputtering, cracks climbing the dome, one flash, the dome
  breaking into its own falling cells and slivers, then the core's last glow
  and smoke. 54 instances, about 516 particles, 6.5 s, no uploads (it reuses
  the live dome's and RaidLanding's textures). Backup:
  [ShieldCollapse.rbxm](../assets/vfx/ShieldCollapse/ShieldCollapse.rbxm),
  written with `SerializationService` and a one-shot localhost POST, size
  and hash checked. Brief: [assets/shield-collapse.md](assets/shield-collapse.md).
  Wiring spec drafted: [specs/shield-collapse-fx.md](specs/shield-collapse-fx.md).
- **Found while building:**
  - A `ForceField` Ball is nearly invisible from inside, so inside-camp reads
    of the dome need particles on its surface. `ShapePartial` 0.5 on a sphere
    emitter keeps them on the upper half; a Cylinder emitter is a vertical
    ring.
  - The place's ColorCorrection tint (`#A2E9FF`) turns orange yellow-green.
  - The edit place's `GameMap.Generator` is a legacy stand-in; the runtime
    swaps in the MK1-MK5 models, whose cores sit 5.9-15.6 studs up.
  - `Model:ScaleTo` scales particle size, speed and acceleration with the
    parts; `PointLight.Range` stops at 60.
  - Another session started a fast-mode playtest mid-capture, which cloned
    the capture setup (dome hidden, generator dimmed) into its run. The
    effect copy was removed from that playtest and the scene restored once
    Play stopped; captures now restore after every batch.
- **Status:** look approved; the edit scene is restored with no capture
  attributes left. No game code changed.
- **Next:** the human approves the spec (four open questions with
  recommendations), then build `ShieldPowerFxController`,
  `ShieldCollapseRules` and the `DrainShield` debug verb.
- **Open (verify):** the look on the real MK1-MK5 generators, full speed, on
  a phone, and at shield levels 2-5.

## 2026-10-25 - Codex (Claude review) - Shield collapse wiring

- **Changed:** implemented the approved [shield-collapse spec](specs/shield-collapse-fx.md)
  with [ShieldPowerFxController](../src/client/Controllers/ShieldPowerFxController.luau),
  pure [ShieldCollapseRules](../src/shared/Modules/ShieldCollapseRules.luau),
  presentation config in [GameConfig](../src/shared/Config/GameConfig.luau),
  and the no-argument `DrainShield` verb in
  [StudioDebugHook](../src/server/Systems/StudioDebugHook.luau) and
  [StudioDebugCommandRules](../src/shared/Modules/StudioDebugCommandRules.luau).
  Marker bindings use baselines; falling edges play a scaled, positioned clone
  with cancellable playback. No restore behavior, sound, camera kick or low-fuel
  warning was added; VFXEmit and the authored template were left unchanged.
- **Status:** implementation done, uncommitted as requested. The
  [default rules runner](../tools/expedition-integration/run-rules-tests.mjs)
  passes 23 reports, including 78
  [collapse cases](../src/server/Tests/ShieldCollapseRulesTests.luau), 133 debug
  command cases and 557 hook runtime checks in
  [StudioDebugCommandRulesTests](../src/server/Tests/StudioDebugCommandRulesTests.luau).
  `ResolveOutward` uses three Vector3 inputs plus the offset threshold because
  the runner's general CFrame stub lacks pivot properties. Offline type analysis
  reports no errors in the seven touched Luau files; `stylua --check` passes
  for all seven. Dependency diagnostics remain outside this change (verify
  in the native client). The generated sourcemap was removed after analysis.
- **Review (Claude):** accepted with two fixes: the controller now finds the
  map by `RAIDS.GAME_MAP_NAME` with any class (it required a `Folder`), and a
  marker streaming out no longer stops a playing collapse, which does not need
  the marker. Rules suite rerun: 23 reports pass; StyLua and luau-lsp clean on
  the touched files.
- **Next / open (verify):** Studio was not run, as requested. Follow the
  [acceptance checklist](specs/shield-collapse-fx.md#playtest-acceptance):
  `StudioFastMode`, `SkipOpening`, wait for the banner, then `DrainShield`;
  verify levels 1/3/5, timing, raid damage, restart/drain, streaming and late
  joins, distant visibility, phone Performance Mode, cleanup and console output.
  System details: [ShieldGenerator](systems/ShieldGenerator.md#shield-collapse-presentation),
  [debug hook](systems/StudioDebugHook.md), [VFXEmit](systems/VFXEmit.md).

## 2026-10-25 - Claude - Shield collapse playtested

- **Changed:** fast-forwarded the dev branch to f88af80 (the human's
  uncommitted `GameConfig` edits were set aside and re-applied byte for
  byte), then ran the [spec's acceptance checks](specs/shield-collapse-fx.md#playtest-results-2026-10-25)
  in the dev Game place with `DrainShield`, a health and enemy guard, and a
  client watcher. Results and an in-game contact sheet are in the spec and
  [asset brief](assets/shield-collapse.md#in-the-game).
- **Status:** passes: same-frame start as the dome vanishes, fit at levels 1,
  3 and 5 with core and vent on the MK1/MK3/MK5 models, nothing on restart,
  plays again on the next drain, plays at 200 and 400 studs, about 6.5 s
  cleanup, no warnings. No code changed after review.
- **Found:**
  - In three of four playtests the client loader stalled in a controller
    `Init` (`LifecycleReady` false, loading-screen failsafe), so no
    controller `Start` ran. Those sessions logged many `HttpError: Timedout`
    failures; the healthy one did not. Checks there ran with a hand-started
    copy of the controller. Not caused by this change; needs its own
    investigation.
  - The flash is harsher in the generated map's daylight than in the edit
    place; a tune is offered, not applied.
  - The Studio MCP resets the camera type after each `execute_luau` in Play,
    and a run is lost if the only character suffocates with the shield down:
    start the health guard before the first drain.
- **Next / open (verify):** a real raid emptying the shield, a second client
  joining late, phone and Performance Mode, and the client loader stall.

## 2026-10-26 - Claude - ElevenLabs sound-effects workflow

- **Changed:** added ElevenLabs sound-effect generation to the workflow, at
  the human's request (chat, 2026-10-26) and on the plan they approved:
  - [sound-effects skill](../.claude/skills/sound-effects/SKILL.md), adapted
    from ElevenLabs' upstream skill (commit `9a1a4b7`, MIT; the upstream
    files are unedited in its `references/`). It replaces the upstream setup
    (SDK, CLI, `onboard init`) with the repo's own script and key rules.
  - [generate_sfx.py](../tools/audio/generate_sfx.py) (standard library
    only) reads [manifest.json](../assets/audio/sfx/manifest.json), checks
    the whole manifest before any request, makes the takes, skips sounds
    whose settings are unchanged, locks sounds with `chosen` set, and
    rebuilds a gitignored `audition.html`.
  - `--audio` in [upload_fbx_open_cloud.py](../tools/model-install/upload_fbx_open_cloud.py)
    uploads chosen takes as group-owned Audio, recorded under `audio` in
    `uploaded-assets.json`.
  - [docs/assets/sound-effects.md](assets/sound-effects.md) brief, an
    AGENTS.md "Sound effects" section and command, and `.gitignore` entries
    for `.env` files and the audition page.
  - Seeded the manifest with `shield_collapse` (4 s, 3 takes, prompt
    influence 0.5), timed to the
    [collapse timeline](assets/shield-collapse.md#timeline).
- **Status:** done. [test_generate_sfx.py](../tools/audio/test_generate_sfx.py)
  (12 tests) and
  [test_upload_fbx_open_cloud.py](../tools/model-install/test_upload_fbx_open_cloud.py)
  (11, 3 new) pass with the network stubbed. The generator's dry run on the
  real manifest lists 3 requests. No real ElevenLabs or Open Cloud call has
  been made, so the live request and the Audio upload are unverified.
- **Next:** the human sets `ELEVENLABS_API_KEY` as a user environment
  variable; then generate the `shield_collapse` takes, audition them, upload
  the pick and wire it into the collapse effect (needs a small spec change
  to [shield-collapse-fx](specs/shield-collapse-fx.md), which shipped with
  no sound).
- **Open (verify):** whether the human's ElevenLabs plan allows commercial
  use; whether group-owned audio loads in the lobby place without a
  permission grant; whether Open Cloud accepts WAV audio uploads (the guide
  has listed only MP3 and OGG in older versions; MP3 is the default here).

## 2026-10-26 - Claude - Shield collapse sound picked

- **Changed:** first live run of the
  [sound-effects workflow](assets/sound-effects.md). Round 1 of
  `shield_collapse` (electrical sputters, glass, generator hum) made 3 takes;
  the human found them too mechanical. Round 2's prompt is glass only, at
  prompt influence 0.6, and the human picked take 3 (chat, 2026-10-26). The
  [manifest](../assets/audio/sfx/manifest.json) has `chosen: 3` and notes
  on both rounds; the three round-2 takes and `generated.json` are committed.
  6 ElevenLabs requests in all.
- **Status:** the generator's live request works (3 of 3 takes in each round,
  valid MP3s). `upload_fbx_open_cloud.py --audio --dry-run` lists one upload,
  `shield_collapse_3.mp3` (65,244 bytes). Not uploaded yet.
- **Next:** the human runs the `--audio` upload with the Roblox group key;
  then record the asset ID in the [brief](assets/sound-effects.md), and
  update [shield-collapse-fx](specs/shield-collapse-fx.md) to play it with the
  collapse (it shipped without sound), then playtest with `DrainShield`.

## 2026-10-26 - Claude - Shield collapse sound wired and playtested

- **Changed:** the human uploaded take 3 as asset `71127478385954` (in
  `uploaded-assets.json`; its hash matches the take). It loads in the Game
  place (Studio preload `Success`, 4.0 s). Decoding the take showed a crack at
  0 s, the main shatter attack at 0.91 s and the shard shower from about 1.8 s.
  [ShieldPowerFxController](../src/client/Controllers/ShieldPowerFxController.luau)
  now preloads one `Sound` and plays a clone with each collapse, on a
  `Workspace.Terrain` attachment at the shield centre (AudioMixer's SFX group),
  0.07 s after the effect so the shatter meets the 0.98 s flash. Config:
  `GameConfig.GENERATOR.PRESENTATION.SHIELD_COLLAPSE.SOUND`. Spec, system note
  and sound brief updated.
- **Status:** done and playtested
  ([results](specs/shield-collapse-fx.md#sound-playtest-2026-10-26)): plays on
  both drains, SFX routing, roll-off scaled with the dome, nothing on restart,
  6 s cleanup, clean console. The rules runner passes; luau-lsp reports no
  errors in the two changed files (dependency errors in `DecorCatalog` are
  pre-existing); StyLua clean. Only the sound block of `GameConfig.luau` was
  committed; the human's other uncommitted edits there were left unstaged.
- **Next / open (verify):** the first collapse of a session plays about
  0.16 s late in Studio (later ones are on time); a silent warm-up play after
  the preload is a possible fix. Volume 0.6 and loudness at 200-400 studs need
  the human's ear; phone and the lobby place are unchecked.

## 2026-10-26 - Claude - Shield collapse sound warm-up tried and reverted

- **Changed:** at the human's request, tried a warm-up play after the
  preload to remove the first collapse's ~0.16 s sound lag. Four cold Play
  sessions (`SkipOpening`, `DrainShield`) and one direct client test; results
  in the [spec](specs/shield-collapse-fx.md#sound-playtest-2026-10-26).
  Volume 0 did nothing; volumes 0.001 and 0.01 over a near-silent stretch of
  the take left the lag at 0.13-0.17 s. Frame times were normal, so it is
  not a client stall. The warm-up code was reverted; no code change was
  committed, only docs.
- **Status:** the committed sound wiring (2343075) is unchanged and synced to
  Studio; `StudioFastMode` was cleared. The first collapse of a session is
  still about 0.13-0.17 s late in Studio; later ones are on time.
- **Next / open (verify):** check the lag on a phone or a published test
  server before spending more on it. If it holds there, the untried option is
  a short catch-up seek of `TimePosition` when playback starts late.

## 2026-10-26 - Claude - Polish pass: sounds, effects, ambience (WIP)

- **Changed:** the human asked for a broad polish pass (UI, mining, combat
  and ambience sounds and VFX, dust motes, dynamic lighting) without spec
  approval, with approval only at commit (chat, 2026-10-26). Branch
  `claude/polish-vfx-sfx`.
  - Performance Mode now defaults by device until the player sets it: on
    for touch-first devices, off for PC and console, through a saved
    `PerformanceModeChosen` flag ([PlayerDataSystem](systems/PlayerDataSystem.md)).
    Settings client, panels and profile tests pass.
  - New shared players [SoundCues and EffectPool](systems/SoundCues.md);
    effect templates are generated from `tools/vfx/` into
    `src/shared/EffectTemplates/`, reusing the approved raid-landing
    textures.
  - 45 sounds generated (135 takes), picked by Claude from decoded metrics,
    and uploaded. The human then re-picked 8 by ear, which needed 8 more
    uploads (54 of the month's 100 audio uploads used). All load in Studio.
    See [sound-effects](assets/sound-effects.md).
  - Four parallel builders wired the cues and effects into UI and HUD
    (both places), mining and items, combat and enemies, and ambience
    (MoodLightingController, AmbienceFXController,
    MovementFeedbackController, vitals and generator).
- **Status:** WIP. The human asked to stop and push before usage ran out.
  The combat and ambience builders finished; their adversarial reviews and
  the UI and mining builders were stopped mid-run, so those diffs are
  unreviewed and may be incomplete. Every changed Luau file compiles and
  every template parses as JSON. No Studio playtest has been run on the
  wiring.
- **Next steps:** playtest in Studio (both places, phone and desktop):
  check every cue fires once, with nothing on join or respawn and no
  doubles with notification sounds (the map critic flagged rescue and
  wave-cleared doubles). Check effects at full speed, and the mood grade in
  Performance Mode on and off. Re-run the reviews on the UI and mining
  diffs. Run `luau-lsp` on the changed files: AstronautController and
  MobileActionButton showed type errors that may come from the builders.
  Update `tools/hud/settings-graphics-tests.mjs` for the new emit sites; it
  already failed on HEAD for RaidPresentationController.
- **Open:** Rojo for the game place is served from this worktree, not the
  primary checkout. Restart `rojo serve` in the primary checkout to bring
  back the human's uncommitted work in Studio.
## 2026-10-30 - Claude - Workflow moved to Claude only

- **Changed:** the human said the Codex plan ran out (chat, 2026-10-30), so
  `CLAUDE.md` now routes all work through Claude, with subagents for broad
  reading and review. Removed the Codex routing from the `clean-prompt` and
  `wrap-up` skills, and made the review step in `AGENTS.md` model-neutral.
  Older entries and asset notes that credit Codex stay as history.
- **Status:** docs only; no game code touched. A readiness check found the
  toolchain, Rojo, Studio (game place, Edit mode) and the Open Cloud and
  ElevenLabs keys in place. Blender was closed, so its MCP couldn't connect.
- **Next / open:** the working tree still has a large uncommitted set from
  earlier work (about 50 tracked files plus untracked model and concept
  assets) on `codex/lobby-roster-balance-20261008`, 158 commits ahead of
  `main`. Sort that out before new feature work (verify which of it is
  finished). The shield collapse sound check on a phone is still open.

## 2026-10-30 - Claude - Oct 24-26 bug pass reviewed and committed

- **Changed:** nothing new in the game. The uncommitted set flagged in the last
  entry was a finished bug pass with no log entry, so it's now written up in the
  `docs/systems/` notes and split into focused commits: released items no longer
  lift players, first-person body hiding and steep-pitch heading, grinder yields
  on ore pickups, boundary notice only at the wall, vitals rebuild loop and
  dropped `task.defer` callbacks, Roblox's health bar stays hidden, phone HUD
  fit, banner text fit, orphaned reserved routes on lobby rejoin, the coin icon,
  and `StreamingEnabled` off in the lobby. Dates come from file timestamps and
  [HUDController](systems/HUDController.md#scheduled-structure-cleanup-2026-10-24).
- **Status:** a separate Claude reviewer read the `src/` and `lobby.project.json`
  diff and found no high or medium bugs. `stylua --check` passes, and 53 of 55
  offline runners pass. `tools/hud/run-settings-effects-tests.mjs` and
  `tools/hud/settings-graphics-tests.mjs` fail on their particle emit site count
  for `RaidPresentationController` (expected 1, found 0). Both fail the same way
  at 83335f3, before this pass, so the pass didn't cause it. No Studio playtest
  was run this session, and none is recorded for most of this work.
- **Next:** playtest at phone, tablet and desktop sizes. Check these (verify):
  hidden suit Decals and suits not welded under `UpperTorso` in first person
  ([CameraMode](systems/CameraMode.md)); other full-screen HUD children under
  `SafeAreaCompatibility = None` ([HUDController](systems/HUDController.md#phone-fit-2026-10-24));
  drop-under-player behaviour ([WorldItemSystem](systems/WorldItemSystem.md#release-grace-2026-10-24));
  a real teleport-screen quit on a published server
  ([LobbyRejoinSystem](systems/LobbyRejoinSystem.md)).
- **Open:** assets stay uncommitted at the human's request: about 1,455 files,
  927 MB, mostly PNGs. `docs/Start.md` (empty), `docs/assets/stranded-excavator-05.md`
  and `src/server/Tests/CraftingWorldChecks.luau` are untracked and were left
  out too. The reason for the lobby streaming change isn't recorded (verify).

## 2026-10-30 - Claude - Stale raid emit check fixed

- **Changed:** `tools/hud/settings-graphics-tests.mjs` expected one direct
  particle emit in `RaidPresentationController`, but 2bd1c76 removed it when
  RaidDropFX was retired. The expected count is now 0, so a new direct emit
  still fails the audit, and a new assert keeps raid landings on `VFXEmit.play`,
  which scales its own bursts. `run-settings-effects-tests.mjs` imports the same
  check, so one edit fixed both failures from the entry above.
- **Status:** test-only change; no game code touched.

## 2026-10-30 - Claude - Run intro cutscene planned

- **Changed:** wrote [run-intro-cutscene](specs/run-intro-cutscene.md), a plan for
  a 26-second cutscene at the start of every run. The human chose the story, tone,
  words and replay rule in chat: dropped off then stranded, tense and lonely, short
  radio captions, every run and skippable. The spec covers the shots, the server
  and client split, one new packet, late joiners, phones, and every model, VFX and
  sound.
- **Status:** planning only. A separate Claude reviewer read the spec against the
  code, and its two high findings are fixed in it: the Blackout wait couldn't
  follow a skip, and the client had no branch for runs with no intro. No code,
  models, VFX or sounds were made, and nothing was playtested. Studio was only
  read.
- **Next:** the human answers the six decisions at the end of the spec. After
  approval, build the timing pass with a stand-in shuttle first, so pacing is
  judged before any art.
- **Open (verify):** the published manifest's POI field, whether the crew template
  matches the player suit, haze on the sky shots, and phone streaming around the
  landing site. All are listed in the spec.

## 2026-10-31 - Claude - Run intro timing pass, and the client startup stall

- **Changed:** the human approved [run-intro-cutscene](specs/run-intro-cutscene.md)
  with all six recommended decisions (chat, 2026-10-30), then asked for the timing
  pass. Built [RunIntro](systems/RunIntro.md): the server state machine, the
  `RunIntroRequest` packet, the wait in the opening, the client hand-off from the
  loader, all six shots, captions and Skip, using Part stand-ins and no sound. It
  plays in Studio only while `USE_STAND_IN` is on. Added the `SkipIntro` hook
  command and `StudioPlayRunIntro`. The flashlight, breathing and boundary line now
  stay out of the scene.
- **Also fixed:** the old `LifecycleReady` stall. `CraftingUIController.Init` hung
  on `GetTextBoundsAsync` with the HUD font, which stopped every later controller
  and kept the loader up, so the intro didn't show in those sessions. The menu now
  builds on its own thread ([FabricatorMenu](systems/FabricatorMenu.md)).
- **Rojo:** the server running since 2026-10-26 had stopped seeing file changes. It
  was restarted, and the human reconnected the plugin.
- **Status:** the timing pass is done. All 66 offline runners pass, luau-lsp reports
  nothing in the new files, and a separate reviewer's five findings are fixed.
  Played solo in Studio, seed 104729: 25.9 s on schedule, skip by Space, mouse and
  hook, reduced motion and the intro-off path all work, and the console shows no
  intro errors ([results](specs/run-intro-cutscene.md#timing-pass-results-2026-10-31)).
- **Next:** the human plays it and judges the pacing. Then build step 2, the
  shuttle: a sample render for a verdict first.
- **Open (verify):** two-client skip, late joins, a rejoin, a run ending mid-intro,
  phone and tablet, and other seeds are all unplayed. Analytics for started, skipped
  and finished aren't in yet. The real shuttle needs its own lights, because the
  Moon's global light is zero.

## 2026-10-31 - Claude - Run intro's new ending

- **Changed:** the human kept the pacing but replaced the ending (chat, 2026-10-31).
  The crew now walks slowly toward camp while the camera pulls out from third person,
  and a big centred title and line fade in with a music crescendo before the fade to
  black. The scene is 33.4 s. The real characters are hidden for that shot. Taught
  [generate_sfx.py](../tools/audio/generate_sfx.py) to make music, and generated
  three 12-second takes of `intro_ending_music`.
- **Status:** the ending is done and played solo in Studio
  ([results](specs/run-intro-cutscene.md#new-ending-results-2026-10-31)). No take is
  chosen, so the scene has no music yet. All offline runners pass.
- **Next:** the human auditions the takes in `assets/audio/sfx/audition.html`. Set
  `chosen`, have the human upload it with
  `tools/model-install/upload_fbx_open_cloud.py --audio --only sfx/intro_ending_music`,
  put the asset ID in `RUN_INTRO.MUSIC.ASSET_ID`, and line the title's full visibility
  up with the take's peak. Then the shuttle: a sample render for a verdict first.
- **Open (verify):** the music licence on the Starter plan, covered in
  [sound-effects](assets/sound-effects.md#music); the walk with other players'
  characters; and phone and tablet sizes.

## 2026-10-31 - Claude - Run intro music wired in

- **Changed:** the human picked take 2 and uploaded it (chat, 2026-10-31).
  `RUN_INTRO.MUSIC.ASSET_ID` is `rbxassetid://139804600403543`. A track that loads
  after its cue now seeks to the right place, so the peak still lands on the title.
- **Status:** wired, but **not heard in the game**. Open Cloud reports the asset
  `Active` and `Approved`, and the cue fires on time, but no audio could load
  ([results](specs/run-intro-cutscene.md#music-wiring-results-2026-10-31)). Studio
  started at 15:56 UTC and its network layer began timing out 47 minutes later, even
  for `localhost`. The previous Studio session's log ends with the same timeouts, so
  a restart should clear it, but it may come back.
- **Next:** restart Studio, then playtest the intro and check `EndingMusic` is loaded
  with `TimePosition` near 5.6 at 29.4 s. The human judges volume 2 by ear. Then the
  shuttle: a sample render for a verdict first.
- **Open (verify):** whether the Rodeo plugin causes the stall. Its build in
  `%LOCALAPPDATA%\Roblox\Plugins` matches port 44873, which nothing serves, and the
  log has 4,907 failed connections to it. That's a suspect, not a finding. The font
  hang behind `45ac9fc` may be the same stall. Still open from the last entry: the
  music licence, other players' characters, phone and tablet sizes.

## 2026-10-31 - Claude - Run intro music confirmed

- **Changed:** docs only. The human restarted Studio, which cleared the network stall.
- **Status:** the music works in the game
  ([results](specs/run-intro-cutscene.md#music-wiring-results-2026-10-31)). It loaded
  3.2 s in, started at 23.9 s, stayed within 0.02 s of scene time, and was loudest at
  29.5 s, 0.1 s after the title is fully visible. A forced late load seeked correctly.
  The human approved volume 2 by ear (chat, 2026-10-31).
- **Next:** the shuttle: a sample render for a verdict first. A normal Play in Studio
  runs the intro.
- **Open (verify):** `rbxassetid://203785492` logs "Asset type does not match requested
  type" at client startup. It's unrelated to the intro, and neither `src/` nor the
  place's saved Sounds contain it, so something sets it at runtime. Also open: the
  music licence, other players' characters, phone and tablet sizes, and whether Rodeo
  causes the stall.

## 2026-10-31 - Claude - Selene 12 shuttle sample

- **Changed:** the human approved the music volume and asked for the shuttle sample
  (chat, 2026-10-31). Added
  [build.py](../assets/models/shuttle-selene-12/build.py) and the brief
  [shuttle-selene-12](assets/shuttle-selene-12.md). The hull is one continuous skin with
  panels sampled from it, and the pods are closed rocket pods with lift nozzles.
- **Status:** sample only, waiting for the human's verdict. It wasn't exported or in
  Studio, and it was over budget: 14,470 triangles against 12,000, and 63 meshes against 16.
- **Next:** see the next entry.

## 2026-10-31 - Claude - Selene 12 exported

- **Changed:** the human approved the sample ("Looks right", chat, 2026-10-31). Trimmed it
  to 11,946 triangles and 16 meshes, merging parts that don't move by colour, with no
  palette texture. Rendered the closed ramp and lengthened it to close a light gap.
  Exported FBX, GLB and blend, and added `Shuttle_Selene12` to the uploader. Changes from
  the spec are in the [brief](assets/shuttle-selene-12.md#changes-from-the-spec).
- **Status:** FBX round-trip passes and the uploader tests pass. See the next entry.
- **Next:** see the next entry.
- **Open (verify):** the legs can't retract in flight now that they're merged into the hull.

## 2026-10-31 - Claude - Selene 12 in the cutscene

- **Changed:** the human uploaded the shuttle as `107081871974625`. Added the
  [installer](../tools/model-install/README.md#selene-12-shuttle) and
  [RunIntroShuttle](../src/client/Modules/RunIntroShuttle.luau), which replaces the stand-in
  hull, ramp, pods and legs. The ramp is 10.3 studs at 13.5°, and the crew's walk is now a
  path through the hold and down the ramp. `STAGGER_SECONDS` went to 0.3, because the ramp was
  closing on the sixth crew member. Preloading now covers the ship. Tuned the wash light down
  and added a thruster light.
- **Status:** installed in the dev place and played solo on seed 104729, from descent to
  hand-back, with no intro errors
  ([results](specs/run-intro-cutscene.md#shuttle-swap-results-2026-10-31)). The human needs to
  save the place so the template persists.
- **Rojo:** the server on port 34872 was started at 14:15 UTC-4 from another session's
  terminal and serves a checkout with no RunIntro code, most likely `claude/polish-vfx-sfx`.
  Connecting to it wiped the intro scripts from Studio until the plugin moved to a new server
  for this branch on port 34873. That one runs in a terminal tab of this session, so it stops
  if the tab closes.
- **Next:** build step 3, the VFX, one beat at a time starting with the sky shot.
  `markers.json` has the thruster sockets, installed as Attachments on `Root`.
- **Open (verify):** other landing sites, two-player play, late joins, phones and tablets, the
  music licence, and the unrelated `rbxassetid://203785492` console error.

## 2026-11-01 - Claude - Run intro sky shot effects

- **Changed:** built `SkyStreakHit` and `ShuttleFireTrail` with the VFX skill, reusing the raid
  landing's textures, and added [RunIntroEffects](../src/client/Modules/RunIntroEffects.luau).
  The stand-in streak, flash and fire ball are gone. Sky effects play on a stage scaled to 0.3
  toward shot 5's held camera, because the shuttle is 427 studs away and the Atmosphere washes
  particles out at 50-80 studs. Details are in the
  [brief](assets/run-intro-vfx.md).
- **Status:** the human approved the hit from frames and the fall after playing it (chat,
  2026-11-01). Both played at full speed in Play, solo on seed 104729, with no warnings and
  nothing left behind.
- **Next:** see the next entry.
- **Rojo:** a new file written during a live session reached the server but not Studio, while
  edits to existing files came through. Moving the file out and back made Rojo send it.
- **Open (verify):** the flash and streak in a Play capture, phones, other landing sites, and
  the older items in the entries above.

## 2026-11-01 - Claude - Run intro thrusters and ground dust

- **Changed:** built `ShuttleThruster` and `ShuttleGroundDust`, so every effect in the spec now
  exists. `RunIntroShuttle` copies the jets onto the ship's attachments, and `RunIntroEffects`
  plays the dust at landing and liftoff. Details are in the
  [brief](assets/run-intro-vfx.md).
- **Status:** played solo on seed 104729 with no warnings. Frames show the jets on the way down
  and at liftoff, and the dust at touchdown. The human approved both (chat, 2026-11-01).
- **Studio:** the network stalled again 58 minutes after launch, and the ship vanished from a
  run because its meshes never loaded, while its particles still played. A restart cleared it.
  The human saved the place first. Rodeo was still running after the restart, so it's still only
  a suspect: it logged 121,987 failed connections in the stalled session.
- **Next:** see the next entry.
- **Open (verify):** the liftoff dust in a frame, because `screen_capture` blocks around liftoff
  (frame times there are fine), phones, other landing sites, and the older items above.

## 2026-11-01 - Claude - Run intro hides the wrecks

- **Changed:** seed 104729 has three `CrashedCargoLander` POIs, and one is 102 studs from the
  landing site, so players could see the wreck of this ship before it crashed. The human chose
  to hide them (chat, 2026-11-01). Added
  [RunIntroWrecks](../src/client/Modules/RunIntroWrecks.luau), which hides them on each client
  and restores them under black. `WRECK_POI_ID` moved into config.
- **Status:** in Play, all 83 parts on all three wrecks hid during the intro and came back after
  a full run and after a skip. No warnings.
- **Next:** build step 4, the sounds: manifest, takes, the human's audition, upload, wiring.
- **Open (verify):** rescue astronauts beside a wreck stay visible, which is harmless here at
  over 200 studs. Other seeds are unchecked.

## 2026-11-02 - Claude - Enemy health bars spec

- **Changed:** drafted [specs/enemy-health-bars.md](specs/enemy-health-bars.md)
  from a Discord suggestion the developer had approved (screenshot in chat,
  2026-11-02): a client-only health bar above every alien. A separate Claude
  reviewer checked it against the code, and its 12 findings are folded in.
  No code was written.
- **Status:** waiting on the human's approval and three decisions: when bars
  show (combat only or always), the look (reuse the HUD's fill and the
  generator panel's plate, or ask the UI artist), and whether to add a name
  label.
- **Next:** once approved, follow the spec's build order: rules module, tests
  and config; then the controller; then phone, tablet and desktop playtests.

## 2026-11-02 - Claude - Enemy health bars built

- **Changed:** the human approved the spec with three picks (chat, 2026-11-02):
  bars always on within range, the current art style, and the enemy's name
  above the bar. Built [EnemyHealthBarController](../src/client/Controllers/EnemyHealthBarController.luau),
  [EnemyHealthBarRules](../src/shared/Modules/EnemyHealthBarRules.luau),
  `GameConfig.ENEMIES.HEALTH_BAR` and `HUDController.IsVisible()`. The server is
  unchanged. Tests: rules (46 cases, default rules run) and an offline
  controller test (59 assertions,
  [run-enemy-health-bar-tests.mjs](../tools/hud/run-enemy-health-bar-tests.mjs)).
  All 57 offline runners pass.
- **Status:** the logic is confirmed in Studio. Studio's viewport was 1×1 (the
  human was away), so the HUD and bars stayed hidden behind a construction camera
  that never finished, and nothing visual was seen. Details are in the
  [spec's results](specs/enemy-health-bars.md#studio-results-2026-11-02). A
  separate reviewer found no high or medium bugs; its low findings are fixed.
- **Rojo:** an edit to `GameConfig.luau` reached the 34873 server but not
  Studio. Moving the file out of `src/` and back fixed it. Port 34872 is
  serving an older tree from another session.
- **Next:** with the screen unlocked, play a raid and check bars at phone,
  tablet and desktop sizes. These are acceptance checks 1, 3, 5, 6, 9 and 10 in
  the spec: placement above each alien type, fades at 60 studs, hiding in
  cinematics, readability with 6+ aliens on a phone, and frame time.
- **Open (verify):** whether Studio's analyzer flags the `Adornee` assignment;
  the phone scale reads 1.3 whenever the viewport's short side is under 500 px,
  including a 1×1 headless viewport, which is harmless.

## 2026-11-02 - Claude - Items & Aliens Index spec

- **Changed:** wrote [specs/items-aliens-index.md](specs/items-aliens-index.md)
  from a Discord suggestion, "Items & Aliens Index" (screenshot in chat). The
  human picked the recommended answer to all 19 design questions ("Go ahead
  with the recommendations", chat). The spec covers 32 entries: 9 ores, 20
  items and 3 aliens. It also covers server-side discovery hooks, a saved
  `Index` profile table, an in-run notice, a lobby screen for the UI artist to
  build, and 3D models in the lobby. A fresh Claude reviewer found an unsafe
  save design (nil save marker, no retry, a yield inside a pickup callback),
  an unobtainable item (the Emergency Fuel Cell) and missed discovery paths.
  All of these are folded in; see the spec's Review section.
- **Status:** draft, awaiting the human's approval. No code yet.
- **Next:** once approved, follow the spec's build order. Step 2 starts saving
  discoveries before any lobby screen exists. Step 5 needs Figma frames and the
  UI artist's Studio build.
- **Open questions:**
  - Rosalite and Veridite have no use today, so their index cards look
    purposeless.
  - Whether the place-only models can be exported to `.rbxm` the way
    `assets/ui/*.rbxm` are (verify).

## 2026-11-03 - Claude - Items & Aliens Index build (steps 1–4 and 6)

- **Changed:** the human approved the
  [index spec](specs/items-aliens-index.md) ("Approved", chat), and the open
  Rosalite and Veridite question was approved as written. Built in three
  commits (`fadcb96`, `1716679`, and the lobby commit that adds this entry):
  - **Rules:** [IndexConfig](../src/shared/Config/IndexConfig.luau) holds the
    32 entries and the index's own text.
    [IndexRules](../src/shared/Modules/IndexRules.luau) works out names,
    Shield Level ranges, sources, alien appearances and card text from the
    game's config, and owns `Normalize` and the stage rules.
    [ItemDisplayName](../src/shared/Modules/ItemDisplayName.luau) is now
    shared with the interaction prompt.
  - **Game server:** [IndexSystem](systems/IndexSystem.md) records
    discoveries through new success signals on Mining, WorldItem, Sack,
    Crafting, Hunger and RangedWeapon.
    - **Saving:** writes go through `PlayerDataService.UpdateIndex`. A
      throttled per-player save thread confirms an `IndexRevision:<n>` marker
      ([PlayerDataSystem](systems/PlayerDataSystem.md#items--aliens-index)).
    - **Notice:** the in-run "New Index Entry" notice uses
      `IndexDiscovered`.
    - **Run id:** `RunSessionSystem.GetEffectiveRunId` gives settlement and
      the index one Studio run id.
    - **Debug:** a Studio `IndexStatus` debug command reads the saved index.
  - **Lobby:** `IndexLobbySystem` sends `IndexSnapshot` and handles
    `IndexRequest` (Sync and MarkSeen). The recap card says "REWARDS SECURED
    // N NEW INDEX ENTRIES". `lobby.project.json` maps 15 ore and food models
    into `ReplicatedStorage.IndexModels`. The lobby `IndexController` binds
    the artist's future `LobbyHUD` and `IndexUI` by name.
  - **Deviations from the spec:** listed in its "Build notes (2026-11-03)".
- **Reviews:** a fresh Claude reviewer checked each step.
  - **Step 1:** fixed the "Lunar Mre" notice (`noticeName`), the
    class-kit wording, and the test gaps.
  - **Step 2:** no safety defects. Hardening: the encounter-loop `xpcall`,
    weak-keyed player tables, a `MAX_REVISION` cap, and save-marker tests.
  - **Lobby side:** no exploits or wire problems. Fixed in the controller:
    - late snapshots now recolour card models
    - taps through a visible detail panel are ignored
    - the detail model remounts only on a change, and NEW marks are resent
      after a dropped request
    - unbind hides the screen and retries the replacement
    - a close token
    - the model turns about its bounding-box centre
- **Tests:** `run-rules-tests.mjs` runs 33 reports, including
  `IndexRulesTests` (270 cases) and `IndexControllerTests` (59). The 62
  related offline runners pass. Six sliced-function harnesses and the two
  class-shop harnesses needed the new names stubbed. luau-lsp shows no new
  diagnostics in the touched files.
- **Studio (game dev place, fast mode, mock profile store):**
  - `SkipOpening` recorded the starter Pickaxe and a Sword Alien
    (Encountered, then Defeated, or straight to Defeated), and saves
    confirmed (`Saved=true`).
  - Real `MiningRequest`s recorded Coal and Iron once each.
  - The owner received `IndexDiscovered`, and the HUD row `index:Pickaxe` was
    created.
  - The console was clean. Two ByteNet read errors came only from
    command-bar copies of `Network` on the client; a clean run had none.
  - Rojo had missed the new `ItemDisplayName.luau` until the file was
    recreated.
- **Status:** steps 1–4 and 6 of the spec's build order are done, except
  for the parts listed under Next.
- **Next:**
  1. **Step 5:** Figma frames for the phone (844×390), tablet and desktop,
     then the human's approval, then the artist builds `LobbyHUD` and
     `IndexUI` in the lobby place with the names in the spec's UI handoff.
  2. **Export the 17 place-only models** (Lunar MRE, Battery, 12 gear items,
     3 aliens) to `assets/models/index/` and map them in
     `lobby.project.json`.
     - **Where they are:** all 17 are in the game place under
       `ServerStorage.Assets.ItemModels.{Tools,WorldItems}` and
       `ServerStorage.Assets.Enemies`.
     - **Route found:** `SerializationService:SerializeInstancesAsync`
       works from `execute_luau` in Edit and returns binary `.rbxm` bytes
       (Battery: 22 KB, `<roblox!` header).
     - **Still to work out:** how to get the bytes to disk without flooding
       the session's context, for example base64 output saved to a file and
       then decoded.
     - **Before saving:** convert the 12 gear `Tool`s into `Model`s (the
       controller expects a PVInstance), and strip scripts and sounds.
  3. **Lobby Studio playtest at three sizes** once the screens exist. It
     covers acceptance checks 1, 7, 9, 10 and 11, and
     `IndexRequest` spam with junk ids.
  4. **Check in Studio** the paths not yet seen: drag, sack, craft, eat,
     battery, the class-kit Ration Bar (not granted in this Studio session),
     and the notice drawing on screen (needs an unlocked screen).
- **Open questions:**
  - Should a first-ever ore found by pickup keep its "New Index Entry" row
    when the player then mines that ore within a few seconds? It's an accepted
    nit for now.

## 2026-11-03 - Claude - Items & Aliens Index Figma draft (step 5)

- **What changed:** the index screen and the lobby Index button are drafted
  in the project's Figma file, in section `Items & Aliens Index (draft)` on
  page `02 / Components and exports`
  (<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=164-1416>).
  - **Frames:**
    - Phone 844×390: the lobby button, Ores with nothing open, Coal open,
      and Aliens with Sword Alien open.
    - Tablet 1024×768: the lobby button, Items with Ration Bar open, and a
      locked Brute Alien open.
    - Desktop 1920×1080: the lobby button, and Ores with Iron open.
  - **Components and look:** `Index/Card`, `Index/Tab` and `Index/Button`, in
    the approved Fabricator menu v2 style with the `HUD / Artist` variables.
    Layer names are the Studio names `IndexController` binds.
  - **Copy:** real `IndexRules.Describe` output, from an offline dump through
    the rules-test bundle.
  - **Card art:** headless Blender renders of the ore, food and alien GLBs,
    plus black silhouettes for locked cards, uploaded to Figma as stand-ins
    for the viewports. They aren't in the repo.
  - **Docs:** the spec's UI handoff has a "Figma draft" subsection,
    [figma-workflow](ui/figma-workflow.md) lists the section, and
    [IndexSystem](systems/IndexSystem.md) has two new known issues.
- **Found while drafting:**
  - **Alien pose:** alien cards would likely show a T-pose, because a plain
    `ViewportFrame` clone plays no animation (verify in Studio).
  - **Button overlap:** `LobbyHUD` isn't hidden while the class menu or the
    phone party picker is open.
  - **Empty labels:** `SourceT` is empty for ores, and locked entries leave
    every panel label but `NameT` empty. The build should collapse empty
    labels.
- **Status:** the draft is done and waiting for the human's review. No code
  changed.
- **Next:**
  1. The human reviews the Figma draft. Revise it until it's approved.
  2. Then the artist (or Claude through `robloxstudio`, if the human says
     so) builds `LobbyHUD` and `IndexUI` in the lobby place.
  3. Export the 17 place-only models, as in the previous entry.
  4. Lobby Studio playtest at three sizes.
- **Open questions** (also in the Figma notes):
  1. Pose the aliens for the index, or keep the rest pose?
  2. Keep the small "Index" label under the button?
  3. Hide `LobbyHUD` while the class menu or party picker is open?

## 2026-11-03 - Claude - Index review decisions applied

- **Human's review of the Figma draft:**
  - Aliens show their idle pose, not the T-pose.
  - Make the Index button icon a bit smaller.
  - Hide the button while the class menu or the party picker is open.
- **What changed:**
  - **Figma:**
    - The three alien images are re-rendered from
      `aliens-v2/*/anims/idle.blend` at the first idle frame.
    - The `Index/Button` icon went from 96 to 80 px at desktop scale (44 px on
      a phone), and the button instances were rebuilt in all three lobby
      frames.
    - The notes panel records the decisions.
  - **[IndexController](../src/lobby/client/Controllers/IndexController.luau):**
    - While `GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE` or
      `GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME` is true on the
      local player, it disables `LobbyHUD`, closes an open index and refuses
      to open one.
    - Card names are title case (`IndexRules.GetNoticeName`), matching the
      draft and the fabricator rows. The detail name stays upper case.
  - **Tests:** [IndexControllerTests](../src/server/Tests/IndexControllerTests.luau)
    grew from 59 to 77 cases.
    - The doubles gained `GetAttributeChangedSignal`.
    - New cases cover both menus in either order, binding while a menu is
      open, and title-case names.
  - **Docs:** the [spec](specs/items-aliens-index.md#figma-draft-2026-11-03)
    records the decisions, and its "Models in the lobby" section now requires
    the aliens to be exported posed. [IndexSystem](systems/IndexSystem.md) is
    updated.
- **Review:** a fresh Claude reviewer found no significant defects. It
  dumped all 32 card names offline, and each reads well. Fixed from its
  low-severity notes:
  - Hiding the HUD mid-press now resets the button's press dip.
  - New tests cover a class menu that's already open at bind and rebinding
    while blocked.
  - The test double's `SetAttribute` no longer fires when the value is
    unchanged.
- **Checks:** all 33 rules reports pass, `stylua --check src` is clean, and
  luau-lsp shows no diagnostics in the changed files.
- **Status:** done. The draft is reviewed, so the screens can be built in
  Studio.
- **Next:**
  1. Build `LobbyHUD` and `IndexUI` in the lobby place from the Figma frames.
     The artist does this, or Claude through `robloxstudio` if the human
     says so.
  2. Export the 17 place-only models. The 3 aliens are exported posed: bake
     each joint's first idle-frame transform into the rig before saving.
  3. Lobby Studio playtest at three sizes, including opening the class menu
     and party picker with the index open.

## 2026-11-03 - Claude - Index screens built in code

- **Ask:** the human said "You build them" (the index screens), instead of
  the artist.
- **What changed:**
  - **New [IndexLayout](../src/lobby/client/UI/IndexLayout.luau):** it builds
    `LobbyHUD` (the Index button) and `IndexUI` in code, from the approved
    Figma draft, with the names `IndexController` binds.
    - The approach follows `FabricatorMenuLayout`: phone, tablet and desktop
      pixel metrics in `IndexConfig.UI.LAYOUT`, interpolated in between, and
      laid out again when the screen size changes.
    - Tabs are styled from the `Selected` attribute and cards from a new
      `Open` attribute. The counter tip is dim while locked.
    - The entry panel stacks its labels by their real height.
  - **[IndexController](../src/lobby/client/Controllers/IndexController.luau):**
    - It builds the layout at `Start`, unless StarterGui or PlayerGui
      already has ScreenGuis with those names.
    - It sets `Open` on the open entry's card.
  - **[IndexConfig](../src/shared/Config/IndexConfig.luau):** gains
    `UI.LAYOUT` and the screen copy.
  - **Icon:** `assets/ui/icons/IndexBook.png` is the white book icon,
    exported from Figma.
  - **Tests:** the rules runner registers `IndexLayout`, and
    `IndexControllerTests` is now 227 cases. New cases cover the sizing
    maths, the `Open` mark and when the layout gets built.
- **Why code, not a Studio tree:**
  - Nothing depends on saving the lobby place.
  - Only the game place was open in Studio.
  - The fabricator menu already set the pattern.
- **Checked in Studio** (game dev place, Edit, a temporary copy in CoreGui,
  removed afterwards):
  - Columns are 4, 3, 4 and 5 at 844×390, a 750×369 notched safe area,
    1024×768 and 1920×1080.
  - The longest panel text fits at every size, and tabs, Close and Back are
    at least 44 px.
  - The attribute styling works.
- **Review:** a fresh Claude reviewer found no blocking defects. Fixed from
  its findings:
  - The "Tap a card" hint showed through the see-through entry panel; it
    now hides while an entry is open.
  - The panel's stacking now undoes the open/close UIScale.
  - The button is sized from its own ScreenGui, and the screen lays out
    again when it's enabled.
  - `Start` waits for the place to load on its own thread, and warns if
    the place ships only one of the two screens.
  - An unused config key was replaced by the keys the layout reads.
  The second Studio check confirmed the hint hides and that a 0.96 scale
  shifts the stack by 3 px at most.
- **Failed or unverified:**
  - **Icon upload:** Studio's MCP image upload timed out twice; Studio never
    fetched the file. The Studio log shows the network stall from memory
    `studio-http-stall`: every host, `localhost` included, times out after
    300 s, and "Curl connect failed… file descriptor count is -1". Studio
    had been open since 2026-11-01. Restarting Studio should clear it. A drawn book stands in until the icon is uploaded and
    its id goes in `LAYOUT.ASSETS.INDEX_ICON`.
  - **Screenshots:** `screen_capture` timed out, probably from the same
    network stall, so how it looks is unverified.
  - **Lobby playtest:** not run, because the lobby place wasn't open.
- **Status:** built, tested offline, measured in Studio. The visual check
  and lobby playtest are still to do.
- **Next:**
  1. Upload `assets/ui/icons/IndexBook.png` and set `INDEX_ICON`.
  2. Open the lobby dev place with `rojo serve lobby.project.json`, then
     playtest:
     - open the index on each tab, open entries, Back, Close;
     - open the class menu and party picker with the index open;
     - check the phone, tablet and desktop sizes with screenshots.
  3. Export the 17 place-only models (the aliens posed).

## 2026-11-03 - Claude - Index models exported to the lobby (step 4)

- **Ask:** the human was away from Studio and asked whether the index could
  move forward meanwhile. Studio's network was still stalled (memory
  `studio-http-stall`), so the icon upload, screenshots and the lobby
  playtest stay blocked. The model export only needed the open game place.
- **What changed:**
  - **17 new models** in `assets/models/index/<entryId>.rbxmx`: Lunar MRE,
    Battery, the 12 gear items and the 3 aliens. They're mapped in
    `lobby.project.json`, so all 32 index entries now have a model.
  - **New tools in `tools/index-models/`:**
    - `dump_index_models.luau` runs read-only through the Studio MCP in the
      game dev place.
    - `build_index_models.py` writes the files from that dump.
    - The output files are lean: visible anchored parts only, MeshParts with
      `CollisionFidelity` Box, no scripts, joints, Humanoid or attributes.
      The full `.rbxm` export was about 1 MB, nearly all collision data;
      these files total about 340 KB.
  - **Aliens posed** at the first keyframe of each rig's `anims/idle.rbxmx`,
    the file the uploader sends (`upload_fbx_open_cloud.py:73`).
  - **`IndexConfig.MODELS.YAW_DEGREES`:**
    - The aliens turn 180°: they face −Z and the camera sits on +Z.
    - Pickaxe, Space Knife and Energy Rifle turn 90°: they lie along Z.
  - **Docs:** the spec ("Models in the lobby", "Build notes") and
    [IndexSystem](systems/IndexSystem.md) are updated.
- **Checks:**
  - **The dump matches Studio:** per-model fingerprints (part count,
    positions, sizes, mesh and map ids, colours, joint and weld counts) are
    equal for all 17.
  - **The joints are consistent:** each alien's Motor6D chain rebuilds its
    rest-pose parts within 0.005 studs, and every idle pose has a joint.
  - **The pose is right:**
    - The hands drop about 2.3 studs from the T-pose, and the feet stay put.
    - A box drawing of the posed Brute matches
      `brute/anims/idle-strip-front.png` (arms down, club low in the right
      hand).
  - **The lobby builds:** `rojo build lobby.project.json` builds with all
    32 models, and their meshes, maps and settings survive.
  - **Byte-exact copy:** the dump script was run again in Studio, and its
    output matched the saved dump exactly (27,056 bytes, same hash).
  - **Tests:** all 33 rules reports pass (`IndexControllerTests` 229), and
    `stylua --check src` is clean. luau-lsp is clean on the controller
    with a lobby sourcemap.
- **Review:** a fresh Claude reviewer confirmed the maths, the XML, the
  mapping and the yaw directions. Fixed from its findings:
  - **The yaw moved the camera.** The viewport light is fixed in world
    space, so the turned aliens would have shown their unlit side.
    `mountModel` now turns the model about its centre instead, and a new
    test covers it.
  - **The dump could skip visuals silently.** It now prints `X` lines
    for part children it can't copy, and the builder stops on them and on
    part classes other than Part and MeshPart.
  - **A renamed source would hang the dump.** It uses `FindFirstChild`
    and errors.
  - Left as is: the opaque grip `Handle` blocks on the Pickaxe, Space
    Knife and Energy Rifle are exported as they are in the game (verify
    they stay hidden inside the mesh).
- **Status:** step 4 is done offline. How the 17 models look in the lobby
  viewports is unverified.
- **Next** (needs Studio restarted; save first):
  1. Upload `assets/ui/icons/IndexBook.png` and set `INDEX_ICON`.
  2. Open the lobby dev place with `rojo serve lobby.project.json`, then
     playtest the index:
     - open each tab and entry, then Back and Close;
     - open the class menu and party picker while the index is open;
     - take screenshots at phone, tablet and desktop sizes.
  3. While playtesting, check the new models:
     - the Battery label and the bracelets (these lie flat) may need a
       `YAW_DEGREES` turn;
     - check that the Space Knife reads side-on.

## 2026-11-05 - Claude - Run intro sounds wired and played; index icon set

- **Ask:** the start of the human's release day (chat, 2026-11-05). The human:
  - picked the run intro takes by ear: ending music 2 (already in), radio squelch 1,
    shuttle descent 1, touchdown 1, ramp hydraulics 3, shuttle liftoff 3, sky explosion 3,
    radio cut 2, camp power down 1;
  - uploaded the index icon as `84759990844435`;
  - ran the audio upload for the eight new sounds;
  - parked the `claude/polish-vfx-sfx` WIP branch until the smaller items are done.
- **What changed:**
  - `f5a1033`: `IndexConfig` `LAYOUT.ASSETS.INDEX_ICON` is set, so the lobby's index
    button drops its stand-in.
  - `a3a9502`: the picks are in the manifest, and the intro plays them as cues.
    - `RUN_INTRO.SOUNDS` holds the clips and cues. `RunIntroTimeline.BuildSoundCues`
      adds a squelch at each caption, and `GetCueOffset` handles late clients.
    - `RunIntroController` makes one Sound per cue in `SoundService.RunIntroSounds`
      (SFX group), preloads them, and fades them out on skip or cancel.
    - Start times come from each take's envelope, decoded in headless Blender (the
      bundled `aud` module). The tests check them against the shuttle and sky config.
  - This entry's commit: the eight asset IDs. `GameConfig.AUDIO.ONBOARDING_V2.RADIO_INTERFERENCE`
    now uses the radio cut, as the spec planned. The docs are updated:
    [RunIntro](systems/RunIntro.md), [sound-effects](assets/sound-effects.md), and the
    spec's [results](specs/run-intro-cutscene.md#sound-wiring-results-2026-11-05).
- **Checks:**
  - All 33 rules reports pass; `RunIntroTimelineTests` grew from 110 to 147 cases.
    luau-lsp shows nothing in the changed files.
  - A fresh Claude reviewer found no high or medium bugs. All four lows are fixed:
    - unloaded one-shots now wait, and are dropped if they load too late;
    - a seeking cue can't be joined past the end of its take;
    - the tests now cover the real caption list and that every sound ends before the
      fade out;
    - the tests check the clip fields.
  - Three Plays on the Game place, seed 104729. Every cue fired within 0.05 s.
    Skip at 15.5 s faded liftoff out in 0.4 s, and nothing started after a skip.
    Nothing was left over after a skip or a full run, and there were no intro warnings.
- **Status:** done and measured, but not heard by the human. The volumes are first
  guesses (verify by ear). `StudioPlayRunIntro` is cleared again in the dev place.
- **Next:**
  1. The human plays the intro with sound. Set `StudioPlayRunIntro=true` on Workspace
     before Play, or Play with `StudioFastMode` off. Then tune `RUN_INTRO.SOUNDS.CLIPS.*.VOLUME`.
  2. Optional: the streak whoosh before the hit (spec: reuse `RaidAudio.incoming`).
  3. The human's test list from this morning, then the QA reports.
  4. Later: the `claude/polish-vfx-sfx` WIP branch.
- **Open:** `MOTION_PING` and `ALIEN_SCREECH` are still blank, so first contact warns
  about them. One Play logged `Unexpected error occurred` for 18 unrelated asset IDs; the
  next Play didn't (Studio transient, verify if it comes back).

## 2026-11-05 - Claude - Run intro revision 2: spec, loading text, timing pass v2

- **Ask:** the human played the intro and disliked three things (chat, 2026-11-05): the
  crew were blocks, it was too fast, and the camp ending made no sense. They asked for a
  new flow:
  - a chase, then a cabin scene where the crew learn why they're going;
  - the landing beats, slower;
  - shake and blur after the hit, a fall that's seen to hit the ground, Control calling, and
    the radio cutting;
  - an ending walk into the unknown, starting close on the local player;
  - no "Landing the Shuttle…" on the loader.

  Their picks: voiced lines plus captions, the pilot and Control speak, every run with Skip,
  and a new cabin set. They approved
  [revision 2](specs/run-intro-cutscene.md#revision-2-proposed-2026-11-05) ("Approve, start
  building").
- **What changed:**
  - `cbda165`: revision 2 of the spec.
  - `9353f42`: the loader status is the percentage alone, then "Ready!".
    `LoadingTimeline.StatusText` shows `STATUS_PERCENT_FORMAT` when the label is empty.
  - Timing pass v2 (this entry's commit). The scene now runs 63.9 s.
    - **New shots:** `Chase` (Ship space), `CabinCrew` and `Cockpit` (Cabin space), and
      `TheFall`, which turns from the hit's camera to track the ship. The landing beats are
      about 1.3–1.6× slower, and every cue was re-timed with them.
    - **Server crew copies:** `RunIntroSystem` copies each required crew member's character
      (or `RescueAstronautTemplate`) plus a `Pilot` into `ReplicatedStorage.RunIntroCrew`,
      stripped and anchored. It runs before Pending and again before Playing, and the folder
      is cleared on finish, cancel and Prepare.
    - **Client crew:** new `RunIntroCrew` checks each model, puts the local player in slot 1,
      and seats, walks or idles them.
    - **Stand-in cabin:** new `RunIntroCabin`, a parts cabin `CABIN.OFFSET` above the landing,
      shown only for the cabin shots.
    - **Shake and blur:** `ShotRules.GetShake` (chase rumble, decaying hit shake) and
      `GetBlurSize` drive the camera and a `RunIntroBlur` BlurEffect.
    - **Fall and impact:** the fall now ends on the ground. A stand-in fireball and impact
      flash sit on a nearer stage (`SKY_STAGE.NEAR_SCALE`), the ship hides at impact, and
      the radio cut plays there.
    - **Ending:** the walk goes away from camp (`CREW.WALK_OUT_DIRECTION`). Walking toward it
      showed the camp's red emergency light.
    - **Removed:** the camp lights, the `CampPowerDown` cue, and the block crew.
    - **Captions:** the 8-line draft voice script.
- **Checks:**
  - All 33 rules reports pass. `RunIntroShotRulesTests` has 465 cases, and
    `RunIntroTimelineTests` 192, including caption reading speed. After the review fixes,
    `RunIntroShotRulesTests` has 486. The loader tests pass.
  - luau-lsp shows nothing in the changed files, and `stylua --check src` is clean.
  - Four solo Plays on the Game place, seed 104729, with probes and screenshots
    ([results](specs/run-intro-cutscene.md#timing-pass-v2-results-2026-11-05)). Fixed from
    them: the cramped cabin, the cockpit camera, the dark Moon backdrop, the cabin showing in
    the chase, the invisible fall, and the red-lit ending.
  - A fresh Claude reviewer found nothing high and one medium: the cut into `TheFall`
    jumped to the ship. It now eases on over 1.2 s. All the lows are fixed:
    - a reseated actor keeping its old seat;
    - late crew copies, now picked up after a short delay;
    - the shuttle model leaking after the impact;
    - the impact flash running into the walk;
    - the crew folder left full on other run endings;
    - template stand-ins never upgraded;
    - NaN crew orders and nil clones;
    - weak tests, and tunables in code.

    The fixes were checked by tests and luau-lsp, not replayed in Studio, because the human
    was using it. `StudioFastMode` was found off, and was left as the human set it.
- **Status:** build step 1 is done and committed, waiting for the human's pacing verdict.
  `StudioPlayRunIntro` is on in the dev place, but `StudioFastMode` is off, so every Play shows
  the intro anyway.
- **Next:**
  1. The human plays the intro and judges the pacing and shots.
  2. Step 2, the cabin set: sample render, verdict, build, upload, install.
  3. Steps 3 to 6: the pilot's look, the chase trails and ground impact, the voices
     (`generate_sfx.py` gets a `voice` kind), and the new sounds.
- **Open:**
  - two or more clients, large avatars, and a crew member without a loaded character;
  - phones;
  - other seeds, where a ridge may hide the impact;
  - the ElevenLabs text-to-speech licence and the audio upload quota (verify).
## 2026-11-05 - Claude - Polish pass finished and reviewed (not playtested)

- **Ask:** the human asked to pick the polish branch back up without disturbing their
  cutscene work on the dev branch (chat, 2026-11-05). Everything ran in the
  `claude/polish-vfx-sfx` worktree. Studio, Rojo and the main checkout were not touched.
- **What changed:**
  - `4f82184` merges `codex/lobby-roster-balance-20261008` (`9353f42`) into the branch.
    The conflicts were additive: the sound manifest, generated takes, upload ledger,
    hotbar, its tests and this log.
  - Two Claude builders finished the UI and mining hookups. Most items were already
    wired. New:
    - sounds for the lobby Index screens;
    - the `pickaxe_swing` cue, on misses only;
    - nine double sounds removed (notification quiet list and one cue per batch,
      hotbar item/equip claim, fabricator Back, accept and collect, Foundation step
      dings, lobby confirm).
  - Three fresh Claude reviewers read the diff against `9353f42`. This entry's commit
    fixes what they found:
    - pooled effect lights came on when Performance Mode was turned off (EffectPool);
    - combat flashes ignored ReducedHudMotion (new `AlienHitFlash`,
      `AlienDeathFlash` and `ShieldRippleFlash` templates);
    - crossing the dome stacked `dome_pass`, the visor sound and `oxygen_refill`
      (`dome_pass` dropped; the refill waits `OXYGEN.REFILL_DELAY_SECONDS`);
    - `item_acquired` could chime on rejoin (HUDHotbar);
    - phone action buttons clicked over every mine and store tap (click removed);
    - Help and Settings played a click plus the open cue;
    - server-forced fabricator closes played `ui_close`, and the exit key was silent
      for a round trip;
    - the fabricator filter cue was inverted;
    - `PerformanceModeChosen` is now published before `PerformanceMode`, the lobby
      preloads only 2D cues, and a mangled comment is fixed.
  - Docs: [SoundCues](systems/SoundCues.md) maps where every cue plays,
    [EnemySystem](systems/EnemySystem.md) notes the server hit-sound flag, and
    [sound-effects](assets/sound-effects.md) marks `dome_pass` unused.
- **Checks:**
  - All 64 `tools/**/run-*.mjs` runners and `tools/hud/settings-graphics-tests.mjs`
    pass.
  - Every changed Luau file compiles. luau-lsp shows no diagnostics beyond those
    already on `9353f42`; AstronautController, MobileActionButton, HUDBanner,
    InteractionController and ClassMenuController have older ones.
  - New tests: hotbar rejoin, quiet forced fabricator close, delayed refill, and
    mining feedback routing (`tools/vfx/run-mining-feedback-tests.mjs`).
- **Status:** code complete and reviewed, but not playtested and not heard by the
  human. Committed on `claude/polish-vfx-sfx`, not pushed.
- **Next:**
  1. Playtest this branch in a second Studio window, or after the cutscene work. Serve
     this worktree with Rojo on its own port (34874), never 34872 or 34873 while
     another session uses them.
  2. Check that each cue fires once, with nothing on join, rejoin or respawn. Check
     effects at full speed, the mood grade with Performance Mode on and off,
     ReducedHudMotion flashes, and the lobby countdown ticks on a phone.
  3. The human re-picks Claude's 37 takes by ear.
  4. Merge into the dev branch once the human approves it, then push.
- **Open (verify):**
  - the raid drop tint stacking (`MOOD.RAID` against RaidGrade);
  - Roblox's default jump and landing sounds, if `DisableDefaultRobloxCharacterSounds`
    is off;
  - the swing cue is now 3D on the root part;
  - Hunger rising from another source inside the eat window would chime.

## 2026-11-05 - Claude - Run intro: glide from the crash into the walk

- **Ask:** the human liked the revision 2 timing pass except "the abrupt transition from
  selene 12 crashing to the character walking away" (chat, 2026-11-05).
- **What changed:**
  - **The cut is now one camera move.** `TheWalk` has `blendInSeconds = 2.4`.
    `RunIntroShotRules.GetBlendInAlpha` eases from 0 to 1, and `RunIntroController.updateShot`
    lerps the camera and field of view from where the previous shot ended to the walk's pose.
  - **Refactor:** the per-shot camera maths moved into `getShotFrame`, so the controller can
    find where the previous shot ended.
  - **Timing:** the impact holds 1.3 s before the glide, and the pull-back starts at 55.5.
    Reduced motion keeps the hard cut.
  - **Slot 6** moved ahead of the centre, so in a full party it can't stand between the walk
    camera and the local player.
- **Checks:**
  - All 33 rules reports pass; `RunIntroShotRulesTests` has 498 cases, covering the blend, the
    impact beat and the slot.
  - luau-lsp and `stylua --check` are clean.
  - Two Plays in Studio, solo, seed 104729. A probe saw no camera step over 2 studs or 8° from
    50 to 57 s. Frames show the impact hold and the settle behind the player.
- **Review:** a fresh Claude reviewer found nothing medium or high. Fixed from its lows: the
  fall's end frame is cached on the session instead of recomputed each frame, the cut test
  covers every other shot, and a stale comment was corrected. Left open: slot 3 may hide a
  left-leaning impact in parties of 3+ during the hold (verify with a full party).
- **Status:** done. The human hasn't seen the glide yet.
- **Next:** the human's verdict on the glide, then build step 2, the cabin set (sample render
  first).

## 2026-11-05 - Claude - Dark visor for every player; cutscene copies keep the face cover

- **Ask:** the human reported that players "lose their visor and get these weird eyebrow
  parts", in the cutscene and in multiplayer (chat, 2026-11-05).
- **Found:**
  - **The look depends on the appearance path.** Studio close-ups of the StarterCharacter
    covered all three paths:
    - default: the dark face cover behind the green glass visor;
    - face only, for an avatar with no hair: the face cover comes off, the cap stays, and its
      black `ForeheadBand` reads as eyebrows;
    - face and hair: the face cover and cap come off.

    With a real face behind it, the transparency-0.8 visor reads as missing.
  - **The cutscene copies were broken.** The face cover is held on with a `RigidConstraint`,
    and `RunIntroSystem.copyForIntro` stripped every `Constraint`. So every copy looked
    face-only, including the human's, whose own character is on the default path
    (`HairOutsideHelmetBounds`).
- **What changed:**
  - `PLAYER_APPEARANCE.ADAPT_PLAYER_FACES = false`: the human chose the dark visor for
    everyone. `PlayerAppearanceSystem.setupPlayer` returns early with the fallback reason
    `Disabled`.
  - The intro copier keeps `RigidConstraint` and `AnimationConstraint`, and strips every other
    constraint and body mover.
  - A dead or ragdolled character is copied as the template instead.
  - A fresh Claude reviewer found nothing of medium or high severity. Two of its lows became
    the allowlist and the ragdoll check.
  - The template pilot and the stand-ins now keep their AnimationConstraint joints. They used
    to fall apart on the client, so the pilot shot will look different (verify).
- **Checks:**
  - All 33 rules reports pass. luau-lsp shows nothing new; the type errors already in
    `PlayerAppearanceSystem` are in code this change didn't touch.
  - **Not played in Studio.** The Game Studio is synced to the polish branch's worktree, through
    the Rojo server the [Game VFX and sound effects](#local_092c482f-2f28-4676-8ea4-e4984cb73acb)
    session started on 34874. That session was using Studio, and its tree has neither this fix
    nor the glide (`5cb858a`).
- **Next:** once the polish branch merges this branch, or Studio reconnects to this
  checkout's Rojo on 34872, play a run and check that the face cover is on everyone, in game
  and in the cutscene.

## 2026-11-05 - Claude - Misty moonlight haze pass

- **Ask:** the human wanted the game to feel ethereal and hazy (chat, 2026-11-05).
  From Studio screenshots they picked the misty moonlight look: shot 2 for Performance
  Mode and shot 4 for high quality. They also asked for a page to review every
  polish-pass sound. Before the Studio check, the release session relayed their request
  to merge the dev branch (`d33ea77`: the intro glide and dark visors).
- **What changed:**
  - [WorldLightingConfig](../src/shared/Config/WorldLightingConfig.luau) `NORMAL`:
    - Brightness 1.2, exposure 0.15 and lavender ambient light.
    - Atmosphere density 0.5, offset 0.15, haze 2, glare 0.5, in silver-lavender.
    - A softer grade, and Bloom 0.5 / 32 / 1.2, which shows only with Performance
      Mode off.
    - `LOCKED_BRIGHTNESS` is gone, because the Atmosphere only glows with sunlight.
      Brightness now comes from each profile, so `RestoreAuthored` restores the
      authored value, and `NEUTRAL_TERRAIN` uses 2 again, as recorded in the QA doc.
  - [AmbienceFXController](../src/client/Controllers/AmbienceFXController.luau):
    - self-lit motes that drift up and twinkle (40 a second, or 10 in Performance
      Mode);
    - new `AmbientMist` ground sheets (4 a second, or 1), each emitted on its own
      Terrain point ahead of the camera;
    - both thin inside the dome, and stop outside normal play and under the
      `NeutralTerrain` and `NoAtmosphere` diagnostics.
    - The templates come from `tools/vfx/effects_ambience.py`.
  - Docs: [WorldLightingSystem](systems/WorldLightingSystem.md),
    [SoundCues](systems/SoundCues.md) and [MAP_GENERATION](MAP_GENERATION.md).
- **Review:** a fresh Claude reviewer found that the first mist box took its height from
  one ray, so mist floated over craters and sat on ridge tops. Now each sheet has its
  own ray. It also found that the fields ran during cinematics, the cabin and the
  diagnostics, and that the docs were stale. All are fixed.
- **Checks:**
  - All 64 offline runners and `settings-graphics-tests.mjs` pass, and luau-lsp is
    clean on the changed files.
  - Studio Play on seed 104729, high quality and Performance Mode, camp and toward the
    sun: no errors. Performance Mode had Bloom and shadows off, motes at 10 a second
    and mist at 1 a second.
  - The run intro's descent, sky shot and last shot read well with the haze.
- **Status:** done and committed on `claude/polish-vfx-sfx`, not pushed. Not yet played
  by the human or tried on a phone.
- **Next:**
  1. The human plays both modes, ideally once on a phone.
  2. Check that the flashlight and the event mood grades (tuned on the old dark look)
     still suit the brighter world.
  3. The human marks sound replacements on the review page:
     https://claude.ai/artifact/DACiDoYrGVGisnGBUqw7Hz
- **Open (verify):**
  - Through the intro cabin's window, the haze turns space deep blue.
  - In one cabin shot a crew member showed a plain head with no helmet; check against
    the visor change.
  - The glide into the last shot was checked only in stills.

## 2026-11-05 - Claude - Sound review round 1 applied; round 2 takes made

- **Ask:** the human sent their marks from the sound review page (chat, 2026-11-05):
  six take re-picks, 15 replacements (two of them as AI voice lines "like Subnautica"),
  and "remove `rescue_chime` completely".
- **What changed:**
  - Re-picks, uploaded and wired with loudness-matched volumes (Blender audaspace RMS
    against the old take):
    - `purchase_success` take 1 (`92720425688382`), `hit_confirm` 1 (`77698698243110`),
      `rifle_empty` 1 (`120644703244823`), `raid_drop_impact` 3 (`95596856691947`),
      `jump_pushoff` 3 (`104795932413787`) and `land_thud` 2 (`108928448478626`).
    - `rifle_empty`'s take is 13 dB quieter than the old one, so its volume is capped
      at 2.0.
    - `dome_pass` take 1 is recorded but not uploaded, because the cue is unused.
  - `rescue_chime` is removed:
    - AstronautController is back to the dev version, so RescueSystem's own rescue
      sound plays again.
    - `CombatFeedbackConfig.RESCUE` and the cue are gone, and the notification quiet
      rule for `rescue` now points at RescueSystem's sound.
  - [generate_sfx.py](../tools/audio/generate_sfx.py) has a `voice` kind:
    - ElevenLabs text-to-speech, with one voice per take, an optional filter preset and
      voice settings;
    - tests in `test_generate_sfx.py` (17 pass);
    - the fields are documented in the sound-effects skill.
  - Round 2 takes: 13 new sound-effect prompts written from the human's notes, plus
    `oxygen_critical` ("Oxygen critical.") and `generator_low_fuel` ("Generator fuel
    low."). The voice lines use Alice, Sarah and River through `bright_phone`, because
    Subnautica's PDA is a calm synthetic female voice. That made 45 requests, with no
    failures.
- **Status:** the re-picks and the removal are done. Round 2 takes wait for the human's
  picks; until then the old asset IDs stay live.
- **Next:** the human picks takes on the round 2 page. Then upload them (15 uploads),
  wire them with matched volumes (lower for `notify_tip`, `raid_alarm` and
  `oxygen_refill`, which the human called loud), and fast-forward the dev branch.

## 2026-11-05 - Claude - Sound review round 2 applied

- **Ask:** the human's round 2 picks (chat, 2026-11-05):
  - 11 takes picked;
  - `craft_complete`: none, try again, "should just be a ding";
  - `player_hurt`: no audio needed;
  - `oxygen_critical` and `generator_low_fuel`: no audio; use a notification instead.
- **What changed:**
  - Eleven picks are uploaded and wired, with volumes matched to the old live takes,
    which were recovered from `cbc751c` and measured with Blender audaspace.
    `notify_tip`, `oxygen_refill` (-4 dB) and `raid_alarm` (-6 dB) sit below that, since
    the human called them loud. The picks:
    - `ui_open` take 2, `ui_confirm` 2, `notify_tip` 3, `notify_good` 2,
      `notify_problem` 2;
    - `raid_alarm` 1, `item_acquired` 1, `oxygen_refill` 2;
    - `alien_hit` 2, `alien_hurt` 2, `alien_death` 3.
    - The asset IDs are in `tools/model-install/uploaded-assets.json`.
  - `player_hurt` is removed. CombatFeedbackController keeps only the camera knock.
  - Critical oxygen and low generator fuel are now silent HUD notifications:
    `HUDNotificationSources.OxygenCritical` and `GeneratorLowFuel`, copy in
    `HUDConfig.NOTIFICATIONS.COPY`, and `UIFeedbackConfig` `QUIET_KINDS`. They repeat
    every 10 s and 20 s while the state lasts. Their cues are gone from
    SoundCueConfig, and the ambience tests check the notifications.
  - `craft_complete`: three new "single soft ding" takes, on the Craft Complete Ding
    page: https://claude.ai/artifact/TqRLsQqXNX3czwPkxujAgL
- **Checks:** all 64 offline runners and the graphics test pass. luau-lsp is clean on
  the changed files, apart from an older error at `HUDNotificationSources.luau:54`.
- **Status:** committed on `claude/polish-vfx-sfx`. It isn't merged into the dev branch
  or pushed, and it isn't played in Studio.
- **Next:**
  1. The human picks a craft_complete take (1 upload).
  2. Playtest the new sounds and both notifications.
  3. Fast-forward the dev branch and push when the human asks.
- **Follow-up (same day):** the human picked `craft_complete` round 3 take 2 (chat,
  2026-11-05). It is uploaded as `122614550139205` and wired at volume 2.0, the cap: the
  plain ding is about 19.5 dB softer than the old take. The fabricator, mining-feedback,
  rules and tool-audio runners pass.
## 2026-11-05 - Claude - Run intro: typewriter captions, new sounds, chase and crash effects

- **Ask:** "finish the cutscene" (chat, 2026-11-05). Along the way the human:
  - heard all 21 ElevenLabs voices and dropped voiced lines ("scrap that idea");
  - asked for captions without the grey box, with a typewriter;
  - picked takes for the three new sounds and uploaded them;
  - kept the new moon haze in the chase and cabin.
- **What changed:**
  - `4ef5f90`: `generate_sfx.py` gained `"kind": "voice"` and `--voices` (a free preview
    page). Unused now that voices are dropped, but kept.
  - `ebb2c4d`: takes for `intro_chase_flyby`, `intro_cabin_hum` and `intro_crash_impact`.
  - **Captions:**
    - no box: bold white text with a black `UIStroke`, CONTROL in cyan and PILOT in amber;
    - a typewriter at 40 characters a second, driven by the new pure module
      `RunIntroCaption`, from scene time, set in a layout effect so a line never flashes in full;
    - reduced motion shows the whole line.
  - **Sounds:** `ChaseFlyby` (take 1, at 1.4 s), `CabinHum` (take 3, looping 5.8–18.8 s, stopped
    after its fade) and `CrashImpact` (take 3, at 51 s). Looping uses the new
    `Timeline.GetJoinLength` and `GetTakePosition`.
  - **Effects:** the generated `ShuttleGroundImpact` replaces the stand-in flash on the near
    stage. The generated `ShuttleChaseTrail` exhaust runs on the main nozzles during the chase.
    Both are built by `tools/vfx/effects_intro.py`; a subagent authored them.
- **Checks:**
  - All 34 rules reports pass, with a new `RunIntroCaptionTests`. luau-lsp and stylua are
    clean.
  - One Studio Play, seed 104729, with frames and a probe:
    - every sound fired on cue;
    - the typewriter advanced;
    - the chase exhaust was on only during the chase;
    - the impact played at 51 s;
    - the face cover stayed on, and the pilot sat whole;
    - no intro warnings.
  - A fresh Claude reviewer found nothing of high or medium severity, and its lows are fixed.
- **Status:** done, except the cabin set: a subagent is building the Blender sample, which waits
  for the human's verdict. The phone caption size (min 14 px) isn't checked on a device (verify).
- **Next:**
  1. The cabin sample: renders, the human's verdict, the build, upload and install.
  2. Judge the new sounds' volumes by ear.
  3. A two-client run.

## 2026-11-05 - Claude - Run intro: the real cabin set is in

- **Ask:** the human approved the cabin sample ("Looks right") and uploaded it (chat, 2026-11-05).
- **What changed:**
  - `de5dc9f`: the sample (Blender build, renders, brief).
  - `8af080b`: the uploader target.
  - This entry's commit:
    - the Studio installer for `Cabin_Selene12`, mirroring the shuttle's (a subagent built it);
    - `luau_block()` in `model_install_common.py`, so the shuttle builder reads only its own
      table;
    - `RunIntroCabin` now clones the installed template, lights it at its markers and sets the
      glass, and falls back to the stand-in.
- **Checks:**
  - Install in the dev place: the fit residual was about 1e-6 studs and the self-validation
    passed.
  - Play: the real model was used, with 6 lights and the glass at 0.85. The crew and pilot sat on
    their seats, and frames of both cabin shots look right.
  - All 34 rules reports pass, and so do the 79 installer tests.
  - A fresh Claude reviewer found one medium: the cabin's meshes were never preloaded, so on a
    phone with nothing cached the room could pop in. They're now preloaded with the scene. Also
    fixed from its lows:
    - the installer checks the root's pivot offset, and the client honours it;
    - a missing light marker warns;
    - the fallback says why it was used;
    - `luau_block` refuses long brackets instead of cutting a table short.
- **Status:** the cutscene is complete as specced. The only stand-in left is the falling fireball.
  The human saved the place afterwards, which keeps the cabin and shuttle templates (chat, 2026-11-05).
- **Open (verify):**
  - bulky avatars against the harness bars, and the pilot's knees against the console;
  - two clients;
  - phones;
  - the new sounds' volumes by ear.
- **Merge (same day):** before the push, the dev branch's 10 new commits were merged in.
  The dev branch had added its own voice-line support to `generate_sfx.py`, with one
  `voiceId` per line. That version is kept, along with its tests and skill notes, because
  the run intro uses it. This branch's per-take voice version is dropped. The unused
  `oxygen_critical` and `generator_low_fuel` voice entries and takes are deleted. All 64
  runners pass on the merge.

## 2026-11-05 - Claude - Release list item 1: the day clock

- **Ask:** the human sent the pre-release list as a screenshot. It's recorded in
  [qa/2026-11-05-release-list.md](qa/2026-11-05-release-list.md) and is being worked
  one item at a time. Item 1 was a countdown to the next day, top left, not covered
  by the Roblox top bar (chat, 2026-11-05).
- **What changed:**
  - `DayCycle` publishes `DayEndsAt`, and its loop now wakes on the day boundary.
  - New `HUDClock` (`NEXT DAY` over `m:ss`, under the left top line), with the
    `DayClockRules` it uses.
  - A `clock` HUD group, and the phone scale for the clock.
  - HUDResponsive drops the scale of a removed piece.
  - Spec: [day-clock.md](specs/day-clock.md). Notes:
    [HUDController](systems/HUDController.md#day-clock-2026-11-05),
    [DayCycle](systems/DayCycle.md).
- **Checks:**
  - All 35 rules suites pass, including the new `DayClockRulesTests` and the
    `DayEndsAt` cases in `StudioDebugCommandRulesTests`.
  - All HUD runners pass, including the new `run-clock-tests.mjs` (131 checks).
  - Mutations were caught: the pulse reversal, the reveal wake, the pulse guards,
    the registration gate, built-frame cleanup, the boundary wake, the republish
    tolerance and the Lost reset.
  - luau-lsp is clean on the changed files, and stylua passes.
  - Studio desktop Play: countdown, rollover, last-10-s pulse and EndDay all worked,
    and nothing logged.
  - A fresh Claude reviewer found no high-severity issues. The follow-ups it
    suggested were all done: server tests, the separate group, the boundary wake,
    the clamp, tighter tests and the scale cleanup.
- **Status:** done. The human approved the look ("Looks good").
- **Open (verify):** phone and tablet screenshots; the device simulator wasn't
  switched.
- **Next:** the raid marker and spectator restyle the human asked for mid-task
  ([spec](specs/raid-and-spectator-arrows.md), options picked in chat), then
  release item 2 (buff the Energy Rifle). Item 3 (polish-pass sounds) looks like
  it's being handled in the sound review commits on this branch (`7fb8487`,
  `0e107ea`) (verify with the human).

## 2026-11-05 - Claude - Raid marker and spectator controls in the tutorial-arrow style

- **Ask:** mid-way through the clock, the human asked why the raid-area UI still
  used the old style, and to replace it and the spectator UI "in the style of the
  tutorial arrow" (chat, 2026-11-05). Both had been left on the old boxed Moon
  style:
  - the raid marker was explicitly kept on 2026-10-20 (`ca3e944`);
  - the spectator panel lived in the place's old `GameHUD`.

  The human picked "Red dot + label" and "Bottom center".
- **What changed:**
  - New `GuidanceChevron`, the tutorial chevron as plain instances.
  - `RaidGuidanceController` rebuilt: an edge or in-view chevron with the red dot
    and a `RAID AREA` / distance label. Off screen it steps out of HUD pieces.
  - `SpectateController` rebuilt as `SpectateHUD`: title, name, chevron buttons,
    Q/E and L1/R1.
  - The old spectate layout is removed from VisualSystem, and `MoonRuntime` is
    deleted.
  - Spec: [raid-and-spectator-arrows.md](specs/raid-and-spectator-arrows.md).
    Notes: [RaidDirector](systems/RaidDirector.md#guidance-marker-restyle-2026-11-05),
    [PlayerLifeSystem](systems/PlayerLifeSystem.md).
- **Checks:**
  - All 35 default rules suites pass, plus `RaidGuidanceRulesTests` (47) and
    `HighlightStyleTests` (29) by name. A single-pass avoidance mutant fails. All HUD runners pass, and so do the
    VisualSystem-dependent crafting-action and bracelet runners.
  - luau-lsp: the new and rewritten files are clean. VisualSystem's errors are
    pre-existing, above the edited lines.
  - Studio desktop: the raid marker behind and in view, spectate forced locally,
    both hidden on the results screen. Nothing logged from the new code.
  - Fresh Claude reviewer:
    - no high-severity issues;
    - it confirmed the targeting is unchanged from HEAD and that the chevron matches
      the React one;
    - two mediums fixed: phone hit areas were 42 px (now at least 48), and the pop
      grew from the corner.
    - lows fixed:
      - Q/E acted while the controls were hidden;
      - reduced motion didn't stop a running nudge;
      - avoidance missed one bounds case and wasn't repeated;
      - the label could leave the screen near corners;
      - the hints didn't dim;
      - an unused helper;
      - the old non-participant camera retarget.
    - Studio rechecked after the fixes.
- **Status:** done.
- **Open (verify):** phone and tablet; a real two-client spectate; first contact in
  Studio (covered by the unchanged rule and its tests).
- **Next:** release item 2, buffing the Energy Rifle.

## 2026-11-05 - Claude - Release list item 2: Energy Rifle buff

- **Ask:** "Buff the Energy Rifle" ([release list](qa/2026-11-05-release-list.md)).
  The human picked "3 shots, double ammo" from three options (chat, 2026-11-05).
- **Why:** at 20 damage every 0.45 s, the rifle killed a 75 HP alien in 4 shots
  (1.35 s), no faster than the free Space Knife (25 every 0.65 s). It also ran dry
  after 2.5 kills.
- **What changed:**
  - `RANGED_WEAPONS.DEFINITIONS.EnergyRifle`: damage 20 to 25, chargePerShot 10 to 5.
  - That gives 3 shots per Sword or Rifle alien and 6 per Brute, a 0.9 s kill, 20
    shots per full charge, and 10 shots per Battery.
  - `RangedWeaponTests` guards those counts and that the rifle out-damages the knife.
  - Its stale recipe-cost check (1 Iron, 2 Coal) is updated to the real 2 Iron,
    3 Coal. The recipe changed in `703b009` (2026-10-17); the test was failing until
    now.
  - Notes: [RangedWeaponSystem](systems/RangedWeaponSystem.md),
    [CRAFTING_BALANCE](CRAFTING_BALANCE.md).
- **Checks:**
  - `RangedWeaponTests` passes in Studio (Edit, a fresh module copy). It needs
    server modules the offline runner doesn't bundle.
  - All 35 offline rules suites and all HUD runners pass.
  - A fresh Claude reviewer found no problems. Nothing reads the old numbers; the hotbar
    charge is a percentage, and alien damage is separate.
- **Not checked:** firing it live. The server and client read `damage` and
  `chargePerShot` straight from the definition; the human should try the feel.
- **Next:** release item 3 (polish-pass sounds) needs the human's confirmation that
  the other session's sound review covers it. Otherwise, item 4, the default
  class's "no perks" label.

## 2026-11-05 - Claude - Release list item 4: the Recruit's "No perks" line

- **Ask:** "Add a no perks label to default class"
  ([release list](qa/2026-11-05-release-list.md)). The Recruit's Perks panel was
  empty: `ClassMenuView.details()` skipped perk rows for the default class.
- **Choice:** four options were mocked in a lobby Play and sent as a screenshot.
  The human picked D, plain text (chat, 2026-11-05).
- **What changed:**
  - The Recruit gets one `No perks` line: a clone of the authored `PlusH` row with
    its art and icon hidden and its text centred. The text is
    `ClassMenuConfig.NO_PERKS_TEXT`.
  - `ClassShopViewTests` covers it, including a round trip.
  - The offline fixture's perk rows match the authored ImageLabel rows.
  - Note: [LobbyClassShopSystem](systems/LobbyClassShopSystem.md).
- **Checks:**
  - `node tools/class-shop/run-controller-tests.mjs`: 217 view cases and 28
    controller cases pass, and the hidden-art mutant fails.
  - luau-lsp is clean with a lobby sourcemap.
  - Lobby Play: Recruit, Salvager and back looked right, and nothing logged.
  - A fresh Claude reviewer found nothing blocking. Its suggested post-fade
    re-check was added.
- **Studio note:** the lobby Studio had been synced to another worktree's Rojo
  (none of today's commits were in it). The human reconnected it to 34873.
- **Open (verify):** phone.
- **Next:** release item 5, fueling mid-raid and buffing fuels.

## 2026-11-05 - Claude - Release list item 5: mid-raid fueling and a fuel buff

- **Ask:** "Allow fueling mid raid and buff fuels"
  ([release list](qa/2026-11-05-release-list.md)). The human picked "+50% fuel"
  (chat, 2026-11-05).
- **Found:**
  - Fuel was refused while any living alien was inside the shield plus 16
    studs. The player got "You can't refuel during a raid while aliens are
    nearby."
  - `ResourceAllocator` plans the map's guaranteed fuel ore from raw fuel values,
    so the buff had to be applied at the generator rather than to the values
    themselves.
- **What changed:**
  - `GENERATOR.FUEL_INTAKE.BLOCK_NEAR_ENEMIES = false`, and `hasFuelBlockingEnemy`
    honours it.
  - `GENERATOR.FUEL_CREDIT_MULTIPLIER = 1.5`, applied with the class bonus in
    `tryConsumeFuelItem`. ShieldGenerator validates both.
  - The fuel tests keep the block-on cases and add the shipped settings.
  - Docs: [ShieldGenerator](systems/ShieldGenerator.md), [DESIGN](DESIGN.md).
- **Checks:**
  - All 7 fuel suites pass, plus the onboarding fuel-intake, drag, bracelet and
    generator-upgrade runners, the ambience and notification runners, and all 35
    rules suites.
  - The only type errors are the two pre-existing `pcall` ones.
  - Studio: a corpse was taken in beside a living raid alien and credited
    about 30%.
  - Fresh Claude reviewer: nothing blocking.
    - It confirmed the multiplier is applied once.
    - It confirmed the opening's raw corpse accounting and the debug `AddFuel` are
      unaffected.
    - It confirmed nothing else depends on the block. The "DROP - BLOCKED" text
      comes from the opening's oxygen reserve.
    - Two stale StudioDebugHook doc lines were fixed. The tutorial records only that
      fuel was delivered, not the amount.
- **Open (verify):** how the buff feels across a full run.
- **Next:** release item 6, hold to attack.

## 2026-11-05 - Claude - Release list item 6: hold to attack

- **Ask:** "As the mining system has a hold down mouse button to auto mine, I would
  recommend adding this to the attacking system as well"
  ([release list](qa/2026-11-05-release-list.md)).
- **Found:**
  - Pickaxes already repeat while held through the mining hold, which also strikes
    enemies in reach.
  - The rifle repeated on mouse and R2, but on touch it fired once per tap from the
    shared primary button.
  - The Space Knife swung once per click or tap.
- **What changed:**
  - **Knife:** `MeleeController` repeats it while mouse 1, R2 or a touch hold is held.
    It fires at the cooldown plus `MELEE.HOLD_REPEAT_SLACK_SECONDS`, needs an enemy in
    reach for repeats, and stops on release, menus, an unplugged controller, a hidden
    button and `resetState`.
  - **Touch claims:** `InteractionController.AddPrimaryToolHoldHandler` lets tools claim
    touch holds. A claimed touch's release doesn't re-run the tap path.
    `IsPrimaryToolButtonBlocked()` reports a hidden button.
  - **Rifle:** `RangedWeaponController` claims touch holds, so the rifle fires
    continuously on phones, and it stops on an unplugged controller.
  - Note: [MeleeSystem](systems/MeleeSystem.md#hold-to-attack-2026-11-05).
- **Checks:**
  - The interaction, pickup, drag, first-raid, bracelet, tool-audio, touch-button and
    settings runners pass.
  - luau-lsp shows only the pre-existing InteractionController error.
  - Studio desktop: a 3 s mouse hold gave a swing per cooldown and stopped on release.
  - Fresh Claude reviewer: one medium (the touch release re-ran the tap path) and lows
    (repeat slack, hidden button, unplugged controller) were fixed. It also flagged the
    missing rifle touch hold, which was added.
- **Open (verify):** touch holds on a phone for the knife and rifle, and an R2 hold.
- **Next:** release item 7, the low-oxygen warning at 30%.

## 2026-11-05 - Claude - Release list item 7: "Oxygen Low" at 30%

- **Ask:** "Notify the player about their oxygen being low once there is only 30% left
  of it" ([release list](qa/2026-11-05-release-list.md)).
- **Found:** the existing warnings started lower. The warning loop and the once-per-run
  upgrade tip start at 25%, and the silent repeating "Oxygen Critical" notice at 10%.
- **What changed:**
  - "Oxygen Low — Head Back to the Shield!" (Problem kind, normal sound) shows once each
    time oxygen drains through 30%, and re-arms above 35%.
  - The config is `AmbienceConfig.OXYGEN.LOW_NOTICE_RATIO` and
    `LOW_NOTICE_HYSTERESIS_RATIO`. The copy is `HUDConfig...COPY.OXYGEN_LOW`, and the
    source is `HUDNotificationSources.OxygenLow()`.
  - Note: [Oxygen](systems/Oxygen.md#low-oxygen-warnings-2026-11-05).
- **Checks:**
  - The ambience runner passes (40), and both mutations are caught.
  - The vitals, survival and notification runners pass.
  - The only type error is the pre-existing one in HUDNotificationSources.
  - Studio: the notice appeared while draining from 32% outside the dome.
  - Fresh Claude reviewer: nothing blocking.
    - It checked the gating, the queue's replace-by-key behaviour, and spam.
    - No tutorial prompt duplicates the notice.
    - The SoundCues doc now covers the 30% notice.
- **Open (verify):** phone.
- **Next:** release item 8, reducing the time between waves.

## 2026-11-05 - Claude - Release list item 8: shorter wait between raid waves

- **Ask:** "Reduce time between waves" ([release list](qa/2026-11-05-release-list.md)).
  The human picked waves inside a raid, then added: "Don't change how often raids are,
  change the wait between waves inside the raids themselves" (chat, 2026-11-05).
- **What changed:**
  - `RAIDS.INTER_WAVE_DELAY_SECONDS` went from 6 to 2.
  - `RAIDS.GROUP_INTERVAL_SECONDS` went from 0.75 to 0.5.
  - The cadence (a raid every 2 days), wave sizes and fast-mode timings are unchanged.
  - Note: [RaidDirector](systems/RaidDirector.md#shorter-wait-between-waves-2026-11-05).
- **Checks:**
  - All 35 rules suites and the day-order runner pass.
  - Studio Play without fast mode: RaidDirector validated the values and
    `EnemyCombatTests` passed (237).
  - Fresh Claude reviewer found nothing wrong. The intermission deadline and wait use
    one value; drops stay serialized behind their 2 s lead; no client timer depends on
    the intermission's length.
- **Open (verify):** the feel of a real raid with the new break (fast mode uses its own
  timings).
- **Next:** release item 9, dropping food.

## 2026-11-05 - Claude - Release list item 9: drop food on touch

- **Ask:** "when you pick up food you can't drop it at all but you can only eat so add
  dropping to food" ([release list](qa/2026-11-05-release-list.md)).
- **Found:** desktop could already drop by releasing the mouse. On touch, the primary
  button eats a carried consumable (and recharges, uses upgrades, picks up weapons),
  and the touch `DROP ITEM` button showed only for crafting outputs.
- **What changed:** `InteractionController.updateMobileControls` shows `DROP ITEM` on a
  touch carry whenever the primary button uses the item, outside crafting-output
  interaction. A test case was added to the bracelet interaction runner.
  - Note: [WorldItemSystem](systems/WorldItemSystem.md).
- **Checks:**
  - The bracelet interaction (111), crafting action, crafting touch layers, pickup
    selection, drag acceptance, first-raid and touch-button runners pass. The mutant
    fails.
  - luau-lsp shows only the pre-existing InteractionController and SprintController
    errors.
  - Fresh Claude reviewer: one medium. Drop Item and Sprint both bind "Above", so they'd
    overlap. Sprint now hides while Drop Item shows (`IsTouchDropShown`, checked in the
    touch-button runner).
  - The server's `EndDrag` accepts these items, and tutorial reservations are
    unaffected.
- **Open (verify):** on a phone; touch can't be driven from Studio's tools.
- **Next:** the human asked for the alien health bars first (too small and hard to see on
  fast aliens), then the same bars on ores (items 11 then 10).

## 2026-11-05 - Claude - Release list item 11: bigger alien health bars

- **Ask:** "First do the alien health bars then use them on the ores too. The problem with
  the alien ones is that they are too small and hard to see since the aliens are moving
  pretty quick" (chat, 2026-11-05).
- **What changed:** the enemy health bar doubled. The bar is 128x14 (was 64x7), the name
  200x24 (was 100x12), and the padding, corners and gap doubled too. The human picked 2x
  from screenshots of a live Studio preview (`docs/specs/enemy-health-bars.md`, "Look").
- **Checks:**
  - `run-enemy-health-bar-tests.mjs` (59) and `EnemyHealthBarRulesTests` (46) pass.
  - The live preview at 2x matched the new config's 200x42 BillboardGui.
- **Next:** the same bar on ores (item 10).

## 2026-11-05 - Claude - Release list item 10: health bars on ores

- **Ask:** "First do the alien health bars then use them on the ores too" (chat,
  2026-11-05). The human picked "While aimed or being mined (Recommended)": the ore under
  the crosshair with a pickaxe, plus any ore hit in the last 3 s.
- **What changed:**
  - `src/client/UI/WorldHealthBar.luau` now holds the bar (BillboardGui, fade, fill and
    chip) taken out of `EnemyHealthBarController`, which keeps its own rules unchanged.
  - New `OreHealthBarController` shows that bar over `OreNode` models, labelled with the
    ore type in capitals and the current layer's health. It is display only, with no
    server change.
  - Recent hits are keyed by `NodeId`, so the bar follows a broken layer's replacement
    model, and the swap itself counts as a hit. Outcrops break in place, so a `Stage`
    change counts as a hit too.
  - The height comes from the highest drawn part, since the invisible collider sits
    about 2.3 studs above the rock.
  - `MiningPresentationController` gained `GetTarget` and `OnTargetChanged`.
  - Config is `MiningConfig.ORE_HEALTH_BAR`.
  - Notes: [MiningSystem](systems/MiningSystem.md), [spec](specs/enemy-health-bars.md#ore-bars-2026-11-05),
    [EnemySystem](systems/EnemySystem.md).
- **Checks:**
  - Ore runner (87, 18 mutants caught), target hook runner (12), enemy runner (59), the
    mining feedback, tool audio, crafting discovery, notification and settings runners,
    and all 35 rules suites pass.
  - luau-lsp shows only the pre-existing `Adornee` error in EnemyHealthBarController.
  - Studio Play: the first run put the bar behind the DAY counter (measured from the
    bounding box). After the fix it sat just above the rock, stayed up while aimed, and
    followed a real swing.
  - Fresh Claude reviewer: no high findings. It flagged outcrop in-place stage changes,
    streaming heights, listener order and the shared cull distance; all four are fixed,
    and its test gaps (target hook, outcrop, streaming, cull distance) are covered.
- **Open (verify):** phone and tablet sizes, and a real outcrop break in Play (covered
  offline only).
- **Next:** release item 12, infinite mode past day 100. Item 3 (sounds) still needs the
  human to confirm the other session's commits cover it.

## 2026-11-05 - Claude - Release list item 12: infinite mode

- **Ask:** "An 'infinite' mode past day 100: the last two starting areas become infinite,
  and the normal mode stays as it is" ([release list](qa/2026-11-05-release-list.md)).
- **Decisions** (human picks, chat): harder raids plus resupply, a shared BestDay,
  normal mode left as is, and rescue skips kept. Spec approved with "Approve, build it":
  [infinite-mode](specs/infinite-mode.md).
- **What changed:**
  - **Lobby:** zones 5 and 6 reserve routes with `mode = "Infinite"`. The billboard
    reads INFINITE. Teleport data is unchanged.
  - **Route rules:** they keep `mode`, defaulting to Normal.
  - **Run state:** `RunSessionSystem` sets `RunState.SetMode`. RunState publishes
    Workspace `RunMode`. Studio uses `StudioRunMode`.
  - **Days:** `DayCycle` counts past 100 through the new `RunModeRules` and fires a
    one-time milestone. A wipe at day 100 or later ends as Won.
  - **Raids:** raids continue past 100 at LastStand, with alien health and player damage
    +10% per 10 days (`SpawnOptions.statMultiplier`).
  - **Resupply:** the new `InfiniteModeSystem` starts it at the milestone: ore after
    120 s, food after 240 s.
  - **Client:** it shows days past 100 and grows the day counter past 999. The new
    `InfiniteModeController` shows the start and milestone notices. Results read
    INFINITE RUN OVER, then RUN OVER / Day N Reached.
  - **Notes:** DayCycle, RunState, RaidDirector, OreSpawner, ConsumableSpawner,
    LobbyPartyQueueSystem, RunSessionSystem and StudioDebugHook.
- **Checks:**
  - Offline, all pass: 36 rules suites (new `RunModeRulesTests` 55), day HUD 266,
    results 173, lobby queue 80, food resupply 12 (3 of 4 mutants caught; the fourth is
    equivalent), class-shop rules and profile, and every other affected HUD and
    onboarding runner.
  - Type check: only pre-existing errors.
  - Studio Play: day 100 with no win, the milestone, a wipe at 101 ending Won with the
    infinite results text, day-119 raid aliens at 83 max health (75 × 1.1), coal back at
    +121 s, food back at +240 s.
  - Fresh Claude reviewer: no significant defects. Its food level-up gap and silent
    SetMode are fixed.
- **Open:**
  - The human should decide whether leaving an infinite run past 100 should also count
    as a win.
  - Publish the game place before the lobby.
  - Phone layout and a published teleport are (verify).
  - `FoundationRunRulesTests` already fails on a stale shield-fuel expectation (50 vs
    20); it isn't in the default run.
  - The reopened game-place Studio has duplicate copies of this session's new scripts
    (`RunModeRules`, `RunModeRulesTests`, `InfiniteModeSystem`, `InfiniteModeController`).
    It looks like a saved-place versus Rojo sync leftover; deleting the stale copies or
    resyncing will fix it.
- **Next:** release item 13, leaderboards.

## 2026-11-05 - Claude - Pre-publish check, and the run intro in live servers

- **Pre-publish check** (human: "double check that everything works" before publishing):
  - **Offline:** all test runners pass. The type check shows no new errors in the 113
    source files changed today.
  - **Studio vs repo:** Studio's scripts match the repo (game 732, lobby 473). The game
    place had four duplicate scripts left from a saved place plus a fresh Rojo sync. The
    human said "Yes, delete them". One copy of each was deleted, and a temporary newline
    edit proved Rojo still tracks the kept copies.
  - **Studio playtests:** the game place ran intro, opening, raid and a normal win at
    day 100. The lobby zones read INFINITE on 5 and 6. Neither console showed new errors.
  - **Still there, not from today:** old copies of the footstep scripts under
    `StarterPlayerScripts.PostProcessingGuiAssets` (their controllers ignore a second
    start), the lobby's missing `IndexUI` (waiting on the artist), and the
    `rbxassetid://203785492` asset error.
- **Run intro live:** the human published, but the cutscene "plays in studio but not
  the actual game". `RunIntroConfig.USE_STAND_IN` was still true, and that makes
  `RunIntroSystem.shouldPlay` return `RunService:IsStudio()`. It is now false.
  - Live servers play the intro when the template is in the place. It is, with both
    Selene 12 models, and the intro assets are group-owned uploads.
  - A Studio Play with fast mode off (the live path) played it through. The run intro
    suites pass. Note: [RunIntro](systems/RunIntro.md).
- **Next:** the human republishes the game place (the lobby is unchanged). Then release
  item 13, leaderboards.

## 2026-11-05 - Claude - Loading screen to cutscene handoff, and the Skip cursor

- **Ask** (after the live publish, chat):
  - "the loading screen doesn't go away until all the tips have been displayed";
  - "the cutscene starts a few seconds after you load in... remove this delay";
  - then: "I don't mean keep players still till the intro, I just mean start the
    cutscene right as they get out of the loading screen";
  - "they can't see their cursor during the cutscene so it's difficult to click the
    skip button".
- **Found:**
  - **Tips:** the loader doesn't wait for its tips. It waits for the run to start, and
    on a fresh server that is mostly map generation ("Playable took 16.7 s" in Studio,
    about one cycle of the six tips).
  - **The gap:** the intro client sent its Ready vote only after the loader had gone,
    then waited up to 4 s to preload. Studio on the live path measured 4.3 s between the
    loader leaving and the first frame.
  - **Cursor:** the helmet HUD's custom cursor kept the system cursor hidden while the
    intro's Skip had freed the mouse, and cinematics hide that HUD.
- **What changed:**
  - **Ready vote:** `RunIntroController` votes Ready from a side task once it has
    preloaded, while the loader is still up.
  - **Loader hold:** the loader holds until the intro is Playing (or Off, Finished, past
    Blackout) for a living participant. `LoadingTimeline.IsIntroPending` decides it,
    with an 8 s cap (`INTRO_HOLD_SECONDS`) that extends its deadlines and warns if
    reached.
  - **Start lead:** `RUN_INTRO.START_LEAD_SECONDS` went from 0.35 to 1.6 s, to cover the
    loader's exit.
  - **Cursor:** `CameraModeController` shows the system cursor when a cinematic camera
    frees the mouse.
  - **Notes:** [RunIntro](systems/RunIntro.md#order-at-the-start-of-a-run),
    [LoadingScreen](systems/LoadingScreen.md), [CameraMode](systems/CameraMode.md).
- **Checks:**
  - **Offline:** all 36 rules suites pass. The hints runner (322) passes, with its new
    crafting and cinematic cursor cases failing against the old code. The loading screen
    runner passes with the new hold cases, and so do the camera and presentation
    runners.
  - **Studio, live path (fast mode off):** the loader left 1.57 s after the plan was
    published, the first frame came 0.02 s after it, and once Skip showed the cursor was
    visible and free.
  - **Fresh Claude reviewer:** it found a double cursor while crafting (the check keyed
    on any external camera, now on the cinematic camera only), up to 4 s of Roblox UI
    flicker on slow clients (Ready now goes from a side task), two loader tests that
    passed nil overrides, and a deadline that could cut the loader's exit. All fixed.
- **Open:**
  - The loader still lasts as long as map generation plus the party wait. Shortening it
    means speeding up map generation (target 10 s, about 17 s in Studio).
  - Republish the game place to ship this. The lobby is unchanged.

## 2026-11-05 - Claude - Faster map generation for a shorter loading screen

- **Ask** (chat): "Yes, speed it up", after the finding that the loader waits for map
  generation, not its tips.
- **Found** (one profiling pass, Studio, seed 104729):
  - The builder made about 402k height samples over 133k distinct points. The
    formation-independent part (relief noise, raid-route shaping, shield boundary) was
    about half of the sampling time.
  - Manifest computation yielded every 0.08 s and spent about 3.9 s waiting on frames.
  - `--!native` changed the manifest digests, so it was dropped.
- **What changed:**
  - **Base-terrain cache:** `TerrainHeightmap.BeginBaseCache` / `EndBaseCache`.
    Samplers for the same seed, center, spatial-index flag and `raidRoutes` table share
    those five base values per exact `(x, z)`. `MapGenerationSystem.initializeAttempt`
    opens it before manifest computation and closes it after validation and after a
    failed attempt.
  - **Slice:** `PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS` 0.08 → 0.25.
  - **Note:** [MapGenerationSystem](systems/MapGenerationSystem.md#startup-speed).
- **Checks:**
  - **Digests unchanged** (party 1): 104729 `5d895741`, 8675309 `070dd39d`, 31415926
    `05778bf7`.
  - **Timings** (Studio, fast mode off): 104729 playable 16.7–19.1 s → 13.3–14.4 s;
    31415926 12.08 → 10.61 s.
  - **Offline:** all 99 tool runners pass. The world-generation recovery harness
    gained session checks (a mutant without the failure-path close fails), and its
    loading-readiness fixture was fixed: commit 3f4d9d1 had broken it by adding
    `LoadingTimeline.IsIntroPending`, which the fixture didn't stub. It now covers the
    intro hold, the 8 s cap and a late hold.
  - **Studio:** the new cache parity checks in `TerrainHeightmapParityTests` pass. The
    suite then fails on an older material check ("ridge material still paints the
    corner of its oriented rectangle"); the test is unchanged since Oct 1 and the
    sampler's material code changed Oct 17, so it predates this work (verify).
  - **Fresh Claude reviewer:** it confirmed the cache can't serve a value that differs
    from a fresh computation, and found:
    - the validator's base sampler kept the whole session alive through terrain writing,
      so `EndBaseCache` now empties it;
    - nothing enforced that routes never change, so the builder freezes them once built;
    - -0/+0 share a table key (atan2 differs) and NaN keys throw, so points at 0 or NaN
      skip the cache;
    - test gaps: the parity test now covers seed, centre, index mode, swapped routes,
      cache hits and emptying on close; the recovery harness checks that terrain writing
      runs with the cache closed (a mutant without the early close fails).
  - **Studio build comparison** (Edit mode, modules loaded from their synced source,
    because the MCP thread can't `require` game modules (Capabilities)): every
    `FALLBACK_SEEDS` seed at party sizes 1 and 6 built outside and inside a session gave
    the same digest and the same `ValidateSampler` report, 16 of 16. The three party-1
    Play digests above matched. Build time over the 16 pairs went from 256.8 s to
    213.4 s (cache only; this environment runs without the Luau optimizer).
  - **Commits:** the harness repair landed first, as 43ccc67.
- **Open:**
  - The 10 s Studio target is still missed on 104729. The rest needs algorithmic work
    that must keep digests identical: slope proofs, `reservationsRemainSafe` re-checking
    every reservation per candidate, `findHostPOIReservation`, and validation (~2.4 s).
  - Republish the game place to ship this. The lobby is unchanged.

## 2026-11-06 - Claude - Ore fuel buff, typing tick, UI hidden behind Settings and Guide

- **Ask** (chat): "Coal should be giving more fuel than corpses, progression right now
  feels too slow, the coal doesn't do much"; "add a typing sound effect to the tips in
  the loading screen and the cutscene"; "when you open the settings or guide panel in
  the game, all other ui is invisible until you close it. Use the same fabricator enter /
  exit tweens".
- **Fuel:** `GENERATOR.ORE_FUEL_CREDIT_MULTIPLIER = 2.5` at the intake, on top of the
  1.5 buff. Coal Chunk 22.5 → 56.25, Fragment 4.5 → 11.25; corpses stay 30 / 52.5.
  Map ore supply and digests are unchanged (raw values untouched).
  [ShieldGenerator](systems/ShieldGenerator.md#ore-fuel-buff-2026-11-06).
- **Typing tick:** SoundCues cue `ui_type_tick`, played per typed letter in the loading
  tips and the run intro captions, thinned by `minInterval` 0.06 s. It uses the old
  loading screen's `typeSound` (`122814710806711`) for now. Three new ElevenLabs takes
  (3 requests) are in `assets/audio/sfx/ui_type_tick/` for the human to audition.
  [LoadingScreen](systems/LoadingScreen.md), [RunIntro](systems/RunIntro.md#sound-effects).
- **Panel focus:** a client-only `HUDPanelOpen` attribute. Main groups leave with
  `GROUP_OUT` and come back with the fabricator-exit arrivals; health bars, spectate,
  raid and onboarding guidance, item info, the banner, the generator hologram and touch
  action buttons hide too. The crosshair (the pointer) and Roblox's thumbstick and
  menus stay. Gamepad B closes. [HUDController](systems/HUDController.md#panels-step-7).
- **Checks:**
  - All 99 offline runners pass. New cases: ore credit from the real resource list,
    panel focus, G and gamepad close, gamepad selection, forced closes clearing focus,
    and the loader's safe SoundCues load.
  - Studio: a Coal Fragment in `GameMap.FuelIntake` raised level-1 fuel by exactly
    11.25 %. The Guide opened with G hid the HUD, hologram, banner and objective marker,
    and closing brought them back. The console was clean of new errors. The tips fired
    `ui_type_tick` voices on the loading screen; Studio's asset loads were stalled (3 of
    128 sounds loaded), so the tick wasn't heard there.
  - A fresh Claude reviewer found:
    - a loader SoundCues require that could fail for the whole session (now loaded only
      once it and its config replicate);
    - touch action buttons left on screen (now hidden);
    - the `?` pulse firing behind a panel;
    - gamepad selection stranded on a hidden button;
    - missing test cases.
    All fixed.
- **Open:**
  - The human picks a `ui_type_tick` take (or keeps the old `typeSound`); then upload it
    and swap the cue's asset ID.
  - The tick and the hidden UI were not checked on a phone (Studio desktop only).
  - Balance side effects to confirm by play: one Coal Chunk now covers the 50-fuel
    restart, and bigger chunks waste more of their credit at each level-up.
  - Republish the game place to ship this. The lobby is unchanged.

## 2026-11-07 - Claude - Bracelet drops at the generator go straight in

- **Asked (chat):** "When I try to drop a fuel into the generator it says can't do that
  now. I have to drop it elsewhere, then drag it in".
- **Cause:** a bracelet drop starts with a box the size of the item at the player's
  chest. A corpse drops as its whole model (about 8 × 7 × 4 studs), so a few studs from
  the generator that box already met `GeneratorCollision` and the server refused with
  `SackReason.Invalid`. Coal is small enough to fit.
- **Fix:** fuel dropped from the bracelet while facing the generator within drop reach
  goes straight into it: `ShieldGenerator.ResolveHandFeedPosition`, restore context
  `Feed`, then `ConsumeHandFedItem` in the same step. A hand-fed item counts as a crew
  delivery for the opening corpse lesson. If the generator turns it down, it goes back
  into the bracelet and drops normally. A take-in error never hands it back, so it can't
  be fed twice. Restorers now return the restored handle.
  [ShieldGenerator](systems/ShieldGenerator.md#bracelet-drops-at-the-generator-2026-11-07),
  [SackSystem](systems/SackSystem.md).
- **Checks:**
  - All 99 offline runners pass. New cases cover the segment and facing geometry
    (including a wider footprint), `feedGenerator`, `DropLast`, restore contexts,
    exact-position spawns, the corpse and astronaut restorers, and hand-fed consumption.
  - Studio (level 0): the feed geometry on the live map fed from every side when facing
    the generator within reach, and never when facing away or sideways. The server
    booted with no new errors.
  - A fresh Claude reviewer found:
    - a possible double feed if the take-in step errors;
    - a turned-down item left inside the generator;
    - a take-in that skipped its intake check;
    - missing tests.
    All fixed. Its re-review found two small gaps (an unprotected store-back and no
    cooldown after a turn-down), also fixed.
- **Open:**
  - Not played end to end: the command bar can't give the player a bracelet. Try it in a
    real run: drop a corpse and coal from the bracelet while facing the generator, on a
    phone too.
  - When the generator can't take fuel at all (max level, the next map level not ready,
    before the restore phase), a corpse drop beside it still shows "Can't Do That Right
    Now".
  - Seen in passing: `GeneratorAmbienceController` gave up on `GeneratorVisualAnchor`
    after its 10 s wait when map generation took 16.7 s, which disabled generator
    ambience for that session.
  - Republish the game place to ship this.

## 2026-11-07 - Claude - Generator ambience binds after a slow map

- **Ask:** a side session from "Game release bug fixes and polish", started from the
  open item above. Make the ambience controller survive a slow map, check the other
  generator controllers, and keep tunables in config.
- **Cause:** `GeneratorAmbienceController` waited 10 s (`INSTANCE_WAIT_TIMEOUT_SECONDS`)
  for `GameMap.GeneratorVisualAnchor` and then turned ambience off for good. The server
  makes the anchor in `ShieldGenerator.Init`, which runs after map generation, and that
  map took 16.7 s.
- **Fix:** the controller binds the map, marker and anchor through `ChildAdded` /
  `ChildRemoved`, like `ShieldPowerFxController`. A late anchor gets the hum and snaps to
  the marker's power and fuel. An anchor that streams out drops its hum, and the next one
  gets a fresh clone. The marker fallback keeps its 10 s wait and runs only if no
  marker has ever bound. A marker that binds later turns it off. An anchor that has
  never bound gets one warning after `AUDIO.GENERATOR_AMBIENCE.ANCHOR_WARNING_SECONDS`
  (60 s) and still binds when it appears.
  [ShieldGenerator](systems/ShieldGenerator.md#generator-ambience-survives-a-slow-map-2026-11-07).
- **Other controllers:** `GeneratorFuelVfxController` doesn't wait on map parts. No other
  client controller has a timed wait on `GameMap`. RaidCutsceneController's 10 s wait is
  on a root that a priority-2 server system makes before map generation.
- **Checks:**
  - All 68 offline runners pass. The ambience runner (83 checks) now runs the real
    `startAmbience` against instance doubles that fire child and attribute signals.
    Its tweens finish and report Completed or Cancelled only when the test steps them,
    deferred like Roblox's default. It covers an anchor at 16.7 s, power returning
    mid-fade, stream out mid-fade and back, a replaced marker, map loss, a wrong-class
    anchor, the marker fallback, a missing map or source, and both warnings.
  - Mutation checks: each of ten breaking edits fails the runner. The edits remove the
    late bind, the fade cancel, the marker signals, the map-loss rebind or the
    missing-part watch; make the late bind fade instead of snap; drop the fade-out
    guard; or undo one of the review fixes.
  - luau-lsp: no errors in the changed files.
  - Studio, with a temporary 15 s delay before map generation (removed, not committed):
    the client controllers were running before map generation started, and the map then
    took 14.35 s. The anchor got one owned hum and the console had no ambience warning.
    After `SkipOpening` the hum played at its authored 0.5 volume, at pitch 0.94 with
    48 % fuel.
  - A fresh Claude reviewer found:
    - the marker fallback never turned off after a marker bound;
    - a bound marker or anchor that was streamed out at check time counted as missing;
    - test doubles that couldn't catch a dropped fade cancel, a missing watch, ignored
      map loss or unsubscribed marker signals.
    All fixed with `markerSeen` / `anchorSeen` flags and a rebuilt test block. Its
    re-review found the tween double too lenient (no Cancelled callback; goals applied at
    once). That is fixed, and the guard and snap mutations above now fail.
- **Open:**
  - Not heard by ear: the hum was checked through its properties only.
  - If the anchor streams back in before the marker, the hum stays silent until the
    marker returns. They sit together, so this should be rare (verify on a phone).
  - Republish the game place to ship this.

## 2026-11-07 - Claude - LobbyHUD button motion and the Invite button

- **Asked (chat):** "give all the buttons the necessary tweens and stuff and implement the
  invite button since all you have to do is hook that up to Roblox's inviting feature".
  The user had enabled the artist's `StarterGui.LobbyHUD` in the lobby place.
- **Changed:** new [LobbyHUDController](systems/LobbyHUDController.md) and
  `LobbyHUDConfig`.
  - **Motion:** all six buttons (Shop, Quest, Daily, Invite, Coins `IconB`, Settings) get a
    staggered entrance pop, hover (1.06 and an icon turn), press (0.9) and a Back-eased
    release.
  - **Hiding:** the HUD shrinks and disables while the class menu or party picker is open.
  - **Invite:** `CanSendGameInviteAsync`, then `PromptGameInvite` with a config prompt
    message. A refusal gives an error cue and a wiggle. A busy lock is released by
    `GameInvitePromptClosed`.
  - **`SetHandler(key, fn)`:** for the screens that come next.
  - **Not changed:** the artist's layout and art. `LobbyHUD` stays Studio-authored and
    out of `lobby.project.json`.
- **Checks:**
  - `luau-lsp analyze` is clean for both files.
  - **Lobby Studio Play:**
    - all buttons bound;
    - hover, press and drag-off release behaved as expected;
    - the `ui_hover` and `ui_click` cues played;
    - an Invite press opened Roblox's prompt (the next click was absorbed and
      `GameInvitePromptClosed` fired);
    - the hide and show for both blocking attributes worked;
    - no new console output.
  - **Fresh Claude reviewer found:**
    - `authoredEnabled` could save IndexController's hide;
    - touch could leave a button stuck grown or pressed;
    - easing values were hardcoded.
    All three are fixed and re-played. Its other finding, that the hide shrink can't show
    once IndexController binds, is logged in the note.
- **Also started:** a session for the screens the buttons will open
  ("Lobby UI screens for the LobbyHUD buttons").
- **Open:**
  - **(verify)** On a phone: tap feel, drag-off release, and the invite prompt's look.
    MCP captures don't show CoreGui prompts.
  - The Index lost its button. With `LobbyHUD` shipped, IndexController stops building
    its code HUD and warns "The place ships only one of LobbyHUD and IndexUI". It needs
    an `IndexB` in LobbyHUD plus an `IndexUI` screen.
  - `CoinsValueT` still shows the placeholder `15,201`.
  - Shop, Quest, Daily, Coins and Settings open nothing yet.
  - Republish the lobby place to ship this.

## 2026-11-07 - Claude - LobbyHUD coin label shows the real balance

- **Asked (chat):** "Yes, wire coins", after the LobbyHUD motion commit.
- **Changed:** [LobbyHUDController](systems/LobbyHUDController.md) now writes the
  player's Star Dust into `CurrencyH.Holder.CoinsValueT`.
  - The value is the server-set `StarDust` and `ProfileReady` player attributes; the
    client only displays it.
  - Format is "15,201". The label shows "..." until the profile loads.
  - A change counts to the new value and pops the label.
  - Load, a rebind and reduced motion snap instead.
  - The config is `LobbyHUDConfig.COINS`.
- **Checks:**
  - `luau-lsp analyze` is clean.
  - **Lobby Studio Play,** attributes set on the client only, so no saved data was
    touched:
    - the real balance of 0 replaced the placeholder;
    - the count-up, count-down, separator formatting and NaN handling were right;
    - a replaced HUD snapped;
    - an unload and reload in the server's attribute order snapped with no count.
  - **Fresh Claude reviewer:** it found an Immediate-signals ordering risk (every join
    counting up from 0) and negative display under an overshooting easing. Both are
    fixed and re-played.
- **Open:** check a real purchase in the class shop updates the HUD count after the menu
  closes, and republish the lobby place.

## 2026-11-07 - Claude - Released items fall without the mid-air pause

- **Asked (chat):** "when I grab an item and then let go of it mid air, it pauses in the
  air for a second and then falls directly down ... Can you figure out why it's happening?",
  then "Yes, fix it".
- **Cause** (measured in Studio):
  - Roblox shows the server's copy of a part this client doesn't own about 0.2 s late
    (more with ping).
  - The client's predicted fall stopped a fixed 0.12 s after the server's reply, so the
    item froze until the server's fall reached it (0.19 s in Studio).
  - The prediction also landed `DragClearanceRadius` above the ground, so long items and
    corpses "landed" in mid-air.
- **Fix:** client presentation only, in `ReleasePresentationController`
  ([InteractionController](../src/client/Controllers/InteractionController.luau)).
  - On release the real item is hidden locally, and an inert local stand-in draws the
    predicted fall, landing on the item's lowest point.
  - Nothing is written to the real item, so Roblox keeps replaying the server's copy.
  - Once the real item has come down to the landing, or come to rest, the stand-in blends
    onto it and is removed.
  - The handoff rule is `WorldItemReleaseRules.CanHandOff`; the tunables are the
    `WORLD_ITEMS.RELEASE_PREDICTION_*` keys.
  - Details: [WorldItemSystem](systems/WorldItemSystem.md#release-handoff-without-the-mid-air-pause-2026-11-07).
- **Dead ends** (recorded in the system note):
  - Drawing the prediction on the real item: while a client writes a part, Roblox applies
    the server's poses only about every 0.27 s, and a ragdoll limb ended 1.6 studs from the
    server's.
- **Checks:**
  - Offline: the rule tests (63 cases), drag acceptance (286), first grab, placement and
    crafting action pass, and the full sweep passes.
  - Studio, on server-owned probes with a real network round trip: no mid-air hold for a
    cube, a rod, a three-piece ragdoll, a throw or an anchored item. The real item ended
    within 0.001 studs of the server's pose.
  - Studio: the client boots cleanly with the final code.
  - Three fresh Claude reviews; every Medium-or-higher finding was fixed.
- **Open:**
  - Try a real grab and release in a run: a corpse, coal, an astronaut, a throw, on desktop
    and a phone. No loose item could be grabbed in the Studio test runs.
  - Does an outside Highlight or marker (onboarding fuel highlight, tutorial marker) still
    draw on the hidden item? (verify)
  - A throw lands and sits for about 0.2 s before the blend picks up the server's slide.
  - Republish the game place to ship this.

## 2026-11-07 - Claude - Lobby leaderboards: Wins, Best Day, Aliens Defeated

- **Asked (chat):**
  - "can you get started on the leaderboards? We have 3 in the game that need to be
    implemented. What should the leaderboards measure?"
  - Then, after the spec draft: "Yes lets do wins, best day, and aliens defeated."
- **Spec:** [lobby-leaderboards](specs/lobby-leaderboards.md), approved. The other
  questions are at the drafted recommendations: all time, top 10, a code stand-in layout,
  and the order left to right Wins, Best Day, Aliens Defeated.
- **Built:** [LeaderboardSystem](systems/LeaderboardSystem.md).
  - **Score writes:** `LeaderboardScores` (server-shared, both places) follows
    `PlayerDataService.OnSnapshotChanged` and max-merges into three OrderedDataStores
    (`HundredDaysMoon_LB_{Wins,BestDay,Kills}_v1`).
    - A profile load backfills old stats.
    - Zeros and invalid values are skipped, and Studio never writes.
  - **Boards:** the lobby `LeaderboardSystem` reads each top 10 every 120 s and draws the
    three `GameMap` boards on the server.
    - It uses the artist's `RowsF.RowTemplateF` if present, otherwise a plain stand-in.
  - **Game place:** `LeaderboardScoreSystem` starts the writer.
  - **Not touched:** `PlayerDataService`, which the lobby shop session had open,
    uncommitted.
- **Checks:**
  - `node tools/leaderboards/run-leaderboard-tests.mjs` passes 53 checks.
  - `luau-lsp analyze` is clean.
  - **Lobby Play:**
    - the boards bound in order and read as empty, "No runs yet";
    - the sample rows (`StudioLeaderboardFixture`) rendered avatars, names and grouped
      values;
    - `UserService` names resolved.
  - **Game Play:** `LeaderboardScoreSystem` initialized and started cleanly.
  - **Fresh Claude reviewer:**
    - medium: board detection guessed, so it could have drawn over a fourth sign. Now
      fail-closed;
    - low: a silent incomplete template, no error protection in the refresh loop, a
      silent config typo, and stale names. All fixed and re-played.
- **Open:**
  - **Studio stall:** Studio's DataStore calls stalled late in the session (ProfileStore's
    API line missing, probe `GetAsync` hung). Restart Studio before the next lobby
    DataStore test.
  - **Live writes:** unproven, since Studio can't write. After publishing both places,
    play a run and check the boards within two minutes.
  - **(verify)** Stand-in text size on a phone. The artist's board template (names in the
    spec's UI handoff) would replace the stand-in.
  - **Erasure:** requests need `RemoveAsync` on the three stores. Nothing automates it.
  - **Other session's error:** the in-progress shop build logged a ByteNet client error
    ("attempt to index nil with 'reader'") in lobby Play. Reported to that session; not
    from this work.
  - Republish the lobby and game places to ship.

## 2026-11-07 - Claude - LobbyHUD Shop and coin + open the lobby shop

- **Asked:** the lobby shop session asked for its LobbyHUD hookup, in its shared notes and
  a cross-session message. `LobbyHUDController` is owned by this session.
- **Changed:**
  - The Shop button calls `ShopLink.Open("Featured")`, and the coin + calls
    `ShopLink.Open("Coins")`. The pages are in `LobbyHUDConfig.SHOP_PAGES`.
  - When no shop is listening, the press gets the refuse wiggle and error cue.
  - [LobbyHUDController](systems/LobbyHUDController.md).
- **Checks:**
  - `luau-lsp analyze` is clean.
  - **Lobby Studio Play,** with the shop session's uncommitted `ShopController`: Shop
    opened Featured, the coin + opened Coin Packs, and the console had no errors. The
    Studio restart had also cleared the DataStore stall.
  - **Fresh reviewer:** found nothing, apart from a stale header comment, now fixed.
- **Next:** the Shop button's red "!" (`ShopBH.AlertF`) is wired in the next commit.
- **Open:** whether the side buttons hide while the shop is open is the human's call (the
  shop review).

## 2026-11-07 - Claude - LobbyHUD Shop "!" follows the shop's alert

- **Asked:** the shop session committed `ShopLink.GetAlert`/`OnAlertChanged` (d6432eb) for
  the LobbyHUD Shop button's red "!" in the shop spec (motion #1).
- **Changed:** [LobbyHUDController](systems/LobbyHUDController.md) binds the optional
  `SideButtons.ShopBH.AlertF`.
  - It shows while the shop's alert is on.
  - It pulses 1 → 1.2 → 1 every 1.6 s with an alternating ±10° wiggle, using
    `LobbyHUDConfig.SHOP_ALERT`.
  - It stays still under reduced motion.
- **Checks:**
  - `luau-lsp analyze` is clean.
  - **Lobby Play,** with a temporary `AlertF` added only for that Play:
    - it showed on join and pulsed;
    - opening Featured hid it at scale 1 and rotation 0;
    - reduced motion turned on mid-pulse reset it to rest, and it pulsed again when
      turned off.
  - **Fresh reviewer:** found that an in-flight pulse tween could finish over the
    reduced-motion reset and leave the "!" tilted. Fixed by cancelling the pulse tweens
    before any reset, and re-played.
- **Open:** the real `ShopBH.AlertF` frame isn't in the artist's LobbyHUD yet. It needs
  adding in Studio per the Figma frame "LobbyHUD · ShopBH alert"; until then nothing
  shows.

## 2026-11-07 - Claude - Lobby shop built (steps 4-6 of the spec's build order)

- **Asked:** the human approved [the lobby shop spec](specs/lobby-shop.md) and said
  "Approve, build it". Later: remove the "3x VALUE" and "2.4x COINS" stickers ("I don't
  like them"), and "I can handle testing … let me know once it's ready".
- **Changed** (all reviewed by fresh subagents; findings fixed before each commit):
  - `df384d5`: 2x Coins and VIP scale each run award per player, the rescue toast names
    each player's share, and +1 Bracelet Slot adds a sack slot
    ([LobbyShopSystem](systems/LobbyShopSystem.md#game-place-pass-effects)).
  - `57c1694`: the class shop's Lucky roll spends a bought Lucky Reroll, and region bans
    refuse rolls and open every class. Rolls wait for the region check, and the coin +
    and GET open the shop via ShopLink
    ([LobbyClassShopSystem](systems/LobbyClassShopSystem.md#lucky-rerolls-and-regions-2026-11-07)).
  - `3278f7c`: `tools/ui/build-shop-ui.luau` builds StarterGui.ShopUI in the lobby place.
    The Featured stickers are gone from the code and from all the Figma Featured frames.
  - `d6432eb`: ShopLink's alert API, for the LobbyHUD session.
  - `1d5f37e`: ShopController, ShopView, ShopMotion, ShopPresentation and ShopUIConfig,
    with ShopNetwork required early in the lobby client loader
    ([LobbyShopSystem](systems/LobbyShopSystem.md#lobby-client-2026-11-07)).
- **Status:**
  - The shop is done in code and waiting for the human's playtest. ShopUI was built in
    the lobby Studio and screenshotted against Figma.
  - Since the human's last save, ShopUI has picked up three unsaved edits: the sweep
    offset, the removed stickers and the 44 px PlusB. The builder script reproduces
    all of them.
  - Every product and pass id is still 0.
- **Next steps:**
  1. Fix whatever the human's playtest finds.
  2. Put the 13 product ids and 3 pass ids into `ShopConfig` (the human is creating
     them), then test-buy each in Studio.
  3. Add `SideButtons.ShopBH.AlertF` to LobbyHUD (asked the human: Claude or the artist).
  4. Check the game-place pass effects in a run.
  5. Replace the placeholder codes in `ShopCodes`.
  6. Publish both places together.
- **Open questions:** whether restricted mode should also hide the class menu's odds
  panel and stock countdown. The spec's offline GUI harness (`tools/hud/run-shop-tests.mjs`)
  isn't written, because the human is playtesting instead.

## 2026-11-07 - Claude - Queue billboards keep the artist's colour

- **Asked (chat):** "can you remove whatever code is overwriting the font and color of the
  billboard UIs for the queuing system? I changed it but when I press play it reverts
  back".
- **Found:**
  - Only `PartyQueueSystem` touched the zone billboards' styling. It forced
    `Countdown.PartyText.TextColor3` to white at startup and reset, and to red in the last
    5 s.
  - Nothing in the repo or the place writes their font. In lobby Play the authored font,
    JosefinSans Italic, and the green party text stayed as set.
- **Changed:**
  - The colour writes are removed, along with `LOBBY_QUEUE.COUNTDOWN_WARNING_SECONDS`,
    `COUNTDOWN_NORMAL_COLOR` and `COUNTDOWN_WARNING_COLOR` and their validation.
  - The server now writes only the billboards' text.
  - [LobbyPartyQueueSystem](systems/LobbyPartyQueueSystem.md#billboard-styling-2026-11-07).
- **Checks:**
  - `node tools/bug-reports/run-lobby-queue-tests.mjs` passes 80. The colour checks now
    assert that the authored colour never changes, through countdown, the low-time window
    and reset.
  - `luau-lsp analyze` is clean.
  - Lobby Play: every zone's countdown kept the authored red (214, 92, 92), and the font
    and party colour were unchanged.
  - A fresh reviewer found nothing.
- **Note:** the countdown no longer turns red for its last 5 seconds. If that cue is
  wanted back, it should work with the authored colour, for example as a pulse.

## 2026-11-07 - Claude - Shop developer product ids

- **Asked (chat):** "Here's all the developer products" (two Creator Dashboard
  screenshots, 13 products).
- **Changed:**
  - `ShopConfig.PRODUCTS[*].productId` filled for all 13, matched by name. Every
    dashboard price equals its `basePrice`.
  - `ShopPresentationTests` no longer assumes every id is 0. It now derives what live
    servers show from the configured ids:
    - an item without an id is hidden;
    - an item with an id waits for its MarketplaceService price, shows it once loaded,
      and is hidden if the price can't be read.
  - [LobbyShopSystem](systems/LobbyShopSystem.md).
- **Checks:**
  - The rules runner passes: ShopRules 384, ShopReceipts 50, ShopPresentation 40. With
    the Starter id temporarily set back to 0, ShopPresentation also passed (37).
  - **Lobby Studio Play:** `GetProductInfo` returned the right name and price for all 13
    ids. The Coin Packs page showed live prices, and the console had no new errors.
- **Open:**
  - **Game passes:** no ids yet (2x Coins, VIP, +1 Bracelet Slot).
  - **Test purchase:** not run. The purchase prompt is CoreGui and doesn't appear in MCP
    captures. Buy one product in Studio to confirm the grant.
  - **Thumbnails:** add Creator Dashboard images for Cargo Pod and ISS Shipment.

## 2026-11-07 - Claude - Shop game pass ids

- **Asked (chat):** a Creator Dashboard screenshot of the three game passes.
- **Changed:** `ShopConfig.PASSES[*].passId`:
  - `TwoTimesCoins` 2075145916;
  - `VIP` 2076093885;
  - `BraceletSlot` 2075325863.
  Matched by name; the prices (349, 249, 199) equal `basePrice`.
  [LobbyShopSystem](systems/LobbyShopSystem.md).
- **Committed alone:** only these three lines of `ShopConfig.luau` went into this commit.
  The shop session's uncommitted gifting config in the same file was left in its working
  copy.
- **Checks:**
  - The rules runner passes, including ShopRules, ShopReceipts and ShopPresentation.
  - The item-protection runner, which covers pass ownership, passes 25.
  - Roblox's public game-pass API returned each id's expected name and price, for sale.
  - Studio Play wasn't run, because the lobby Studio was busy with the gifting build and
    an Edit-mode `GetProductInfo` timed out.
- **Open:**
  - **(verify)** The Passes page and pass ownership in Studio Play.
  - **(verify)** A Studio test purchase of a product and a pass.
  - `ShopPresentationTests` no longer exercises the id-0 path; noted in the system note.

## 2026-11-07 - Claude - Thumbnail kit for the thumbnail artist

- **Asked (chat):** an `.rbxm` of core 3D models for the thumbnail artist being hired,
  "don't include any scripts", only "core ones … such as our shield generator VFX, shield
  generator levels, fabricator, grinder, etc.".
- **Changed:** new [tools/thumbnail-kit/build_thumbnail_kit.luau](../tools/thumbnail-kit/build_thumbnail_kit.luau)
  and brief [assets/thumbnail-kit.md](assets/thumbnail-kit.md).
  - **Built from:** clones of the game dev place's sources: generators MK1–MK5, the dome,
    the shield-collapse and fuel-burst effects, fabricator, grinder, supply cache,
    `StarterCharacter` (the suit players and rescued astronauts wear), the three aliens,
    tools, all nine ores, the shuttle, and the raid landing and explosion effects.
  - **Cleaned:** scripts, sounds, prompts, remotes and touch objects are removed. Static
    models lose their invisible boxes and metadata and are anchored. Rigs stay poseable.
    Effects keep the attributes `VFXEmit` times them with.
  - **Laid out:** rows are packed on the ground from each item's bounds.
  - **Left for the human:** the script leaves the kit selected in ServerStorage, and the
    human saves it with Save to File.
- **Found:** the Studio MCP now refuses `HttpService` calls to `127.0.0.1` and `localhost`
  ("not in the Assistant HTTP allowlist"). The localhost POST used for `ShieldCollapse.rbxm`
  on 2026-10-25 no longer works.
- **Checks:**
  - luau-lsp is clean.
  - Build: 1,621 instances, no forbidden classes, and the same count after
    `SerializeInstancesAsync` and `DeserializeInstancesAsync`.
  - Preview in the Game Studio: every row rendered.
  - **Fresh Claude reviewer found:**
    - invisible-part removal could drop visible children or effect targets;
    - stripping attributes erased the VFX timings;
    - the kit used `RescueAstronautTemplate`, which the game no longer uses;
    - the layout wasn't checked for overlap.
    All were fixed before the build.
- **Sent copy:** the human saved `Downloads\thumbnailAssets.rbxm` without the Tools and Ores
  folders.
  - **Problem seen:** in the lobby Studio window the characters showed only their joints.
  - **The file is fine:** parsing it showed the body parts present and visible, with their
    mesh IDs.
  - **Cause:** the lobby Studio window's downloads were stalled (queue stuck at 334, meshes
    `Failure`, about 290 `Timedout` in its log). The Game Studio had the same meshes loaded.
- **Open:**
  - Restart the lobby Studio and re-insert the file to see the characters.
  - **(verify)** Meshes load for the artist's account outside group 751477154.
  - The kit folder is gone from ServerStorage, so nothing is left in the place.

## 2026-11-07 - Claude - Lobby shop gifting

- **Asked:** "Can you also add a gift button for everything and then create a gifting
  system?" The human approved the spec ("Approve as is") and the Figma draft ("Approve the
  design").
- **Changed:**
  - `b3acf1f`: the spec, [lobby-shop-gifting](specs/lobby-shop-gifting.md).
  - `325cff0`: the server side ([LobbyShopSystem](systems/LobbyShopSystem.md#gifting-server-side-2026-11-07)).
    - **Intents:** a gift intent is saved before the prompt.
    - **Receipts:** a receipt is bound to its recipient and saved before sending.
    - **Delivery:** gifts travel as ProfileStore messages, applied once per gift id.
    - **Passes:** gifted passes count as owned in both places.
    - **Notices:** "gifted you" notices wait for the next lobby visit.
    - **Review fixes:** a fresh review found 1 High and 3 Medium findings, all fixed.
  - `de8f15b` and the next commit: the client, with Gift buttons, the player picker,
    the send flow and ShopNoticeUI. It's built in the lobby Studio with the builder, and the
    gift icon is uploaded. A fresh review found 2 Medium findings, both fixed. It also fixed a
    purchase race: a grant arriving while Roblox's success screen is still up no longer
    starts a "Delivering..." wait.
- **Status:** built and reviewed. Not played end to end: every `GIFT_PRODUCTS` id is 0.
- **Next steps:**
  1. The human creates the 12 "Gift:" developer products (each at its item's price);
     their ids go into `ShopConfig.GIFT_PRODUCTS`.
  2. A two-player Studio test (Test > Clients and Servers) covering the spec's playtest
     acceptance list.
  3. Release: publish both places together and shut down old servers. An old server
     would drop the new gift fields (spec "Risks").
- **Open:** while gift ids are 0, live servers hide the Gift buttons, and the pass cards'
  Buy button shows 100 wide and centred instead of 150.

## 2026-11-07 - Claude - Lobby daily quests

- **Asked:** "Next implement the QuestsF under LobbyHUD … make a spec". The human approved
  the spec ("Approve as is").
- **Changed:** [lobby-quests spec](specs/lobby-quests.md) (`183614f`) and the build
  ([LobbyQuestSystem](systems/LobbyQuestSystem.md)).
  - **Quests:** three daily quests per player (easy, medium, hard), picked from a 12-quest
    pool by user id and day. Rewards are 40 / 75 / 125 coins, and the reset is at midnight
    UTC. Finished quests you didn't claim are paid at the reset.
  - **Counting:** in the game place, from gameplay events. Supply caches and rescues each
    gained one small event.
  - **Claims:** in the lobby, saved with a marker before the server answers.
  - **Panel:** QuestsF opens from the LobbyHUD Quest button through
    `LobbyHUDController.SetHandler`; LobbyHUDController itself isn't edited.
  - **Fresh review:** no High findings. It found 2 Medium (scales on the Claim button,
    missing tests) and several Low, all fixed or documented.
- **Checks:**
  - **Tests:** QuestRulesTests (83), QuestTrackingTests (19), the profile suite with the
    claim marker, and every other suite pass. luau-lsp is clean.
  - **Lobby Play:** the Quest button opened three server rows. The Studio-only
    `StudioQuestsComplete` attribute finished them, and claiming one raised coins 0 → 40
    and showed Claimed. A second press did nothing, and Close worked.
- **Next steps:**
  1. Play a real run to see progress count in the game place.
  2. Add the Quest button's "!": a `QuestBH.AlertF` in LobbyHUD plus a
     `LobbyHUDController` hookup to `QuestLink` (the LobbyHUD session).
  3. Release: publish both places together (the new `Quests` profile field).

## 2026-11-08 - Claude - LobbyHUD Quest "!" follows QuestLink

- **Asked:** the quests session committed daily quests (b412141) with
  `QuestLink.GetAlert`/`OnAlertChanged`. It asked for the Quest button's "!" in
  `LobbyHUDController`, owned by this session.
- **Changed:** the HUD "!" code is now keyed by button.
  - `ALERT_SOURCES` maps Shop to `ShopLink` and Quest to `QuestLink`.
  - `LobbyHUDConfig.ALERT_PATHS` holds the frames (`ShopBH.AlertF`, `QuestBH.AlertF`), and
    `LobbyHUDConfig.ALERT` the shared pulse. `SHOP_ALERT` is gone.
  - Each key has its own pulse token and tweens.
  - The Shop "!" behaves as before. Both frames are optional until the artist adds them.
  - [LobbyHUDController](systems/LobbyHUDController.md).
- **Checks:**
  - `luau-lsp analyze` is clean.
  - **Fresh reviewer:** found nothing. It checked the per-key tokens, the closure captures,
    rebind, missing frames and the typing.
  - **Not playtested:** no Studio was connected (`list_roblox_studios` was empty).
- **Open:** **(verify)** In lobby Play, swap in a HUD copy with temporary `ShopBH.AlertF`
  and `QuestBH.AlertF`, then set the server-side player attribute `StudioQuestsComplete`.
  The Quest "!" should show and pulse, independently of the Shop one.

## 2026-11-08 - Claude - Lobby Daily Rewards and the Pioneer class

- **Asked (chat):** "implement the Daily Rewards frame. You'll have to both come up with
  ideas for the rewards and create icons for them. Create the spec. Ensure the player
  wants the day 7 reward. Perhaps we could make it a special class". Then "Approve as
  drafted".
- **Spec:** [lobby-daily-rewards](specs/lobby-daily-rewards.md).
  - Days 1–6: 100 Coins, 1 Lucky, 200 Coins, 2 Lucky, 300 Coins, 3 Lucky.
  - Day 7: the **Pioneer** (oxygen ×0.85, speed ×1.05, no drawback, never sold) plus 500
    Coins. Repeat weeks pay 5 Lucky in place of the class.
  - Missed days pause the track. One claim per UTC day.
- **Built:** [LobbyDailyRewardSystem](systems/LobbyDailyRewardSystem.md).
  - **Shared rules:** `DailyRewardConfig` and `DailyRewardRules`.
  - **Network and server:** `DailyRewardNetwork` and the lobby `DailyRewardSystem`. A claim
    is one profile change, confirmed with the `DailyClaim:<day>` save marker.
  - **Client:** `DailyRewardsController`, `DailyRewardsView` and `DailyLink`. The screen
    opens from the Daily button, and once on join when a claim waits.
  - **Profile and shop:** the profile's `DailyRewards` field; `ShopRules.AddEarnedGrant`.
  - **The Pioneer:** `ClassConfig.EXCLUSIVE_ORDER` and `ClassRules.TryGrant`. Equipping now
    allows any owned class; before, an exclusive class would have fallen back to Recruit
    in runs. There's an `oxygenDrainMultiplier` in `Oxygen`.
  - **Class menu:** lists the Pioneer as "DAY 7" and LOCKED, with no odds row. The list
    canvas is fitted to its seven rows.
  - **Daily "!":** in `LobbyHUDController`.
  - **Project file:** `lobby.project.json` starts DailyRewardsSC disabled.
- **Checks:**
  - All 69 offline runners pass. `DailyRewardRulesTests` has 96 checks, `ClassRulesTests`
    51 with the Pioneer cases, the survival fixture checks the oxygen modifier, and the
    class menu view test checks the Pioneer row.
  - `luau-lsp analyze` is clean.
  - **Lobby Studio Play:**
    - the screen auto-opened;
    - Days 1–7 were claimed by click with `StudioDailyNextDay`: coins 0 → 1,100, check
      badges, the payout header, and Day 7 "Pioneer unlocked!";
    - the class menu showed the Pioneer owned, and EQUIP set the server's
      `EquippedClassId` to Pioneer.
  - **Fresh reviewer:**
    - medium: a Day 7 claim could strand the class shop's pending save. Fixed by refusing
      a claim while it's pending;
    - four lows, fixed;
    - one non-issue: Studio profiles are mocks.
- **Icons:** a subagent drew ten icons in Figma (section "Daily Rewards (draft)", node
  `203:4193`). The PNG and SVG sources are in `assets/ui/icons/daily/`. They're waiting
  on the human's review; nothing is uploaded, and `DailyRewardConfig.ICONS` is empty.
- **Open:**
  - **Studio stall:** the final Studio re-check of the review fixes was blocked. The
    character never spawned and no ProfileStore line printed. Restart Studio, then re-run
    the auto-open and the claim with `ClassMutationPending` true, then false.
  - **Icons:** after approval, upload through Studio's `upload_image` and fill
    `DailyRewardConfig.ICONS`, plus the Pioneer's `ClassConfig` icon.
  - **(verify)** The Pioneer in a real run. Phone and tablet sizes with touch.
  - **Alert frames:** `DailyBH.AlertF` (like the Shop and Quest ones) isn't in the
    artist's LobbyHUD.
  - **Rojo:** must restart to apply the DailyRewardsSC project properties.
  - Republish both places.

## 2026-11-08 - Claude - Daily Rewards icons uploaded

- **Asked (chat):** "Approve icons", then "Studio restarted" after the first upload timed
  out on Studio's network stall.
- **Changed:**
  - The ten Figma icons are uploaded through Studio's `upload_image`, from a temporary
    `python -m http.server` on 127.0.0.1:8765, since stopped.
  - The ids are in `DailyRewardConfig.ICONS`. The Pioneer emblem is also the Pioneer's
    `ClassConfig` icon and kit icon.
  - [LobbyDailyRewardSystem](systems/LobbyDailyRewardSystem.md#icons-2026-11-08).
- **Checks:**
  - `DailyRewardRulesTests` (96), the class rules and the class menu runners pass.
  - **Lobby Studio Play, after the restart:**
    - every card showed its icon, and the screen opened on its own;
    - a claim with `ClassMutationPending` set was refused, paying nothing;
    - after clearing it, a claim paid 100 coins with the uploaded check badge;
    - no new console errors.
  - This closes the open Studio re-check from the Daily Rewards entry.
- **Open:**
  - The Rojo server (34872) needs a restart to apply the DailyRewardsSC project
    properties: start disabled, `ResetOnSpawn` off.
  - **(verify)** The Pioneer in a real run. Phone and tablet sizes.
  - **Alert frame:** `DailyBH.AlertF` isn't in LobbyHUD yet.
  - Republish both places.

## 2026-11-08 - Claude - LobbyHUD "!" badges, a permanent Shop "!", a Starter Pack that stays

- **Asked (chat):** "Add the exclamation marks on the daily button when your daily is
  ready and permanently on the shop. Also, when you buy the starter pack, just make it
  say purchased and leave the frame there, don't destroy it."
- **Changed:**
  - **Badges:** [add-lobbyhud-alerts](../tools/ui/add-lobbyhud-alerts.luau) built
    `AlertF` in `SideButtons.ShopBH`, `QuestBH` and `DailyBH` in the lobby Studio, in the
    shop's alert style. `LobbyHUDController` already showed and pulsed them through
    `ShopLink`, `QuestLink` and `DailyLink`; only the frames were missing.
  - **Shop "!":** `ShopUIConfig.UI.HUD_ALERT_ALWAYS` (true) keeps `ShopLink`'s alert on.
  - **Starter Pack:** once bought it stays on Featured with a disabled PURCHASED button
    (no Robux icon, sweep or "!"). Its Gift button stays.
  - Notes: [LobbyHUDController](systems/LobbyHUDController.md),
    [LobbyShopSystem](systems/LobbyShopSystem.md), the shop spec's "States" and
    acceptance check 3, and the Daily and Quest notes' open items.
- **Checks:**
  - `ShopPresentationTests` (45) and `ShopRulesTests` (498) pass; luau-lsp is clean on
    the changed files.
  - **Lobby Studio Play:** the Shop and Daily "!" showed and pulsed (scale up to 1.22,
    ±11°), and the Quest "!" stayed hidden with no finished quest. "PURCHASED" fits the
    Starter Pack button. No console errors from this code.
- **Status:** done, except the lobby place must be saved in Studio for the badges to
  persist.
- **Open:**
  - **(verify)** A real Starter Pack purchase showing PURCHASED, then a rejoin.
  - **(verify)** The Quest "!" with a finished quest; phone and tablet sizes.

## 2026-11-08 - Claude - Lobby billboard texts restyled in Studio

- **Asked (chat):** "Do this to all the billboard texts: remove their stroke, set the
  fontface to inter and remove the italicize. Also make it so that their size doesn't
  change based on how far you are from them."
- **Changed** (lobby Studio edits, no code), recorded as one undo step:
  - the six queue zones' `ZoneBillboard` and `Countdown`, plus the "Class Shop" and
    "Coming Soon" signs, are now in Inter, not italic, with no `UIStroke`;
  - their sizes are in pixels;
  - each zone's two billboards share one anchor and are pushed apart by `SizeOffset`.
  - Details: [LobbyPartyQueueSystem](systems/LobbyPartyQueueSystem.md#billboard-styling-2026-11-07).
- **Checked:** in lobby Play, the queue texts were the same size at about 23 and 120
  studs, and the countdown sat under the party text. "Class Shop" drew without its stroke.
  No console errors.
- **Status:** done once the human saves the lobby place.
- **Open:** if the text reads too small on a phone, raise the pixel sizes. The queue texts
  copy the artist's old size caps of 100 and 60 px.

## 2026-11-08 - Claude - Leaderboard board design, top 100

- **Asked (chat):** "Can you populate the leaderboard with some test data so I can see
  what it'll look like", then "It looks ugly, can you make it look nicer, I made the
  billboard with minimal effort so don't use that as a style", then "it should show top
  100".
- **Changed:**
  - Sample rows came from the existing `StudioLeaderboardFixture`, so nothing touched the
    stores.
  - [build-leaderboard-ui](../tools/ui/build-leaderboard-ui.luau) builds a board template
    (`BoardF`) in all three SurfaceGuis: slate panels, a per-board accent, gold, silver and
    bronze rows with a crown on #1, and a scrolling list.
  - `LeaderboardSystem` clones `Row<n>TemplateF` for position n when the template has one
    (`LeaderboardConfig.RANK_TEMPLATE_FORMAT`).
  - `ROWS` is 100. The stand-in still draws only 10 (`STAND_IN.MAX_ROWS`).
  - [LeaderboardSystem](systems/LeaderboardSystem.md#board-design-2026-11-08) and the
    spec's rows decision are updated.
- **Checks:**
  - `LeaderboardRulesTests` (53) pass, and luau-lsp is clean.
  - A reviewer found no bugs in the per-position templates.
  - **Lobby Play with the fixture:** 100 rows per board, the podium rows and crown, and a
    simulated mouse wheel scrolled the list.
  - Studio froze once while preloading an avatar (the network stall) and was restarted;
    the saved place kept everything.
- **Status:** done once the human saves the lobby place (the crown and top-100 rebuild
  happened after the restart).
- **Open:** **(verify)** touch scrolling and readability on a phone; republish the lobby.

## 2026-11-08 - Claude - Lobby Settings panel

- **Asked (chat):** "can you implement the game settings into the lobby settings button?
  The only setting that should be in the lobby one should be music volume and sfx on /
  off". The spec [lobby-settings](specs/lobby-settings.md) was approved with "Approve as
  is".
- **Changed:**
  - The human pasted the game's `HUD.SettingsF` into the lobby. It now lives in
    `StarterGui.LobbySettingsUI` with two rows: the Music slider, and the Performance
    toggle row relabelled "Sound Effects".
  - New `LobbySettingsConfig`, `LobbySettingsView` and `LobbySettingsController`, built on
    the existing `PlayerSettingsClient`. No server, remote or saved-data changes.
  - Sound Effects off saves volume 0; on restores the last volume above 0.
  - Notes: [LobbySettings](systems/LobbySettings.md), the index, the HUD note.
- **Checks:**
  - luau-lsp is clean, and a reviewer found no serious bugs. Three small fixes went in:
    the track sinks touches, a drag ends when the window loses focus, and a late
    `QuestsF` is still watched.
  - **Lobby Play:** the button opened the panel and closed Daily Rewards. The toggle saved
    0, then restored 1. The music drag saved 0.501. Close and the shop both closed the
    panel. No console errors from this code.
- **Rojo:** Studio's plugin had dropped after a Studio restart. The servers still running
  on 34874 and 34875, started from a terminal on Nov 5, served a stale tree with no
  shop, quests or leaderboard code. The human started a fresh
  `rojo serve lobby.project.json` from this checkout. Check a Rojo server's tree before
  connecting Studio to it.
- **Status:** done. The lobby place was saved with `LobbySettingsUI` (it survived a
  Studio reopen).
- **Open:** **(verify)** phone size and touch drag; restoring a volume below 100%.

## 2026-11-08 - Claude - Playtest feedback: five fixes, three specs

- **Asked (chat):** after playing a similar game with a new player, the human asked for:
  - a much better tutorial;
  - "some sort of storyline which means cutscenes before raids";
  - fixes for the blocky intro pilot, crewmates' visors that slide instead of rotate,
    early raids that are too hard ("the second raid already has more than 6 aliens"),
    the grinder missing coal and carried items teleporting back on release;
  - auto-exiting the fabricator after the craft animation;
  - a fabricator UI remake to match a reference screenshot.
- **Changed (code), each with offline tests and a system-note section:**
  - **Fabricator auto-exit:** after an accepted craft, the client exits 0.75 s after the
    arm clip's output is ready. Closing the session cancels the timer.
    [FabricatorMenu](systems/FabricatorMenu.md#auto-exit-after-a-craft-2026-11-08).
  - **Visor hinge:** the authored open pose is a pure slide (checked in Studio), so the
    visor now pitches 80° about a pivot solved from the two poses.
    [HelmetPresentation](systems/HelmetPresentation.md#visor-hinge-2026-11-08).
  - **Intro pilot:** the pilot and crew stand-ins copy `StarterCharacter` instead of the
    blocky `RescueAstronautTemplate`.
    [RunIntro](systems/RunIntro.md#pilot-uses-the-player-suit-2026-11-08).
  - **Raids:** new `Scouts` (day 3) and `Probes` (day 7) tiers. With 2 players that's
    4, 4, 6, 6, then 8 from Day 11 (it was 8 from Day 3).
    [RaidDirector](systems/RaidDirector.md#gentler-early-raids-2026-11-08).
  - **Drag snap-back and grinder misses:** the server carry no longer freezes on a
    neighbouring piece, a teammate or a ground graze. It follows the carrier when stuck,
    behind a wall check. Opening coal under the grinder hood no longer reads as buried.
    [GrinderSystem](systems/GrinderSystem.md#carried-coal-no-longer-snaps-back-2026-11-08).
- **Specs drafted, waiting for approval:**
  - [tutorial-overhaul](specs/tutorial-overhaul.md): a tutorial colour, arrows and a
    ground trail on every step, icon cards, Day 1 lessons after the bracelet, and a goal
    line.
  - [story-raid-cutscenes](specs/story-raid-cutscenes.md): a Control radio storyline
    with 9 milestone beats before raids.
  - [fabricator-menu-v3](specs/fabricator-menu-v3.md): level tabs, an item grid and a
    details panel. The reference is in `assets/concepts/fabricator-menu-v3-2026-11-08/`.
- **Checks:**
  - A fresh reviewer found three must-fix issues, all fixed:
    - the drag fallback could pull an item through a wall for a noclipped carrier; now
      guarded, with a test that fails without the guard;
    - the visor pivot was solved on the joint, not the part;
    - a stale auto-exit timer survived a re-entry.
  - Passing: the fabricator suites (5), placement (27), terrain clearance (18), drag
    acceptance (286), item protection (25), first grab (15), StudioDebugCommandRules,
    RaidCutsceneRuntime, RunIntroRequest and RunIntroTimeline. luau-lsp is clean for
    every changed file, apart from a pre-existing `xpcall` diagnostic in WorldItemSystem.
- **Not playtested.** Studio's game place wasn't synced to this checkout: Rojo on 34874
  serves an old tree. A fresh `rojo serve default.project.json --port 34876` is running
  from this checkout and needs the human to connect the game place's Rojo plugin to
  port 34876. Screenshots time out on this machine, so visor visuals need the human's
  eyes or a client probe. `EnemyCombatTests` only runs in Studio.
- **Status:** the fixes are done and committed. The playtest is pending (see above).
  The three specs are waiting for decisions.
- **Next steps:**
  1. Connect Rojo (34876) and playtest:
     - craft, then auto-exit;
     - 2 clients: visors from the side, and carrying coal through a spill and past each
       other into the grinder;
     - `StudioPlayRunIntro`: the pilot suit;
     - `JumpToDay:3` and `StartRaid`: 4 aliens for 2 players;
     - `EnemyCombatTests`.
  2. Get decisions on the three specs, then build the tutorial Part 1 first.
- **Open questions:**
  - the tutorial colour (yellow `#FFD43B`?);
  - the story lines and whether to save seen beats;
  - who builds the fabricator v3 tree (UI artist or code), and the material icons;
  - whether an 80° visor clips the helmet shell (verify visually).
- **Also:** a side session (`remote-side`, branch `claude/beautiful-hofstadter-f6303f`)
  was started for the human to drive by Remote Control. It has no task yet.
- **Unrelated working-tree changes left alone and uncommitted:** stylua reformatting of
  `ShopSystem.luau` and `WorldItemReleaseRulesTests.luau`, plus the untracked
  `docs/Start.md`, `docs/assets/stranded-excavator-05.md`, `CraftingWorldChecks.luau`,
  `tools/model-install/out/` and the alien concept PNGs.

## 2026-11-08 - Claude - Playtest of the five fixes

- **Asked (chat):** "Connected, playtest". The human connected the game place's Rojo
  plugin to `rojo serve default.project.json --port 34876`, run from this checkout.
- **Played:** game dev place (114300851838412), solo, `StudioFastMode`, three Play
  sessions.
  - **Fabricator auto-exit:** the session closed 0.76 s after the bracelet's output was
    ready, and the bracelet stayed on the tray. The prompt was opened with
    `InputHoldBegin`, and the craft packet sent from a client harness.
  - **Raids:** Days 3 and 5 (`Scouts`) sent 4 Sword Aliens each (2 + 2); Day 7 (`Probes`)
    sent 5 (2 + 3).
  - **`EnemyCombatTests` passes in Studio**, after its fixed coverage count went from 126
    to 150 (the only code change in this entry).
  - **Intro pilot:** wears the suit, with an amber `Head.Helmet.Visor` and no
    placeholder ball.
  - **Visor:** exactly on the authored open spot at 80°. Live tweens close and reopen
    through intermediate angles.
  - **Drag fix:** not testable live. A harness grab is cancelled by the real client
    within about 40 ms, and locked-screen Studio has no mouse input. It is still covered
    by the offline suites only.
- **Console:** nothing from the changed code. Seen and not caused by this work:
  - asset 203785492 is the wrong type;
  - Onboarding V2 audio is missing;
  - map timing is over target;
  - `RaidCutsceneController` reported a "malformed raid cutscene revision 2" after
    `SkipOpening` straight after the intro. That code is untouched; the cause is likely a
    fast-forwarded first-contact plan that had already expired **(verify)**.
- **Status:** done. Notes are updated in FabricatorMenu, HelmetPresentation, RunIntro,
  RaidDirector and GrinderSystem.
- **Next steps:**
  - a hand test with 2 clients: carry coal through a spill and past each other into the
    grinder, and look at the visor from the other client;
  - a 2-player Day 3 raid should have 4 aliens;
  - then decisions on the three specs.
- **Rojo:** the 34876 server is still running from this checkout. The stale servers on
  34874 and 34875 (started Nov 5) are still up and serve old trees; don't connect to
  them.

## 2026-11-08 - Claude (remote side session) - Spec review: tutorial and fabricator approved, story on hold

- **Asked (chat, by Remote Control):** review the three draft specs from the main
  session's playtest round. The human then said: "I approve the fabricator menu v3 and
  the tutorial overhaul. Hold off on the storyline / cutscene stuff for now."
- **Branch:** `claude/beautiful-hofstadter-f6303f`, fast-forwarded to `bb328ef` on
  `codex/lobby-roster-balance-20261008` to pick up the specs. Docs only; no code changed.
- **Changed:**
  - [tutorial-overhaul](specs/tutorial-overhaul.md): **approved**, with every decision
    taking its recommendation (yellow `#FFD43B`, lessons once per player, nothing gated,
    ground trail, Part 1 first). The saved data is corrected from two new mask bits to
    three: the `RunsStarted` counter (0–2) needs two on its own.
  - [fabricator-menu-v3](specs/fabricator-menu-v3.md): **approved**, with every decision
    taking its recommendation (the artist builds the static tree in Studio, artist
    material icons, our colours, preview in the details panel).
  - [story-raid-cutscenes](specs/story-raid-cutscenes.md): **on hold**. Review notes are
    added: Skip and repeat beats save no time while the server holds the full story
    length; the Day 51 line contradicts Day 3; seen beats go in the tutorial mask if it
    has 9 bits free.
- **Review checks:** Gold ore (`#F4BE40`, near the tutorial yellow) is only in the
  `DeepCrater` pool (`MiningConfig.REGION_POOLS`), so it never shares a screen with Day 1
  guidance.
- **Status:** done. Neither approved spec is built.
- **Next steps:**
  - tutorial overhaul Part 1 (client only) is the first build;
  - fabricator v3 needs the UI artist's `FabricatorUI` tree, built to the spec's instance
    names, before agents bind it. Phone height (667×375) is the main layout risk;
  - this branch's commit needs merging into `codex/lobby-roster-balance-20261008`.
- **Open:** the tutorial mask's free bits **(verify)** before building Part 2.

## 2026-11-08 - Claude (remote side session) - Tutorial overhaul Part 1 built (not playtested)

- **Asked (chat, by Remote Control):** "yes and then start working on the tutorial overhaul",
  after approving [tutorial-overhaul](specs/tutorial-overhaul.md). Build order: Part 1 first.
- **Branch:** `claude/beautiful-hofstadter-f6303f` (worktree), on top of `2dadef5`.
- **Changed** (client only: no remotes, saved data or server code). Details are in
  [FoundationUIController](systems/FoundationUIController.md#tutorial-overhaul-part-1-2026-11-08):
  - One tutorial colour (`GUIDANCE_STYLE.COLOR`, `#FFD43B`) for highlights (with a pulsing
    outline), the arrows, the edge chevron, the new ground trail and the Mine button
    pulse. The raid marker keeps its white chevron.
  - An arrow over the target on every guided step. The edge chevron shows at once when
    no target is on screen.
  - A ground trail of 12 pooled neon dashes, refreshed every 0.25 s, laid out by the new
    [GuidanceTrailRules](../src/shared/Modules/GuidanceTrailRules.luau).
  - Step cards: the objective copy is a verb and a count of three words at most ("Mine
    Coal 1/3"). A new opening step pops the pill at the screen centre, then it glides to
    its slot (`NOTIFICATIONS.SPOTLIGHT`; `HUDNotifications.Show` gained a `spotlight`
    argument, and `SetHold` pauses waiting pills). A finished step shows "✅" with
    `ui_confirm` before the next card.
- **Checks:**
  - Offline: guidance targets (149), notification view (384), sources (335), the
    Foundation objective sequence, `tools/onboarding/verify.mjs`, every
    `tools/hud/run-*.mjs` and the shared rules tests all pass.
  - luau-lsp is clean on the changed files (one pre-existing `TouchAction` diagnostic
    remains).
  - A reviewer subagent found 8 issues in the first pass: the HUD hid the popped card,
    the card copied a faded row, a done mark could stick, held notices expired unseen,
    and others. All are fixed with tests. A second pass confirmed them and found 4 small
    items, which are also fixed.
- **Not playtested.** This session was told not to use Studio or Rojo, because the main
  session owns them, and Studio runs the main checkout.
- **Status:** Part 1 done in code, except:
  - the step-card icons and the small full sentence under each card, which need the UI
    artist;
  - quiet guidance for veterans, which needs Part 2's saved run counter. Until then,
    everyone with Guide Me on gets full guidance every run.
- **Next steps:**
  1. Merge this branch into `codex/lobby-roster-balance-20261008` and playtest the opening
     on phone, tablet and desktop. Check the trail on slopes, the card's pop position and
     layering, the "✅" glyph, and arrows over the grinder, fabricator and ore.
  2. Decide on the step-card icons and subtitle with the UI artist.
  3. Part 2 (Day 1 lessons and the 3 saved bits).
- **Open:** `graphify update .` wasn't run, because this worktree has no graph. Run it in
  the main checkout after the merge.

## 2026-11-08 - Claude (remote side session) - Tutorial Part 1 merged and playtested (headless)

- **Asked (chat, by Remote Control):** "Merge and playtest".
- **Merged:** `codex/lobby-roster-balance-20261008` was fast-forwarded from `bb328ef` to
  `10639a1` in the main checkout, while the main session was idle. The main checkout's two
  unrelated stylua edits (`ShopSystem.luau`, `WorldItemReleaseRulesTests.luau`) and its
  untracked art were left alone. Rojo on 34876 synced the new modules into the game place.
- **Played:** game dev place (114300851838412), solo, `StudioFastMode`, two Play sessions.
  - The first run was lost to suffocation, because a headless player can't walk back to
    the dome.
  - The second run used a server guard to keep oxygen and health full.
  - Results are in
    [FoundationUIController](systems/FoundationUIController.md#tutorial-overhaul-part-1-2026-11-08):
    every opening step from the pickaxe to Craft Bracelet showed its card, centre pop,
    done mark, highlights, arrows and trail. The trail sits 0.06 studs above real
    terrain.
  - No errors from this code.
- **Headless artifact:** `GeneratorConstructionCameraActive` stays true, so the whole HUD
  stays hidden and the card can't update until that client attribute is cleared. This
  matches the known Studio limit for locked screens. It's not a bug in this change.
- **Status:** Part 1 merged and logic-verified in Studio. The look and motion (pulse, pop
  and glide, ✅ glyph, sound, layout on phone, tablet and desktop) need a playtest with
  a visible screen.
- **Studio state:** Play stopped. The Edit place's Workspace has `StudioFastMode = true`;
  it was not saved.
- **Next steps:** a visible-screen pass on phone, tablet and desktop; decide the step-card
  icons and subtitle with the UI artist; then Part 2.

## 2026-11-08 - Claude (remote side session) - Tutorial Part 2: Day 1 lessons and quiet guidance

- **Asked (chat, by Remote Control):** "Start Part 2".
- **Built** ([spec](specs/tutorial-overhaul.md), [notes](systems/FoundationUIController.md#tutorial-overhaul-part-2-2026-11-08)):
  - Six Day 1 lessons after the bracelet, driven by [DayOneLessonRules](../src/shared/Modules/DayOneLessonRules.luau) and the [DayOneLessons](../src/shared/UI/Foundation/DayOneLessons.luau) hook: store 2 ore, fuel the generator, step outside and come back, generator level 2, craft Oxygen Capacity, and the next raid. Each has a 3-word card and a payoff after its done mark.
  - Payoff effects through [GuidancePayoffs](../src/shared/UI/GuidancePayoffs.luau): bracelet slot bump, oxygen bar flash, fuel bar flash, shield highlight, and a camera turn toward the new area ([LessonPayoffController](../src/client/Controllers/LessonPayoffController.luau)).
  - Lesson marks show only after 12 s without progress. Returning players (from their third run) get no centre pop and stall-only marks on opening steps.
  - Server: `TutorialCommand` action `CompleteDayOneLessons` (7), checked against the server's own bracelet, generator level and oxygen tier ([TutorialProgressSystem](systems/TutorialProgressSystem.md)).
- **Saved data (as approved in the spec):** three bits in the existing `Tutorial.ObservedMask`: 2048 for the lessons, and 4096/8192 for a runs-started count capped at 2. `SAVED_OBSERVED_MASK` is 16383. Profiles from before the counter use `Stats.RunsPlayed` as the floor. The mask attribute now stays unset until the profile loads.
- **Changes from the spec:** "Shield" instead of "dome" in the copy; lesson 6's payoff shows after the raid; lesson 4 is a camera turn, not a fly-over, with no material icons; there are no payoff icons yet.
- **Checks:** all offline suites pass, including two new ones ([DayOneLessonRulesTests](../src/server/Tests/DayOneLessonRulesTests.luau), `tools/onboarding/run-day-one-lessons-tests.mjs`). Two reviewer passes; every finding is fixed.
- **Not playtested.** Studio wasn't used.
- **Deploy warning:** code from before this change clamps the mask to 2047 when it loads a profile. Publish the lobby and game places together, and migrate old servers, before players start runs on the new version. Otherwise an old server wipes the lessons bit and the run count and marks every observation seen.
- **Status:** Part 2 done in code and staged in the worktree on `claude/beautiful-hofstadter-f6303f`, waiting for the human's go-ahead to commit. Not merged into the dev branch.
- **Next steps:**
  1. Merge into `codex/lobby-roster-balance-20261008` and playtest the lessons in Studio with a visible screen (phone, tablet, desktop): each card and payoff, the pulses, the shield highlight from inside, the camera turn, and the raid payoff after a raid.
  2. A returning-profile check: start three runs and confirm the third is quiet.
  3. Payoff and card icons with the UI artist.
  4. Part 3 (the goal ladder).
- **Open:** the shield highlight's look from inside the dome is unknown; the fuel lesson often finishes on a teammate's delivery in a full crew (crew-wide by design).

## 2026-11-08 - Claude (remote side session) - Tutorial Part 2 merged and playtested (Studio)

- **Asked (chat, by Remote Control):** "Commit the working tree changes", then "Merge and playtest".
- **Merged:** `codex/lobby-roster-balance-20261008` was fast-forwarded to `c4ba26e` (Part 2), then `2cd3562` and `b75adf5`, while the main session was idle. The main checkout's two unrelated stylua edits and untracked art were left alone. Rojo synced each step into the game place.
- **Added:** a `DeliverFuel` debug hook command ([StudioDebugHook](systems/StudioDebugHook.md), `2cd3562`). It carries a loose fuel item, or one spawned fuel cell, through the real intake, so the fuel lesson can run headless.
- **Fixed after the first Play session (`b75adf5`):**
  - context hints took the card between lessons;
  - a payoff held by a raid arrived with the next card;
  - a shield collapse counted as stepping outside;
  - type errors in the new lesson files that an earlier type-check filter had missed.
- **Played:** the second session ran every lesson in order and the server saved the lessons bit (mask 5645 to 7693). Results are in [FoundationUIController](systems/FoundationUIController.md#tutorial-overhaul-part-2-2026-11-08). The bracelet, stored count and oxygen tier were set on the server; fuel, the shield exit, level 2 and the raids ran for real.
- **Status:** Part 2 merged and logic-verified in Studio. Not pushed.
- **Studio state:** Play stopped. `StudioFastMode` is still true on the unsaved Edit place.
- **Next steps:**
  1. A visible-screen pass on phone, tablet and desktop: the pulses, pop and glide, and the shield highlight from inside the dome.
  2. A returning-profile check on a place that keeps data between sessions, to confirm the third run is quiet.
  3. Payoff and card icons with the UI artist.
  4. Before publishing: publish the lobby and game places together (see the Part 2 deploy warning above).


## 2026-11-14 - Claude - Rojo bumped to 7.7.1

- **Asked (chat):** "Bump Rojo first". It was flagged in the status update because
  the human's Roblox notes (`~/roblox-kb/02-tooling-and-workflow.md`) list 7.7.1 as the
  current release, with Windows path fixes, and name it the minimum from 2026-11-11.
- **Changed:** `rokit.toml` pins `rojo-rbx/rojo@7.7.1`. `rokit install` fetched it, and
  `rojo --version` reports 7.7.1. Older doc mentions of 7.7.0 are dated records and stay
  as they are.
- **Checks:** with 7.7.1, `rojo build` of both `default.project.json` and
  `lobby.project.json` succeeds, and so does `rojo sourcemap default.project.json`
  (outputs in `tmp/rojo-771/`).
- **Rojo servers:** none were running (the old 7.7.0 servers on 34872 and 34874-34876
  are gone), so the next `rojo serve` uses 7.7.1. **(verify)** that Studio's Rojo
  plugin connects without a version warning. If it complains, `rojo plugin install`
  installs the matching plugin, and Studio needs a restart.
- **Status:** done. Not pushed.

## 2026-11-14 - Claude - Tutorial overhaul Part 3: the goal line

- **Asked (chat):** "Build Part 3", after "could you update me on what exists right now and
  what still needs to be built?" and the Rojo 7.7.1 bump.
- **Built** ([spec, Part 3 as built](specs/tutorial-overhaul.md),
  [notes](systems/FoundationUIController.md#tutorial-overhaul-part-3-2026-11-14)):
  - After the bracelet and the Day 1 lessons, a quiet goal line shows the first unmet goal
    from `FOUNDATION.TUTORIAL.GOAL_LADDER`: Generator Lv 3, Day 10, a rescue, Lv 4, Day 25,
    Lv 5, Day 50, Day 75, Day 100.
  - Reaching a goal shows its ✅, then the next goal.
  - Marks (highlight, arrow, trail) show after 60 s without progress, or for 20 s after the
    player taps the pill. Pauses (raid, low oxygen, menus) hold the idle clock.
  - Marks lead to the generator or to ore. There are none for rescues, or once the
    generator takes no more fuel.
  - Client only: no remotes or saved data.
- **Checks:**
  - The rules (91 goal and 471 arbiter checks), target arrows (191), notification view
    (390), sources (471), the full `verify.mjs`, every HUD runner and the full rules run
    pass. luau-lsp is clean.
  - A fresh reviewer found 2 real bugs and several smaller items, all fixed with tests.
  - A two-session Studio playtest covered the first goal, idle marks on ore, ✅
    progression to "Survive to Day 10" and "Rescue an Astronaut", and the level-5 Day 50
    goal with no marks or tap. Details are in the notes.
- **Status:** done and committed. Not pushed. Rojo 7.7.1 is serving this checkout on
  34876, and Studio's game place is connected.
- **Next steps:**
  1. A visible-screen pass for Parts 1–3 on phone, tablet and desktop, including a real
     tap on the goal pill.
  2. A returning-profile check of the quiet third run, on a place that keeps data.
  3. Decide the ladder's goals and wording, and whether gamepad needs a reveal binding.
  4. Fabricator v3 waits on the UI artist's `FabricatorUI` tree; the storyline is on hold.
- **Open:** whether 60 s idle feels right at normal day length; payoff and card icons
  from the artist.

## 2026-11-14 - Claude - Mobile Jump fix, smoother trail, fabricator oxygen spotlight, astronaut and raid-warning spec

- **Asked (chat):** "make the yellow line thing smoother… add raid music during tutorial
  raid… auto selects the oxygen capacity and then somehow gets the players attention onto
  the red notification… replace the Rescue prompt on the astronauts… make rescuing the
  first astronaut as part of the tutorial… 1 astronaut in shield generator 2… 1 in shield
  level 3, then 2 in shield level 4, and then 3 in shield level 5… make it more apparent
  when the raid is going to happen… the jump button isn't working on mobile."
- **Built:**
  - **Mobile Jump** ([HUDController](systems/HUDController.md)): the held jump was
    written at a point in the frame the Humanoid no longer reads. A Studio measurement
    gave 0 studs of lift there and 7.49 studs after ControlModule's Input-priority
    write. The hold now binds a render step at Input + 1.
  - **Trail** ([FoundationUIController](systems/FoundationUIController.md#smoother-ground-trail-2026-11-14)):
    it follows the player every frame while anyone moves, with end fades. The ray
    filter stays on the 0.25 s loop.
  - **Fabricator** ([FabricatorMenu](systems/FabricatorMenu.md#oxygen-lesson-spotlight-2026-11-14)):
    during the oxygen lesson the menu opens on the T1 tank. The "Need 1 More Iron"
    pill then pulses under a guidance chevron.
- **Not built, waiting for approval:**
  [spec](specs/astronaut-tutorial-and-raid-warning.md) for:
  - 7 astronauts (1/1/2/3 by zone), one per site, spread out;
  - the tutorial rescue lesson;
  - the rescue prompt replaced by the standard interaction;
  - the raid warning ("RAID IN m:ss" clock, 30 s callout).
- **Raid music finding:** the raid theme already starts in the tutorial raid. A Studio
  log showed `RaidAudio.theme` playing from raid 1's Cinematic state through Cleared.
  In that run it was still playing 4 s after Cleared, then faded later; the cause is
  unknown **(verify)**. Studio audio couldn't be heard from here.
- **Checks:**
  - touch buttons with Jump (79 Jump checks), target arrows (203), fabricator suites
    (675 menu and 309 controller), the full `verify.mjs`, every HUD runner and the full
    rules run all pass;
  - luau-lsp is clean on the changed files apart from old TouchJumpController warnings;
  - a fresh reviewer found one medium issue: the spotlight came back after the tank
    was crafted, because the payoff waits while the menu is open. It also found
    smaller ones: the scale pulse grew off-centre, a filter tap didn't stop the
    spotlight, a resize dropped it, and fully faded dashes still got rays. All are
    fixed with tests; the pulse is now the menu's own alpha flash.
- **Status:** the three fixes are done and committed. The spec is waiting for the
  human. Nothing is pushed.
- **Next steps:**
  1. A real phone press of Jump.
  2. A Studio look at the trail and the fabricator spotlight once the font download
     works (restart Studio if the menu doesn't build).
  3. The human answers the spec's four questions; then build it.
  4. If the tutorial raid still sounds silent, say which raid and on what device.
- **Open:** why the raid theme outlived Cleared by a few seconds in one Studio run.

## 2026-11-14 - Claude - Astronaut tutorial, 1/2/4 placement and raid warning

- **Asked (chat):** the answers to the spec's questions:
  - "I meant to create a new frame for it because it still uses the old blue style
    instead of the new white style. Save this for when you remake the fabricator UI";
  - "just make it so that there is 1 in level 2, 2 in level 3, and then 4 in level 4";
  - "yes down to 7";
  - "keep".

  Also: "can you wire the run ending UI to the lobby as well". That runs in its own
  session (lobby results card), on its own worktree branch.
- **Built** ([spec](specs/astronaut-tutorial-and-raid-warning.md), now approved with
  changes):
  - **Placement** ([MapGenerationSystem](systems/MapGenerationSystem.md),
    [RescueSystem](systems/RescueSystem.md#seven-astronauts-and-the-tutorial-astronaut-2026-11-14)):
    7 astronauts, one per site.
    - Level 2: the lander nearest the camp. Level 3: the widest pair of drill sites.
      Level 4: all four rover wrecks.
    - `POIAllocationRules` chooses from site positions. The builder and both validators
      share it.
    - `GENERATION_VERSION` is 15. A subagent built the map side; Claude reviewed it.
  - **Tutorial astronaut:** the level 2 one is tagged and Persistent, its id is
    published, and its delivery sets `TutorialAstronautRescued`.
  - **Rescue lesson** ([FoundationUIController](systems/FoundationUIController.md#rescue-lesson-and-raid-warning-2026-11-14)):
    - it comes after the oxygen tank: "Rescue the Astronaut", then "Carry Them Inside",
      then "Rescues Make Days Pass Faster";
    - marks show at once; only that astronaut is revealed;
    - the server's lessons-done check now needs that delivery.
  - **Raid warning** ([RaidDirector](systems/RaidDirector.md#raid-warning-outlook-2026-11-14)):
    - the server publishes `RaidCyclesUntilNext` and `RaidStartDay`;
    - the clock reads "RAID IN m:ss" in red on the day before a raid;
    - the banner reads "Raid When This Day Ends", then "Raid Incoming!";
    - a callout with `raid_alarm` plays 30 s before;
    - the RaidWarning lesson tip comes on that day.
  - **Rescue prompt:** deferred to fabricator menu v3 ([spec note](specs/fabricator-menu-v3.md)).
  - **DESIGN.md:** updated for 7 astronauts and the tutorial reveal.
- **Checks:**
  - **Offline:** the full rules run, `verify.mjs`, every HUD runner, the fabricator
    suites and target arrows all pass.
  - **New checks:** POIExpansion 2083, DayOneLessonRules 66, RaidCadence 28, RaidWarning
    14, the lessons hook 38, arrows 216, clock 137, banner 29.
  - **luau-lsp:** clean on the changed lines.
  - **Review:** a fresh reviewer found no blockers. Fixed from it:
    - the callout could fire early or twice;
    - the lesson ended on any rescue, not the tutorial one;
    - the banner flag read nil == nil as a raid day;
    - plus nits.

    Studio also showed Day 1 had no raid outlook until the first day change; it is now
    published on opening completion.
  - **Studio (solo, fast mode):**
    - 7 astronauts as planned;
    - the raid warning end to end;
    - the lesson card, trail and highlight;
    - the carry and deliver steps, driven by client-side state changes.

    Details are in the notes.
- **Status:** done and committed (not pushed).
- **Next steps:**
  1. A real Rescue hold, carry and delivery on a visible Studio, plus a 2-player run.
  2. A phone pass for the lesson and the raid clock.
  3. The lobby results-card session waits for the human to connect the lobby Studio to
     Rojo on `localhost:34878`; its work is on its own branch.
- **Open:** whether the 30 s callout and the "Raid When This Day Ends" banner feel right
  at normal 120 s days.

## 2026-11-14 - Claude - Three Discord bug reports: dragged pickaxe, fabricator snap-back, banner overlap

- **Asked:** the human pasted three Discord bug reports (chat, 2026-11-14), and chose
  "Fade notices under banners" for the overlap.
- **Changed:**
  - **Pickaxe dropped at First Contact (multiplayer)**
    ([WorldItemSystem](systems/WorldItemSystem.md#cinematic-release-keeps-a-dragged-starter-pickaxe-2026-11-14)):
    - the cause: dragging never claims the pickaxe; the other player's pickup plus the 30 s
      deadline started First Contact, and the cinematic set the drag down;
    - the fix: `ReleaseParticipantDragsForCinematic` gives a dragged starter pickaxe to its
      dragger through `TryAcquireStarterPickaxe`;
    - DESIGN.md is updated.
  - **Items snapping back behind the fabricator**
    ([WorldItemSystem](systems/WorldItemSystem.md#carried-items-follow-you-round-the-fabricator-2026-11-14)):
    - the cause: the server pose froze against the fabricator, and the stuck-carry fallback
      was refused because the fabricator blocked the item-to-carrier ray;
    - the fix: the carrier link (`carrierAnchor`, `carrierLinked`, `carrierBlocked`), and
      `WORLD_ITEMS.DRAG_STUCK_TOLERANCE_STUDS = 0.01`.
  - **Day banner over the top notices on mobile**
    ([HUDController](systems/HUDController.md#notices-step-aside-for-the-banner-2026-11-14)):
    - HUDBanner reports when it shows, and HUDController hides `BANNER.HIDDEN_GROUPS`
      (notifications) meanwhile;
    - rows replay their entrance on return, and a step card hidden before its pop pops on
      return.
- **Checks:**
  - **Offline:** all pass: the full rules run, `verify.mjs`, every HUD runner, terrain
    clearance (24), first grab (17), release grace (97), placement, drag acceptance,
    grinder, fuel, first-raid actions and item protection.
  - **luau-lsp:** no new errors.
  - **Review:** a fresh reviewer found no blockers. Fixed from it:
    - the carrier rays now ignore the carried item (astronaut ragdolls);
    - a step card hidden in its pop frame now pops on return;
    - the banner schedules its hide before it hides the notices;
    - the stuck tolerance is cut to 0.01.
  - **Studio:** not run. The game Studio had none of this change, because its Rojo plugin
    wasn't on this checkout's server (port 34876). Another `rojo serve default.project.json`
    runs on 34872 (verify which checkout).
- **Status:** done and committed as three commits (not pushed).
- **Studio (2026-11-15, after the human connected Rojo to 34876):**
  - the banner and notices worked end to end (timings in HUDController.md);
  - the scripted fabricator carry could not be completed: fast-mode raids kept
    releasing it, and the mouse hold stopped registering; it needs a hand test;
  - the pickaxe fix needs two players.
- **Next steps:**
  1. Connect the game Studio's Rojo to `localhost:34876`. Then playtest: the day banner
     with the notices leaving and returning (phone, tablet, desktop), and a carry round the
     fabricator to the fuel intake.
  2. A two-player run: drag the starter pickaxe while the other player picks theirs up.
- **Open:** whether rows sliding back in after every panel close feels right; it is now
  the same for banners, panels and crafting.

## 2026-11-15 - Claude - Generator health, fixed air bubble, Life Support Critical, raid-paused days

- **Asked:** the human pasted TromsDev's Discord post on separating the generator's
  defence from its oxygen (2026-11-10). They said: "build the spec and go with your
  recommendations … you have my approval now". They were asleep, so there were no
  questions.
- **Spec:** [generator-health-and-oxygen-bubble](specs/generator-health-and-oxygen-bubble.md),
  with decisions, an as-built section and phase 2.
  - Where TromsDev and my research note (`~/roblox-kb/07`) disagreed: a destroyed
    generator starts a 60 s repair window instead of ending the run at once, and the
    hammer waits for an asset pass.
- **Changed:**
  - **Generator health, separate from fuel**
    ([ShieldGenerator](systems/ShieldGenerator.md#generator-health-the-fixed-air-bubble-and-life-support-critical-2026-11-15),
    [GeneratorHealthRules](../src/shared/Modules/GeneratorHealthRules.luau)):
    - alien hits remove health (250 / 450 / 700 / 1000 / 1400);
    - a level-up heals fully; level 5 regenerates health;
    - the 50-fuel restart credits only the fuel paid.
  - **One fixed 48-stud air bubble.** `IsActive()` means powered and not destroyed.
  - **Life Support Critical:** at 0 health, air and power go off and a 60 s countdown
    starts. Repairing to 30 % recovers; otherwise the run is lost (`RunEndReason =
    GeneratorDestroyed`, and the results card says so).
  - **Repair** ([GeneratorRepairSystem](../src/server/Systems/GeneratorRepairSystem.luau)):
    a server prompt on the generator, held, validated every tick. Hand repair runs at
    1.5 % of the maximum per second (4.5 % with the hammer: wired, but no recipe sets it
    yet).
  - **No defence dome:** aliens walk in, fight players, and strike the generator
    ([EnemySystem](systems/EnemySystem.md#no-defence-dome-aliens-strike-the-generator-2026-11-15)).
    Built by a subagent; Studio showed melee aliens stopping short of the ring, fixed with
    a reach-based hold.
  - **Raid-paused days** ([DayCycle](systems/DayCycle.md#raids-pause-the-day-2026-11-15)).
    The clock shows `RAID` and the frozen time.
  - **Client** ([HUDController](systems/HUDController.md#generator-health-bar-and-critical-countdown-2026-11-15)):
    - a "Generator Health" world bar while the generator is damaged;
    - a critical countdown notice, plus the alarm;
    - the "Oxygen Low" notice at 35 %;
    - copy now says Generator and air instead of Shield.
  - **Studio debug:** `DrainShield` now destroys the generator; new
    `RepairGenerator:<seconds>`.
- **Checks:**
  - **Offline:** every rules, HUD, onboarding, bug-report and ambience suite passes. New or
    changed: GeneratorHealthRules 32, fuel and generator health 29, repair 16, clock 148,
    ambience 83, the debug hook 148 + 573, enemy generator focus 48.
  - **luau-lsp:** no new errors.
  - **Review:** a fresh reviewer found one blocker and two should-fixes, all fixed and
    re-checked in Studio:
    - a level-up during critical left it critical, so the run was lost at full health;
    - aliens in reach but blocked idled;
    - solo recovery was impossible at levels 4–5, so repair is now a share of the
      maximum.

    Plus nits: the countdown now waits out cinematics, and the debug day hooks work while
    the day is paused.
  - **Studio (solo, fast mode, level 1):**
    - aliens walked in, held about 9 studs out and struck: health 250 → 205 in 45 s, fuel
      unchanged;
    - the day froze at 25 s for the whole raid and resumed after;
    - `DrainShield` → critical (no air, "Repair Now!", the client countdown notice and
      bar label);
    - `RepairGenerator` 2 × 10 s → 80 health → recovered;
    - letting a second critical run out → the run was lost, with "GENERATOR DESTROYED" and
      "Generator Destroyed on Day 3" on the results card;
    - no console errors.
  - **Not checked:** the health bar's fill and fade (client tweens don't run in a locked
    Studio), phone sizes, rifle and Brute raids, two players.
- **Status:** done and committed (not pushed). The hammer recipe and phase 2 are not built.
- **Next steps:**
  1. Playtest a real run by hand: the raid feel, the 12-stud player engage radius, the
     health numbers, the bar on a phone.
  2. Hammer: an asset brief plus a fabricator recipe that sets `HasRepairHammer`.
  3. Phase 2 from the spec: astronaut Guard posts, respawns, a quiet window after raids,
     relief after a bad raid, and the solo/duo raid curve.
  4. Remove the retired config keys (`RESTART_FUEL_PERCENT`, `MAX_LEVEL_REGEN_*`, and the
     unused shield slot and acquire keys).
- **Open:** whether 60 s of critical, 30 % to recover and 1.5 % per second hand repair
  feel right. Also whether the shield-hit effect on bolts that burst near 48 studs
  (RangedExplosionController) should become a generator-hit cue.

## 2026-11-15 - Claude - Craftable Repair Hammer

- **Asked:** a side session from the generator-health session. Build TromsDev's craftable
  repair hammer, on the human's earlier approval to go with the recommendations. Branch
  `claude/repair-hammer` (worktree `.claude/worktrees/repair-hammer`, from 799ee2e).
- **Spec:** [repair-hammer](specs/repair-hammer.md). Tier 1, 2 Coal (time, not scarce ore),
  one per crew member; using the output sets `HasRepairHammer`; no hotbar slot; lost on death,
  kept across a level-up.
- **Changed:**
  - **A new `Repair` upgrade family** in UpgradeCatalog, routed by UpgradeSystem to
    GeneratorRepairSystem (`CanReceiveHammer`, `TryGrantHammer`; cleared when `IsAlive` turns
    false and on leaving) ([ShieldGenerator note](systems/ShieldGenerator.md#repair-hammer-2026-11-15),
    [UpgradeSystem](systems/UpgradeSystem.md#repair-family-2026-11-15)).
  - **Recipe and menu data:** `RECIPES.RepairHammer` (index 12) in the `MINING` tab, a new
    `Owned` craft state ahead of stock, "YOU ALREADY HAVE ONE" from the server
    ([FabricatorMenu](systems/FabricatorMenu.md#owned-state-2026-11-15)). The Index gains the entry
    (33 entries; no lobby model yet).
  - **Debug:** `CraftAndUse:<recipe index>` runs the real craft and Use
    ([StudioDebugHook](systems/StudioDebugHook.md#craftanduse-2026-11-15)).
  - **Asset sample:** a one-mesh hard-surface claw hammer, 2,780 tris, family palette atlas
    ([brief](assets/repair-hammer.md), `assets/models/repair-hammer/repair-hammer-sheet.png`),
    built by a subagent with the headless pipeline. The uploader lists it as `RepairHammer`.
- **Checks:**
  - **Offline:** all 71 `tools/*/run-*.mjs` runners pass. New or changed: generator repair 28,
    fabricator menu rules 578, UpgradeCatalog 49 + 8 recipe cases, debug command rules 153,
    uploader unit tests 11. Catalogue counts moved 12 → 13 recipes and 32 → 33 Index entries.
  - **luau-lsp:** no new errors in the changed files.
  - **Review:** a fresh reviewer found no serious bug or spoofing route. Fixed: an owner saw
    "Out of Stock" instead of "Already Owned"; the server refusal text; the debug hook's
    borrowed crafting flag and material top-up; missing tests. Logged, not fixed: "one each"
    checks ownership, not unused hammer outputs (same as the oxygen upgrades; spec decision 9).
  - **Studio: not run.** The game Studio's screen was locked (screen capture timed out), and its
    Rojo is on 34876, the shared checkout, which doesn't have this branch.
- **Status:** code, tests, docs and the asset sample are committed on `claude/repair-hammer`
  (not pushed, not merged). Until the hammer art is installed, the fabricator shows the existing
  placeholder Tool and CraftingSystem warns once.
- **Next steps:**
  1. Human: a verdict on the sample sheet (and sage vs sand cheek panels).
  2. Human, after approval: `python -B tools/model-install/upload_fbx_open_cloud.py --only RepairHammer`
     with their own key. Then an agent inserts the asset, checks whether the texture maps came
     through, and adds `ServerStorage.Assets.ItemModels.Tools.RepairHammer` (and the lobby
     `IndexModels.RepairHammer` via the index dump tools).
  3. Playtest: connect the game Studio's Rojo to this worktree's server
     (`rojo serve default.project.json --port 34880` from the worktree), set `StudioFastMode`,
     then `SkipOpening`, `CraftAndUse:0` (bracelet), `CraftAndUse:12`, `DrainShield`,
     `RepairGenerator:10` (expect 45 % of the maximum, 15 % by hand), a second craft refused, and
     the menu at phone size.
  4. Merge `refs/heads/claude/repair-hammer` into the dev branch (fast-forward from 799ee2e).
- **Open:** `MINING` vs `SUIT` for the menu tab; whether the cyan window needs a Neon part;
  map Coal capacity for a full crew with 2 more Coal each.

### Repair Hammer, continued (2026-11-15, same session)

- **Asset:** the human approved the sample ("Looks right") and uploaded it (asset
  111447222130035; the first try failed with HTTP 401 because my example kept the `< >` round the
  key). Installed as `ServerStorage.Assets.ItemModels.Tools.RepairHammer` in the Team Create game
  place, with a rebuilt SurfaceAppearance (the import's EmissiveMap pointed at a missing asset and
  blocked the textures) ([brief](assets/repair-hammer.md#status-2026-11-15)).
- **Studio** (game place, Rojo on this worktree's 34880, fast mode, solo):
  - `SkipOpening` → `CraftAndUse:0` (bracelet) → `CraftAndUse:12`: `HasRepairHammer` true, stock
    1 → 0, the 2 Coal spent; a second `CraftAndUse:12` was refused (`CannotReceive`) before any
    material changed.
  - `DrainShield` → `RepairGenerator:10` added 112.5 of 250 (4.5 %/s) and ended critical; the same
    10 s by hand added 37.5. Three times faster.
  - The real menu: after `DeliverCoal:2`, the Repair Hammer row read Ready to Craft (Coal 3/2,
    1 left); E crafted it (Coal 3 → 1, stock 1 → 0, the hammer on the plate). An owned hammer
    reads "Already Owned" with an "Owned" button.
  - Phone metrics (`FabricatorUI.Main` at 844×390): the hammer's title, type, description,
    stock, unlock and Coal rows fit.
  - Death: `HasRepairHammer` true → false the moment `IsAlive` dropped.
  - Console: no errors or warnings from the hammer code after the SurfaceAppearance fix.
  - **Not checked:** pressing Use by hand on the plate (the scripted first-person camera couldn't
    aim at it; the server path is the one `CraftAndUse` ran), real touch, two players, the cyan
    window in game lighting.
  - A fast-mode raid destroyed the generator during one menu check and lost the run, as designed.
- **Also seen, not mine:** `SkipOpening` times out in Blackout when `StudioPlayRunIntro` is on (the
  intro runs about 60 s); wait for `RunIntroState=Finished` first. The fabricator row icon falls back
  to the bracelet icon: `HUDConfig` `itemIcons` has no hammer icon (UI artist).
- **Status:** done, committed on `claude/repair-hammer`, not pushed or merged. The Tool template is
  in the Team Create place; it reaches the live game when the place is published.
- **Next steps:**
  1. Human: switch the game Studio's Rojo back to 34876 (or merge the branch into the dev branch,
     a fast-forward, and keep using the shared checkout's server). The 34880 server stops when this
     session ends.
  2. UI artist: a white hammer icon for `HUDConfig` `itemIcons.RepairHammer`.
  3. Lobby Index model for the hammer via the index dump tools (the lobby shows an empty viewport).

## 2026-11-15 - Claude - Fabricator menu v3 Figma draft, colour icons, white Rescue prompt

- **Asked:** a side session from the Repair Hammer session, to work on "the new fabricator UI".
  It is [fabricator-menu-v3](specs/fabricator-menu-v3.md), approved 2026-11-08 but waiting on
  the UI artist's Studio tree. Neither Studio place has that tree. The human: "just make it in
  figma? Ensure it matches our white hud style UI", then, mid-task, "can you make better icons
  while you are at it? the current ones are boring and don't have color".
- **Changed:**
  - **Figma:** section `Fabricator menu v3 · HUD style (draft)` on page
    `02 / Components and exports`
    (<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=213-4758>):
    - desktop Ready, Short on materials, Locked level, Owned and First bracelet; tablet Ready;
      phone First bracelet, Ready and Short;
    - `FabV3/*` components at three sizes, bound to `HUD / Artist` variables, plus two new
      tokens (`color/fab/exit-fill`, `color/fab/dim`);
    - the white-style `Rescue/Prompt` (the scope added on 2026-11-14) and a notes panel.
  - **Colour icons:** [color_icons.mjs](../tools/ui/color_icons.mjs) (Node, no dependencies)
    writes 17 SVGs to `assets/ui/icons/color/`:
    - 3 bracelets, 3 pickaxes, 3 oxygen tanks, knife, rifle, battery, Repair Hammer;
    - Coal, Iron, Lunacite and Crimsonite.

    They use the camp-machine palette, the `MiningConfig` ore colours, and a tier accent
    (T1 cyan, T2 green, T3 violet, T4 red). They are in Figma as the `FabV3/Item/*` and
    `FabV3/Ore/*` components, which every card, chip and cost row uses.
  - **Docs:** the v3 spec's new [Figma draft section](specs/fabricator-menu-v3.md#figma-draft-2026-11-15),
    [figma-workflow](ui/figma-workflow.md) and [hud-design-system](ui/hud-design-system.md).
- **Checks:**
  - Figma screenshots of every frame. No overlaps after two fixes: the desktop Craft button
    covered the last cost row, so the preview box shrank; icon glyphs didn't scale in smaller
    instances, so their constraints are now Scale.
  - Phone text is at least 11 px, and touch targets are 44 px (tabs, Craft, Exit).
  - No game code changed, so no Luau tests or Studio run. The icons are not uploaded to Roblox.
- **Status:** the draft is done and waiting for the human's review. Nothing is built in
  Studio or code.
- **Next steps:**
  1. Human: review the Figma section and answer the five questions in the spec (red Exit,
     colour icons, icons or 3D viewports, grid order, Rescue prompt).
  2. After approval, build it in code as v2 was (`FabricatorMenuLayout`, `View`, `Reveal` to
     the `FabV3` tree). Rasterise and upload the chosen icons with Studio `upload_image`, and
     put their IDs in config. Retarget TutorialGuidance and the oxygen spotlight. Update the
     offline suites and check phone, tablet and desktop in Studio.
  3. Rescue prompt: restyle `RescueUIController` to the `Rescue/Prompt` frames.
- **Open:** whether the colour icons should replace the flat white HUD hotbar icons too; the
  `Shield` wording still in `CRAFTING.MENU.TEXT`.

### Fabricator v3 built (2026-11-15, same session)

- **Asked:** "Approve, build it", answering the draft's approval question. The five open
  questions took what the draft drew: a red Exit, colour icons as images (no 3D viewports),
  catalog order, and the white Rescue prompt.
- **Changed:**
  - **Menu**
    ([FabricatorMenu v3](systems/FabricatorMenu.md#v3-level-tabs-card-grid-details-card-2026-11-15)):
    `FabricatorMenuLayout` and `FabricatorMenuView` were rewritten to the FabV3 tree (resource
    bar, level tabs, card grid, dark details card, red Exit, dim).
    - `FabricatorMenuRules` gains `BuildLevels`, `ResolveLevel`, `ResolveLevelSelection` and
      `BuildResourceRows`, plus `Owned` and `Tier` marks.
    - `CraftingUIController` uses level tabs; each open starts on the selected recipe's level.
    - The plate's 3D preview is gone; the camera still frames the fabricator.
    - The oxygen spotlight now points at the first short cost row.
    - `TutorialGuidance` targets the card, Craft, or the recipe's level tab.
    - Text no longer measures fonts (scaled labels), so a slow font can't stall the build.
  - **Config:** `CRAFTING.MENU.UI` holds the v3 metrics from the Figma frames, the icon IDs and
    the compact, narrow-phone and level keys. `MENU.TEXT` copy says Generator. `MENU.MOTION`
    panel names are retargeted. Phone and tablet toasts are narrower, so they stay inside the
    grid.
  - **Icons:** the 17 colour PNGs (`assets/ui/icons/color/png/`) and a lock glyph were uploaded
    through Studio (a temporary `http.server` on 127.0.0.1:8765, since stopped; Studio refuses
    Figma asset URLs as "not trusted"). The IDs are in `MENU.UI.ICONS`.
  - **Rescue prompt**
    ([RescueSystem](systems/RescueSystem.md#white-hud-prompt-2026-11-15)): restyled to the white
    HUD card by a Claude subagent. It uses `HUDConfig.RESCUE_PROMPT`, and the new offline test
    `tools/hud/run-rescue-prompt-tests.mjs` passes.
  - **Debug:** `OpenFabricator` opens a real session in Studio, through
    `CraftingFlowSystem.StudioBeginSession`, which works in Studio only
    ([StudioDebugHook](systems/StudioDebugHook.md#openfabricator-2026-11-15)). Prompts never
    show on a locked screen. AGENTS.md lists the new command.
- **Checks:**
  - **Offline:**
    - fabricator view 585, controller 334, init 47, flow HUD 44, layout and motion 1,234 (the
      view, controller and layout suites were rewritten for v3);
    - rules 635; debug rules 157 and hook runtime 573; rescue prompt 85;
    - all 72 `tools/*/run-*.mjs` runners pass.
  - **Strict luau-lsp:** clean in every changed module.
  - **Review:** a fresh Claude subagent found no blockers. Fixed:
    - the resource chips' outline was being laid out as a list item;
    - the spotlight was placed while the details card was still sliding in;
    - passed upgrade tiers now read Owned instead of "Needs T0";
    - five tabs now fit on 360 px phones;
    - the tutorial hint matches a level-tab target;
    - `StudioBeginSession` puts the player back when a session is refused.

    Left as known: the refusal toast sits over the lower grid on touch phones for about 3 s.
  - **Studio** (game place, fast mode, solo; the screen was locked):
    - `OpenFabricator` opened a real session, and the client menu read the First-bracelet state;
    - after `CraftAndUse:0`, it read the full Level 1 with correct tags and labels;
    - in-engine geometry at phone, tablet, 4:3 tablet and native sizes: no overlaps, every label
      fits, columns as drafted;
    - no errors from the changed code.
- **Not checked (verify):**
  - the menu and the Rescue card on screen: the locked screen stalls the client presentation and
    prompts, so there are no screenshots;
  - the icons rendering: Studio's HTTP queue stalled, though the IDs are real Image assets;
  - real touch and gamepad;
  - the craft → output → auto-exit loop through the new Craft button.

### Category data removed, colour hotbar icons, on-screen check (2026-11-15, same session)

- **Asked:** "Delete the unused old category data and yes I want the icons on the hotbar too. I
  restarted studio also".
- **Changed:**
  - **Removed** `MENU.CATEGORIES`, `FabricatorMenuRules.BuildList`, `ResolveSelection` and the
    `Category`/`Group` types. The rules tests now cover the same marks and catalog order
    through `BuildLevels`: 616 checks, down from 635, since the category-validation cases went
    with the API.
  - **Hotbar:** `HUDConfig.HOTBAR.ITEM_ICONS` is the colour set, plus a new plain starter pickaxe
    (asset 133150333064620, from `color_icons.mjs`).
    - The fabricator view reads item icons from it, and `MENU.UI.ICONS` keeps only the ores.
    - The touch buttons keep the flat set (`FLAT_ITEM_ICONS`), because they tint them.
    - See [HUDController](systems/HUDController.md#colour-item-icons-2026-11-15).
  - **Grid fit:** the grid adds a column while the largest level's cards would overflow
    (`layout.cardCount`), so cards keep one size across tabs.
  - **Review:** a fresh Claude subagent found no blockers. Fixed:
    - steady card size across tabs;
    - a view test that the column count is set;
    - stale "flat icon" wording;
    - the fallback icon now comes from config (`FALLBACK_ICON_ITEM_TYPE`).

    Pinning `ItemIcon` white in code was dropped, because the HUD harness has no `Color3`; the
    authored icon is white, checked in Studio.
- **Checks:**
  - **Offline:** all 72 runners pass; strict luau-lsp is clean in the changed files.
  - **Studio** (restarted, screen unlocked):
    - the real menu on screen at the native window, phone (844 × 390) and tablet (1024 × 768);
    - E → craft → output stage → automatic exit;
    - the colour icons load, and hotbar slot 1 shows the colour pickaxe;
    - no console errors.
  - Rojo stopped syncing after a Play restart, so the grid-fit tweak was checked offline only.
- **Status:** done and committed (see below). Not pushed.
- **Next steps:**
  1. Reconnect Rojo in the game Studio (it's serving on 34876) and glance at the 1365 × 768 grid.
  2. Real touch and gamepad on a device.
- **Open:** the camera still flies to the fabricator (decision 4 remainder).

## 2026-11-17 - Claude - Pre-launch game direction report

- **Asked:** a full pre-launch evaluation: current game, the QA record, 99 Nights in the Forest,
  the first five minutes, retention, a proposal, a roadmap and launch criteria, as a report in
  the docs vault.
- **Changed (docs only, no game code):**
  - [direction/2026-11-17-game-direction-report.md](direction/2026-11-17-game-direction-report.md),
    the report. It is a proposal; every change in it needs its own spec and approval.
  - [direction/research-notes/](direction/research-notes/): six read-only audits (first session,
    core loop, threat/death/co-op, meta and lobby, QA and feedback, this log) and four research
    notes (99 Nights design, audience, history; the lane and benchmarks), written by Claude
    subagents, each with its own `path:line` or URL citations.
  - [00-index.md](00-index.md): a Direction section.
- **Main findings:** the run's content (generator levels, recipes, regions) ends in roughly the
  first 10–25 minutes; level 5 switches the fuel loop off; death is final; day 100 has no fight;
  coins ignore days and wins; no human play past day 10 or on a real phone is on record.
- **Checks:** none in Studio (no Studio was connected). Every timing in the report is arithmetic
  from config and marked (verify). No QA report was attached, so the October review and backlog
  were used.
- **Status:** done and committed (not pushed).
- **Next steps:** the human reads the report and decides which proposals go to spec. The report's
  Milestone 0 (analytics funnel, device sheet, one timed human run to day 100, check what build
  is live) needs no design decision and can start first.
- **Open:** whether a newer QA report exists; the live build's state and audience settings;
  whether default health regeneration is active; the Repair-hold case against raids.

### Analytics funnel spec (2026-11-17, same session)

- **Asked:** "Yes, spec it", answering whether to start the report's Milestone 0 with the
  analytics funnel.
- **Changed:** [specs/analytics-funnel.md](specs/analytics-funnel.md) (proposed): one shared
  server module, a 14-step onboarding funnel across both places, `Run`, `Queue`, `Shop` and
  `ClassShop` funnels, ten custom events, coin sources and sinks. No remotes, no saved data.
- **Status:** spec written and committed; waiting for approval. Nothing is built.
- **Open:** the three questions at the end of the spec (replace the old five steps; test
  universe; retire `MoonOpening*`).

### Analytics funnel, increment 1 built (2026-11-17, same session)

- **Asked:** "Approve, build it", answering the spec's approval question with the recommended
  14-step funnel.
- **Changed:**
  - **New:** `AnalyticsConfig`, `AnalyticsBuckets`, `GameAnalytics` (the shared sender:
    wrapped, Studio-skipped, rate-limited) and `RunAnalyticsSystem`
    ([note](systems/RunAnalyticsSystem.md)). The game place now sends the `Run` funnel by
    day, `RunEnded` with day and cause, `RunMinutes`, `RaidResult`, `RaidGeneratorLost`,
    `PlayerDeath` with cause, `GeneratorLevel` with minutes, `AstronautRescued`,
    `PartyAtStart`, `RunLeftEarly`, and onboarding steps 5 and 10–14.
  - **Onboarding steps renumbered:** the five existing steps are now 4, 6, 7, 8, 9 of the
    shared funnel (`GameConfig.ONBOARDING_ANALYTICS.ONBOARDING_STEPS`), and
    OnboardingAnalyticsSystem's step walker handles the gaps.
  - **Hooks:** `RaidDirector.OnRaidStarted`, `PlayerLifeSystem.OnDied` (fired before
    `RunState.ReportDeath`), `Oxygen.OnCapacityUpgraded`, `RunIntroSystem.OnFinished`, and a
    `LastDamageCause` player attribute set by alien, oxygen and hunger damage.
  - **Test harnesses:** `crew-health-tests.luau` and `survival-runtime-fixture.luau` got
    stubs for the new config and event.
- **Checks:**
  - **Offline:** new `AnalyticsFunnelTests`, 146 checks; all 72 `tools/*/run-*.mjs` runners
    pass; `stylua --check src` clean; strict luau-lsp clean in the changed files.
  - **Review:** a fresh Claude subagent found no blockers and no gameplay change. Fixed four
    should-fixes (the run-ending death was dropped; `GeneratorDestroyed` unreachable; the last
    player leaving read as a wipe; tests passing for the wrong reason) and two minors (burst
    over the rate limit; stale death cause).
  - **Studio: not run.** No Studio was connected. Nothing has been seen in Creator Hub.
- **Status:** increment 1 done and committed (not pushed). The spec's acceptance checks are
  all unverified: they need a published test universe and "View Events".
- **Next steps:**
  1. Increment 2: lobby onboarding steps 1–3, the `Queue`, `Shop` and `ClassShop` funnels,
     economy sources and sinks through `GameAnalytics`, `TeleportFailed`.
  2. Human: a published test universe, then acceptance checks 1–4, 7 and 8 from the spec.
  3. Check the `AnalyticsService` signatures against the API reference (they follow the
     existing calls).
- **Open:** a solo quit may log no `RunEnded` (the leaver is gone); whether to retire the
  older `MoonRun` and `MoonOpening*` events.

### Analytics funnel, increment 2 built (2026-11-17, same session)

- **Asked:** "Yes, build them": the lobby, shop and economy events.
- **Changed** ([note](systems/RunAnalyticsSystem.md#lobby-and-economy-increment-2-built-2026-11-17)):
  - **New:** `LobbyAnalyticsSystem` (onboarding steps 1-3, the `Queue` funnel,
    `TeleportFailed`, `Shop` steps 3-4, `ClassShop` Bought) and `CoinFlowAnalytics`, which
    logs every change in Coins once in both places from the profile snapshot, with a
    reason given by `Tag`, `Explain` or `Baseline`.
  - **Reasons added** in DailyRewardSystem, QuestSystem, QuestProgress, ClassShopSystem,
    ShopSystem (codes), ShopReceipts, ShopGifts and PlayerDataService (settlement and
    the opening reward, direct and by profile message).
  - **Removed:** the three direct `StarDust` economy calls (RunSettlementSystem,
    PlayerDataService, TutorialProgressSystem).
  - **Hooks:** `PartyQueueSystem.OnQueueEvent`, `ShopSystem.OnPurchaseGranted`,
    `ClassShopSystem.OnClassBought`.
  - `ShopSystem.luau` carried a formatting-only change from before this session; it is in
    this commit.
- **Checks:**
  - **Offline:** new `AnalyticsLobbyTests`, 45 checks; `AnalyticsFunnelTests` 146;
    `ShopReceiptsTests` 93; all 72 runners pass; `stylua --check src` clean; strict
    luau-lsp clean in the changed files (TutorialProgressSystem's three older errors
    remain).
  - **Review:** a fresh Claude subagent found no blockers. Fixed four should-fixes and
    the quest-rollover minor (listed in the note).
  - **Studio: not run.** No Studio was connected; no purchase was made.
- **Status:** done and committed (not pushed). Every acceptance check in the spec is
  unverified.
- **Next steps:**
  1. Human: a published test universe, then the spec's acceptance checks, including one
     real coin-pack purchase (check 6).
  2. Check the `AnalyticsService` signatures against the API reference.
  3. Remove the dead `pendingRewardEconomyEvent` flag in TutorialProgressSystem.
- **Open:** whether to add a client signal for shop "Opened" and "Viewed"; whether to
  carry a queue session id in the run route for step 5.

### Exploration content spec (2026-11-17, same session)

- **Asked:** "can you work on more content (new aliens, pois, more explorational stuff in
  general?"
- **Changed:** [specs/exploration-content.md](specs/exploration-content.md) (proposed), in
  three phases. Phase 1 needs no new models: a Sapper alien that drains fuel, a Crashed
  Probe site in the first region, a Signal Beacon hold-out at the lander sites, meteor
  showers, Data Tapes, and Flare, Med Gel and Scanner recipes that use Rosalite, Veridite
  and Silver. Phase 2: a Burrower alien, an Alien Nest and a Lava Tube. Phase 3: a stalker.
- **Status:** spec written and committed; waiting for approval. Nothing is built.
- **Open:** the five questions at the end of the spec (which phases; Sapper's first day;
  blueprints per run or per account; who writes the tape text; UI artist time).

### Exploration content, phase 1: Sapper built (2026-11-17, same session)

- **Asked:** "Approve phase 1" of [exploration-content](specs/exploration-content.md). The
  open questions got no answer, so the spec's defaults apply.
- **Changed:** the Sapper alien, built by a Claude subagent and reviewed by a second one
  ([EnemySystem](systems/EnemySystem.md), [RaidDirector](systems/RaidDirector.md),
  [ShieldGenerator](systems/ShieldGenerator.md)).
  - `ENEMIES.SapperAlien` (40 health, speed 16, the Scythe rig at 0.7 scale with a green
    core through new `modelScale` and `coreTintColor` options in EnemyFactory).
  - `EnemyLatchRules`: it never targets players and latches on the generator.
    `ShieldGenerator.SetEnemyFuelDrain` applies 3 raw fuel a second per latched Sapper in
    the passive drain step.
  - A new day-25 raid tier (`SappersArrive`) and Sapper swaps in later tiers; Sappers are
    not scaled by party size (`RAIDS.UNSCALED_ENEMY_TYPES`). Raid totals are unchanged.
  - Index entry (34 entries, 4 aliens), no lobby model.
- **Checks:**
  - **Offline:** `SapperRulesTests` 1,283 checks; Index tests updated; all 72 runners pass;
    `stylua --check src` clean; strict luau-lsp shows no errors from the change.
    `EnemyCombatTests` is Studio-only and was not run there.
  - **Review:** no blockers. Fixed: the walk-speed compare re-applied every tick; a stale
    comment; the `StartRaid` index in the alien-rigs spec. Left and recorded in the spec:
    the client tell, the lobby Index model, and that a Sapper is harmless at generator
    level 5.
  - **Studio: not run.** No Studio was connected.
- **Status:** done and committed (not pushed). Acceptance check 3 is unverified.
- **Next steps:** hand playtest (`StudioFastMode`, `SkipOpening`, `StartRaid:6`): the rig's
  grounding and clips at 0.7 scale, the tint, latch, drain, knock-off, two knife hits,
  letting go in Critical. Then the rest of phase 1: recipes and blueprints, Data Tapes,
  meteor showers, the Crashed Probe, the Signal Beacon.
- **Open:** what a Sapper should do at generator level 5; whether 3 fuel a second is
  noticeable at level 4 (about 0.2% of the bar a second).

## 2026-11-18 - Claude - Exploration content, phase 1: recipes and blueprints

- **Asked:** continue phase 1 of [exploration-content](specs/exploration-content.md).
- **Changed:** Flare, Med Gel and Scanner, built by a Claude subagent and reviewed by a
  second one ([BlueprintSystem](systems/BlueprintSystem.md),
  [FieldItemSystem](systems/FieldItemSystem.md)).
  - **Blueprints:** opening a cache at a lander, drill site or rover wreck unlocks the
    Flare, Med Gel or Scanner recipe for the whole crew for the run (`CacheCatalog.BLUEPRINTS`,
    `BlueprintRules`, `BlueprintSystem`). The craft gate is in `CraftingSystem.TryCraft`;
    the menu shows a "needs blueprint" lock.
  - **Items:** `FIELD_ITEMS` in GameConfig, `FieldItemRules`, `FieldItemSystem`. Used through
    the existing world-item Use action; the Flare's aim point rides in that request and
    is validated on the server. `EnemySystem.StunInRadius` freezes aliens near a landing.
  - **Materials:** Silver, Rosalite and Veridite now show in the fabricator when relevant.
  - Index entries for the three items (37 entries); `BlueprintFound` analytics event.
- **Checks:**
  - **Offline:** `BlueprintRulesTests` 153, `FieldItemRulesTests` 154, updated menu, stock
    and Index suites; all 72 runners pass; `stylua --check src` clean; strict luau-lsp
    shows no errors from the change.
  - `ResourceAllocationTests` (not in the default list) was already failing since the
    Repair Hammer added 2 Coal; its expected recipe demand is updated (Coal 18, plus
    Silver 2, Rosalite 1, Veridite 1) and it passes: 100 seed pairs.
  - **Review:** no blockers; server authority on the Use request verified. Fixed: flares
    could be chained into a near-continuous freeze (now a 3 s immunity, and anchored
    aliens are skipped). Recorded in the spec: the phone card grid, the debug command,
    the lingering Scanner ping.
- **Status:** done and committed (not pushed). Acceptance checks 2 and 7 are unverified.
- **Next steps:** hand playtest with two clients and on a phone; UI artist review of the
  level-2 grid; the art list in the spec. Then Data Tapes, meteor showers, the Crashed
  Probe, the Signal Beacon.

### Sapper Studio check (2026-11-18, same session)

- **Studio** (game place, Rojo on this checkout, fast mode, solo; server-driven, not
  watched on screen): `SkipIntro`, `SkipOpening`, `StartRaid:6`. Results are in the
  [spec](specs/exploration-content.md): the Sapper spawns at 0.70 scale with a green core,
  latches about 4 s after landing, drains 3 fuel a second with no generator health loss,
  dies to 50 damage, and the drain stops. `BlueprintSystem`, `FieldItemSystem` and
  `RunAnalyticsSystem` initialise; the only new console lines are the three expected
  placeholder-model warnings.
- **Seen:** a Sapper killed at the generator has its body burned at once for 30 fuel. An
  idle solo player dies in this raid and loses the run, as designed. `StartRaid` is
  refused while a day banner shows (`BannerShowing`); retry after a few seconds.
- **Not checked:** anything on screen, melee knock-off, Critical, the three new items,
  two clients, a phone.

### Exploration content, phase 1: Data Tapes (2026-11-18, same session)

- **Changed:** Data Tapes, built by a Claude subagent and reviewed by a second one
  ([TapeSystem](systems/TapeSystem.md)). `TapeCatalog` (eight tapes and all story text),
  `TapeRules`, `TapeSystem` (grants on `LootCacheSystem.OnOpened`), a `Tape` kind and a
  fourth "Tapes" tab in the Index (45 entries), `PlayerDataService.HasStarDustGrant`, a
  "Data Tape Found" notice, `TapeFound` analytics and a `Tape` coin reason.
- **Checks:**
  - **Offline:** `TapeRulesTests` 363; Index suites updated; all 72 runners pass;
    `ResourceAllocationTests` passes; `stylua --check src` clean; strict luau-lsp shows no
    errors from the change in either place.
  - **Review:** no blockers. Verified: the Coins cannot be paid twice by any route; saved
    Index format unchanged; packets fit 45 entries. Left and recorded in the spec: config
    validation fails hard at load; the test for the coin closure uses a fake of it.
  - **Studio: not run.**
- **Status:** done and committed (not pushed). Acceptance check 6 is unverified. The tape
  text waits for the human's edit.
- **Next steps:** hand playtest (`OpenCache` at a lander): the notice beside a blueprint
  notice, 10 Coins once, the lobby Tapes tab on a phone. Then meteor showers, the Crashed
  Probe, the Signal Beacon.

### Exploration content, phase 1: meteor showers (2026-11-18, same session)

- **Asked:** "Yes, keep building" (the rest of phase 1).
- **Changed:** meteor showers, built by a Claude subagent and reviewed by a second one
  ([MeteorShowerSystem](systems/MeteorShowerSystem.md)). `MeteorConfig`,
  `MeteorShowerRules`, `MeteorShowerSystem`, `MeteorShowerController`; a transient-node mode
  in OreSpawner (`SpawnTransientNode`, `RemoveTransientNode`, `GetDepositKeepouts`);
  `MiningSystem.OnNodeDepleted`, `EnemySystem.GetLivingNear`,
  `RaidDirector.OnDayChangeRecorded`; a `MeteorShower` debug command; a `Meteor` death
  cause and two analytics events; its own notice key.
- **Checks:**
  - **Offline:** `MeteorShowerRulesTests` 11,266 checks; debug-command and notification
    suites updated; all 72 runners pass; `ResourceAllocationTests` passes; `stylua --check
    src` clean; strict luau-lsp shows no errors from the change.
  - **Review:** no blockers; manifest nodes and raids verified unaffected. Fixed: a late
    shower could run into the next raid's callout; a node could spawn on a player; one
    error stopped showers for the run; notices shared the field-item slot; meteor nodes
    could block infinite-mode resupply.
  - **Studio** (game place, fast mode, solo): see the spec. Five meteors, five Iron nodes
    outside the air, despawned at 150 s, no errors, before and after the fixes.
- **Status:** done and committed (not pushed). Acceptance checks 5 and 8 are partly
  verified (no phone, no damage check).
- **Next steps:** the Crashed Probe, then the Signal Beacon.

### Exploration content, phase 1: Crashed Probe, switched off (2026-11-18, same session)

- **Changed:** the Crashed Probe, built by a Claude subagent and reviewed by a second one
  ([art brief](assets/crashed-probe.md), [MapGenerationSystem](systems/MapGenerationSystem.md)).
  `CrashedProbeConfig`, `CrashedProbePlacement` (the "CampRing" rule),
  `CrashedProbeModelFactory` (code-built placeholder), `CrashedProbeLayout`,
  `SiteVisitRules` and `POIEncounterSystem.logSiteVisits` (`SiteVisited` analytics), world
  builder and validator support, a `ProbeCache`, the ninth tape, and an offline manifest
  sweep tool (`tools/world-generation/manifest-sweep.mjs`, `--probe on|off`).
- **Ships switched off** (`CrashedProbeConfig.ENABLED = false`): 8 of 100 seeds that build
  today fail with it on (it takes the level-1 starter rock core). The spec records what
  switching it on needs.
- **Checks:**
  - **Offline:** all 72 runners pass; the rules suite passes with `--probe off` and
    `--probe on` (54 of 54 each); `ResourceAllocationTests` passes; `stylua --check src`
    clean; no luau-lsp diagnostics on changed lines.
  - **Review:** no blockers; world generation with the flag off verified unchanged by
    reading and by an offline digest comparison. Fixed: the crafting harness tested the
    switched-on Flare; nothing ran the switched-on config offline; two loosened tests.
  - **Studio** (game place, flag off): seed 104729 party 1 gave digest `6deb699c`,
    generation 15/8, 16 sites, as before. No new errors.
- **Status:** committed (not pushed), switched off.
- **Next steps:** the placement fix (reserve the starter rock core, then sweep with the
  Probe on until zero new failures), then the Signal Beacon. The asset session can merge
  its branch now and start the Probe model from the brief.

## 2026-11-18 - Claude (side session) - Phase 1 exploration art, effects and sounds

- **Asked:** by the main session (task from the human: "keep in mind you have the sound effect and
  vfx creation skills. Also, I've connected MCP server for blender 5.3 so use that for asset
  creation from now on"): make, install and wire the missing art, icons, sounds and effects for
  phase 1 of [exploration-content](specs/exploration-content.md). Branch
  `claude/phase1-assets-34ae1f`, from the dev branch tip `442e7d3`.
- **Changed:**
  - **Sounds:** six manifest entries and 3 takes each (18 ElevenLabs requests): `meteor_whistle`,
    `flare_throw`, `flare_burn` (loop), `medgel_heal`, `scanner_ping`, `sapper_drain` (loop). Blank
    cue and loop slots in `SoundCueConfig` ([sound-effects](assets/sound-effects.md)).
  - **Presentation code** (client only, replicated state only, no new remote):
    `FieldItemPresentationController` (flare trail, burn and loop; Med Gel heal; Scanner ping),
    `SapperTellController` (Highlight pulse, `SapperLatchFX`, rising whine), and the meteor whistle
    and textured ring in `MeteorShowerController`. Config: `FIELD_ITEMS.PRESENTATION`,
    `ENEMIES.LATCH.PRESENTATION`, `METEOR.PRESENTATION` (`WARNING_SOUND_CUE`, ring textures).
  - **Effects in the game dev place** (`ReplicatedStorage.Shared.Assets.VFX`): `MeteorImpact` (the
    raid landing at 0.42 scale, no sky gather, baked red-leaning tint; `TEMPLATE_NAME` now points at
    it, `TINT_BLEND` 0), `FlareFX`, `MedGelHealFX`, `SapperLatchFX`, from the already-uploaded
    raid-landing textures. Build scripts in `assets/vfx/`. Briefs:
    [meteor-shower-vfx](assets/meteor-shower-vfx.md), [field-items](assets/field-items.md).
  - **Ring textures** drawn (`assets/vfx/MeteorRing/`), not uploaded.
  - **Models** sampled in the live Blender 5.3 MCP (Flare, Med Gel, Scanner, Data Tape;
    `assets/models/field-items/build_field_items.py`), with an FBX export, an install spec and
    `tools/model-install/install_field_items.luau` ready. Not exported or uploaded.
  - **Icons:** seven colour icons in `tools/ui/color_icons.mjs` (3 items, Data Tape, Silver,
    Rosalite, Veridite), rasterised with headless Chrome. Not uploaded.
  - **Lobby Index:** the Sapper's model (`derive_index_model.py`: SwordAlien at 0.7, green Neon),
    mapped in `lobby.project.json`; every tape entry shows one `DataTape` model
    (`IndexConfig.MODELS.MODEL_NAMES`).
- **Checks:** all default rules runners pass (53 suites, incl. Index and Tape); `stylua --check src`
  shows no diff in a changed file (it fails only on `WorldItemReleaseRulesTests.luau`, untouched
  here, from `65d7e91`); strict luau-lsp shows no errors from the change.
  - **Review** (fresh Claude subagent): no blockers. Fixed: the Sapper tell gave up if the root
    part hadn't streamed in (now the Highlight goes on the model and the effects follow the root
    part in and out, keeping the pitch ramp's place); retiring a phase cleared trails and particles
    at once (now it disables them directly and lets them fade); a heal that began before the
    character streamed in never showed (now it retries on the character and root part, cue once);
    the Sapper template mount ignored `PerformanceOptional`; the installer could stop half way
    (now it checks every entry first and sets an undo point); a docstring. Studio, edit mode only: `MeteorImpact`
  captured at 0.38, 0.62 and 1.3 s from a player's view. The flare, heal and Sapper effects could
  not be framed in edit-mode captures; not seen in a playtest. No Play was started (Studio is
  shared with the main session).
- **Status:** waiting on the human for: the model verdict, the icon and ring-texture upload OK, and a
  take for each of the six sounds. Then: export and upload (human runs
  `upload_fbx_open_cloud.py --only FieldItem_...` and `--audio`), install, wire IDs, dump the Index
  models, and a playtest.
- **Learned:** the Blender 5.3 MCP (add-on 2.0, protocol 16) builds and renders fine; `look` angles
  and EEVEE renders work, there was no driver crash. Edit-mode `screen_capture` ignored scripted
  camera moves for close-ups after the first few frames (verify why).

### Phase 1 assets: approved, uploaded, installed (2026-11-18, same side session)

- **Asked:** the human approved the models ("yes they look good"), the icon and ring uploads
  ("yes"), dropped the whistle ("I don't like the whistle it's so loud and long, I don't think
  it's necessary to include") and picked flare_throw 1, flare_burn 2, medgel_heal 1, scanner_ping
  1, sapper_drain 3. Then "Upload done" after running the uploader.
- **Changed:**
  - Whistle removed everywhere (takes, manifest, cue, config key, controller call).
  - 7 icons and 2 ring textures uploaded through Studio's `upload_image` (all Image assets) and
    wired: `HUDConfig` item icons, the fabricator's material icons, `MeteorConfig` ring textures.
  - The four models exported, uploaded by the human (Open Cloud Models 95238285664736,
    92687599498617, 92291357143896, 84504348731695) and installed in the game dev place
    ([brief](assets/field-items.md#installed-2026-11-18)). The five sounds' IDs are in
    `SoundCueConfig`.
  - Lobby Index models for Flare, MedGel, Scanner and DataTape, mapped in `lobby.project.json`;
    a per-entry tilt (`IndexConfig.MODELS.PITCH_DEGREES`) so the Scanner and tape face the camera.
- **Checks:** rules runners (53 suites) and the fabricator menu runners pass; both places build
  with Rojo; strict luau-lsp clean on the changed files; uploader tests pass (fixture gained the
  field-item FBXs). Studio Edit mode: all five sounds preload (`Success`); `ItemModelFactory`
  builds the three world items from the templates with no warning. **No Play run** (shared Studio).
- **Status:** done apart from the playtest. **Next steps** (human or main session): merge this
  branch, then a Play in the game place to see the effects, hear the loops and confirm no
  placeholder warning; open the lobby Index (Sapper, items, tapes). The Crashed Probe and Signal
  Beacon models come when the main session sends the probe brief.

### Crashed Probe model (2026-11-18, asset side session)

- **Asked:** the main session's brief `docs/assets/crashed-probe.md`; the human approved the
  sample ("Probe looks right") and ran the upload ("Upload done").
- **Changed:** `assets/models/poi-v4/crashed-probe/` (build on the POI kit, sampled in the live
  Blender 5.3 MCP, built headless in 5.3), the POI install tools list it as a ninth site
  (`CrashedProbe_V3`; its spec entry added without regenerating the other eight, whose hashes
  read differently from a worktree with LFS pointers), `run_build.py` finds Blender 5.3 (4.4's
  executable is gone). Uploaded as Open Cloud Model 73101057109547 and installed with
  `install_pois` (import mode, Probe-only spec) in the game dev place
  ([brief](assets/crashed-probe.md#installed-model-2026-11-18)).
- **Checks:** the build's socket, budget, keep-out and FBX round-trip checks; POI spec and
  uploader tests pass; in Studio Edit mode the installed model has 34 parts, Box collision on all
  28 MeshParts, sockets as the brief places them, and `POIAssetRegistry.Build()` succeeds with
  `CrashedProbe_V3` as the installed template (so an unclaimed template can't break generation).
  No Play: the site ships switched off and Studio is shared.
- **Next steps:** see it in a run once the main session's placement fix turns the site on; then
  the Signal Beacon mast when its brief arrives.

### Signal Beacon art, sounds and effects (2026-11-18, asset side session)

- **Asked:** the main session's brief [signal-beacon](assets/signal-beacon.md) (commit `791a822`),
  merged into this branch first.
- **Changed:** six sound entries with 3 takes each (`beacon_activate`, `beacon_charge` loop,
  `beacon_hit`, `beacon_fail`, `beacon_complete`, `supply_pod_land`; 18 requests); the mast build
  (`assets/models/poi-v4/signal-beacon/`, POI kit, sampled in the live Blender 5.3 MCP, full build
  headless: 16 objects, 2,832 triangles, FBX round trip OK); `build_beacon_install_spec.py`,
  `install_signal_beacon.luau`, the uploader entry `SignalBeacon`; five effect templates built in
  the game dev place by `assets/vfx/SignalBeacon/build_beacon_fx.luau`.
- **Checks:** uploader tests pass; strict luau-lsp clean on the generated installer. Studio
  captures of `BeaconComplete`, `SupplyPodLanding`, `BeaconFail`, and `SiteBeam` at 400 studs
  under the runtime lighting profile (applied for the capture and restored). Beams alone vanished
  in the haze at that range, so `SiteBeam` gained a BillboardGui glow.
- **Learned:** Edit-mode lighting differs from the game's runtime profile (`WorldLightingConfig`
  NORMAL: Atmosphere density 0.5, haze 2, ColorCorrection tint (230, 232, 255) rather than the
  edit tint #a2e9ff). Effect colours judged in Edit mode lean wrong: the meteor's red-leaning tint
  was chosen against the edit tint and will read redder in game (verify).
- **Status:** waiting for the human's mast verdict and six take picks; then the upload, install,
  and the sound IDs go to the main session (it owns the cue slots in `SoundCueConfig`).
- **Update (same day):** the human approved the mast and uploaded it (Open Cloud 125717614126686);
  installed as `ServerStorage.Assets.Props.SignalBeacon`, contract check all passing
  ([brief](assets/signal-beacon.md#art-status-asset-side-session-2026-11-18)). Sounds still wait
  for take picks.
- **Update:** the human picked and uploaded the six Beacon sounds; all preload in the Game place
  and the IDs went to the main session (it owns the cue slots). The Signal Beacon art, sounds and
  effects are done apart from a playtest.


### Exploration content, phase 1: Signal Beacon (2026-11-18, same session)

- **Asked:** "Yes, keep building" (the rest of phase 1); "keep in mind you have the sound effect
  and vfx creation skills".
- **Changed:** the Signal Beacon, built by a Claude subagent and reviewed by a second one
  ([SignalBeaconSystem](systems/SignalBeaconSystem.md), [art brief](assets/signal-beacon.md)).
  - New: `SignalBeaconConfig`, `SignalBeaconRules`, `EnemyObjectiveRules`,
    `SignalBeaconModelFactory` (placeholder), `SignalBeaconSystem`, `SignalBeaconController`,
    `SignalBeaconRulesTests`.
  - EnemySystem: an optional `objective` on `SpawnOptions` (attack a mast instead of the
    generator), `EndObjective`, `OnEnemyKilled`; objective aliens give no kill rewards.
  - `ENEMIES.GLOBAL_LIVING_CAP` 16 → 19 (a dedicated beacon budget of 3).
  - A `SupplyPod` cache, `POIEncounterSystem.HasVisited`, two analytics events, a notice key,
    six sound cues (IDs from the asset session), debug commands `StartBeacon` and
    `CompleteBeacon`.
  - The asset session built and installed the mast (`ServerStorage.Assets.Props.SignalBeacon`),
    five VFX templates and six sounds; the human approved the mast and picked the takes.
- **Checks:**
  - **Offline:** all 72 runners pass; the rules suite passes (`SignalBeaconRulesTests` 304
    checks); `ResourceAllocationTests` passed before the review fixes; `stylua --check` clean on
    the changed files; no new luau-lsp errors.
  - **Review:** no blockers; every EnemySystem hunk verified unchanged without an objective.
    Fixed: failed attempts could be repeated to farm fuel corpses and kill credit; the site beam
    clone skipped anchoring and could sit half underground; one tick error could stop beacons
    for the server; a done mast could pay twice if its model was removed; pods could land on a
    player or be dropped; interrupted attempts weren't logged.
  - **Studio** (game place, fast mode, solo): see the system note's "Studio check". Both fail
    paths, a forced success (Coins, site mark, beam, pod with the right items) and the raid and
    generator Sapper paths behaved as designed; no console errors.
- **Status:** done and committed (not pushed). Not checked: anything on a rendering client, the
  sounds by ear, a defended full hold, a phone, two players.
- **Open questions for the human:** should a Sword Alien also attack an unprovoking player
  standing beside it; should the pod count for the daily cache quest (it does); is three
  beacons per run the right cap; confirm the beam clearing once its site is visited; the meteor
  ring texture failed to load in Play (`MeteorRing` 122861700809480).
- **Next steps:** finish the Crashed Probe placement fix (running), then its Studio check with the
  flag on, the seed-23 golden digest update, and switching it on. That ends phase 1.

### Signal Beacon: the human's four answers (2026-11-18, same session)

- **Asked:** "Yes to all four" (proximity aggro for beacon Sword Aliens; the pod counts for the
  daily cache quest; three beacons per run; the beam clears once its site is visited).
- **Changed:** a beacon Sword Alien now also takes the nearest crew member within 10 studs of it,
  keeps them within 14 studs, and only while they are inside the 30-stud ring around the mast
  (`EnemyObjectiveRules.ChooseNearbyPlayer`, `SignalBeaconConfig.ATTACKERS`). Built by a Claude
  subagent; the other three answers are recorded as confirmed in the spec and
  [SignalBeaconSystem](systems/SignalBeaconSystem.md).
- **Review** (fresh subagent, then a re-review): the first version's leash was measured from the
  alien, so one player could lure both Sword Aliens away while another held the ring; fixed with
  the ring anchor. Also fixed: the aggro radius missed a player on the far side of the mast; the
  decision moved into a tested pure rule; the 10 Hz scan no longer allocates.
- **Checks:** rules suite (`SignalBeaconRulesTests` 337), all 72 runners, `stylua --check src`, no
  luau-lsp errors in changed files. The no-objective path is unchanged (review).
- **Status:** committed, not pushed. Not run in Studio yet; planned with the Crashed Probe's Play
  check.
- **Balance note:** a solo player who stays by the mast now pulls both Sword Aliens off it (modelled
  mast keeps 66-90%); the danger moves to the player's health. Not retuned; if playtests find it
  too easy, bring the Sapper in at 6 s instead of 12.
- **Open question:** a player who keeps hitting a Sword Alien can still lead it anywhere (each hit
  restarts the 8 s chase), as in the first Beacon commit.

### Burrower and Stalker: models cut, rigged and animated (2026-11-18, Claude)

- **Asked:** ideas for new aliens and items (answered in chat); then reference prompts, then
  rigging and animating the two creatures from [exploration-content](specs/exploration-content.md)
  (Burrower phase 2, Stalker phase 3, neither approved) after the human generated and imported
  each mesh. "Animations all look good. Leave them in blender for now."
- **Changed:** [assets/models/burrower/](../assets/models/burrower/) (27 rigid parts, 26 joints,
  seven clips, 5,958 tris) and [assets/models/stalker/](../assets/models/stalker/) (24 parts,
  24 joints, six clips, 6,335 tris), each rebuilt from its untouched import by scripts; shared
  tools moved to [assets/models/creature-kit/](../assets/models/creature-kit/). Briefs:
  [burrower](assets/burrower.md), [stalker](assets/stalker.md). Reference prompts in
  `assets/concepts/burrower-stalker-2026-11-18/`.
- **Checks:** frame strips of every clip; a numeric pass for claws below the ground and
  planted-foot slip (Stalker walks); preview videos rendered for both. The human approved
  the Burrower clips by eye.
- **Status:** committed, not pushed. Art only: no Roblox export, nothing in Studio or the game.
- **Next steps:** spec phase 2/3 before any game work; a Motor6D + KeyframeSequence exporter for
  these non-R15 rigs (the alien kit's `anim.py` XML writer is the model); decide root motion vs
  server-moved model; set walk speeds.
- **Tooling notes:** the Blender MCP timed out on a long render and stayed failed for the
  session; work continued over the add-on's socket (localhost:9876) and headless Blender. The
  add-on survives opening another .blend (persistent timer and load handler). Headless Blender
  takes about 84 s to start on this machine.

### Exploration content, phase 1: Crashed Probe switched on (2026-11-18/19, same session)

- **Asked:** "keep going with the probe", then "Quick finish, on".
- **Changed:** `CrashedProbeConfig.ENABLED = true` (generation 16 / asset set 9). Placement fixed by a
  Claude subagent ([MapGenerationSystem](systems/MapGenerationSystem.md)): level 1's starter rock
  core is planned before the Probe (Natural, then CoreFirst, ProbeFirst, Repair), so decor is built
  once and the camp area keeps its decor; core rocks are measured by their publish category;
  checkpoints during placement; a per-build allocation-check cap with cached results; the lattice's
  edge rings sit 0.05 studs inside the 80-110 band (Roblox's float32 `Vector2` put seed 46's Probe
  7.6e-6 past 110). The offline sweep now emulates float32 vectors. Seed 23's golden digest in
  `MapGenerationTests` is `30597b8a`. Docs that said "off by default" are updated.
- **Review** (fresh subagent, then a re-review): no blockers; flag-off generation traced
  byte-identical. Fixed the core-clearance build failure, the missing checkpoints, the per-search
  cap, and the decor change on every seed. Remaining nits (validator's own copy of the allocation
  options, over-constrained optional rocks, the observer's repair count) are minor.
- **Checks:**
  - **Offline:** seeds 1-100 x party 1 and 6 with float32 vectors: 180 of 200 pass with the flag
    off and on, 0 new failures, Probe 80.05-109.95 studs; flag-off digests match HEAD. Rules suite
    55/55 on and off; all 72 runners pass with the flag on; `ResourceAllocationTests` passes with
    it on; stylua clean.
  - **Studio** (Play server, Roblox RNG): seeds 1-50 x party 1 and 6 before the edge fix: flag off
    11 failures, flag on the same 11 plus seed 46. After the fix (party 1): failures 9, 19, 27, 36,
    37, the same as flag off; seed 46 passes; no Probe on an edge.
  - **Studio Play** (fast mode, seed 104729): 17 sites with `CrashedProbe_V3` installed; its cache
    spawned at Shield Level 1 and spilled three foods and a Rosalite Fragment; `BlueprintFound_Flare`
    went true; `TapeCrashedProbe` saved to the Index. The Sword Alien aggro took a player beside it
    and dropped them past its 14-stud leash.
- **Status:** committed, not pushed. Phase 1 of the exploration spec is complete.
- **Known, not fixed:** about 1 in 10 seeds fails to build with or without the Probe (Studio: 9,
  19, 27, 36, 37, and 23 at party 6); the game picks another seed. `MapGenerationTests` (100
  seeds) hasn't run in Studio since 2026-10-01 and froze Studio's MCP connection when tried; its
  other seed-23 expectations are unverified. Each lander's own guard hurts players during a
  beacon. A Sword Alien once chased a player at 4 studs without striking for 15 s (likely melee
  pathing on uneven ground).
- **Lesson:** full 100-seed sweeps were re-run after every small fix and took about five hours in
  all; targeted checks of the affected seeds would have been enough after the first proof.

## 2026-11-19 - Claude - Phases 2-3 design agreed; day and night step 1 built

- **Asked:**
  - A report on phase 1 and the plans for phases 2 and 3.
  - The Burrower should "sometimes jump out of ores", with subtle tells that veteran players
    spot.
  - "would it be a good idea to make a day night system?", then "just add it to phase 2 or 3
    and let's keep making decisions on phase 2 and 3".
  - The human answered the 14 design decisions (three changed), then said "Yes to both" to the
    two follow-ups and "Approve, your picks" to [day-night](specs/day-night.md).
- **Changed (design):** [exploration-content](specs/exploration-content.md) records every agreed
  decision. In brief:
  - **Burrower:** an ambush in some ore rocks of the level-3 ring and beyond, only while the
    Nest lives. The tell is a small rock shake every few seconds.
    - Only mining sets it off. Mining pays normal ore; the kill drops the extra ore.
    - It dives and resurfaces near the player once or twice, then fights until killed. It
      moves to another rock only if the player runs away. Never in raids.
  - **Nest:** each guard killed calls in more aliens with the raid drop effect and no cutscene,
    capped by the core's death or a total per Nest.
  - **Lava Tube:** a surface model, and the dark is mood only. An air pocket refills each
    player's oxygen once per run.
  - **Phase 3 is now "the night and the Stalker":**
    - A moving sun and raid nights, which ship first.
    - Lunar Nights from about day 10, every 8-12 changes.
    - The Stalker hunts only on Lunar Nights. A catch is a pounce for half health.
- **Changed (code):** day and night step 1 ([DayNight](systems/DayNight.md)):
  - `DayNightRules` and its tests.
  - `DayNightController` (client lighting).
  - The mood controller's `NIGHT` grade.
  - The RaidDirector `RaidNightActive` / `RaidNightChangedAt` pair.
  - Config in `WorldLightingConfig.DAY_NIGHT`, `AmbienceConfig.MOOD.NIGHT` and
    `RAIDS.ATTRIBUTES`.
- **Checks:**
  - All 72 offline runners pass, including `DayNightRulesTests` (35,042 checks after the fixes).
  - Strict luau-lsp is clean on every changed file. DecorCatalog's existing errors are
    unrelated.
  - **Review:** two passes by a fresh subagent. Fixed:
    - An unwanted night at day 1.
    - Two diagnostic modes freezing the sky.
    - No clock limiter, and then the limiter freezing the sun after a hitch.
    - A backward blend wrapping through the night.
    - The `NIGHT_CLOCK` validation.
    - The mood weight steps.
    - Offline presentation validation.
  - **Studio:** fast mode, solo, read from the client. Covered day 1, dusk, the short night,
    the raid dusk, the raid night, the dawn and the diagnostics, with no console errors
    ([details](systems/DayNight.md#studio-check-2026-11-19)). The client in Studio ran the
    version before the last limiter and blend fix.
- **Status:** built and committed, not pushed. **The look review with the human is still due:**
  sun range, night darkness, the grade, the raid cinematic at night, and the run's first blend.
  Studio's locked screen blocks screenshots, so it needs the human at the screen.
- **Next steps:**
  1. The look review with the human, then tune `DAY_NIGHT` and `MOOD.NIGHT`.
  2. A phone check: readability at 30 studs during a raid night, and frame rate.
  3. The detailed phase 2 spec (Burrower, Nest, Lava Tube) from the agreed decisions.
- **Open questions:** should the run's first light blend run the sun backwards, or start day 1
  near today's 15.25 afternoon? Let the human decide in the look review.

## 2026-11-20 - Claude - Exploration phase 2 approved; step 2 (Burrower behaviour and rock tell) built

- **Asked:** "Approve, your picks" for [exploration-phase-2](specs/exploration-phase-2.md):
  - the Burrower crawls after the player;
  - Bismuth as the Lava Tube's second ore;
  - the Nest guards wake at 18 studs;
  - the enemy cap rises to 25 after a phone measurement;
  - a kill drops a full rock's worth of ore.
- **Step 1 (art):** sent to the asset session "Art, sounds and effects for exploration content":
  the Crawl clip, the creature rig export with Motor6Ds and a HumanoidRootPart, eight
  KeyframeSequences, the uploads and the install. It has authored the Crawl clip and is waiting for
  the human's OK on the preview. Its work is on its own branch, `claude/phase1-assets-34ae1f`.
- **Step 2 (this session), behind `BurrowerConfig.ENABLED = false`:**
  - [BurrowerSystem](systems/BurrowerSystem.md) and `BurrowerRules`, with tests (279 checks).
  - `BurrowerPresentationController`.
  - EnemySystem hooks: external control, damage-taken scale, home.
  - EnemyFactory: weaponless creatures and a code placeholder.
  - OreSpawner: node lookups, flags and creation listeners.
  - `MiningSystem.OnNodeHit`.
  - The death cause `Burrower`.
  - Debug commands `OccupyNearestRock`, `TriggerBurrower` and `BurrowerStatus`.
  - Health bars are hidden while it's buried.
  - An Index entry, gated on the flag.
  - The global cap goes from 19 to 21.
- **Checks:**
  - All 72 offline runners pass. Three fixtures were updated for new fields.
  - Strict luau-lsp is clean on every changed file. The remaining errors are older ones in other
    files.
  - **Review** (a fresh subagent) found:
    - rocks rolled only before the run went Active (fixed: a run-start roll plus a once-per-rock
      roll);
    - a hit that mined a rock out lost its Burrower (fixed: the mark keeps a rock snapshot);
    - the hidden placeholder still blocked hits and players (fixed: no collision or queries while
      buried, and a non-colliding placeholder body);
    - the Index entry shipped early (gated);
    - the ground probe saw only Terrain (fixed: Exclude, probed from the reference height);
    - clips would play on the corpse;
    - the Flare stunned a controlled Burrower;
    - the client shake could leave a rock offset;
    - infinite-mode re-arming.
  - **Studio:** see [the system note](systems/BurrowerSystem.md#studio-check-2026-11-20). The tell,
    windup, both eruptions, daze, dive and surfacing, the fight's bites, moving rocks with carried
    health, and the 2-item bonus on a Small rock were all seen, with no errors. The check found the
    eruption-reach problem, fixed with the head-centred eruption and emerging beside the rock.
- **Status:** step 2 is done and committed, not pushed.
- **Not checked:** the x2 and x0 damage scale from a real hit, a dive that travels a distance, the
  natural roll with the flag on, a phone, two players.
- **Next steps:**
  1. When the asset session reports the rig installed, wire its clip IDs into
     `ENEMIES.BurrowerAlien` and `BURROWER.ANIMATIONS`, remove `codePlaceholder`, and Studio-check
     the real clips.
  2. Step 3: the Nest and Lava Tube sites in world generation, with placeholders, behind a flag.
     Give the sweep's time before running it.
- **Open questions:** none new.

### Exploration phase 2, step 3: the Lava Tube and the Alien Nest in world generation (2026-11-20, same session)

- **Asked:** "Yes, step 3".
- **Changed:** built by a Claude subagent, behind `ExplorationPhase2Config.SITES_ENABLED = false`.
  See [MapGenerationSystem](systems/MapGenerationSystem.md#the-lava-tube-and-the-alien-nest-2026-11-20)
  and the spec's as-built section.
  - Two POI types: `LavaTube` (level 3, hosted by `BrokenBasaltEscarpment`) and `AlienNest`
    (level 4, hosted by `HighlandCentralPeakCrater`), on graded pads. Each shares its host formation
    with that formation's existing site. The builder's host map now holds a list per formation,
    and the validator's one-type-per-host rule is gone.
  - The flag switches the catalog entries, `MAX_TOTAL` (17 to 19) and the versions (16 / 9 to
    17 / 10). Both types are in `TapeCatalog.EXCLUDED_SITE_TYPES` until step 6.
  - Code-built placeholders from data (`POIPlaceholderLayout`, `POIPlaceholderModelFactory`): a
    walkable tube, 54 studs deep with 10 of headroom, and a resin mound with a `Core`, with the
    spec's sockets. Content profiles are empty.
  - `--sites on|off` in the rules runner and the sweep tool; new `ExplorationSitesTests`;
    flag-aware counts in five suites.
- **Checks:**
  - **Offline:** the flag-on sweep (seeds 1-100, party sizes 1 and 6) took 38 minutes: 180 of
    200 build, the same 20 failures as the flag-off baseline, and both sites are on every passing
    build. With the flag off, seeds 1-12 at both party sizes give the baseline's digests. The
    rules suite passes with the flag off and on; all 72 runners pass; luau-lsp shows no new
    errors; stylua is clean.
  - **Studio** (flag on for the check only): seed 104729 built with 19 sites at versions 17 / 10.
    There was no Terrain inside the tube at 300 points. The seed set (seeds 1-10 at party size 1,
    1-3 at party size 6) built 12 of 13; seed 9 fails as it does with the flag off. No new console
    errors.
  - **Review** (a fresh subagent): no blockers. Flag-off generation is unchanged and the shared
    host is sound. Fixed: a test that failed with the Probe off, and the version comment. Logged
    for step 5 in the spec: the camera will pass through the tube's roof (visible POI parts don't
    collide and colliders are invisible); the cache keep-out starts a stud high; the mouth frame
    has no colliders.
- **Status:** step 3 is done and committed with the flag off, not pushed.
- **Not checked:** the camera inside the tube on a phone, walking in, two clients,
  `MapGenerationTests` with the flag on.
- **Next steps:**
  1. Step 4, the Nest fight: core, guards, reinforcements with the drop effect, quieting the rocks,
     raid relief.
  2. When the asset session reports the Burrower rig installed: wire its clips and remove the
     code placeholder.
  3. The real Nest and tube models must keep the placeholders' sockets; a different footprint
     needs a targeted sweep.
- **Open questions:** none new.

### Exploration phase 2, step 4: the Nest fight, and the asset backlog (2026-11-20, same session)

- **Asked:** "Yes, step 4, also start a list of assets that need to be made and I'll work through
  them later".
- **Asset backlog:** [assets/asset-backlog.md](assets/asset-backlog.md), committed on its own
  (e3bd850) and linked from the index. It's a checklist of every model, clip, effect, sound and icon
  still missing or faked, built from a read-only survey of the code, specs, briefs and the asset
  branch. It's grouped as phase 2 needs, stand-ins in shipped features, UI artist work, later
  phases, wiring and tidying, and keep-or-drop questions. The Nest core's own model was added after
  step 4.
- **Step 4, built by a Claude subagent, then fixed after review and the Studio check.** See
  [NestSystem](systems/NestSystem.md) and the spec's step 4 notes. With `SITES_ENABLED = false` it's
  dormant; the only live change is the enemy cap, 21 to 25.
  - `NestSystem`: the site wakes at level 4 when a player comes within 100 studs. The inert `NestCore`
    enemy (300 health, a glowing ball stand-in) and a Rifle Alien appear. Two buried Burrower guards
    wake at 18 studs or on the core's first damage (`BurrowerSystem.SpawnGuard`).
  - Each Nest alien killed calls one more after 2.5 s, landing at a drop socket with the raid
    landing effect (`NestArrival`, `RaidPresentationController`). Up to 6 + 2 per extra crew member,
    at most 4 alive. The type comes from the day's raid tier, without Sappers.
  - When the core dies: the held Crimson cache is released at `Loot_01`, every rock goes quiet, the
    next recurring raid is one tier lower (`RaidDirector.GrantRaidRelief`), and the crew gets a
    notice.
  - Supporting changes: an `inert` enemy flag (no AI or rewards, outside the cap, hurt only by a
    player); held loot in `POILootSystem`; `NestRules` with 130 tests; four debug commands
    (`NestStatus`, `WakeNest`, `DestroyNestCore`, `GoToSite:<POIId>`), added to AGENTS.md.
  - Mine after the build: damaging the core wakes the guards; meteors can't hurt the core; guards
    stand up after erupting (below); and the two review fixes.
- **Checks:**
  - **Offline:** the rules runner passes 59 suites with the sites off and on; luau-lsp shows no
    errors in the touched files; stylua is clean.
  - **Studio** (game place, sites on for the check only, fast mode, solo, seed 104729):
    - The core and rifle spawned at day 2 within 24 studs.
    - **Bug found and fixed:** the guards fell through the ground on erupting, to Y -445 in 3 s.
      Their Humanoid was `FallingDown` after spawning straight into an anchored bulge. With the fix
      they held the pad and bit a player stood beside them.
    - A guard kill landed a Sword Alien at a drop socket at 2.5 s.
    - `DestroyNestCore`: relief pending, the gate off, the Crimson cache Sealed at `Loot_01` with its
      prompt, and the notice on the player.
    - No new console errors.
    - The first attempt lost the run: the solo test player stood near the Rifle Alien and died.
  - **Review** (a fresh subagent): no blockers. Fixed: a one-hit core kill woke the guards as it
    died, and the core pushed aliens off the mound top through crowd separation.
- **Status:** step 4 is done and committed with the flag off, not pushed.
- **Not checked:** the landing effect on screen (locked screen), rock marks clearing (none were
  occupied), relief from a tier above Scouts in Studio, melee reach up the mound, a phone, two
  clients, the frame rate in the fight.
- **Next steps:**
  1. Step 5, the Lava Tube's contents: the ore pocket with its always-occupied rock, the Expedition
     cache, the air pocket and `Oxygen.Refill`, and the camera roof problem from step 3.
  2. When the asset session reports the Burrower rig installed: wire its clips and remove the code
     placeholder.
  3. Step 6: turn `SITES_ENABLED` and `BURROWER.ENABLED` on together. The Nest's guards are
     Burrowers, and their Index entry needs the Burrower flag.
- **Open questions:**
  - Ranged play at the Nest: woken guards hold their posts, so a rifle player beyond their reach can
    still destroy the core while the Rifle Alien shoots back. Is that fine, or should damaging the
    core also call reinforcements?
  - Crimsonite shows in the Index from level 4 with the sites on, because the Nest's Crimson cache
    can roll it. Is that wanted?

### Exploration phase 2, step 5: the Lava Tube's contents (2026-11-20, same session)

- **Asked:** "Yes, step 5".
- **Built by a Claude subagent, then fixed after review and the Studio check.** See
  [LavaTubeSystem](systems/LavaTubeSystem.md) and the spec's step 5 notes. With `SITES_ENABLED = false`
  nothing changes: no tube, no system loop, and the world is byte-identical.
  - **Ore pocket:** six Small rocks at `Ore_01..06` (three Veridite, three Bismuth), registered at
    runtime through a new OreSpawner `"Site"` placement mode. The manifest can't hold sockets inside a
    site. The sockets moved to fit the real rock colliders.
  - **Pinned rock:** one pocket rock, picked by the world seed, always holds a Burrower while the Nest
    lives, outside `MAX_OCCUPIED` (`BurrowerSystem.SetPocketRocks`).
  - **Cache:** the `LavaTube` content profile holds an Expedition cache.
  - **Air pocket:** within 6 studs of `AirPocket` and under the roof, a living player's oxygen is
    refilled to full once per run (`Oxygen.Refill`, new). Their client dims the vent and plays
    `oxygen_refill`.
  - **Camera:** living players are always first person, so only the spectator camera needed a fix
    (`LavaTubeCameraController`).
  - **Placeholder:** mouth colliders and a ramp; the cache keep-out starts at the cache's floor;
    colliders no longer count against the 40-object limit.
  - **Debug command:** `LavaTubeStatus`, added to AGENTS.md.
- **Checks:**
  - **Offline:** the rules runner passes 60 suites with the sites off and on; luau-lsp shows no
    errors in touched files; stylua is clean. World digests: flag off seeds 1-12 x party sizes 1 and
    6 match the step 3 baseline; flag on seeds 1-4 and 6 x both match HEAD.
  - **Studio** (game place, both flags on for the check only, fast mode, solo, seed 104729): all six
    rocks placed with none in a collider, the cache on the floor, the walk in clean, the refill once
    per run, nothing from behind the end wall after the fix, and the pinned Burrower fought in the
    walkway. No new console errors.
  - **Review** (a fresh subagent): no blockers. Fixed: the air pocket reached outside the end wall;
    a relocating pinned Burrower counted against the cap; the refill cue could replay on a rejoin.
- **Status:** step 5 is done and committed with both flags off, not pushed.
- **Not checked:** the vent dimming and cue on screen (locked screen freezes client tweens), a phone,
  the spectator camera (two clients), a Burrower relocating out of the pocket.
- **Next steps:**
  1. Step 6: tapes for both sites, the Burrower's Index entry, analytics (`BurrowerEncounter`,
     `NestDestroyed`, `AirPocketUsed`, the `Burrower` death cause) and sounds. Real models in as they
     arrive. Turn `SITES_ENABLED` and `BURROWER.ENABLED` on together, after a phone measurement of the
     Nest fight.
  2. When the asset session reports the Burrower rig installed: wire its clips and remove the code
     placeholder.
- **Open questions:**
  - With the sites on, the tube's level-3 Expedition cache can roll a Gold Chunk and a Lunar MRE, so
    the Index lists both from level 3 instead of 4. That partly undoes picking Bismuth to keep Gold at
    level 4. Keep it, or give the tube a cache without Gold?
  - Still open from step 4: ranged play at the Nest, and Crimsonite from level 4.

### Exploration phase 2, step 6 first part: tapes, analytics and sound slots (2026-11-20, same session)

- **Asked:** "Yes go ahead" (to step 6).
- **Built by Claude in the main session.** See the spec's step 6 notes. Both flags stay off; with
  them off the only change players get is silent sound slots.
  - **Tapes:** `TapeLavaTube` ("Air in the Rock") and `TapeAlienNest` ("The Nest") in TapeCatalog,
    on with `SITES_ENABLED`, so `EXCLUDED_SITE_TYPES` is empty. Both are a Selene 11 "miner's note",
    so logs 1-8 keep their numbers. Draft text for the human's edit.
  - **Index:** the Burrower's entry already existed from step 2 (on with `BURROWER.ENABLED`).
  - **Analytics:** `BurrowerEncounter` (ambush Burrowers; outcomes Killed, PlayerDied, Escaped,
    Vanished, Ended; value dives used), `NestDestroyed` and `AirPocketUsed`, through a new
    `src/server/Modules/RunEventLog.luau`. `PlayerDeath`'s `Burrower` cause dates from step 2.
  - **Sounds:** ten manifest entries with three takes each (30 ElevenLabs requests), all slots wired
    and blank: Burrower bite and dig from its EnemyState, per-type hurt and death cues
    (`CombatFeedbackConfig.ENEMY.CUES_BY_TYPE`, generic alien cues until uploaded), and a vent hiss
    loop on the Lava Tube's vent.
- **Checks:**
  - **Offline:** the rules runner passes 60 suites with the probe on or off and the sites on or off;
    luau-lsp shows no errors in touched files; stylua is clean.
  - **Studio** (game place, both flags on for the check only, seed 104729, a temporary print in
    `GameAnalytics.LogCustom` removed after): `TapeFound` for both sites from `OpenCache`,
    `AirPocketUsed` 31, `BurrowerEncounter` 1 `Killed,Pocket`, `NestDestroyed` 3 `1,0,3-6`. No errors
    on server or client. After the review fixes, a flags-off load: 9 tapes, no errors.
  - **Review** (a fresh subagent): no blockers. Fixed: the probe-off tape count in CrashedProbeTests;
    the miner's death now watched on `IsAlive` (PlayerLifeSystem also counts removed characters);
    `Vanished` split from `Escaped`; tape text that named the Burrower before Log 3 and spoiled Log
    7's red cores; a stale config comment; the analytics event-name cap raised from 20 to 40 (the
    platform allows about 100); per-type cue keys read from config; one-shot sounds no longer replay
    when a Burrower streams in.
- **Status:** step 6's first part is done and committed, not pushed. Takes for the ten sounds are in
  `assets/audio/sfx/<id>/` for the human's pick.
- **Not checked:** any sound in play (no assets yet), the `PlayerDied`, `Escaped`, `Vanished` and
  `Ended` outcomes in Studio (offline only), a phone, two clients.
- **Next steps:**
  1. The human picks a take per sound (audition page `tmp/step6/phase2-sound-takes.html`, or
     `assets/audio/sfx/audition.html`), uploads them, and the IDs go into `SoundCueConfig`.
  2. When the asset session's Burrower rig is installed: wire its clips, the death clip slot and the
     lobby Index model.
  3. A phone measurement of the Nest fight, then turn `SITES_ENABLED` and `BURROWER.ENABLED` on
     together and run the spec's acceptance checks.
- **Open questions** (unchanged): the tube's Expedition cache brings Gold and Lunar MRE to level 3;
  ranged play at the Nest; Crimsonite from level 4. Also new: the two tape texts are drafts.

### Exploration phase 2: the three open questions answered and built (2026-11-20, same session)

- **Asked:** the human answered "1A, 2A, 3A" (Claude's recommended picks) to the three open questions
  from steps 4 and 5. Recorded in the spec's "The three open questions from the build, answered".
- **Built by Claude in the main session.** Both flags stay off.
  - **1A, the Lava Tube's cache:** a cache draw can carry `minimumLevel` (`CacheCatalog`,
    `CacheLootRules`). `Roll` now takes the shield level (`LootCacheSystem` passes
    `ShieldGenerator.GetLevel()`, loaded on first use) and leaves gated draws out below it; the Index
    counts a gated draw from its own level. The Expedition cache's Gold Chunk and Lunar MRE wait for
    level 4, so with the sites on both stay level 4 in the Index.
  - **2A, a rifle at the Nest:** every hit a player lands on the core sets every living Nest alien on
    them for `NEST.CORE_HIT_CHASE_SECONDS` (8), past their leash, through a new
    `EnemySystem.Provoke` and `EnemySystem.OnHitByPlayer`; each hit restarts it and aliens that come
    up during it join for the time left. New Studio command `HitNestCore`; `NestStatus` shows the
    chase.
  - **3A, Crimsonite at level 4:** kept, no change.
- **Checks:**
  - **Offline:** the rules runner passes 60 suites with the probe on or off and the sites on or off;
    luau-lsp shows no errors in touched files; stylua is clean.
  - **Studio** (game place, both flags on for the check only, seed 104729, solo): the level-3 tube
    cache gave a meal tray, battery, protein tin and Bismuth; at level 4, one `HitNestCore` from 60
    studs out set the Rifle Alien and both erupting guards on the player and they returned when the
    8 s ran out; a hit every 3 s kept both guards on the player out to 66 studs from the core, where
    they bit. No errors. A flags-off load was clean.
  - **Review:** a fresh subagent found no blockers. Fixed: the shield level is read before the cache is claimed
    (a failure there no longer spends it); `Provoke` never shortens a longer provocation by the same
    player; the chase target is dropped when they leave; a bad draw reports its own error before the
    ungated-count check. Noted, not changed: two players hitting in turn make the aliens switch
    targets; `HitNestCore` with a rootless first participant starts no chase. The review fixes were
    checked offline only (tests and types), not in Studio again.
- **Found, not caused by this change:** the Nest's Rifle Alien got stuck in `Freefall` with its root
  sunk into Rock terrain 30 studs from its post, before the first hit, and never moved (verify the
  cause; noted in NestSystem.md).
- **Status:** done and committed, not pushed.
- **Not checked:** a phone; two clients (two players hitting the core in turn); the Rifle Alien
  closing in during a chase (it was stuck).
- **Next steps** (unchanged from step 6's first part): the human's sound picks and upload; the
  Burrower rig from the asset session; a phone measurement of the Nest fight; then both flags on and
  the acceptance pass. Also look at the stuck Rifle Alien.
- **Open questions:** the two tape texts are drafts for the human's edit.

### Nest aliens spawn buried: found and parked (2026-11-20, same session)

- **Asked:** "Yes, look into it" (the stuck Rifle Alien), then, mid-investigation, "if it's a bug we
  can figure it out later. If it's not game breaking let's worry about it later."
- **Found by Claude in Studio** (flags on for the check only, then reverted): the Nest's Rifle Alien
  and, by the same code path, its reinforcements spawn with their legs about 4 studs underground,
  because `NestSystem.spawnAlien` puts the template's pivot (the root, 3-4 studs above the feet) at
  sockets 0.5 studs above the floor. The alien slides off and stays in `Freefall` for good. Full
  notes and a likely fix in [NestSystem](systems/NestSystem.md#known-bug-nest-aliens-spawn-buried-found-2026-11-20-not-fixed).
- **Status:** not fixed. It doesn't crash or block a run and is behind the sites flag, but with the
  flag on the Nest fight loses its Rifle Alien and every reinforcement, so it must be fixed before
  the flags go on. No code changed.
- **Also:** Studio dropped its MCP connection while a Play session was running; the flags are off in
  the files. The asset session was asked to hold its Burrower install while the human moves asset
  making to another AI.

## 2026-11-20 - Claude (side session) - Burrower export, Crawl clip and install

Step 1 of the approved [exploration phase 2 spec](specs/exploration-phase-2.md#build-order),
asked for by the main session. Branch `claude/phase1-assets-34ae1f`. Brief:
[burrower.md](assets/burrower.md), section "Roblox contract".

- **Crawl clip:** the above-ground chase at 10 studs/s
  ([author_crawl.py](../assets/models/burrower/author_crawl.py), creature kit).
  - A 0.4 s in-place scuttle at 60 fps. Each foot and claw is placed by a two-joint solve with
    a Z turn.
  - Slip on the kit's check: 0.75–1.24 studs/s. On planted frames: back-speed error up to
    0.04 studs/s, sideways drift up to 0.011 studs.
  - The human approved the look ("Crawl looks right").
- **Creature export (new, generic for `creature-rig-1` bodies):**
  - [export_fbx.py](../assets/models/creature-kit/export_fbx.py) writes the rest-pose parts as
    one FBX, splitting the baked maps for Open Cloud.
  - [build_creature_export.py](../tools/model-install/build_creature_export.py) writes:
    - the install spec;
    - eight KeyframeSequences, with `Strike` kept at 0.50 s and 0.45 s;
    - with `--pose-check`, a Studio pose check.
  - The KeyframeSequences are checked against Blender's posed parts
    ([pose_reference.py](../assets/models/creature-kit/pose_reference.py)).
  - [install_creature.luau](../tools/model-install/install_creature.luau) builds the template:
    a Humanoid, a ground-level `HumanoidRootPart` (2.66 × 1 × 8) and 27 Motor6Ds named after
    the joints.
- **Uploads:** done by the human. Model 105102800964875 and eight Animation assets
  (`uploaded-assets.json`, keys `Burrower/<clip>`).
- **Studio:** worked in Edit mode, with the main session's go and later the human's "Go ahead".
  - Installed `ServerStorage.Assets.Enemies.BurrowerAlien`.
  - The pose check on a temporary clone played the uploaded clips: within 0.06° and 0.0004
    studs of Blender (DigAway's last frame is at 1.133 s). Both markers read back at their
    authored times.
  - Ran a read-only dump for the Index.
- **Lobby:** [BurrowerAlien.rbxmx](../assets/models/index/BurrowerAlien.rbxmx), posed at
  ExposedIdle. Mapped in `lobby.project.json`, with a 180° turn in `IndexConfig.MODELS`.
- **Not changed:** `GameConfig`, `EnemySystem`, or anything else under `src/server` or
  `src/shared/Config` except that one `IndexConfig` line (the main session wires the IDs).
- **Checks:**
  - Uploader tests 11/11.
  - Rules tests pass.
  - `rojo build lobby.project.json` works.
  - `stylua --check src` flags only the existing `WorldItemReleaseRulesTests.luau`.
  - luau-lsp is clean on the generated installer and check.
  - **Review:** one fresh subagent pass on the exporter. Fixed:
    - rear feet sliding 0.16 studs sideways;
    - a self-confirming Motor6D check, replaced by the Blender reference, which catches a wrong
      Euler order;
    - two misleading diagnostics.
- **Status:** done: installed and recorded. After approval, the Crawl's swing phase turned out
  to fold the claws' upper arms through about 165° and swing the rear thighs over the hip
  (brief "Open"). The human asked for a rework, previewed: claws off the ground, four legs
  with 0.2 s steps, hip swings 70–79°. The human preferred the original ("no the old one
  looked way better"), so the uploaded Crawl stays. The rework was reverted, not committed.
- **Next steps:**
  1. The main session wires the clip IDs and the template into `GameConfig` and `EnemySystem`,
     then runs Play tests. Check `HipHeight` 0 on terrain.
  2. An Index entry for `BurrowerAlien`, so the model shows in the lobby.
- **Open questions:** whether the `_R` = creature's-left naming matters to any game code that
  picks a claw by side.
- **Also found by the final review:** DigAway's last sample is 1.133 s at 4.16 studs down, not
  the authored 1.15 s at 4.5: the samplers round half-frames to even (brief "Open"). The body
  still ends fully underground.

### Burrower branch merged and its clips wired (2026-11-20, same session)

- **Asked:** "merge the branch and wire the Burrower clips".
- **Merged** `claude/phase1-assets-34ae1f` (a480457): the asset session's rig, eight clips and
  uploads, export and install tooling, lobby Index model and the brief's contract. It forked from
  this branch at b01434a, so nothing from main came with it. The only conflict was this log (both
  sides kept). Rules tests passed after the merge.
- **Wired by Claude in the main session:**
  - The fight clips in `ENEMIES.BurrowerAlien` and the buried clips in `BURROWER.ANIMATIONS`;
    `codePlaceholder` and `allowMissingAnimations` removed.
  - A new optional `deathAnimationId` (EnemySystem): the Burrower plays Death instead of the
    ragdoll, which would have had nothing solid (its parts are all massless), holds the last frame,
    and rests on its root slab (made to collide). `DEATH_CLIP` config.
  - A new optional `hipHeight` (EnemyFactory), 0.25 for the Burrower. **Found in Studio:** with the
    rig's HipHeight 0 it went into `Freefall` as soon as it was unanchored to erupt and fell through
    the terrain.
- **Checks:**
  - **Offline:** the rules runner passes 60 suites with defaults, `--sites on` and `--probe off`;
    luau-lsp shows no errors in touched files; stylua is clean.
  - **Studio** (flags off; `OccupyNearestRock` and `TriggerBurrower` work without them): with 0.25,
    erupt, dazed and dig-away stayed standing on the rock that had dropped it; a close fight played
    a full dive (DigAway, Bulge, Erupt, ExposedIdle), then Crawl and Bite; killed, the Death clip
    froze at 1.45 s and the corpse held its height. No clip load errors.
  - **Review:** a fresh subagent found no blockers. Fixed: the death pose is re-held if the clip
    already ended, and after a corpse comes out of the sack. Re-checked the death in Studio after the
    fix.
- **Status:** done and committed, not pushed. Both phase-2 flags stay off.
- **Not checked:** the look on a rendering client, carrying or bagging the corpse, a Nest guard with
  the rig, a phone. The 0.25 lift raises the buried clips a quarter stud (verify the look).
- **Next steps:** unchanged otherwise: the Nest buried-spawn bug, the Nest and Lava Tube models
  from the human, effects, sound picks, phone measurement, then flags on and the acceptance pass.

## 2026-11-20 - Claude (side session) - Alien Nest mound and Nest Core, made ready to wire

The human's generated models, cleaned and installed for the main session to wire. Branch
`claude/phase1-assets-34ae1f`, fast-forwarded to the dev branch (9a14d81) first. Briefs:
[alien-nest.md](assets/alien-nest.md) and [nest-core.md](assets/nest-core.md).

- **Mound** (`ServerStorage.Assets.POIs.AlienNest_Mound`, asset 123925634609986):
  - Cleanup: welded, one base hole filled, scaled to 22 studs across in the unchanged 30 × 30
    footprint.
  - 2,838 triangles, 1 object, 25 colliders: stepped dome tiers, lip and shoulder rings round the
    cup, and a 4-stud ramp up the front resin channel at 18–45°.
  - Sockets as the placeholder, except two: `Core` at y 8.61, where the authored core's base sits
    on the cup floor, and `Loot_01` moved 6.5 studs left so the cache clears the ramp.
  - `POIAssetRegistry.ValidateTemplate` passed before install, and `Build()` lists it as the
    Nest's only variant.
- **Nest Core:**
  - **Stage 1:** the enemy template `Enemies.NestCore` (asset 100378055513749). A Neon #FF2A34
    crystal `Head` and a textured `Cage`, welded to a 1-stud `HumanoidRootPart` at the orb's
    centre. R15 Humanoid with an Animator; 2,900 triangles; the orb encloses 4 studs.
  - **Damage stages:** swap sources `Enemies.NestCoreStages.Stage2` (116478734789367) and
    `Stage3` (120930940901704). Same part names, scale and pivot height.
  - The human picked stage 3 by look and chose that the glow fades with damage: the damaged
    shells keep their textures, and stage 3 has a dim Neon `Heart`.
- **Tools (new):** `build_nest.py`, `render_nest.py`, `build_core.py`, `build_core_stage.py`,
  `render_core*.py`, `build_nest_install_spec.py`, `build_core_install_spec.py`,
  `install_alien_nest.luau`, `install_nest_core.luau`, and uploader targets for all four models.
- **Checks:**
  - The spec builders check the footprint, apron, sockets against colliders, the core against the
    colliders, the cache clearance, budgets, and that the stages line up.
  - The installers type-check under luau-lsp.
  - Uploader tests pass.
  - In Studio, a short Play with the flags off (seed 104729) reached Ready with no Nest warnings
    and no Nest placed.
- **Not changed:** no game code, POICatalog, NestSystem or flags.
- **Status:** done, ready for implementation.
- **Next steps (main session):**
  1. Wire the Nest with the flags on.
  2. Retire `ENEMIES.NestCore.placeholderBall` and `codePlaceholder`, and the stand-in width test.
  3. Build the stage swap (brief, "Swapping a stage in").
  4. Fix the buried Guard and Drop spawns in NestSystem.
- **Open questions:** whether the core should be smaller now the authored mound has no `Core`
  part to enclose (it's 6.6 studs tall); a Play test walking the ramp.
- **Review fixes (2026-11-21):** a fresh reviewer found four problems; all are fixed and
  re-installed in Edit.
  - The mound's `Lip` boxes held the core's lower claws, so hits there landed on colliders. The lip
    now starts at radius 2.96, outside the cage (2.91).
  - Ring box corners stood up to 0.29 studs above the surface. Each box's top is now the lowest
    point under its whole footprint.
  - The cache check sampled its front face instead of the 4 studs out, and now uses the 6.0 × 4.5
    box.
  - The damage stages' cages sat 0.12 studs off stage 1's. The stage `Pivot` moved by
    `pivotOffset` (−0.027, 0, −0.123).
  - Also: both review renders drew collider boxes with height and depth swapped (Roblox local
    X, Y, Z is Blender-local x, z, y). Only the render was wrong; it's fixed and the mound's sheet
    re-rendered.
  - Studio check: Rojo 34872 was serving the main checkout. `ValidateTemplate` and `Build()`
    passed, the stage pivots are at the offset, and nothing was left in Workspace.

### The Nest's authored mound and core wired, and the buried-spawn fix (2026-11-21, Claude, main session)

- **Asked:** "Yes, wire the Nest".
- **Merged:** `claude/phase1-assets-34ae1f` as a fast-forward to f3768c2. That brought the asset
  session's mound and three core stages, their tools and their briefs ([alien-nest](assets/alien-nest.md),
  [nest-core](assets/nest-core.md)); no `src/` changes came with it.
- **Wired** ([NestSystem](systems/NestSystem.md#the-authored-mound-and-core-wired-2026-11-21)):
  - `ENEMIES.NestCore` drops `codePlaceholder` and `placeholderBall`; EnemyFactory's ball builder is
    gone.
  - Damage stages: `NestConfig.CORE_STAGES` (Stage2 at 2/3 health, Stage3 at 1/3),
    `NestRules.CoreStageIndex`, and a new server module `NestCoreStages` that swaps the live
    core's parts for a stage's. It runs from the core's `HealthChanged` handler, after the guards'
    wake and guarded, so a failed swap only keeps the old look. `NestStatus` shows `stage=`.
  - The buried-spawn bug (parked 2026-11-20) is fixed. The Rifle guard and reinforcements spawn
    `NestConfig.SPAWN.LIFT_STUDS` (4.5) over the ground found by a raycast under the socket. The
    tallest root over its feet that can land there is the Rifle Alien's 3.91.
  - Init warns if the core template or a stage is missing.
- **Checks:**
  - **Offline:** the rules runner passes 60 suites with defaults, `--sites on` and `--probe off`.
    luau-lsp shows no errors in touched files; stylua is clean.
  - **Studio** (sites flag on for the check only, seed 104729, solo, level 4, `GoToSite:AlienNest`):
    - The Mound variant loaded, with the core at its socket.
    - The Rifle Alien stood `Running` on Slate instead of buried.
    - Stage 2 swapped in at 200 health and stage 3 at 100, the parts' offsets exact; a real hit
      still landed after the swap.
    - A reinforcement Sword Alien landed 2.6 s after the Rifle Alien's death and stood on the ground.
    - The player then died to the woken guards, ending the run.
    - No errors from these systems.
  - **Review:** a fresh subagent found no blockers. Fixed:
    - the guards now wake before the swap, which is guarded and retried if it fails;
    - the handler also checks the live Health (deferred signals);
    - Init warns about a missing core template;
    - a non-Archivable stage part is refused;
    - the brief's "copy what's attached to Head" step is corrected (nothing needs copying).

    The fixes were checked offline (tests, types), not in Studio again.
- **Status:** done and committed, not pushed. Both phase-2 flags stay off.
- **Not checked:** how the stages and the health bar look on a rendering client (locked screen); the
  core's death after a swap (the run ended first); walking up the mound; a phone; two players.
- **Noticed, not caused by this:** `rbxassetid://76684861582177` logged "Asset content
  representation is being generated" during Play. Nothing in Edit or `src/` references it; it may
  be a fresh upload still processing (verify).
- **Next steps:**
  - the Lava Tube and shuttle wreck: the human uploads them, the asset session installs them, then
    they get wired here when the human says to merge;
  - the core's destroy effect (the cup is empty after it dies) and the other effects;
  - the sound picks;
  - a phone measurement of the Nest fight;
  - then flags on and the acceptance pass.

## 2026-11-21 - Claude (side session) - Lava Tube repaired and installed; intro shuttle wreck installed

The human's last two generated models, cleaned, uploaded by the human and installed in the game
dev place in Edit (Rojo 34872 checked to serve the main checkout first). Branch
`claude/phase1-assets-34ae1f`. Briefs: [lava-tube.md](assets/lava-tube.md) and
[intro-shuttle-wreck.md](assets/intro-shuttle-wreck.md).

- **Lava Tube** (`ServerStorage.Assets.POIs.LavaTube_Main`, asset 137255899261242):
  - The generator made a cutaway (one wall and half the roof missing for 30 studs) with a 10-wide
    inside. The human chose "repair it here".
  - Closed by mirroring the intact half, and widened round the chamber. A new lining sized to the
    contract (14-wide tunnel, 18.5-wide chamber, floor at 1) is textured by baking the generator's
    own inner surfaces. `VentGlow` is a Neon crack on the end wall at x 3.
  - 6,339 triangles, 3 visual objects, 40 colliders (the budget), footprint 26 × 64 unchanged.
  - Only `Entrance_01` moved (z −28 to −24). The rocks clear the walls by 0.5–0.6.
  - A fresh reviewer found holes over the mouth arch, floor gaps at the flare, slots at the back
    and an unchecked CollisionFidelity step. All were fixed and the builder checks each one; a
    re-review confirmed them. The thin slits left (camera rays only) and the outside push-in are in
    the brief.
- **Shuttle wreck** (`ReplicatedStorage.Shared.Assets.Cinematics.RunIntro.ShuttleWreck_Selene12`,
  asset 74818331075137):
  - Welded, turned (torn end −Z), 5 studs long for the near stage.
  - Attachments `Trail`, `EngineLeft`, `EngineRight`.
  - The reviewer showed the intro camera sees it end-on from the engines, so the brief's wiring
    notes keep the sky-stage fire trail, put the light at `EngineLeft`, keep the size at 5 or more,
    and preload it.
- **Tools:** `build_tube.py`, `render_tube.py`, `build_tube_install_spec.py`,
  `install_lava_tube.luau`, `build_wreck.py`, `render_wreck.py`, `build_wreck_install_spec.py`,
  `install_shuttle_wreck.luau`, and uploader targets. Both installers now stage the model and wait
  for CollisionFidelity Box before swapping.
- **Not changed:** game code, config or flags.
- **Status:** done, ready for implementation (wiring is the main session's).
- **Open (verify):** both are unseen in Play. The tube: game light, phone, walking it. The wreck: in
  the shot.
- **Next (this session):** the six exploration effects ([exploration-effects.md](assets/exploration-effects.md)).

### Sounds wired, the Lava Tube and the intro wreck merged and wired (2026-11-21, Claude, main session)

- **Asked:** the human's ten sound picks, "Done, wire them", then "once you finish this, continue
  working through everything else".
- **Sounds** (53025cf, d82ef79):
  - The picks were recorded in the manifest.
  - The human uploaded them; the first run failed with HTTP 401 (an invalid key in that shell) and
    the second worked.
  - The IDs are in `SoundCueConfig`. Volumes are unheard.
- **Merged** the asset branch (97e352f): `LavaTube_Main` (9a3ede4) and `ShuttleWreck_Selene12`
  (4eff996). The conflicts in this log and in uploaded-assets.json were resolved by keeping both
  sides.
- **Lava Tube:** no code change ([LavaTubeSystem](systems/LavaTubeSystem.md#the-authored-tube-2026-11-21)).
  `ASSET_SET_VERSION` stays 10. The Play check (sites flag on locally):
  - variant `Main`, 6 rocks and the cache;
  - standing inside the mouth and mid-run;
  - the air pocket's refill fired once.
- **Intro wreck** ([RunIntro](systems/RunIntro.md#the-falling-wreck-2026-11-21)):
  - `RunIntroEffects` drops the authored wreck instead of the Neon ball (`SKY_STAGE.WRECK`). It
    falls back to the ball if the template is missing.
  - Found in Play: the template's pivot carries a 90° import turn, so the code places it by its
    hull's frame. The asset session was told twice; the template still has it.
  - The glow moved to `EngineLeft` on the asset session's note.
  - Checked on a Play client: the rotation matches the ship and the torn end leads.
  - Review: a fresh subagent found no bugs; its three nits were fixed. The hull-frame change came
    after the review and was checked in Play.
- **Nest core's death after a damage-stage swap:** checked in Play. Every part hid, the Crimson
  cache spawned, the relief was set, the rocks went quiet and the body was removed.
- **Status:** committed, not pushed. Both phase-2 flags stay off.
- **Not checked:**
  - the whole intro on screen (locked screen);
  - the tube's three re-review colliders, installed after the tube's check;
  - the sounds in Play;
  - a phone.
- **In progress elsewhere:** the asset session is building the six effects (dust wisp, eruption
  burst, dust trail, bulge, core hit/destroy, vent air); the main session wires them.
- **Next steps:**
  - wire the effects;
  - the acceptance pass with the flags on;
  - then ask the human about turning the flags on for good.
- **Waiting on the human:** the two tape texts, the `ui_type_tick` and `player_hurt` picks, the
  leftover blank sounds, the phone frame-rate check, the day-night look review.

### The exploration effects wired (2026-11-21, Claude, main session)

- **Asked:** "continue working through everything else". The asset session built seven VFX
  templates in Studio; their brief comes with its branch (85770a5, merged next).
- **Wired:**
  - **Burrower** ([BurrowerSystem](systems/BurrowerSystem.md#the-effects-wired-2026-11-21)): the
    wisp, the bulge, the eruption, and the trail. The code-built dust and its config are gone.
  - **Nest core** ([NestSystem](systems/NestSystem.md#the-cores-hit-and-destroy-effects-2026-11-21)):
    hit and destroy in place of the ichor.
  - **Lava Tube vent** ([LavaTubeSystem](systems/LavaTubeSystem.md#the-vents-air-2026-11-21)): its air,
    run alongside the hiss.
- **Found in Play and fixed:** the first eruption after a rock is hit never played, the old dust and
  the erupt sound included. The model is born erupting, and its root streams in after the model.
  First looks at Surfacing and Erupting now play, after waiting up to 1 s for the root.
- **Polish** from the asset session's reviewer and this session's review:
  - the trail is freed 1.4 s after it ends;
  - the bulge and eruption are tilted to the slope;
  - the core's hit is pulled outside the orb and limited to one every 0.25 s;
  - the dead core stays 0.25 s for the destroy effect's implosion;
  - the vent's air goes off under the POI LOD;
  - the trail waits for a late root;
  - the new keys are validated, including that a dig plus the longest dive fits the trail's 10 s.
- **Wreck pivot:** the asset session reset it in the template (80302d9, merged next). The code
  places the wreck by its hull either way; the comments and docs were updated.
- **Checks:**
  - **Offline:** 60 suites with defaults, `--sites on` and `--probe off`; luau-lsp shows no errors in
    touched files.
  - **Studio** (sites flag on for the check only, seed 104729, solo, healed; client camera pinned
    at the Nest because the locked screen doesn't move it; a client listener logged each effect
    copy). It saw:
    - the wisp at an occupied rock;
    - the bulge at the windup, then the first eruption, after the fix;
    - a dive's trail, bulge and eruption;
    - both Nest guards' bulge and eruption;
    - NestCoreHit on two hits and NestCoreDestroy on the kill;
    - the vent's three emitters on, then off after the refill.

    No warnings. The polish came after the Studio runs and was checked offline only.
  - **Review:** a fresh subagent found no blockers; its points are fixed (above).
- **Status:** committed, not pushed. Both phase-2 flags stay off.
- **Not checked:**
  - how any effect looks: no frame was seen by either session (locked screen);
  - a phone;
  - Performance Mode;
  - two players.
- **Next steps:**
  - merge the asset branch's last two commits;
  - the acceptance pass with the flags on;
  - then ask the human about turning the flags on.

## 2026-11-21 - Claude (side session) - Exploration effects built as VFX templates

The six exploration phase 2 effects (seven templates) built in the game dev place in Edit, in
`ReplicatedStorage.Shared.Assets.VFX`, for `Shared.Modules.VFXEmit`. Branch
`claude/phase1-assets-34ae1f`. Brief and wiring notes:
[exploration-effects.md](assets/exploration-effects.md).

- **Templates:** `BurrowerRockWisp`, `BurrowerEruption`, `BurrowerTrail`, `BurrowerBulge`,
  `NestCoreHit`, `NestCoreDestroy` and `LavaTubeVentAir`. They reuse the raid landing's uploaded
  textures, so there were no new uploads.
- **Build script:** `assets/vfx/ExplorationFX/build_exploration_fx.luau`, run through
  `execute_luau`; it replaces each template by name.
- **Checks:** each template played once through `VFXEmit.play` on a temporary stage, which was
  removed afterwards. There were no VFXEmit warnings, and the counts, durations and `ImpactTime`
  values are in the brief. The bulge's 1.6 s `EffectDuration` was dropped, because it would have
  cut off live dust. The vent became a held effect, because VFXEmit stops everything at 30 s.
- **Not seen:** `screen_capture` timed out (the PC was locked), so no frame of any effect has been
  looked at.
- **Review:** a fresh Claude reviewer found no API misuse. Its template fixes are applied in the
  script and the place: ZOffsets in front of the core's opaque orb, glows that no longer sink into
  walls, the bulge's cracks fading out fully, and a smaller, lower destroy ring. Its wiring points
  are in the brief and were sent to the main session.
- **Not changed here:** game code, config or flags. The main session wired the templates in its
  own checkout (its message, 2026-11-21).
- **Shuttle wreck pivot:** the main session's Play check found `ShuttleWreck_Selene12`'s
  `Hull.PivotOffset` turned −90° about X, so the wreck fell on its side. It was reset to identity in
  place and re-read. `install_shuttle_wreck.luau` now re-sets it after the CollisionFidelity wait
  and fails if the pivot or an attachment is off (`spec.pivot` in the spec).
- **Status:** built, reviewed and checked headless; unapproved.
- **Next:**
  - the human watches each effect at full speed in a playtest, and on a phone;
  - the main session checks its wiring against the brief's updated wiring notes.
- **Open:**
  - the Nest core's damage glow is not made;
  - texture loading was not re-checked this session, because `PreloadAsync` hung (verify).

### Exploration phase 2: the acceptance pass (2026-11-21, Claude, main session)

- **Asked:** "continue working through everything else".
- **Done:** a subagent mapped the spec's 12 acceptance checks to existing evidence. One Studio
  session with both flags on (for the check only, reverted) then closed the solo gaps:
  - rocks only in level-3 bands;
  - the run-away dig;
  - the full budget;
  - the guards waking at 18 studs without a hit;
  - reinforcements stopping at 6/6;
  - the core's death clearing 12 occupied rocks;
  - a real walk through the authored tube;
  - a clean console.

  Results and the table are in the spec,
  [Acceptance pass](specs/exploration-phase-2.md#acceptance-pass-2026-11-21).
- **Status:** committed, not pushed. Both flags stay off.
- **Left for the human:**
  - a phone playtest with the flags on: looks, sounds, touch, the camera in the tube, frame rate;
  - two players;
  - quest and Index credit from a real Burrower kill;
  - the decision to turn the flags on.

  Also still open: the two tape texts, the `ui_type_tick` and `player_hurt` picks, the leftover blank
  sounds, the day-night look review.
- **Not covered by a debug command:** a real pickaxe hit (`TriggerBurrower` skips
  `MiningSystem.OnNodeHit`) and a player-credited enemy kill. Small debug commands would close
  both if wanted.

### Playtest bugs before publishing (2026-11-21, Claude, main session)

- **Asked:** the human playtested and reported: the terrain looks messed up; the Store Ore card
  starts at 1/2 because of the bracelet's food; the player sometimes walks in place while
  standing still; infinite mode's intro talks about a relief ship; the raid cutscene's banner and
  the aliens' arrival take too long. Also: what's left before publishing.
- **Terrain:** not found to be a generator change. The terrain code is unchanged since the last
  push (ea05eb3) apart from phase-2 code behind the off flag. What did change: this session left
  `Workspace.GameMap.WorldSeedOverride = 104729` in the dev place, so every Studio Play built the
  same map. Removed (it only applies in Studio). On that seed a long dark straight-edged strip
  runs north from spawn toward the crashed lander. It isn't a raid corridor (routes rebuilt from
  the manifest), a part, or a shadow from any visible part (ray-box test toward the sun); with
  every part hidden a faint terrain outline stays. Screenshots went to the human; waiting on
  whether that's what they meant (verify).
- **Fixed:**
  - Store Ore counts mined ore only: `SackOreCount` and `SackFuelCount`
    ([SackSystem](systems/SackSystem.md#ore-and-fuel-counts-2026-11-21),
    [FoundationUIController](systems/FoundationUIController.md#store-ore-counts-ore-only-2026-11-21)).
  - Walk in place: not reproduced; the idle repair now retries and no longer fights a slow walk
    ([PlayerAnimationController](systems/PlayerAnimationController.md#idle-repair-retries-2026-11-21)).
  - Infinite intro: caption 4 replaced in infinite runs
    ([RunIntro](systems/RunIntro.md#infinite-runs-drop-the-relief-ship-line-2026-11-21)).
  - Raid cutscene: 8.6 s → 4.85 s (first contact 10.25 s → 4.85 s), banner hold 4 → 3 s
    ([RaidCutsceneSystem](systems/RaidCutsceneSystem.md#shorter-raid-cutscene-2026-11-21)).
- **Checks:** all 60 rules suites; `run-day-one-lessons-tests.mjs`; in Studio
  `PlayerMovementRulesTests` (26), a forced stale walk repaired twice, the infinite caption shown
  in an infinite run, the new sack attributes published, no new console warnings. luau-lsp shows
  no errors in touched lines. Review (a fresh subagent): the first-contact raid still padded about
  1.9 s of empty ground (fixed: `RAIDS.DROP_LEAD_SECONDS` 0.35, equal to the cutscene's prep lead);
  holding a phone thumbstick while anchored might flicker walk/idle (verify on a phone).
- **Status:** committed as four commits, not pushed. Phase-2 flags still off.
- **Not checked:** the ore card from a real bracelet plus ration (no debug command gives the
  bracelet); the cutscene's feel (Studio fast mode has its own timings, screen locked); the
  human's walk-in-place case.
- **Next steps:** the human's answer on the terrain strip; a playtest of the four fixes; the
  publish list (flags on or off, tape texts if on, the unowned change in
  `WorldItemReleaseRulesTests.luau`, publish both places together).

### Analytics checked against Roblox's docs, four fixes (2026-11-21, Claude, side session)

- **Asked:** what's left before release for analytics and Creator Hub; then "Yes, check them"
  (the `AnalyticsService` calls against the API reference); then "Yes, fix them".
- **Checked:** every call against Roblox's API reference and analytics guides from the
  official `Roblox/creator-docs` repo (commit `a23352b`). Argument order and types were right
  everywhere. Notes: [RunAnalyticsSystem](systems/RunAnalyticsSystem.md#api-check-and-fixes-2026-11-21).
- **Fixed:**
  - Older direct calls used field keys Roblox drops silently (`status`, `result`, `marker`,
    `outcome`, `store`, `setting`); they now use `CustomField01`. Most visible:
    `ProfileLoadMilliseconds` can now split `Ready` from `Failed`.
  - Funnel filters use only the first step's fields, so the intro's Skipped/Watched on
    onboarding step 5 never reached a chart. New custom event `IntroFinished`.
  - `Shop` funnel renumbered to 1 Prompted, 2 Granted. A receipt and its prompt are matched
    per product id, in either order, within `FUNNELS.Shop.MATCH_SECONDS` (the prompt closes
    after the player taps OK, usually after the receipt). Bought passes now log step 2; gift
    receipts count as grants. `ShopSystem.OnPurchaseGranted` now passes the product id.
  - `ClassShop` funnel and `ClassShopSystem.OnClassBought` removed (only step 3 was ever
    logged). Class buys still show as Coins sinks.
- **Checks:** analytics suites 150 + 65, `ShopReceiptsTests` 93, class-shop profile tests
  73, 71 of 72 runners. `run-grinder-tests.mjs` fails in `CorpseRestore`, sliced from
  `EnemySystem.luau`; nothing this change touched (it reads EnemySystem, GrinderSystem,
  SackSystem, WorldItemSystem). luau-lsp: nothing new in the changed files.
- **Review** (a fresh Claude subagent): no blockers. Fixed: one matching slot per player lost
  overlapping purchases (now per product); a grant after the player left kept their `Player`.
  Left (analytics accuracy only, listed in the system note): a gift confirmed on Roblox's
  receipt retry fires no grant (receipt-path fix, also restores the buyer's "Sent" notice); a
  receipt run twice at once can log two grants.
- **Status:** committed, not pushed. Nothing run in Studio or on a published server.
- **Next steps:** the Creator Hub list from this session's first answer (live build state and
  "Exclude from recommendations", Audience > Reach, Plus status before the next publish,
  questionnaire, test universe), then the spec's acceptance checks with "View Events",
  including one real product, one pass and one gift purchase to see the Shop funnel complete
  once each.
- **Open:** whether the live build still sends `MoonRunOpeningV3` (funnel slots 7 of 10 if
  so); the grinder runner's `CorpseRestore` slice needs updating for the 2026-11-20
  EnemySystem changes (separate fix).

### Lobby: same-zone cooldown and far exits (2026-11-21, Claude, main session)

- **Asked:** "make it so that there is a cooldown between joining the same queue zone and also
  when you leave / disband a party, spawn them from further away. Also ensure that edge cases are
  accounted for such as leaving the game when in a solo party, etc."
- **Done:** [LobbyPartyQueueSystem](systems/LobbyPartyQueueSystem.md#same-zone-cooldown-and-far-exits-2026-11-21):
  a 5 s same-zone cooldown for whoever cancels, leaves, disbands or is kicked; far, checked release
  spots (16 studs out, level floor, clear path, standing room, clear of zones, spread for a group);
  leaving the game cleans up without moving or blocking the leaver.
- **Checks:** 127 offline queue checks; lobby Play on all six zones; a solo party kicked
  mid-countdown; luau-lsp clean; a fresh-subagent review, its points fixed.
- **Status:** committed, not pushed. The lobby place must be republished to ship it.
- **Not checked:** two or more real players; a phone.

### Bigger chunks; raids every 3 days with more corpse fuel (2026-11-21, Claude, main session)

- **Asked:** "can you make chunks bigger than fragments?"; raids are still too often, how to handle
  it; then "Yes, both" to raids every 3 days with corpse fuel raised 1.5x.
- **Chunks:** metal chunk templates were smaller than fragments; `MINING.PICKUP_SCALE` scales metal
  chunks 1.6x at spawn ([WorldItemSystem](systems/WorldItemSystem.md#chunks-bigger-than-fragments-2026-11-21)).
  Committed separately.
- **Raids:** `CYCLES_PER_RAID` 2 -> 3 ([RaidDirector](systems/RaidDirector.md#raids-every-3-days-2026-11-21)).
  Corpses credit 1.5x more, except the Brute, kept at 52.5 so coal still beats every corpse (the
  human's 2026-11-06 rule; flagged to them)
  ([ShieldGenerator](systems/ShieldGenerator.md#corpse-fuel-credit-2026-11-21)).
- **Checks:** 60 rules suites; RaidCadenceRulesTests; fuel, HUD copy and onboarding runners; Studio:
  the third day change started the first recurring raid. luau-lsp: nothing new. Review (a fresh
  subagent, full tier): fixed the grinder test's bracelet-feed expectation (unrunnable until that
  runner's `CorpseRestore` slice is fixed in its own session), added a fuel-cell credit case and
  per-type validation. Its design note: Burrower and Nest corpses get the 1.5x without fewer of
  them; raid Brutes bring less per minute.
- **Also:** reviews are now sized to the risk (none, quick or full; `CLAUDE.md`, human: "Yes,
  tiered"), committed separately.
- **Status:** committed, not pushed.
- **Not checked:** fuel balance over a real run (whether the generator keeps up at levels 3-4); a
  real chunk dropped by a mined node.

### Grinder runner: corpse-restore stub (2026-11-21, Claude, side session)

- **Asked:** make `node tools/bug-reports/run-grinder-tests.mjs` pass again; it died in the
  corpse-restore case with `attempt to call a nil value`.
- **Cause:** 58ed3a6 (Burrower death clip) made `restoreStoredCorpse` call `holdDeathPose(record)`
  after a successful registration. The runner's `CorpseRestore` slice already includes that line;
  the test's sandbox had no `holdDeathPose`, so it was nil. EnemySystem behaviour is unchanged.
- **Done:** `tools/bug-reports/grinder-tests.luau` stubs `holdDeathPose` with a counter and checks
  it runs once for each of the three successful restores (drop, spill, feed) and never for the
  three refused ones. A mutant without the call fails that check.
- **Checks:** grinder runner passes (26 restore assertions); all 72 `tools/*/run-*.mjs` runners pass.
- **Status:** committed, not pushed.

### Shop receipts: callbacks on Roblox's retry (2026-11-21, Claude, side session)

- **Asked** (from the analytics session): fix the gap its reviewer found. A gift receipt
  retried after its first save confirm timed out fired no callback, so the buyer got no "Sent"
  or "Returned" notice and the `Shop` funnel never logged step 2.
- **Found:** the saved receipt can't tell a sent gift from a returned one (`RecordGiftSent` and
  `ReturnGift` both only add the PurchaseId and clear `SendingGifts[id]`). Also, a timed-out
  save usually lands later, so the retry stops at the `hasSavedMarker` early return, which fired
  no callback for products either. Asked before changing receipt code; the user chose "In-memory
  map, both" (relayed by the analytics session).
- **Done:** [LobbyShopSystem](systems/LobbyShopSystem.md#callbacks-on-a-retry-2026-11-21).
  `ShopReceipts` keeps a per-server `unannounced` table (PurchaseId → the grant that landed,
  the gift's recipient, or the returned gift's outcome), written when the receipt is applied,
  taken after a confirmed save on the normal path, in `confirmEarlier` and at the early return,
  and dropped on `PlayerRemoving` (never written for a buyer who left mid-receipt). Each
  callback fires once, so overlapping calls no longer fire `onGrant` twice, and a retry's notice
  shows what landed rather than the config grant. No saved data changed; granting and sending
  are still guarded only by the receipt record.
- **Checks:** `ShopReceiptsTests` 158 (was 93; retried gift sent, returned and returned-pass,
  each with the save not landed and landed late; overlapping gift calls through the send path;
  a capped grant's retry; a throwing callback; a late save found in a new server; a buyer who
  left; once-only notices in the existing cases), `AnalyticsLobbyTests` 65; 71 of 72 runners,
  the same as before the change (`run-grinder-tests.mjs` already failed). luau-lsp with the game
  and lobby sourcemaps: nothing in the changed files or their callers. StyLua clean for the
  changed files; `WorldItemReleaseRulesTests.luau` was already unformatted and belongs to another
  session's work.
- **Review** (a fresh Claude subagent): no blockers. Fixed: an entry written after its buyer
  left was never cleared. Added the tests it asked for (the capped retry, the throwing callback,
  the new-server late save, the gift overlap through the send path).
- **Status:** committed on `claude/beautiful-mclaren-bd5076`, not pushed. Nothing run in Studio.
- **Limit:** Roblox's docs say a `NotProcessedYet` receipt is retried only on the buyer's rejoin
  or next developer-product purchase, with no timed retry. So the notice and funnel step 2 come
  at their next purchase in the same server; after a rejoin, a server close, or with no further
  purchase they're still missing (as before; nothing is granted twice).
- **Next steps (proposal, not built):** announce when a timed-out save lands, by watching for the
  receipt's marker after the confirm times out, so the common case gets its notice without a
  second purchase. Purchase-receipt code, so the user decides.

### Infinite mode's day-100 texts; asset 203785492 traced (2026-11-21, Claude, main session)

- **Asked:** "what's actually left before publish and I start ads?" (answered in chat: the
  phase-2 flag decision and tape texts, a phone playtest of today's changes, the terrain answer, a
  data and purchase test in a test universe, the lobby Index button, the unowned
  `WorldItemReleaseRulesTests.luau` change, publishing both places; then for ads Audience > Reach
  and the Highly Engaged threshold, the creator requirements and questionnaire, store assets,
  analytics checks, and small Engagement-first spending, from `~/roblox-kb` 06 and 08). Then
  "Yes, fix both".
- **Done:** infinite runs' loading tip, guide section 7 and goal line no longer promise a day-100
  win ([RunIntro](systems/RunIntro.md#infinite-runs-the-other-day-100-texts-2026-11-21)).
- **Asset 203785492:** Roblox says it is "Pop Close Sound", an audio asset from 2015 (looked up
  with `MarketplaceService:GetProductInfo`). Not in the repo (`git grep`), not in either place's
  scripts (`script_grep`), Sounds or saved instances, and not on any instance a script can reach in
  a running game, the player's character and avatar description included. It fires at client
  start in both places, which points at a Studio plugin (Workspace carries `rodeoStudioId`
  attributes from one). Not fixable in the game; (verify) that a live server's Developer Console
  (F9) doesn't show it.
- **Status:** committed, not pushed.

### Exploration phase 2 switched on (2026-11-21, Claude, main session)

- **Asked:** "Yes, turn them on" (both phase-2 flags, before publishing).
- **Done:** `SITES_ENABLED` and `BurrowerConfig.ENABLED` on; `BurrowerRulesTests` now expects the
  ambush on. Notes: [spec](specs/exploration-phase-2.md#flags-on-2026-11-21).
- **Checks:** 60 rules suites; a Studio run with 19 sites. No review (a config flag backed by
  tests; the features had their acceptance pass with the flags on).
- **Found:** seed 1552995159 fails resource allocation in Studio with the sites on or off and the
  world recovers on a fallback seed (about 30 s to playable). Pre-existing, logged in the spec.
- **Status:** committed, not pushed. Next: the lobby Index button and bigger Quests and Settings
  screens (human, chat).

### Lobby: Index button and bigger Quests and Settings (2026-11-21, Claude, main session)

- **Asked:** "there's no index button at the moment in the lobby. Add one. Also scale up the quest
  and settings UI for the lobby."
- **Done:** an Index button copied from the artist's Quest button, the column fitted to five
  buttons at 80% size, and the Index's code screen built beside the artist's HUD
  ([LobbyHUDController](systems/LobbyHUDController.md#the-index-button-2026-11-21),
  [IndexSystem](systems/IndexSystem.md#the-lobby-button-and-screen-with-the-artists-hud-2026-11-21)).
  QuestsF and SettingsF 1.3x ([LobbyQuestSystem](systems/LobbyQuestSystem.md#bigger-panel-2026-11-21),
  [LobbySettings](systems/LobbySettings.md#bigger-panel-2026-11-21)).
- **Note:** the AGENTS.md UI rule leaves layout to the artist; the human asked for these directly.
  The artist may want to restyle the button (a colour icon) or the column.
- **Also:** the artist's HUD hides while the Index is open (a `LobbyIndexOpen` player attribute,
  the same pattern as the class menu). The side column showed through the dim and the gear
  overlapped the Index's Close button. The dim already blocked taps; an earlier reading said
  Settings opened through it, but it checked `SettingsF.Visible`, which stays true, instead of
  `LobbySettingsUI.Enabled`.
- **Checks:** IndexControllerTests and IndexRulesTests; all 60 rules suites; luau-lsp clean. Lobby
  Play in Studio on desktop, a Galaxy A06 (705 x 339) and an iPad Air (1178 x 819): the five buttons
  are clear of the coins and the 1.3x panels fit. Two quick reviews (Sonnet): the main change, then
  the HUD hide.
- **Status:** committed, not pushed. The lobby place must be republished.

### Pre-publish smoke run and the Lava Tube rock fix (2026-11-21, Claude, main session)

- **Asked:** "is the game place good to publish too? the phase 2 stuff is turned on right", then
  "Yes, fix it".
- **Checked:** `ExplorationPhase2Config.SITES_ENABLED` and `BurrowerConfig.ENABLED` are true, and
  the game Studio's synced source matches this checkout (Rojo 7.7.1 on 34872 serving
  `default.project.json` here). A solo fast-mode run on seed 350273735 reached day 1 with
  NestSystem, LavaTubeSystem and BurrowerSystem running and no errors. `AddFuel` to level 3 opened
  the tube and spawned its cache.
- **Found and fixed:** only 3 of the tube's 6 rocks appeared, and the missing three warned on every
  5-second retry. Terrain poked above the floor collider and tilted their snap
  ([OreSpawner](systems/OreSpawner.md#site-rocks-snap-to-the-floor-not-terrain-2026-11-21)). After
  the fix the same seed reads `rocks=6/6`, all rocks upright on the floor, with no warnings.
- **Seen, not changed:** `[OutcropSystem] Region 1: fitted 0/6 supply caches` on this seed; a
  client `WaitForChild("GameHUD")` infinite-yield warning on the slower of the two runs (map ready
  at 24.6 s; the HUD did arrive); the known missing audio (emergency alarm, `MOTION_PING`,
  `ALIEN_SCREECH`).
- **Checks:** luau-lsp clean on OreSpawner; Studio re-run on the failing seed; quick review
  (Sonnet). There is no offline test for OreSpawner placement.
- **Status:** committed, not pushed. The game place must be republished, together with the lobby.

### Playtest batch: bug fixes and a plan for the design items (2026-11-21, Claude, main session)

- **Asked** (chat, played on mobile): about 18 items; see the
  [plan](specs/playtest-2026-11-21-plan.md) for the ones that need a decision.
- **Fixed in code:**
  - Oxygen: sprinting no longer drains faster; tanks 120/210/360 ([Oxygen](systems/Oxygen.md)).
  - Alien damage about 40% lower ([EnemySystem](systems/EnemySystem.md)).
  - Generator roof: an invisible blocker column, so nobody can stand on it out of melee reach
    ([ShieldGenerator](systems/ShieldGenerator.md)).
  - The goal line and other guidance hide from the raid cutscene on (`OpeningCueArbiter.IsRaidThreat`
    adds Cinematic and Warning).
  - Lobby queue: the cooldown walls the zone off on the player's client instead of teleporting them
    ([LobbyPartyQueueSystem](systems/LobbyPartyQueueSystem.md)).
  - Lobby sprint icon: the game's approved icon, not the one with the extra arm
    ([LobbySprintSystem](systems/LobbySprintSystem.md)).
  - Index: alien meshes rebuilt at lobby start (they drew at 100x); ore models turned, the metals
    shown as their node rock with a coloured vein; the phone tab row no longer covers the entry
    panel ([IndexSystem](systems/IndexSystem.md)).
  - Mobile action buttons: the "white text" was a load-order race; buttons now pick up the artist's
    template when the HUD arrives ([HUDController](systems/HUDController.md)).
- **Plan, waiting for approval:** fixed raid days (14 raids), less first-five-minutes text, a skip
  tutorial button, a colour restyle of the mobile buttons, the lobby Expedition Ended screen restyle,
  cutscene music, and two questions (hammer-only repair, the ores).
- **Checks:** all 60 rules suites; OpeningCueArbiterTests, UpgradeCatalog, ExpeditionIntegration,
  Burrower, WorldItemInfo, IndexController and IndexRules; onboarding runners; touch button runners;
  lobby queue tests (135); luau-lsp clean on the changed files (the older ShieldGenerator,
  MobileActionButton and OpeningCueArbiterTests errors it prints aren't from this batch). Studio,
  after a restart of both: seed 350273735's digest unchanged; the generator blocker in the opening and
  the run; the queue wall end to end; the Index on desktop and a Galaxy A06 (aliens, ores, tapes); the
  touch-button restyle. A full review (default model) and a quick review of its fixes.
- **Not verified:** EnemyCombatTests and MapGenerationTests (engine-only) weren't run; the lobby
  sprint icon on a phone wasn't looked at; how the human climbed the generator wasn't reproduced.
- **Status:** committed, not pushed.

### Raids on fixed days (2026-11-21, Claude, main session)

- **Asked:** approved the plan's fixed raid days ("Yes").
- **Done:** recurring raids on days 4, 9, 15, 20, 27, 35, 43, 50, 60, 70, 78, 85, 92 and 98, and every
  5 days past day 100 in infinite runs (`RAIDS.RECURRING_SCHEDULE`, new shared
  `RaidScheduleRules`). A rescue never skips a raid: a change that passes two raid days raids for the
  first and the next change for the second (the plan's rule; the full review caught a first version
  that dropped the second). Meteor showers avoid the new raid changes; the Day 1 raid payoff names the
  next raid's day ([RaidDirector](systems/RaidDirector.md#raids-on-fixed-days-2026-11-21)).
- **Also:** the HUD responsive test stub gained `RUN.MODES` (it broke with `6d01594`'s infinite guide
  page); the survival fixture bundles RaidScheduleRules.
- **Checks:** all 60 rules suites (RaidCadenceRulesTests 72, MeteorShowerRulesTests,
  StudioDebugCommandRulesTests); onboarding verify; HUD runners (notification sources 547, responsive
  87); luau-lsp clean. Studio: day 1 → next raid day 4, the change to day 4 started
  NightRaid1_Scouts, then next day 9. A full review (default model); its fixes are in.
- **Open:** many delivered astronauts mean a raid on most day changes (still at most 14 a run; due
  raids are dropped when day 100 arrives); in infinite runs past day 100 with 5+ astronauts every
  change raids. The payoff's day can be a day or two early with rescues. Raid sizes not retuned.
- **Status:** committed, not pushed.

### Less text in the first five minutes (2026-11-21, Claude, main session)

- **Asked:** "Less early text" (the plan's item 2).
- **Done:** two pills on screen (was three), and a shown notice keeps its place when a problem
  arrives; while a new player's Day 1 lessons run (Guide Me on, through day 3) discovery, Index and
  refine pills are held back (`HUDNotifications.SetQuietMode`); six of the eight lesson payoffs show
  no text and wait 2.5 s instead of 4; a plain day banner reads just
  "Day N"; the intro has five captions instead of eight; the unused `EMERGENCY_TRANSMISSION` config
  is gone ([HUDController](systems/HUDController.md#less-text-in-the-first-five-minutes-2026-11-21),
  [RunIntro](systems/RunIntro.md#five-captions-2026-11-21)).
- **Checks:** all 60 rules suites; every HUD and onboarding runner (notification stack 361,
  notification sources 512, banner 172,875, lessons hook 46); onboarding verify; luau-lsp clean on the
  changed files (older EasingStyle and line-133 errors aside). Studio: the day-2 banner has no subtitle
  row; a raid banner keeps its subtitle.
- **Review:** full (default model). It found quiet mode could stick on (Guide Me off, or a lesson
  waiting on a craft), one pill at a time hid the lesson card, a problem could push a pill off
  mid-read, the 1.5 s gap cut the generator camera reveal short, and the first caption leaned on a
  cut line. All fixed: quiet needs Guide Me on and the save known and ends after day 3; quiet only
  filters finds (dropped from the plan); shown notices keep their place; 2.5 s; caption rewritten.
- **Not verified:** quiet mode in Studio (the dev profile has the lessons done; the offline stack and
  hook tests cover it), and the five-caption intro by eye.
- **Status:** committed, not pushed.

### Skip tutorial (2026-11-21, Claude, main session)

- **Asked:** "Skip tutorial button" (the plan's item 3). Asked to choose, the human picked "Skipped
  status, as planned" over a reversible saved setting, and the label "Tutorial".
- **Done:** a Tutorial On/Off row in both Settings panels, copied from the artist's hidden Template
  row ([skip-tutorial](specs/skip-tutorial.md)).
  - Off asks first: "Lose 50 StarDust?" (or "Skip the Tutorial?" once paid), and Off reads YES.
    A second tap within 4 s skips.
  - The skip is a new command, `SkipTutorial` (8), on both servers. It saves `Status = "Skipped"`
    and forfeits an unpaid reward, but pays one First Contact already earned.
  - The client hides guidance through `GuidanceEnabled` (`TutorialSkipClient`). In a run, On/Off
    turns hints back on or off for that server only; the lobby row reads "Tutorial Skipped".
  - Also fixed: First Contact after a skip used to save under a marker that could never confirm
    (an endless retry).
  - Notes: [TutorialProgressSystem](systems/TutorialProgressSystem.md#skip-tutorial-2026-11-21),
    [LobbyTutorialStatusSystem](systems/LobbyTutorialStatusSystem.md#skip-tutorial-2026-11-21),
    [LobbySettings](systems/LobbySettings.md#tutorial-row-2026-11-21),
    [HUDController](systems/HUDController.md#settings-tutorial-row-2026-11-21),
    [PlayerDataSystem](systems/PlayerDataSystem.md#tutorial-skip-2026-11-21).
- **Checks:**
  - Offline: all 61 rules suites (new TutorialSkipRulesTests), every HUD and onboarding runner
    (panels 566), the profile tests (new skip cases), onboarding verify; luau-lsp clean on the
    changed files.
  - Studio (mock profile store, nothing persists): game place on desktop and Galaxy A06 — the
    confirm, YES, On, a skip mid-opening (the pickaxe pill and arrow hid), and First Contact after a
    skip (save confirmed, no StarDust). Lobby on the Galaxy A06: Off → YES → "Tutorial Skipped".
- **Review:** full (default model), with no blocking bugs. Its fixes:
  - the opening's oxygen easing now stays for a skipped player until First Contact;
  - onboarding exit analytics are counted once;
  - a skip the server never marks gives up after three sends;
  - Off waits until the saved record is known;
  - First Contact after a skip has its own save marker;
  - an earned-but-unpaid reward is paid before a skip;
  - the lobby save loop is guarded.
  A quick review (Sonnet) checked those fixes and found the same marker gap on the offline First
  Contact message path (fixed).
- **Follow-up** (human: "Yes, allow it"): the Guide and Settings buttons now show through the
  playable opening (`HUDConfig` stage groups), so the Tutorial row can skip there. The Guide pulse
  still waits for the full HUD. Tests: panels 568, motion 100. Studio (Galaxy A06): Settings
  opened during Grab a Pickaxe and the skip worked. A quick review (Sonnet).
- **Open:**
  - Not verified in Studio: a later run after a skip (the mock store keeps nothing), so whether hints
    flash before the profile loads is unchecked.
  - The artist may want to restyle the copied row.
  - Take a DataStore snapshot before publishing.
- **Status:** committed, not pushed. Both places need republishing.

### Clock icons, no moon in the sky, no guidance from day 10 (2026-11-22, Claude, main session)

- **Asked** (chat, 2026-11-22):
  - "why is there a moon in the sky if we are on the moon lol";
  - "add a little moon signal next to clock if it's night and add a sun if it's day";
  - "also add a meteor shower symbol if there is a meteor shower";
  - "there should be no more guidance after they make it to day 10".
  - A beacon oxygen-zone request went to its own session (spec first).
- **Done:**
  - **Moon:** the authored Sky kept Roblox's default moon, which rises at night now that the
    clock moves. `NightSkyGFX` sets `MoonAngularSize` to `WorldLightingConfig.STARS.MOON_ANGULAR_SIZE`
    (0) ([WorldLightingSystem](systems/WorldLightingSystem.md#the-skys-moon-is-hidden-2026-11-22)).
    The lobby's Sky already draws no sun or moon (`CelestialBodiesShown` off).
  - **Clock icons:** `HUDClock` shows a sun or moon from `Lighting.ClockTime` and a meteor while
    the new Workspace boolean `MeteorShowerActive` (set by `MeteorShowerSystem`) is true. New colour
    icons from `color_icons.mjs`, uploaded through Studio's `upload_image`
    ([HUDController](systems/HUDController.md#clock-status-icons-2026-11-22)).
  - **Day 10:** `TutorialSkipClient` keeps `GuidanceEnabled` false from
    `TUTORIAL.GUIDANCE_ENDS_ON_DAY` (10); the Settings row reads "Tutorial Done" with both
    buttons inert ([HUDController](systems/HUDController.md#settings-no-guidance-from-day-10-2026-11-22)).
- **Checks:**
  - Offline: 61 rules suites (new `IsSunUp` and day-10 cases), every HUD runner (clock 172, panels
    575), every onboarding runner, onboarding verify and the profile tests; luau-lsp clean on the
    changed files.
  - Studio (game place): sun on day 1, sun and meteor during a debug shower, moon in a raid night;
    no moon in the sky at the moon's direction (it was there at size 11); day 9 guidance on, day 10
    off with "Mine Coal 0/3" gone and "Tutorial Done" in Settings; on the Galaxy A06 the icons sit
    beside the time at the digits' height.
- **Review:** quick (Sonnet), no blocking bugs. Fixed what it found:
  - the final-seconds tick (a UIScale on the time label) relaid the icons every frame; the layout
    now uses the label's own Position and Size, so the tick doesn't move them;
  - the HUD's arrival scale did the same for its quarter second; a size change now queues one
    layout 0.1 s later (`LAYOUT_DELAY_SECONDS`);
  - a skip pressed on day 9 could still resend after day 10; resends stop once guidance is over.
  Clock tests 172 after the fixes; Studio desktop showed the icons at the time line's height.
- **Notes:**
  - The game-place Studio crashed earlier (GPU "Device removed") and was reopened; the game Rojo
    server on 34872 had stopped and was restarted from this checkout (terminal tab "rojo game
    34872"), and the human reconnected the plugin.
  - Studio logged "ProfileStore: Roblox API services available - data will be saved" in this
    session, so the dev universe's saved data for the test account may now hold these test runs
    (day 10 reached by `JumpToDay`/`EndDay`).
  - The beacon session works in this same checkout; its files (oxygen, beacon, survival tests,
    `GameConfig`, the rules runner, `docs/00-index.md`) were left out of this commit.
- **Open:**
  - The three icons aren't approved by the human yet, and the UI artist may want to restyle or move
    the row.
  - The keyboard key hints on the left still show after day 10 (they aren't guidance; ask if they
    should go too).
- **Status:** committed, not pushed. The game place needs republishing.

### Beacon air zone: a finished beacon refills oxygen, and its column stays up (2026-11-22, Claude, side session)

- **Asked** (human, via the main session): "when you activate a beacon that area becomes a space to
  regain oxygen and the cool vfx that it shoots up stays like that forever". Spec first:
  [beacon-oxygen-zone](specs/beacon-oxygen-zone.md), approved "as written" (3 s to full like the
  dome, works with the generator down, 30 studs, never adds to the dome, the column at the beacon
  with site-mark beams unchanged, the shorter success notice).
- **Done:**
  - Oxygen has an air-zone registry (`Oxygen.SetAirZone`), cleared on every run state change, and a
    new player attribute `IsInsideAirZone`. Inside the dome or a zone, a tank refills at the faster
    source's rate; `IsInsideShield` still means the dome only
    ([Oxygen](systems/Oxygen.md#air-zones-2026-11-22)). Pure rules in the new `AirZoneRules`.
  - SignalBeaconSystem opens a zone at each success (after the rewards) and publishes an `Air_`
    Folder; `resetRun` removes both. The success notice now reads "SIGNAL SENT: AIR ON HERE. ..."
    ([SignalBeaconSystem](systems/SignalBeaconSystem.md#air-zone-and-column-2026-11-22)).
  - The client draws a faint ring at the air's edge and the new `BeaconAirColumn` effect (two Beams
    and one slow streak emitter, suppressed in Performance Mode) from the mast's tip, appearing at
    the success burst's peak. The refill sound plays inside a zone too.
  - `BeaconAirColumn` is built in the game place by
    [build_beacon_fx.luau](../assets/vfx/SignalBeacon/build_beacon_fx.luau). Its first values were
    too faint in a Play, so the core became an untextured line and the glow wider.
- **Checks:** all 62 rules suites (new AirZoneRulesTests 36; SignalBeaconRulesTests 354); the
  survival fixture (61: the real `updatePlayer` in a zone, plus `SetAirZone` and the clear); ambience
  85; HUD vitals 1016; luau-lsp clean on the changed files. Studio (game place, fast mode, Galaxy
  A06 emulation): zone opened, 5 → 45 oxygen in 3.3 s, drain at 40 studs, edges at 29/30.8 studs and
  18/22 studs up, refill with the generator in Critical, everything cleared when the run ended;
  the column and ring drawn on the client; no errors from the changed code.
- **Review:** full (default model): nothing serious. Fixed: the zone opens after the rewards, the
  height tolerance is validated against the ring, a stronger "removed zone" fixture case and new
  registry cases, the index line. The fixes had no second review (small and test-backed).
- **Not verified:** the look at full speed by eye (the human should look), the column appearing at
  the burst's peak, a late-joining second client, Performance Mode, the refill sound by ear, a real
  phone's frame rate.
- **Studio:** `BeaconAirColumn` exists only in the open game place until it is saved (Ctrl+S);
  rerun the build script if it is lost. The solo test player died to what looked like the lander's
  guard (an existing known issue), not oxygen.
- **Status:** committed, not pushed. The game place needs saving and republishing.

### Dev panel for the trailer maker (2026-11-22, Claude, main session)

- **Asked** (chat, 2026-11-22): "make a dev panel? The guy who is making a trailer for the game
  wants one since it would help him make the video easier. Include anything that would make it
  useful. Give it to only skardev21 for testing in the published game." Spec first:
  [dev-panel](specs/dev-panel.md), approved "as written" (crew rule, end screen at 0 rewards, no
  phone free camera, F8/F7/F6).
- **Done** ([DevPanel](systems/DevPanel.md)):
  - **Access:** a server-only allowlist (skardev21 = UserId 9868189322, looked up in Studio) sets
    `DevPanelAllowed`; Studio gives everyone the panel unless `DevPanelLiveRulesInStudio` is set.
    Every request is checked again: allowlist, rate limit, hostile-value validation, active run, and
    the crew rule over everyone connected plus the run's roster.
  - **Dev runs:** the first game-changing command marks the run; settlement shows the recap with 0
    StarDust and "DEV RUN - NOT SAVED" and saves nothing; Index, quests, tape coins, First Contact,
    tutorial steps and analytics skip too.
  - **Run tab** through the Studio debug hook's commands via the new `SubmitCommand` (acting on the
    sender); its helper gates on six systems moved to `DevAccess.CanUseDebugHelpers()` (fast mode or a
    dev run), with fast-mode timings unchanged ([StudioDebugHook](systems/StudioDebugHook.md#dev-panel-2026-11-22)).
    Hold day timer is new in DayCycle.
  - **Aliens and Player tabs:** spawn (frozen option), freeze, unfreeze, clear; god mode, heal,
    teleports, items, materials.
  - **Camera tab (both places):** Hide UI, normal/third person/free camera with smoothing and FOV,
    hide own character, marks with glides and orbits, time of day, depth of field.
    CameraModeController gained yieldable camera owners and a dev cursor claim; DayNightController a
    local clock override.
- **Checks:**
  - Offline: all rules suites (new DevPanelRulesTests 151; hook runtime 636 with live dev-run cases),
    survival fixture 62 (god mode), every runner that loads a changed file (ambience, camera,
    crafting, fuel, repair, bracelet, HUD vitals/hints/notifications, onboarding); luau-lsp clean on
    the changed files except errors that were already there.
  - Studio (game place, fast mode off, the Studio player is skardev21): every Run, Aliens and Player
    command through the remote (Skip opening in 18 s at live timings, Jump to day 12, frozen Brutes,
    Burrower ambush, meteor shower, generator break and repair, site and point teleports), bad
    requests and the rate limit refused, dev run marked; Hide UI on and off restored the exact gui
    set; the free camera gave way to raid 2's cinematic and came back; the time override; the panel
    over the intro; Galaxy A06 layout and DEV button.
- **Review:** full (server, default model): no way for an unlisted player in; fixed the crew rule
  (roster), god mode freezing the dome visuals, the day hold released before the hook accepted, live
  debug attributes, roof grounding and velocity, freezing Burrowers, tutorial and rejoin writes, log
  flooding. Quick (Sonnet, client): fixed late-loading parts for Hide my character, its reset, the
  clock override easing back, the free camera's resume retry, queued mouse look, FOV on start and
  label cleanup. The Studio checks above ran after the server fixes; the client fixes had a smoke test.
- **Not verified:**
  - Clicking panel buttons: Studio's simulated mouse reached no GUI (the game's Settings button
    didn't open either), so marks, glides, orbits, third person, depth of field and button presses
    were exercised only through keys, the remote and review. Click through them once (verify).
  - The lobby panel (its Studio was closed), a real phone, a dev run's end screen, a live server.
  - With the panel open, holding the right mouse button in the free camera moves the cursor instead
    of looking (the game frees the cursor for the panel); close the panel to look around.
- **Notes:**
  - `execute_luau` that requires a ByteNet module loads a second ByteNet copy, which logs "attempt to
    index nil with 'reader'" for other namespaces' packets. Test artifact only; the game's client
    logged nothing in normal use.
  - Other sessions' files in this checkout were left out of the commits (`docs/Start.md`,
    `docs/assets/stranded-excavator-05.md`, `src/server/Tests/CraftingWorldChecks.luau`,
    `tools/model-install/out/`, and the existing `WorldItemReleaseRulesTests.luau` change).
- **Status:** committed, not pushed. Both places need republishing; until then skardev21 has nothing
  live. Take a DataStore snapshot before publishing (settlement and analytics changed).

### Playtest bugs: walk in place, cursor hint, Lancer clip, Nest, bracelet (2026-11-22, Claude, side session)

- **Asked** (main session, the human's playtest words): fix five bugs, one commit each: the bracelet
  "doesn't work when you craft it on day 1 before the first raid"; other players "walking in place";
  "rifle alien animations are not working"; "ensure the alien nest is actually spawning"; add middle
  mouse to the cursor hint.
- **Done:**
  - **Walk in place** (`a6c2f6a`): PlayerAnimationController edited Animate's AnimationIds at spawn
    and on every sprint toggle; a track whose Animation changes ID mid-play can't be stopped for
    anyone else, so the server and other clients kept the run/sprint clip. Proved with Studio probes
    and a real walk (sprint clip left at weight 0.55 on the server while standing). Now it swaps
    Animation instances (one per clip ID per set) and the idle repair stops every Animate track
    ([PlayerAnimationController](systems/PlayerAnimationController.md#other-players-walking-in-place-fixed-2026-11-22)).
  - **Cursor hint** (`d221997`): `[V/MMB] Unlock Cursor`, keys from
    `HUDConfig.HINTS.CURSOR_TOGGLE_KEYS_FORMAT` ([HUDController](systems/HUDController.md)).
  - **Lancer** (`fe90fac`): its `toolHold` clip keyed Root and legs at Weight 1 (the resample tool
    wrote every joint), hiding walk and idle under an Action-priority loop. The resample keeps each
    clip's keyed joints now and `toolHold` is regenerated; **the upload is the human's step**
    ([aliens](assets/aliens.md#lancer-toolhold-keyed-the-whole-body-found-2026-11-22)).
  - **Nest:** no bug. It is placed at run start and wakes at generator level 4 with a player in range
    (Studio: core 300/300, Lancer and Sword guards). Below level 4 it is outside the revealed area
    ([NestSystem](systems/NestSystem.md#spawn-check-2026-11-22)).
  - **Bracelet:** solo works on day 1. In a party, opening coal can't be stored until every crewmate
    has a bracelet (the coal reserve), while the client still shows "[F] Store". The fix changes the
    reserve or not, so it is a spec waiting on the human:
    [bracelet-crew-coal](specs/bracelet-crew-coal.md).
- **Checks:** hint tests 322; luau-lsp on the controller shows only its six existing errors; Studio
  (game place, fast mode, solo): sprint toggles and spawn left the server's player tracks equal to
  the owner's, the hint row at 16 px, the Lancer's track priorities, the Nest's activation, and the
  bracelet store path. Studio's HTTP queue was stalled the whole session (every asset fetch
  `Timedout`), so no clip loaded: animation checks read replicated track state, not motion.
- **Review:** quick (Sonnet) over the animation, hint and resample diffs: fixed the unbounded retired
  Animation set; the hint and clip tool had no issues. Docs had none.
- **Not verified:** two real clients watching each other (walk in place, and whether a remote
  landing loops: script-set `Looped` may not replicate); the Lancer in motion after the upload;
  anything visual until Studio restarts.
- **Next steps:**
  1. Human: run `python -B tools/model-install/upload_fbx_open_cloud.py --animations --only Lancer/toolHold`,
     then put the new ID in `GameConfig` `RifleAlien.toolHoldAnimationId` and the aliens.md table.
  2. Human: choose A or B in [bracelet-crew-coal](specs/bracelet-crew-coal.md), then build it.
  3. Restart Studio before visual checks (HTTP stall), then a two-player test for the walk fix.
- **Status:** three commits, not pushed. The game place needs republishing.

### ForgeGUI connected to Claude, `forgegui` skill and reference set (2026-11-22, Claude, main session)

- **Asked:** "a skill on claude I can use whenever I want to generate something on forge GUI",
  that gets "the right references and stuff the first time", because credits are scarce.
- **Connection:** ForgeGUI's ForgeMCP is a remote MCP server with OAuth, so no API key is
  needed. `forge-mcp` is added at user scope (`https://forgegui.com/mcp`) and signed in with
  `claude mcp login forge-mcp`; `claude mcp get forge-mcp` reports Connected. It has 41 tools
  (`tmp/forge-mcp/tools.md`, gitignored).
- **Skill:** `~/.claude/skills/forgegui/SKILL.md` (user scope, outside the repo). It sorts paid
  from free tools, says when to publish (only when asked, including the `delivery` option on
  3D, sound and music), and sets credit rules: reuse first, write prompts without the paid
  `enhance_prompt`, count 1, a preflight confirmation with expected cost, idempotent
  `request_id`, polling instead of resubmitting, one fix per retry, and a cost log. It also
  covers prompt structure, type choice and the free upload flow.
- **References:** [forgegui-references](assets/forgegui-references.md).
  [prep_refs.ps1](../tools/forgegui/prep_refs.ps1) builds 10 upload-ready JPEGs in
  `assets/marketing/forge-refs/`, including a three-alien lineup made from the final renders.
  All 10 were uploaded with the free tools. The free style identity
  `100 Days on the Moon - game look v1` (`b6034ad8-…`, v1) holds the art-direction brief plus
  the astronaut, alien-lineup and MK5 references. Why it matters: an earlier reference-free web
  thumbnail drew the aliens as red spiders.
- **Credits spent:** none. Only free tools ran (uploads, `style_create`, `style_get`). This
  session couldn't load the new server, so setup went through the MCP endpoint directly with
  Claude Code's stored token, using a free-tools-only script in the scratchpad (not kept).
- **Review:** quick (Sonnet) of the skill against `tools/list`. Fixed: `asset_prepare` is
  free and never publishes; added the `delivery` publish path; `style_revise` replaces the
  brief and references; added the upload size cap. `prep_refs.ps1` had no issues.
- **Not verified:** a paid generation through the skill, and what one costs over MCP
  (`generation_image` has no model parameter). The astronaut and dome lack clean references
  (sheet, Gaps).
- **Next steps:**
  1. In a new session (this one can't see the tools), run `/forgegui` for recipe 1 (dome
     collapse) and log the cost.
  2. Capture a full-body astronaut and a wide camp-and-dome shot in Studio with the HUD
     hidden, then upload them and `style_revise`.
- **Status:** committed, not pushed.

### Bracelets carry crew coal (2026-11-22, Claude, side session)

- **Asked:** the human chose option B of [bracelet-crew-coal](specs/bracelet-crew-coal.md) ("B: carry
  crew coal"): in a party, the first bracelet couldn't store opening coal until every crewmate had a
  bracelet.
- **Done:** a `Held` status in the coal ledger; crew coal is storable and keeps its drop id in the
  bracelet; every way out of a bracelet restores it as the same crew coal; it isn't generator fuel
  until every bracelet is paid for ([OpeningCoalSystem](systems/OpeningCoalSystem.md#crew-coal-in-a-bracelet-2026-11-22),
  [SackSystem](systems/SackSystem.md#crew-coal-2026-11-22),
  [WorldItemSystem](systems/WorldItemSystem.md#crew-coal-is-storable-2026-11-22)). No GrinderSystem,
  ShieldGenerator, StudioDebugHook or GameConfig change (the parallel features session owns those).
- **Checks:** OpeningCoalRulesTests 34; item protection fixture 65 (real OpeningCoalSystem,
  WorldItemSystem snapshot and storage, SackSystem restore, spill, rejoin, feed and fuel code);
  bracelet interaction 23/67/111 (touch Store over crew coal); all 63 rules suites; every runner that
  loads a changed file, and `verify.mjs`, pass; luau-lsp shows no new errors.
- **Review:** full (default model): no route to duplicate, lose or burn crew coal. Fixed: the touch
  Store button still said "CARRY TO GRINDER"; crew coal drops now bypass the world-item cap; a
  disconnecting player's crew coal spills at once instead of waiting out the 300 s rejoin grace;
  fixture gaps. Quick (Sonnet) on those fixes: no issues, one assertion tightened.
- **Open:** AdaptiveGuidance's `coalDrops` ignores coal in bracelets, and
  `WORLD_ITEMS.ACTION_LABELS.CARRY_TO_GRINDER` is unused; both are in files the parallel session is
  editing, so they were left (spec "Open").
- **Studio** (game place, fast mode, solo, once the parallel session's config landed): a mined crew
  coal piece (`Resource-G-669efa87/Small/2`) stored through the real `SackRequest` (reason 0), no live
  copy while stored across recovery intervals, and after `DropLast` exactly one piece with the same
  identity, `OpeningRequiredCoal` and the player as its dropper. No errors from the changed systems.
- **Not verified:** a two-player run, the only way to hold a bracelet while a crewmate still lacks
  one (unpaid demand: no generator feed, no respawn). That path is covered by the fixture (verify in
  a two-player test).
- **Status:** committed, not pushed. The game place needs republishing.

### Playtest features: grinder zone, level-5 fuel, held hammer and scanner (2026-11-22, Claude, side session)

- **Asked** (human's playtest notes, relayed by the main session): ore landing on the grinder from
  the bracelet should go in; "make the building hammer an item you hold out and use"; "make the
  scanner an item in your hotbar"; "make it so that the gen at lvl 5 loses fuel and u have to fuel
  it". Spec first: [playtest-2026-11-22-features](specs/playtest-2026-11-22-features.md), approved
  "as written" (dry level 5 = levels 1–4, drop to swap in a full hotbar, prompt kept for hands, the
  Repair Hammer is the hammer, 0.05 %/s pending a supply measurement). Commit `809d604`.
- **Done** (one commit each, not pushed):
  - `d67ddc7` grinder capture zone: loose ore anywhere in the grinder's bounding box + 3 studs (4
    over the roof) is claimed through the same contributor and lock rules; power loss keeps the
    contributor ([GrinderSystem](systems/GrinderSystem.md#capture-zone-ore-near-the-grinder-goes-in-2026-11-22)).
  - `ddf9a99` level 5 drains 0.05 %/s of a 1500 tank, takes a piece only if it fits whole, never
    levels up; dry = power and air off until a 50-fuel restart; Sappers drain it; health regenerates
    only while powered. New `SetFuel:<percent>` debug command
    ([ShieldGenerator](systems/ShieldGenerator.md#level-5-burns-fuel-2026-11-22)).
  - `553b821` Repair Hammer as a held hotbar tool: new `HeldToolRequest` packet and
    `HeldToolSystem`/`HeldToolController`/`HeldToolRules`; 2.7 % a swing every 0.6 s; the prompt
    stays for hands and never stacks with swings; slots 3–5; `UseHeldTool` debug command
    ([HeldToolSystem](systems/HeldToolSystem.md)).
  - `61a2213` Scanner as a held hotbar tool (`FieldItemSystem.TryScan`, `ScannerReadyAt`, touch
    countdown) ([FieldItemSystem](systems/FieldItemSystem.md#the-scanner-is-a-held-hotbar-tool-2026-11-22)).
- **Checks:** all 64 default rules suites; fuel (level-5 suite 22), grinder (zone 17 + 14),
  generator repair 42, new held-tool runner 21, fabricator, crafting, onboarding verify, guidance
  and other runners touching the changed files; luau-lsp clean on changed files apart from errors
  that were already there. Studio (game place, fast mode): a roof-dropped Coal Chunk ground and
  credited once, 15/15 resolved bracelet drop spots fell in the zone; level 5 drained 0.0500 %/s,
  dry and restart behaved; 12 hammer swings ended Life Support Critical, held R2 swung on the real
  client; the scanner found a cache and refused a second scan inside the recharge. Galaxy A06
  emulation: "Repair" and "Scan 27s" touch buttons, Repair prompt hidden with the hammer out.
- **Measured:** a solo map held 7,925 raw ore fuel (about 29,700 at the intake), against about
  7,400 the level-5 drain needs to day 100, so the rate stayed at 0.05.
- **Reviews:** full for parts 1, 2 and 4, quick for part 3. Fixed: power-loss contributor, scan
  double query, zone tilt warning (1); fits-whole fuel rule, `SetFuel` range (4); prompt stacking by
  putting the hammer away between swings, held tools taking slot 1 or 2, swing grace 0.2, request
  tests (2); stale comments (3). Fixes had no second review (small, test-backed).
- **Also fixed:** a stale shield-fuel expectation in `FoundationRunRulesTests` (50 vs 20) so it runs.
- **Studio state:** `ServerStorage.Assets.ItemModels.Tools.Scanner` exists only in the open game
  place: **save it (Ctrl+S)**, or the scanner shows a placeholder Tool. Both places need
  republishing. Studio's HTTP queue was still stalled (no images or animations load in Play).
- **Not verified:** the hammer's grip from third person (default grip, held mid-mesh), the hotbar
  icons in Play (HTTP stall), the hammer spark and sound by eye, a real phone, the fuel intake's
  size at level 5 against the grinder zone (overlap can't pay twice), opening rocks within 3 studs
  of the grinder, a real bracelet drop on a phone.
- **Open:** the DEV button overlaps the touch primary button's corner on a Galaxy A06 (dev
  accounts only; dev-panel layout). The first free hotbar slot rule still lets the knife and rifle
  take slot 1 or 2 (pre-existing, unchanged for weapons).
- **Status:** done, committed, not pushed.

### Economy rebalance: slower coins, Index coins, class emblem drafts (2026-11-22, Claude, main session)

- **Asked:** make players want the dev products: "add icons for all the classes like the pioneer
  class icon, then make it harder to get coins. It should take a few runs to save up for a
  class", and 5 coins for opening a newly unlocked Index entry. Spec first:
  [economy-rebalance](specs/economy-rebalance.md) (commit `6ecc1b4`), approved "Approve as written".
- **Done (coins):** run payouts about halved (rescue 15, caches 8 / 15 / 25, beacon 15), daily
  quests 15 / 30 / 50, Daily Rewards 50 / 75 / 100 / 200 coins and 1 / 1 / 2 / 3 Lucky Rerolls,
  2x Coins text "Doubles the coins you earn in runs." Class prices, packs and passes unchanged.
- **Done (Index):** opening a NEW card pays 5 once per entry per stage through the once-only ledger
  (`ProfileMutationRules.MarkIndexSeen`), new `IndexReward` packet, "+5" pop over the entry, coin
  and "+5" on the NEW badge, `IndexEntry` analytics SKU, Studio-only `StudioIndexDiscover`
  attribute ([IndexSystem](systems/IndexSystem.md#new-cards-pay-5-coins-2026-11-22)).
- **Done (emblems):** `tools/ui/class_emblems.mjs` draws six shield emblems from the
  Pioneer's frame (rim = price tier: grey, green, blue, purple; gold stays the Pioneer's) and, with
  `--png`, renders 256 px PNGs and a contact sheet with headless Chrome. In
  `assets/ui/icons/classes/`. Approved ("Yes, upload them"), uploaded through Studio's
  `upload_image` and set in `ClassConfig` ([class-emblems](assets/class-emblems.md) has the ids).
  Only the class menu rows draw class icons today; the party menu's `RenderMember` has no caller
  (spec corrected).
- **Checks:** all 64 rules suites, the four class-shop profile suites, the HUD notification
  runners, luau-lsp clean on changed files. Studio (mock profiles, tester owns 2x Coins and VIP):
  probe cache 0 → 17 pending (8 × 2.2), beacon 0 → 33 (15 × 2.2); lobby Coal paid 5, repeats and
  bad ids 0, Sword Alien 5 when met and 5 after Defeated, `IndexReward` received.
- **Reviews:** full (default model) on the code: fixed two HUD tests that hard-coded "+25 Coins",
  scoped the pop to the paid entry and one pop at a time. Quick (Sonnet) on those fixes and the
  Studio hook: no issues.
- **Seen on screen** (lobby Play, 1365 x 768): the new Daily Rewards track, all seven emblems at
  64 px and inside cloned class-shop rows, and the NEW badge's "NEW", coin and "+5".
- **Not verified:** the "+5" pop on screen, the real class menu from its NPC, a real phone, quest
  and Daily Rewards claims in Play (rules tests only), the economy pace itself (estimates from
  site counts; check the Coins sources in Economy analytics after release).
- **Open:** restricted regions' Daily Rewards pay Lucky days at 75 coins each (725 a week vs 425 +
  4 Lucky); spec "Open" (decide).
- **Next steps:**
  1. Republish both places together (game: run payouts; lobby: quests, Daily Rewards, Index,
     emblems).
  2. Open the class menu on a phone and check the emblems and the Index badge there.
  3. Decide the restricted-region Daily Rewards conversion (spec "Open").
- **Status:** done, committed, not pushed.

### Store Ore tutorial step: stores only, store prompt, right ore (2026-11-23, Claude, main session)

- **Asked:** fix the tutorial's "Store ore 0/2" step (7 of about 20 QA testers confused, one
  stuck): no store instruction, arrows on treasure or iron, the objective changing after pickup,
  the marker only showing up close, and check the final step.
- **Causes:** the arrow took the nearest `OreNode` of any kind, and streamed-out nodes report a
  pivot about 42 studs away, so it went to locked ore and Buried Supplies outcrops until the player
  stood at the real rock. On pickup the carried piece stopped being a target and the arrow jumped
  to another rock with nothing saying to store. The count was the bracelet's ore level, not stores.
- **Done:** stores-only count (`DayOneLessonRules`), a store prompt in the card while carrying ore
  (keyboard and touch, bracelet out or not; `HUDConfig` `OBJECTIVE_STORE_*`), marks hidden while
  carrying, the ore target limited to open real ore, and `OreSpawner` publishes `GuidancePosition`
  for streamed-out nodes. Details:
  [FoundationUIController](systems/FoundationUIController.md#store-ore-stores-only-a-store-prompt-the-right-ore-2026-11-23),
  [OreSpawner](systems/OreSpawner.md#guidance-position-2026-11-23).
- **Checks:** all 64 rules suites, HUD notification source and foundation runners, every onboarding
  runner, target arrows with decoys (mutation-checked). Studio (game dev place, PC and Galaxy A06
  emulation): arrow on the open Iron node, prompts as above, card back to "Store Ore 0/2" after.
- **Review:** quick (Sonnet) on the diff; see the commit message for what it found.
- **Not verified:** a real drag and F press in Play counting 1/2 and 2/2, a real phone, low-memory
  streaming.
- **Open (needs a decision):** the final lesson (RaidWarning) has no card and finishes on day 3 at
  the earliest; until then no card or goal line shows and the lessons aren't saved, so an early
  loss repeats them. Also a gamepad has no store binding; low oxygen still hides the lesson card;
  the StoreOre payoff shows no text (by the 2026-11-21 "less text" decision).
- **Next steps:**
  1. Play the step on a real phone and PC: mine, carry, store twice.
  2. Decide the final-step fix (a RaidWarning card, finish it at once with the raid day, or send the
     save and start the goal line after the rescue lesson).
  3. Republish the game place.
- **Status:** done, committed, not pushed.

### QA HOTFIX list, items 1–9 (2026-11-23, Claude, main session)

- **Asked:** the human's `/goal`: fix every item in the HOTFIX section of `docs/backlog.md`, each in
  its own commit naming the bug, and tick it. The list came from
  [decisions/hotfix-prompts.md](decisions/hotfix-prompts.md) (untracked; the human's file), added as
  the backlog's HOTFIX section (`ead33c7`).
- **Done (one commit each):** 1 Store Ore step `7709c71`; 9 daily reward text and claimed badge
  `07fc84c`; 3 pickaxe thrown out of camp (and opening coal past the boundary) `5b570b7`; 4 pickaxe
  window from the first claim `396f0e4`; 2 alien melee tracking, cancel refund, no back-off
  `9268bb2`; 8 shop fit and the `LobbyPanels` one-panel-at-a-time registry `2974c69`; 7 Thumb sprint
  button and saved Camera Sensitivity `3fc099a`; 6 IndustrialDebris colliders `8522cd7`; 5 return
  waypoint and saved Base Marker toggle `1712685`. Details in each item's `docs/systems/` note.
- **Checks:** all 65 rules suites, the onboarding, HUD, settings and profile runners; Studio (game
  dev place) for 2, 3, 5, 6, 7 (sprint) as in each note. Reviews: quick for 2, 3, 4, 6, 8, 9; full for
  7 and 5 (saved data and a packet field).
- **Data/remote:** `ProfileSnapshot` gained `cameraSensitivity` and `returnWaypoint`, so **publish the
  lobby and game places together**. Settings actions 7 and 8 are new.
- **Not verified:** lobby Play for 8 and 9; a 3-client opening test for 4; the Settings panel rows by
  touch on a phone (simulated clicks don't reach GUI); a before/after raid comparison for 2.
- **Open:** the Crashed Cargo Lander's thin poles and nozzles have no colliders (asset pass, listed
  in MapGenerationSystem.md); the drill chamber's Beam arch stays walk-through (one box would block the
  walkway); no gamepad store binding (from item 1); the final Day 1 lesson waits for day 3 (from item 1,
  needs a decision).
- **Status:** done, committed, not pushed.

### Ore lessons in small steps (2026-11-23, Claude, main session)

- **Asked:** split "Store Ore 0/2" into Mine Ore → Pick Up Ore → (Store Ore, one piece, the human's
  choice) → Fuel the Generator. Spec [day-one-ore-steps](specs/day-one-ore-steps.md), approved
  in chat (option B).
- **Done:** see [FoundationUIController](systems/FoundationUIController.md#ore-lessons-in-small-steps-2026-11-23);
  also fixed the objective card ignoring a step change when the text stayed the same.
- **Checks:** 65 rules suites, the lesson, notification and guidance runners; Studio run of the four
  cards. Quick review fixes applied.
- **Not verified:** a real pickaxe mine and pickup, a phone.
- **Status:** done, committed, not pushed.

### Early-game fixes A: starter bracelet, F to store and take out, Play Again (2026-11-25, Claude, main session)

- **Asked:** the human's `/goal` over `early-game-prompts.md` (Downloads): tasks A, B and C in
  order. Specs written for all three; the human approved all with the recommended options ("Approve
  all"): [starter-bracelet-and-replay](specs/starter-bracelet-and-replay.md),
  [day-night-fog-chunks](specs/day-night-fog-chunks.md), [flat-ground](specs/flat-ground.md).
- **Done (task A, three commits):**
  1. Starter bracelet granted after the intro, T1 recipe hidden, oxygen tank lesson right after the
     first fuel delivery, starter Iron and Coal within 64 studs
     ([StarterOreSystem](systems/StarterOreSystem.md)), funnel step 9 now means first hold.
     [BraceletOnboardingSystem](systems/BraceletOnboardingSystem.md#starter-bracelet-on-arrival-2026-11-25).
  2. F stores and takes out; gamepad X too while the bracelet is held; right-click take-out removed;
     touch "Take Out". [SackSystem](systems/SackSystem.md#f-stores-and-takes-out-2026-11-25).
  3. Play Again (Same Team): a 15 s vote on the end screen, voters to a reserved new run
     ([RematchSystem](systems/RematchSystem.md)), others to the lobby, rematch arrivals accepted with
     `source = "Rematch"`. [RunSettlementSystem](systems/RunSettlementSystem.md#play-again-vote-2026-11-25).
- **Checks:** every rules suite and every `tools/*/run-*.mjs` runner pass. Studio (game dev place,
  one player): bracelet in slot 2 after `SkipOpening`; starter Coal and Iron at 52 studs; a wipe
  opened the vote, a client vote read "Ready 1/1", the mock rematch was reserved and the lobby
  return skipped the voter.
- **Reviews:** full ×2 (Claude subagents). Fixed: rejoin could strip the granted bracelet, a tool
  could take slot 2, starter ore keep-outs and retries, Back to Lobby after the vote closed,
  Return stuck after switching to Play Again, user routes not expired before the rematch
  reservation, weak teleport-failure handling and no arrival deadline, analytics spam.
- **Data/remote:** new packet `PlayAgainVote` (FoundationNetwork) and new TeleportData field
  `source`. **Publish both places together** (the lobby gets the shared FoundationNetwork).
- **Not verified:** real reserved-server rematch teleport and arrival, "Second Run Started" on the
  new server, a 2–3 player vote, a late joiner and rejoin with the granted bracelet, real F /
  gamepad presses, touch on a phone. `PlayAgainB` is a code clone of `ReturnB` until the UI artist
  places a real one.
- **Status:** A done, committed, not pushed. B (fog and lighting) is being built next, then C.

### Early-game fixes B: clear days, foggy nights, fog-of-war chunks (2026-11-25, Claude, main session + build subagent)

- **Asked:** task B of the early-game prompts; spec [day-night-fog-chunks](specs/day-night-fog-chunks.md)
  (approved with all recommended options). Built by a Claude subagent from the spec, reviewed by a
  second one, checked in Studio by the main session.
- **Done:** clearer daytime Atmosphere (density 0.25, haze 0.5), a 15 s night-fog tween on raid
  nights and a small dip on short nights (Atmosphere density; `FogEnd` does nothing with an
  Atmosphere, so it isn't written), a home light at the generator, generator light scaling, softer
  bloom. Fog of war: 64-stud chunks, server-owned revealed bitset shared by the team and fresh per
  run, ByteNet snapshot plus deltas, client blocks only near the revealed edge (cap 400) plus
  merged shells (each at most 2048 studs), landmark and in-fog alien outlines, `ChunksRevealed`
  analytics. See [FogOfWarSystem](systems/FogOfWarSystem.md), [DayNight](systems/DayNight.md).
- **Checks:** 69 rules suites (FogOfWarRulesTests 100 checks) and the affected runners. Studio (game
  dev place, one client): 12 starter chunks clear and 84 fog parts, the widest 2048 studs; walking
  out revealed 12 → 21 chunks and the client rebuilt; simulated raid night took density 0.25 → 0.62
  in about 15 s; home light 1.2 at full night; no console errors.
- **Review:** full. Fixed: shells wider than 2048 studs leaving unfogged strips, ground re-sampling
  starving nearby blocks, the NoAtmosphere diagnostic being overwritten, `FogEnd` writes that did
  nothing, rebuilds on unchanged resyncs, a snapshot dropped on slow loads.
- **Not verified:** frame time on a phone (RenderStepped doesn't fire on the locked Studio screen;
  check the MicroProfiler on a Galaxy A06 emulation), two clients and a late joiner, a real raid
  night (`StartRaid` skips the night), alien outlines in a raid, the look itself (all values are
  first guesses for a look review).
- **Data/remote:** new packets `FogSnapshot` and `FogReveal` in `Network` (game place only).
- **Status:** B done, committed, not pushed. C (flat ground) is next.

### Early-game fixes C: flat part ground instead of Terrain (2026-11-26, Claude, main session + build subagent)

- **Asked:** task C of the early-game prompts; spec [flat-ground](specs/flat-ground.md) (step-1
  report, then approved with all recommended options). Built by a Claude subagent, reviewed by a
  second one, checked in Studio by the main session.
- **Done:** `MapGenerationConfig` `GROUND_MODE = "FlatParts"` (rollback: `"Terrain"`, one line;
  generation version 27 vs 17). In flat mode:
  - The height sampler is a constant 32 with an up normal.
  - `FlatGroundWriter` builds 128-stud plates aligned to the 64-stud fog grid, a backstop, an
    outward edge ring, and both cave chambers as part shells with ramps. About 1,000 parts in
    `GameMap.Ground`, a Persistent Model.
  - Terrain writes and carving are skipped.
  - `GroundQuery` replaces every Terrain-only ray, IsA check and box check from the spec table.
  - Decor and rocks skip the base and raid routes.
  - Fallback seeds 528065038 and 2147483629 are replaced by 14 and 11 (they failed on flat ground).
  - New `tools/world-generation/run-fallback-seed-tests.mjs`.
  - See [FlatGroundWriter](systems/FlatGroundWriter.md) and
    [MapGenerationSystem](systems/MapGenerationSystem.md).
- **Checks:** rules suites; all 74 `tools/*/run-*.mjs`; the fallback runner 16/16 in both modes.
  Studio (game dev place):
  - Flat generation in 5–6 s, against 23–32 s on Terrain; client sees all 1,001 ground parts.
  - 60 sampled ore rocks rest on the plates; a meteor shower left 3 nodes.
  - Raid aliens reached the base and the player with none stuck or below ground.
  - Both caves pathable to their floors, with cave ore.
  - `GROUND_MODE = "Terrain"` generates as before. No console errors.
- **Fixed in the main session:** a table-constructor `assert` in `OreSpawner` that put a string into a
  raycast filter (level-3 resource publishing errored in Studio).
- **Review:** full. Fixed: fallback seeds, plates not streamed in under a player (now Persistent),
  coplanar colour flicker at cave openings and the edge ring, backstop holes around rotated caves,
  the grinder drag-assist box seeing plates, the test ground-mode override leaking into a live build.
- **Not verified:** a phone; walking the 40° cave ramps by hand; beacon attackers spawning (none in
  20 s); the look (plate colour variation, seams from a low camera, edge ring); the new fallback
  seeds in Studio; StreamingTargetRadius 64 on a device.
- **Status:** C done, committed, not pushed. All three early-game tasks are done.
- **Next steps:**
  1. Publish the lobby and game places together (A changed shared FoundationNetwork; B added
     packets; C changed generation).
  2. On a real phone: fog frame time (Galaxy A06 MicroProfiler), F / Take Out on touch, cave ramps.
  3. In the published place with 2–3 players: Play Again rematch teleport and "Second Run Started".
  4. Look review: clear days / foggy nights, fog colour and height, plate colours; the UI artist
     should place a real `PlayAgainB`.

## 2026-11-26 — Claude (Opus 5.5): reverted flat ground, lighting and fog of war

- **Why:** human, chat, 2026-11-26: "This looks awful, can you revert all the terrain and lighting
  related changes? keep everything else". Asked whether fog of war counted; the human chose
  "Remove fog of war too".
- **What changed:**
  - `git revert ebd4a20` (flat part ground, GroundQuery, the C fallback seeds and the OreSpawner
    fix that belonged to that change). The run map is generated from Terrain again.
  - `git revert 653c674` (clear days and night fog in `WorldLightingConfig` / `DayNightController`,
    the home light and generator light scaling, and the whole fog-of-war chunk system with its
    `FogSnapshot` / `FogReveal` packets and `ChunksRevealed` analytics). Lighting is back to the
    misty profile picked on 2026-11-05.
  - `FogOfWarRulesTests` taken out of `tools/expedition-integration/run-rules-tests.mjs` (it was
    registered in ece1b03).
  - Kept: the session-log entries for B and C, and both specs
    ([day-night-fog-chunks](specs/day-night-fog-chunks.md), [flat-ground](specs/flat-ground.md)),
    now marked "built, then reverted".
- **Untouched:** task A (starter bracelet, starter ore, oxygen lesson order, F store/take out,
  Play Again) and the held-tool test fix def9c80.
- **Checks:** rules tests pass; every `tools/*/run-*.mjs` runner passes. No Studio
  playtest this time: the change restores code that was playtested before 2026-11-25. Review:
  none (straight reverts).
- **Next steps:** publish both places together still applies (FoundationNetwork changed in A3).
  The `Network` module lost the two fog packets, which is game-place only.

# Overnight QA run, 2026-10-17 → 18

Work queue for the unattended `/loop` session. Each wake-up: check Codex
jobs, review finished diffs, run tests, commit each fix on its own, start
the next job, update this file. Source backlog:
[2026-10-17-qa-test.md](2026-10-17-qa-test.md).

## Rules

- One focused commit per fix, after its tests pass and Claude has reviewed
  the diff. **No pushes, no publishing, no Studio script edits.**
- Anything that needs a design or taste decision becomes a spec in
  `docs/specs/` marked proposed. No code for it until the human approves.
- Codex model tiers per `CLAUDE.md`. At most 3 Codex jobs at once, and only
  if their files don't overlap. A capacity error gets one retry on
  `gpt-6.1-sol`; a usage-limit error means Claude does the remaining small
  items itself.
- Studio: only the game place may be open. Use it for Play-load checks (no
  new console errors). Anything needing real input or the lobby waits for
  the human.
- Stop when the queue is done; finish with a session-log entry that works as
  the morning report.

## Queue

| # | Item | Kind | Status |
|---|---|---|---|
| Q1 | I18: enemy HUD shows the enemy you actually hit (accepted-hit focus beats aim for the hold window) | Codex, easier | **done** |
| Q2 | I14/I16: short personal refusal reasons for existing pickup/store refusals, plus a carry acknowledgement, on the existing personal notice surface (pickup-findings fix 1, low-risk part only: no new reason codes or network contract) | Codex, larger | **done** |
| Q3 | I16: eligibility labels match the server: claimed starter says already claimed, reserved Coal says carry to grinder (pickup-findings fix 4); after Q2, same files | Codex, easier | **done** |
| Q4 | Rescue message says `+25 STARDUST`; visible currency is Coins per the approved Oct 13 class-shop spec | Claude | **done** (now formatted from `REWARD_STARDUST`) |
| Q5 | Codex review of this session's gameplay commits (`35bf8f7` excluded: the six checkpoint commits are old work); Claude triages and fixes small confirmed findings | Codex, larger | **done**: 2 medium findings, fixed |
| S1 | Spec: consistent controls: E interact for loose items, Q drop taught, dependable touch release (pickup-findings fix 3) | Claude spec | **written**: [consistent-pickup-controls](../specs/consistent-pickup-controls.md) |
| S2 | Spec: pile target cycling with a visible selection (pickup-findings fix 2; touch affordance needs the artist) | Claude spec | **written**: [pile-targeting](../specs/pile-targeting.md) |
| S3 | Spec: discovering materials and oxygen upgrades (I05, I21) | Claude spec | **written**: [materials-and-oxygen-discovery](../specs/materials-and-oxygen-discovery.md) |
| S4 | Spec: measurement plan for raid pacing and party scaling (I20, I22) | Claude spec | **written**: [raid-pacing-measurement](../specs/raid-pacing-measurement.md) |
| Q6 | I16 pile targeting phase 1: look past unusable world items (spec [pile-targeting](../specs/pile-targeting.md); a selection fix, covered by the human's blanket approval) | Codex, larger | **done** |
| Q7 | Second Codex review covering the overnight commits; Claude fixes small confirmed findings | Codex, larger | **done**: 1 medium finding, fixed |
| Q8 | Build S3 (materials and oxygen discovery notices), under the human's blanket approval | Codex, larger | **done** |

## Waiting for the human (not touched overnight)

- Class shop feel at phone and tablet sizes (`b48c020`).
- Re-measure the first raid with the printing sampler (needs a human run).
- Art/UI artist: grinder and processor station labels (I06), sprint icon
  (I35), Coal vs Iron look (I09), mobile shop sizing (I10).
- Held files: empty `docs/Start.md`, stale probe
  `src/server/Tests/CraftingWorldChecks.luau`.
- Console noise seen in every playtest: Roblox CorePackages `FoundationProvider
  not found` and assets 203785492 / 128154785. Not referenced in `src/` or
  in the game place's authored instances (checked 2026-10-17); treated as
  Studio/engine noise.

## Log

- 22:40 queue written.
- 22:45 Q1, Q2, Q5 started in Codex. Specs S1–S4 written (proposed).
- Q1 committed (EnemyHUDController accepted-hit priority).
- Q5 review done ([review-2026-10-17](../../tools/qa/review-2026-10-17.md)): 2 medium findings. Finding 1 (melee fallback could ignore a wall inside the enemy box) fixed by Claude; finding 2 (touch hold cancels buffered combat taps) waits for Q2 to free InteractionController.
- Q2 first run stalled (orphaned Codex job); retried as a detached background job and committed. Personal notices now also show while holding crafted output (`craftingMenuOpen` gate): check visually in the morning.
- Review finding 2 fixed by Claude: touch hold starts only when ore is targeted, so enemy taps keep their buffered one-shot swing.
- Q3 committed (eligibility labels); Claude stubbed the new label helpers in the crafting-action fixture. Q6 added.
- Q6 committed (pile phase 1). Note: a claimed starter pickaxe still counts as carryable, so it is not skipped; the player can move it.
- Game place load check after the overnight input changes: clean; pickup notice shows in PersonalNotice. Q7 and Q8 started.
- Q7 review ([review-2026-10-17-overnight](../../tools/qa/review-2026-10-17-overnight.md)): claimed starter pickaxes still blocked usable items behind them (the server refuses carrying them). Claude fixed: selection skips them but falls back to them when nothing usable is behind, so ALREADY CLAIMED still shows.
- Q8 committed. Claude stubbed the new discovery notices in the drag-acceptance fixture (it extracts the shared notice hook).
- ~00:20 queue done; final game-place load clean; morning report in the session log. Loop stopped.

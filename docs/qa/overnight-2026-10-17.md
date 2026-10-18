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
| Q1 | I18: enemy HUD shows the enemy you actually hit (accepted-hit focus beats aim for the hold window) | Codex, easier | queued |
| Q2 | I14/I16: short personal refusal reasons for existing pickup/store refusals, plus a carry acknowledgement, on the existing personal notice surface (pickup-findings fix 1, low-risk part only: no new reason codes or network contract) | Codex, larger | queued |
| Q3 | I16: eligibility labels match the server: claimed starter says already claimed, reserved Coal says carry to grinder (pickup-findings fix 4); after Q2, same files | Codex, easier | queued |
| Q4 | Rescue message says `+25 STARDUST`; visible currency is Coins per the approved Oct 13 class-shop spec | Claude | **done** (now formatted from `REWARD_STARDUST`) |
| Q5 | Codex review of this session's gameplay commits (`35bf8f7` excluded: the six checkpoint commits are old work); Claude triages and fixes small confirmed findings | Codex, larger | queued |
| S1 | Spec: consistent controls: E interact for loose items, Q drop taught, dependable touch release (pickup-findings fix 3) | Claude spec | queued |
| S2 | Spec: pile target cycling with a visible selection (pickup-findings fix 2; touch affordance needs the artist) | Claude spec | queued |
| S3 | Spec: discovering materials and oxygen upgrades (I05, I21) | Claude spec | queued |
| S4 | Spec: measurement plan for raid pacing and party scaling (I20, I22) | Claude spec | queued |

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

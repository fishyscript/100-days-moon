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

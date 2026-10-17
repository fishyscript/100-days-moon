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

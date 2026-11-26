# StarterOreSystem

## Purpose

Makes sure the first oxygen tank's ore (Iron and Coal) is near home. When the opening reaches
NormalRun and no live rock of a material is within `STARTER_ORE.MAX_RADIUS_STUDS` (64) of the
generator, it adds one transient node of that material on rings just outside the level-1 shield.
Source: [spec starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md), decision A2
(human, chat, 2026-11-25: "Approve all").

## Code

- Server: [StarterOreSystem.luau](../../src/server/Systems/StarterOreSystem.luau).
- Rules: [StarterOreRules.luau](../../src/shared/Modules/StarterOreRules.luau) has the missing
  materials, the candidate rings and the deposit keep-out test. Tests are in
  [StarterOreRulesTests](../../src/server/Tests/StarterOreRulesTests.luau).
- Config: `MiningConfig.STARTER_ORE` ([MiningConfig.luau](../../src/shared/Config/MiningConfig.luau)).

## How it works

- Runs once per run, on `RunOpeningSystem.OnPhaseChanged` to NormalRun. By then the generator is
  level 1, so a transient node can be mined at once.
- Rings run from the level-1 shield radius plus `SHIELD_MARGIN_STUDS` out to `MAX_RADIUS_STUDS`:
  `RING_COUNT` rings of `STEPS_PER_RING` points each, starting from a random angle.
- Spots inside `OreSpawner.GetDepositKeepouts` are skipped. A transient node there would make
  infinite-mode resupply warn on every retry; MeteorShowerSystem skips them for the same reason.
- Nodes come from `OreSpawner.SpawnTransientNode`. That means `NODE_SIZE` "Small" and the tag
  `StarterOre`. Transient nodes never respawn and are never saved.
- If something is still unplaced (missing marker, crowded ring), it tries `ATTEMPTS` times,
  `RETRY_SECONDS` apart.

## Checks

- Studio (game dev place, 2026-11-25): after `SkipOpening`, a Coal and an Iron starter node sat 52
  studs from the generator. No live Iron or Coal existed inside 64 studs before.
- Not checked: a crowded camp where every ring spot is blocked (verify).

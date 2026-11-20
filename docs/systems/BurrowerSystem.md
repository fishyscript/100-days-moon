# BurrowerSystem

## Purpose

The Burrower ore ambush, phase 2 step 2 of [exploration-phase-2](../specs/exploration-phase-2.md),
built 2026-11-20. Some ore rocks in the level-3 ring and beyond hide a Burrower:
- A small, irregular shake gives it away.
- Mining the rock sets it off. It erupts, dives and resurfaces near the player once or twice, then
  fights until killed.
- If everyone runs off, it moves into another rock.
- A kill drops a full rock's worth of that rock's ore.

It's **off** (`BurrowerConfig.ENABLED = false`) until phase 2 is finished. Studio debug commands
work either way. Sources: [BurrowerSystem](../../src/server/Systems/BurrowerSystem.luau),
[BurrowerRules](../../src/shared/Modules/BurrowerRules.luau),
[BurrowerConfig](../../src/shared/Config/BurrowerConfig.luau).

## How it works

- **Rocks:**
  - A mark on a rock is all a hidden Burrower is. `OreSpawner.SetNodeFlag` sets the
    `BurrowerOccupied` attribute and the `BurrowerRock` tag, which carry across stage swaps.
  - Eligible rocks: ore-deposit rocks at or past level 3, not meteor nodes and not the opening's
    coal. Each rolls once per run, seeded by the world seed and its NodeId, against
    `OCCUPIED_CHANCE` 0.12, up to `MAX_OCCUPIED` 6.
  - When the run goes Active, every standing rock rolls in NodeId order (most are created while the
    world generates, before the run starts). Rocks created later roll as they appear
    (`OreSpawner.OnNodeCreated`). A rock that respawns in infinite mode keeps its roll, so it can't
    re-arm for more ore.
  - Every mark depends on `SetNestAlive`, which defaults to alive until the Nest exists (step 4).
- **Trigger:**
  - `MiningSystem.OnNodeHit` fires on every accepted hit. The first hit on a marked rock sets
    `BurrowerWindupAt`, and the client shakes the rock hard.
  - After `WINDUP_SECONDS` (1.2 s) it emerges, unless its budget (2) or the global cap is full. Then
    the rock stays marked and the next hit tries again.
  - The mark keeps a snapshot of the rock, so a hit that mines it out still lets the Burrower out
    where it was.
- **Where it emerges:** at the rock's base on its left as the miner faces it, clear by half its
  body's width, facing the miner (`BurrowerRules.SpawnPosition`).
- **The encounter:** a coroutine per Burrower, driving it through `EnemySystem.SetExternalControl`.
  It publishes the `EnemyState` values in `STATES`.
  1. **Erupting.** 30 damage within 6 studs of its head (`FrontPoint`) on the Erupt clip's
     `Strike` marker, or after 0.5 s without a clip.
  2. **Exposed.** 3 s, taking ×2 damage.
  3. **Then, by `AfterExposed`:**
     - A player within 12 studs with dives left: **Burrowing.** It's anchored and can't be hit
       (damage scale 0, body without collision or queries). It travels underground toward the
       nearest player at 14 studs/s for at most 3 s, following the ground, until it is 4 studs plus
       half its length away. Then **Surfacing** (1.2 s), and back to step 1.
     - Anyone within 25 studs: **the fight.** Control goes back to EnemySystem's melee AI: crawl,
       15-damage bite, leash 30 from where it last surfaced (`SetHome`). It leaves when nobody has
       been within 25 studs for 3 s.
     - Nobody near: **Retreating.** It digs away into the nearest free, unmined rock within 60 studs
       (or its own rock), carrying its health and bonus ore. Its model goes.
- **Death:** EnemySystem's normal kill rewards apply (fuel corpse, quests, kill count, Index). The
  bonus is `FullRockItemCounts(MINING.REWARDS, size, BONUS_ROCK_MULTIPLIER)` items: 6, 4 or 2.
  They're spawned in a ring at the body, within world-item capacity.
- **Its body:** until the rig is installed (asset session, `docs/assets/burrower.md`), EnemyFactory
  builds a code placeholder: a non-colliding box body on a ground-level root. It's hidden while
  buried.
- **The tell (client):** [BurrowerPresentationController](../../src/client/Controllers/BurrowerPresentationController.luau).
  - Occupied rocks within 140 studs of the camera shake every 4–7 s: 0.08 studs for 0.25 s, on the
    visible parts only, never the `GameplayCollider`.
  - Each shake puffs dust and plays a scrape heard within 12 studs.
  - The windup shakes the rock hard and plays a rumble.
  - A dust trail follows a burrowing Burrower. Surfacing and erupting get bursts and cues.
  - Dust is code-built particles. The three cues (`burrower_scrape`, `burrower_rumble`,
    `burrower_erupt`) are blank slots until takes are picked.
- **Health bars:** [EnemyHealthBarController](../../src/client/Controllers/EnemyHealthBarController.luau) hides the bar in the
  buried states.

## Remotes and data

No new remotes and nothing saved.

## Debug commands

In [StudioDebugHook](../../src/server/Systems/StudioDebugHook.luau):
- `OccupyNearestRock` marks the nearest unmined rock to the first player, at any level and with
  the flag off.
- `TriggerBurrower` is the first hit on the nearest occupied rock, as that player.
- `BurrowerStatus` (read-only) lists the occupied count, living Burrowers, and each one's state,
  health and dives left.

## Config

[BurrowerConfig](../../src/shared/Config/BurrowerConfig.luau), as `GameConfig.BURROWER`:
- the rock roll and cap;
- encounter timings and damage;
- radii;
- the states;
- the creature clip IDs (empty until uploaded);
- presentation.

The fight is `GameConfig.ENEMIES.BurrowerAlien`: health 120, bite 15, reach 5.5, leash 30,
equipment `None`, `codePlaceholder`, `allowMissingAnimations`, `damageCause = "Burrower"`. The
global living-enemy cap went from 19 to 21 for its budget.

## Studio check (2026-11-20)

Game place, fast mode, solo, code placeholder, driven from the server. Session log 2026-11-20.

- **The tell:** `OccupyNearestRock` marked an Iron rock 85 studs away. On the client its visible
  part moved in about 0.25 s bursts, at most 0.086 studs, roughly every 4–7 s. It returned exactly
  to rest, and the dust attachment appeared.
- **The encounter,** with the test player stood 2 studs off the rock's edge, then `TriggerBurrower`:
  1. It emerged at 1.3 s.
  2. It erupted for 30, cause Burrower.
  3. It stayed Exposed for 3 s.
  4. It went Burrowing, then Surfacing, then erupted for another 30.
  5. It was Exposed again, then fought (Chasing, Windup) and landed 15-damage bites.
- **Moving rocks:** with the player moved 45 studs off, it went Retreating at 3.1 s and its model
  was gone at 4.2 s, with one rock occupied (its own, the nearest free one).
- **Coming back and dying:** triggered again, it came back with its carried health (77/120). Killed,
  it dropped 2 Iron items (a Small rock).
- **Console:** no errors, only the placeholder warning.
- **Not checked in Studio:** the ×2 and ×0 damage scale from a real hit (command-bar code can't
  reach the running EnemySystem), a dive that actually travels, the natural roll with the flag on, a
  phone, two players, the real rig.

## Known issues

- **Phone performance:** the global cap rise (19 → 21, and 25 with the Nest) is unmeasured. The
  spec says to measure before the flag goes on.
- **No death clip yet:** the Burrower ragdolls like the other aliens. The Death clip waits for the
  rig.
- **No analytics yet:** `BurrowerEncounter` comes in step 6.
- **The Index entry** appears only with the flag on (`IndexConfig`).

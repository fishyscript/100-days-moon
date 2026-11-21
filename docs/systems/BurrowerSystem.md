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
  - Every mark depends on `SetNestAlive`. It defaults to alive. With a Nest in the world,
    [NestSystem](NestSystem.md) sets it alive when the run starts and false when the Nest's core
    dies, which clears every mark (2026-11-20).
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
- **Its body:** the installed rig, `ServerStorage.Assets.Enemies.BurrowerAlien`
  ([burrower](../assets/burrower.md), "Roblox contract"; wired 2026-11-20, see "The rig and its
  clips" below). Its clips sink it underground while it's buried. Before the rig, EnemyFactory
  built a code placeholder (a non-colliding box on a ground-level root, made invisible while
  buried); that path is still there for a missing template on other types.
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
- the buried-state clip IDs (BuriedIdle, Bulge, Erupt, ExposedIdle, DigAway);
- presentation.

The fight is `GameConfig.ENEMIES.BurrowerAlien`: health 120, bite 15, reach 5.5, leash 30,
equipment `None`, `hipHeight = 0.25`, its fight and death clips, `damageCause = "Burrower"`. The
global living-enemy cap went from 19 to 21 for its budget, then to 25 for the Nest's
([NestSystem](NestSystem.md)).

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

## Nest guards (2026-11-20)

Added for the Alien Nest's fight ([NestSystem](NestSystem.md), spec step 4). Source:
[BurrowerSystem](../../src/server/Systems/BurrowerSystem.luau).
- **`BurrowerSystem.SpawnGuard(position, sourceId)`** is how the Nest wakes one of its two buried
  guards. It spawns a Burrower at the ground under `position` and runs it on the same state machine
  without a rock:
  1. **Surfacing:** the bulge, 1.2 s. It's hidden and can't be hit; the client's bulge dust and cue
     are the tell.
  2. **Erupting:** 30 within 6 studs of its head, which faces the nearest player.
  3. **Exposed:** 3 s, taking ×2 damage.
  4. **The fight,** handed to the melee AI with its home at the post, so the 30-stud leash keeps it
     there.

  It never dives, never runs off to a rock, and drops no bonus ore. Kills pay EnemySystem's normal
  rewards.
- **Budget:** guards come from the Nest's `BUDGET`, not this system's. `SpawnGuard` checks only the
  run and `EnemySystem.HasLivingCapacity(1)`, and returns nil when there is no room (the Nest
  retries).
  - `livingCount` / `GetLivingCount()` count ambush Burrowers only, so a guard never blocks a rock's
    eruption.
  - Guards are counted in `guardCount`. `BurrowerStatus` now reads
    `occupied=<n> living=<n> guards=<n> nest=<bool>`, and lists guards with a `:guard` suffix.
- **Code shape:** the encounter's `homeRock`, `bonusMaterial` and `bonusSize` became optional, and
  `guard` and `guardHome` were added. `emerge` and `SpawnGuard` share a new `beginEncounter`
  (register, pivot, clips, death and destroy hooks, the runner thread). The ambush path is
  otherwise unchanged.
- **Standing up after an unanchor:** `setAnchored(false)` returns a Humanoid that is `FallingDown`,
  `Freefall` or `Ragdoll` to Running. A guard is anchored straight after it spawns, while its
  Humanoid is still falling, and came back `FallingDown`. With no colliding parts it then fell
  through the ground (to Y -445 in 3 s) in the step 4 Studio check. After the fix it held the pad
  through every state. Ambush Burrowers land before they are anchored, so they were never affected.

## Known issues

- **Phone performance:** the global cap rise (19 → 21, and 25 with the Nest) is unmeasured. The
  spec says to measure before the flag goes on.
- **Death clip (since 2026-11-20):** it plays its Death clip instead of ragdolling (see below).
- **Analytics:** `BurrowerEncounter` since step 6; see below.
- **The Index entry** appears only with the flag on (`IndexConfig`).

## The Lava Tube's pinned rock (2026-11-20)

Phase 2 step 5 ([LavaTubeSystem](LavaTubeSystem.md)): one rock in the tube's ore pocket always holds
a Burrower while the Nest lives.
- **`SetPocketRocks(nodeIds)`**, called by LavaTubeSystem at `Init`, picks one rock by the world seed
  (`BurrowerRules.PickPinnedRock`, the same pick whatever the list's order) and returns it.
- **When it rolls** (the run starting, or the rock appearing), the pinned rock is marked with
  `pinned = true`, only with `BURROWER.ENABLED`, and counted in `pinnedCount`, not against
  `MAX_OCCUPIED`. The pocket's other rocks (any rock with a `siteId`) never roll.
- **When the Nest dies** it goes quiet with every other mark (`clearAllMarks`).
- **Once triggered** the mark is spent, like any rock's: rocks roll once per run. If its Burrower
  digs into another rock, the encounter carries `pinned` to the new mark, so it stays outside
  `MAX_OCCUPIED` (a review fix: before it, the cap could reach 7).
- **API:** `GetPinnedRock`, `IsRockOccupied(nodeId)`. `BurrowerStatus` now shows `pinned=`.
- **Studio check:** at level 3, `occupied=6 pinned=1`. `TriggerBurrower` beside the pinned rock
  erupted it in the tube's walkway, and it fought there.

Source: [BurrowerSystem](../../src/server/Systems/BurrowerSystem.luau).

## Analytics and sounds (2026-11-20)

Step 6, first part ([exploration-phase-2](../specs/exploration-phase-2.md#step-6-first-part-tapes-analytics-and-sound-slots-2026-11-20)).
- **`BurrowerEncounter`** is logged when an ambush Burrower's encounter ends (`endEncounter`, not a
  Nest guard's: the Nest's fight has `NestDestroyed`), through
  [RunEventLog](../../src/server/Modules/RunEventLog.luau), against the player whose pickaxe hit set
  it off (any crew member if they left).
  - **Value:** the dives it used (`BurrowerRules.DivesUsed`: rolled minus left).
  - **Fields:** the outcome (`BurrowerRules.EncounterOutcome`), `Rock` or `Pocket` (the Lava Tube's
    pinned rock, carried through a relocation), and the day band.
  - **Outcomes, first match wins:** `Killed` (it died); `PlayerDied` (the miner died during the
    encounter, watched on their `IsAlive` attribute, the game's one death signal, since
    PlayerLifeSystem also counts a character or root removed before `Humanoid.Died`; `endEncounter`
    disconnects the watch); `Escaped` (it dug away and marked another rock); `Vanished` (it dug away
    with no rock to hide in, because the Nest is dead or none is free, so it's gone for the run);
    `Ended` (the run ended or its model was cleared). `Vanished` was split from `Escaped` in review.
  - A Burrower that escapes and is set off again is a new encounter with a new roll, so one
    Burrower can log `Escaped` more than once.
- **Death cause:** `PlayerDeath` already reports `Burrower` for its eruption and bite (step 2:
  `ENCOUNTER.DAMAGE_CAUSE`, `ENEMIES.BurrowerAlien.damageCause`).
- **Sounds** ([BurrowerPresentationController](../../src/client/Controllers/BurrowerPresentationController.luau)):
  `burrower_dig` when its `EnemyState` turns `Burrowing` or `Retreating`, and `burrower_bite` when it
  turns `Windup` (EnemySystem's melee windup, `PRESENTATION.BITE_STATE`). Its hurt and death play
  `burrower_hurt` and `burrower_death` through `CombatFeedbackConfig.ENEMY.CUES_BY_TYPE`. All of them,
  and the step 2 scrape, rumble and erupt, are blank until takes are picked and uploaded; meanwhile
  hurt and death fall back to the generic alien cues and the rest are silent.
- **Studio check** (both flags on for the check, seed 104729): `TriggerBurrower` on the tube's pinned
  rock, then its Humanoid killed mid-dive, logged `BurrowerEncounter` value 1 with
  `Killed,Pocket,1-2`. `PlayerDied`, `Escaped` and `Ended` are covered offline only
  (`BurrowerRulesTests`).

## The rig and its clips (2026-11-20)

The asset session's branch `claude/phase1-assets-34ae1f` was merged (a480457) at the human's request
("merge the branch and wire the Burrower clips"). Sources:
[GameConfig](../../src/shared/Config/GameConfig.luau) (`ENEMIES.BurrowerAlien`),
[BurrowerConfig](../../src/shared/Config/BurrowerConfig.luau) (`ANIMATIONS`),
[EnemySystem](../../src/server/Systems/EnemySystem.luau), [EnemyFactory](../../src/server/Modules/EnemyFactory.luau),
clip IDs from [burrower](../assets/burrower.md) ("Clips") and `tools/model-install/uploaded-assets.json`.
- **Fight clips** (`ENEMIES.BurrowerAlien`): idle ExposedIdle, attack Bite (its `Strike` marker at
  0.45 s matches `attackWindupSeconds`), walk Crawl (in place at 10 studs/s, its walk speed), and
  Crawl again for jump and fall. `codePlaceholder` and `allowMissingAnimations` are gone, so a
  missing template or clip is now an error.
- **Buried clips** (`BURROWER.ANIMATIONS`): BuriedIdle, Bulge, Erupt (`Strike` at 0.5 s, the same as
  `ERUPT_STRIKE_FALLBACK_SECONDS`), ExposedIdle, DigAway. BurrowerSystem already played them once
  set.
- **Death clip:** `deathAnimationId` (new in EnemySystem; see
  [EnemySystem](EnemySystem.md#death-clips-and-hipheight-2026-11-20)). The rig's parts are all massless and
  non-colliding, so the ragdoll would have nothing solid and the body would fall through the ground.
  The Death clip plays instead, freezes on its last frame, and the root slab is made to collide so
  the corpse rests on it. It stays a carryable fuel corpse.
- **HipHeight 0.25** (`hipHeight`, new in EnemyFactory): with the rig's own HipHeight of 0, the
  Burrower went into `Freefall` the moment it was unanchored to erupt (its root 0.3 studs over the
  ground instead of 0.5) and fell through the terrain, since nothing on it collides. A quarter stud
  keeps the Humanoid standing. `rootLift` reads the Humanoid, so the buried placements follow.
- **Studio check** (game place, both flags off: `OccupyNearestRock` and `TriggerBurrower` work
  without them; solo):
  - Before the fix: erupting with the player 85 studs away, it dropped through the ground within
    0.2 s.
  - With 0.25, from the same rock: erupt, dazed (ExposedIdle looping) and dig-away all stayed
    `Running` on the floor. With the player close: a full dive (DigAway, Bulge, Erupt, ExposedIdle),
    then the fight: Crawl while chasing, Bite through windup and recovery, ExposedIdle between bites,
    still standing over Slate and Basalt.
  - Killed (Health 0): the Death clip played and froze at 1.45 s, the root collided, the corpse held
    its height for 4 s and moved to WorldItems. The server's joints matched the clip's last keyframe
    (a 14° slump with the body down 0.62 studs). No clip load errors and no placeholder warning.
- **Review** (a fresh subagent): no blockers. Fixed: the hold now replays the clip if it already
  ended (a slow frame past the 0.05 s margin would otherwise leave the corpse standing), and a corpse
  restored from the sack takes its final pose again (`holdDeathPose`, offline only). Noted: the 0.25
  lift also raises the anchored buried clips a quarter stud, so BuriedIdle's shell shows about
  0.65 studs instead of 0.4 (verify how it reads); a corpse grabbed during the clip freezes
  mid-roll until it's let go.
- **Not checked:** how it reads on a rendering client (locked screen), carrying the corpse, storing
  and restoring it from a sack, a Nest guard with the rig (sites flag off), a phone.

## The effects wired (2026-11-21)

The asset session's templates in `ReplicatedStorage.Shared.Assets.VFX` (Studio-authored, so the
published place needs them too) replace the code-built dust in
[BurrowerPresentationController](../../src/client/Controllers/BurrowerPresentationController.luau),
played through [VFXEmit](VFXEmit.md). Keys in [BurrowerConfig](../../src/shared/Config/BurrowerConfig.luau)
`PRESENTATION` (`DUST_*` and the `*_DUST_COUNT` keys are gone):
- `WISP_EFFECT` (`BurrowerRockWisp`) at the rock's base on each idle tell (still only within
  `TELL_MAX_DISTANCE_STUDS` of the camera).
- `BULGE_EFFECT` (`BurrowerBulge`) at the rock on the first hit's windup, and at its feet on
  `Surfacing` (each resurfacing, and a Nest guard coming up).
- `ERUPT_EFFECT` (`BurrowerEruption`) at its feet on `Erupting`.
- `TRAIL_EFFECT` (`BurrowerTrail`) while `Burrowing`: started once its root has streamed in, moved
  under it every `TRAIL_STEP_SECONDS`, and ended by switching its emitters off, then `stop()` after
  `TRAIL_FADE_SECONDS` (1.4) so the dust fades first. `TRAIL_EFFECT_SECONDS` (10) is the template's
  run; BurrowerRules checks a dig plus the longest dive (4.15 s) fits in it.
- The bulge and eruption at its feet are tilted to the ground's slope (`groundFrame`: a ray of
  `GROUND_PROBE_STUDS` each way, colliding parts only, skipping `Workspace.Runtime` and the local
  character), since their cracks and ring are flat.
- `BurrowerRules.ValidateConfig` now checks `PRESENTATION` (names and positive timings).
- **Two fixes found in Play:**
  - The first eruption never played, the old dust burst and the erupt sound included. A triggered
    rock's Burrower is spawned and erupted in one server step, so the client's first look already
    reads `Erupting`, and first looks played no one-shot. Now a first look at `Surfacing` or
    `Erupting` (the states a Burrower is born into) still plays it.
  - The model reaches the client before its root part streams in (enemy models aren't atomic), so
    the bulge and eruption wait up to `ROOT_WAIT_SECONDS` (1) for the root, and play only if the
    state hasn't changed.
- **Studio check** (game place, sites flag on for the check only, seed 104729, solo, the player kept at full health,
the client camera pinned at the Nest (the locked screen doesn't move it); a client listener logged
each effect copy appearing):
  - the wisp every 4–7 s at an occupied rock;
  - the bulge at the windup, then the eruption 1.2 s later beside the rock;
  - a dive: the trail, the bulge, the eruption;
  - both Nest guards' bulge and eruption at their posts.

  No warnings. The looks weren't seen (locked screen).

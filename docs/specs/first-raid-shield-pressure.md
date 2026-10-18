# First recurring raid: level-1 shield pressure

Status: **option A approved and implemented** (2026-10-17); playtest
measurement pending. QA issue I19 in
[qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md).

## Problem

Two testers kept dying around Day 3, the first recurring raid. A measured
solo run on 2026-10-17 (phone emulator, normal speed) showed the cause
(source: the I19 row of the QA backlog, commit `15cad71`):

- Enemies landed 256.6 s after Day 1, as the source predicts
  ([raid-timing-findings](../../tools/qa/raid-timing-findings.md)).
- The shield had 39 % fuel when they landed. Three SwordAliens drained
  **38.6 % in 8 s** by hitting it.
- With the shield down, refuelling was blocked by the nearby aliens and the
  player died 13 s later from their attacks. Oxygen was still at 31.

The level-1 shield is uniquely fragile because enemy shield damage is a
fixed raw amount but level 1 holds very little raw fuel
([GameConfig.luau](../../src/shared/Config/GameConfig.luau) `GENERATOR.LEVELS`,
`ENEMIES` SwordAlien/RifleAlien):

| Level | Raw capacity | SwordAlien hit (3 raw) | RifleAlien hit (2 raw) |
|---:|---:|---:|---:|
| 1 | 100 | 3 % | 2 % |
| 2 | 300 | 1 % | 0.67 % |
| 3 | 750 | 0.4 % | 0.27 % |
| 4 | 1500 | 0.2 % | 0.13 % |

Three SwordAliens attack every 1.6 s each, so they remove about 5.6 % a
second at level 1. Even a full shield lasts about 18 s. Clearing three
75-HP aliens with the starting pickaxe (15 damage, 0.9 s cooldown) takes
about 14 s of landed hits while the aliens also hit the player. The
shield gives a new player almost no protection in the first raid.

## Goal

A new solo player who fights at the generator can survive wave 1 of the
first recurring raid without the shield collapsing in seconds. The raid
must still cost fuel and feel dangerous. Change one lever, measure it,
then decide whether a second lever is needed.

## Options (pick one to try first)

| | Lever | Effect at level 1 with 3 SwordAliens | Risk |
|---|---|---|---|
| **A (recommended)** | Per-level enemy shield-damage multiplier, `GENERATOR.LEVELS[n].enemyShieldDamageMultiplier`; level 1 = 0.35, other levels 1.0 | ~2 %/s; full shield ~50 s, 39 % lasts ~20 s | Low. Only level 1 changes; later levels and all other rules unchanged |
| B | Smaller first recurring raid: one wave of 3 SwordAliens at 45 HP instead of 2 waves at 75 HP | Shield drain unchanged; aliens die about 40 % faster | Medium. Changes raid pacing and the step up from First Contact |
| C | Cap enemy shield damage per second per generator, e.g. 2 %/s at level 1 | Bounded drain however many aliens attack | Medium. Large crews' raids also get capped; needs party testing |
| D | Allow refuelling while the shield is down even with aliens nearby | Recovery possible mid-raid | High. Fuel spam can trivialise raids; reverses the Oct 8 design decision (`docs/superpowers/specs/2026-10-08-discord-gameplay-bugfixes.md`) |

**Recommendation: A.** The measurement shows the per-hit cost against
level 1's small capacity is the main cause. A is one number per level,
scales cleanly if later levels need tuning, and leaves raid composition,
refuel rules and oxygen alone. The 0.35 value is a starting point to test,
not a final balance.

## Server/client split (option A)

- Server only. [EnemySystem](../../src/server/Systems/EnemySystem.luau)
  applies shield damage to [ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau).
  Multiply the enemy's `shieldDamageRawUnits` by the current level's
  multiplier (default 1.0 when the key is absent) at the point the raw
  damage is consumed.
- Client: no change. The fuel meter already follows the replicated
  `FuelPercent`.

## Remotes and validation

None added or changed.

## Data saved

None. Run-only state.

## Config keys

- `GENERATOR.LEVELS[1].enemyShieldDamageMultiplier = 0.35`
- `GENERATOR.LEVELS[2..5].enemyShieldDamageMultiplier = 1` (explicit, so
  the table documents itself)

## Acceptance checks (playtest)

Use the sampler `tools/qa/raid-timing-sampler.server.luau`. Run normal
speed and solo, with both the phone emulator and desktop.

1. **Measured baseline repeated:** deliver all three First Contact bodies
   (about 90 % at Day 1, about 39 % when wave 1 lands, as in the
   2026-10-17 run). The shield stays up for at least 15 s of wave-1
   contact. It lasted 8 s before this change.
2. **Fighting at the generator:** in that run, a player using the pickaxe
   at the generator clears wave 1 before the shield drops. The shield
   still loses at least 10 % during the fight.
3. **No change at level 2+:** with a level-2 generator, the fuel lost per
   SwordAlien hit is still 1 %.
4. **Touch:** on the phone emulator, fighting wave 1 at the generator is
   survivable with hold-to-mine and the pickaxe.
5. Fix every console error or warning the change causes.

**Known limit (correction, 2026-10-17):** an untouched generator, with
only the startup body, still drains to empty from passive drain at about
250 s, right when the raid lands (see the Problem section). Option A
can't help there. An earlier draft listed this as check 1; it was
removed because no shield-damage change can pass it. If playtests show
players often arrive near empty, the next lever is startup fuel or raid
timing.

## Out of scope

Raid frequency (I20), solo vs party scaling (I22), oxygen trip length
(I21), and the 250 s startup-fuel timing (see Known limit).

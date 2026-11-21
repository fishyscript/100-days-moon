# Oxygen

## Purpose

Owns server oxygen capacity, shield refill, outside drain, and the elapsed time passed to suffocation damage. Opening protection, raid cinematics, participation, and life state gate updates. [Oxygen.luau](../../src/server/Systems/Oxygen.luau)

## Code

- Server: [Oxygen.luau](../../src/server/Systems/Oxygen.luau); damage is delegated to [PlayerLifeSystem.luau](../../src/server/Systems/PlayerLifeSystem.luau).
- Client: [VitalsHUDController.luau](../../src/client/Controllers/VitalsHUDController.luau) renders oxygen and hunger; [BreathingAudioController.luau](../../src/client/Controllers/BreathingAudioController.luau) plays breathing outside the shield after visor closure.
- Shared: [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau) resolves capacity tiers; [RunOpeningRules.luau](../../src/shared/Modules/RunOpeningRules.luau) supplies opening protection/drain decisions. Visor presentation is documented in [HelmetPresentation](HelmetPresentation.md).
- Related design: [Oxygen](../DESIGN.md#oxygen).

## Remotes and data

No oxygen request packet is registered. The server writes player attributes `Oxygen`, `MaxOxygen`, `IsInsideShield`, and the configured oxygen-tier attribute. Capacity upgrades change the maximum without directly refilling current oxygen. `RestoreCapacityTier` validates membership, finite nonnegative integer tier, and a supported capacity; state is held in attributes rather than saved by this module. [Oxygen.luau](../../src/server/Systems/Oxygen.luau)

The HUD observes attributes; breathing additionally requires an active run, a living participant, and a fully closed visor. [VitalsHUDController.luau](../../src/client/Controllers/VitalsHUDController.luau), [BreathingAudioController.luau](../../src/client/Controllers/BreathingAudioController.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `OXYGEN.MAX`, `STARTING`, `REFILL_SECONDS`, `DRAIN_PER_SECOND`, `SPRINT_DRAIN_MULTIPLIER`, `TUTORIAL_DRAIN_MULTIPLIER`, `LOW_WARNING_RATIO`, `SUFFOCATION_DAMAGE_PER_SECOND`, `UPDATE_INTERVAL_SECONDS`; `SPRINT.MOVEMENT_SPEED_THRESHOLD`; `RUN_OPENING.ATTRIBUTES`, `PHASES`, and `REFUELING`. Capacity definitions come from `UPGRADES` through UpgradeCatalog. Client presentation reads `AUDIO.BREATHING`, `AUDIO.GENERAL`, `VISOR`, `HUD.OXYGEN_WARNING`, `HUD.LUNAR_STYLE`, `HUNGER`, and opening/cinematic HUD settings. [Server reads](../../src/server/Systems/Oxygen.luau), [HUD reads](../../src/client/Controllers/VitalsHUDController.luau), [audio reads](../../src/client/Controllers/BreathingAudioController.luau)

## Low-oxygen warnings (2026-11-05)

The client warns in three steps as the tank drains (all in
[VitalsHUDController](../../src/client/Controllers/VitalsHUDController.luau)):

| Share of tank | What happens | Config |
|---|---|---|
| 30% | "Oxygen Low — Head Back to the Shield!", once per drain, with the normal notification sound | `AmbienceConfig.OXYGEN.LOW_NOTICE_RATIO` |
| 25% | The low-oxygen warning sound starts looping; the once-per-run upgrade tip | `GameConfig.OXYGEN.LOW_WARNING_RATIO` |
| 10% | "Oxygen Critical — Get to the Shield!", silent, repeating every 10 s | `AmbienceConfig.OXYGEN.CRITICAL_RATIO` |

The 30% notice is release list item 7 ("Notify the player about their oxygen being low
once there is only 30% left of it"). Details:
- It shows only when oxygen drains through 30% between two comparable snapshots. A
  snapshot already below 30% after a join, respawn, cinematic or capacity change only
  marks it shown.
- It shows again only after the tank refills past 35% (`LOW_NOTICE_HYSTERESIS_RATIO`).
- It keeps the notification sound, because the warning loop hasn't started at 30%. The
  critical notice and low fuel are silent by the human's choice.

**Tests:** `tools/ambience/run-ambience-tests.mjs` covers draining through, bobbing
around 30%, the re-arm, and hydration; both mutations are caught.

**Studio:** a Play outside the dome drained from 32%, and the notice appeared with its red
dot. Phone is (verify).

## Known issues

- (verify) The configured breathing Sound must exist in SoundService; the controller warns and disables breathing if missing. Confirm playback and mobile warning presentation in Studio. [BreathingAudioController.luau](../../src/client/Controllers/BreathingAudioController.luau)
- Discovery hint: the first time per run oxygen drops below 25% at capacity tier 0, the client shows one notice to craft Oxygen Capacity (or a bracelet first), via `GameConfig.OXYGEN.UPGRADE_HINT` and VitalsHUDController (QA I21, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- Class modifier (2026-11-08): normal drain outside the shield is multiplied by the run class's `oxygenDrainMultiplier` (`ExpeditionClassState.GetModifier`); 1 for every class except the Pioneer's 0.85 ([ClassSystem](ClassSystem.md#exclusive-classes-the-pioneer-2026-11-08)). The opening refuel phase keeps its fixed rate. The survival fixture checks the scaled drain.

## 35 % notice and the air bubble (2026-11-15)

From the approved [generator-health-and-oxygen-bubble](../specs/generator-health-and-oxygen-bubble.md).
- The "Oxygen Low" notice fires at 35 % (`AmbienceConfig.OXYGEN.LOW_NOTICE_RATIO`) and
  re-arms above 40 %. Its copy is now "Head Back to the Generator!", and the critical one
  "Get to the Generator!". Ambience tests (83) cover the new thresholds.
- Refill is unchanged in code, but `IsPositionInsideActiveShield` now means inside the
  fixed 48-stud air bubble while the generator is powered and not destroyed
  ([ShieldGenerator](ShieldGenerator.md)).

## Refill (2026-11-20)

- **`Oxygen.Refill(player)`** sets a living run player's `Oxygen` to `GetMaxOxygen(player)` and
  returns true; false for a player not in the run or dead. Used by the Lava Tube's air pocket
  ([LavaTubeSystem](LavaTubeSystem.md)), once per player per run, which plays the existing
  `oxygen_refill` cue on that player's client.

Source: [Oxygen](../../src/server/Systems/Oxygen.luau).

## Sprinting no longer drains faster; bigger tanks (2026-11-21)

- **Asked** (Human, chat, 2026-11-21 (playtested on mobile)): "remove the thing where sprinting makes your oxygen go down quicker" and
  "increase the amount of oxygen the player gets with each upgrade so that it's not too annoying".
- `GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER` 2 → 1. World generation plans required-content reach
  with the new `PLANNING_SPRINT_DRAIN_MULTIPLIER` (2, the old value), read by
  `WorldGeometry.GetMaximumRequiredContentRadius`, so every seed's map is unchanged.
- Tanks `OxygenCapacityUpgradeT1/T2/T3` 90/165/300 → 120/210/360 (base stays 45). The final tank may
  now exceed `PLANNED_CRAFTED_TANK_MAX` (300): UpgradeCatalog checks "at least" instead of "equal",
  since a bigger tank only adds slack to generation's reach.
- The upgrade hint reads "... FOR A BIGGER TANK" (it said "TO DOUBLE YOUR TANK").
- Tests: UpgradeCatalogTests, ExpeditionIntegrationTests, MapGenerationTests (the planning key).
- Map unchanged in Studio: seed 350273735 still reports digest `4edc7a29` (2026-11-21, after the
  change), the same as before it.

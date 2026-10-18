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

## Known issues

- (verify) The configured breathing Sound must exist in SoundService; the controller warns and disables breathing if missing. Confirm playback and mobile warning presentation in Studio. [BreathingAudioController.luau](../../src/client/Controllers/BreathingAudioController.luau)
- Discovery hint: the first time per run oxygen drops below 25% at capacity tier 0, the client shows one notice to craft Oxygen Capacity (or a bracelet first), via `GameConfig.OXYGEN.UPGRADE_HINT` and VitalsHUDController (QA I21, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

# ShieldGenerator

## Purpose

Owns generator fuel, startup/restart and level progression, shield bounds/damage, generator visuals, and authoritative physical fuel intake. [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau)

## Code

- Server: [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau).
- Client: [GeneratorFuelVfxController.luau](../../src/client/Controllers/GeneratorFuelVfxController.luau), [GeneratorAmbienceController.luau](../../src/client/Controllers/GeneratorAmbienceController.luau), and generator panels in [SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau).
- Shared/server rules: [ShieldFuelRules.luau](../../src/shared/Modules/ShieldFuelRules.luau), [GrinderIntakeRules.luau](../../src/shared/Modules/GrinderIntakeRules.luau), [RunOpeningRules.luau](../../src/shared/Modules/RunOpeningRules.luau), [RegionCatalog.luau](../../src/shared/Config/RegionCatalog.luau), [WorldGeometry.luau](../../src/shared/Modules/WorldGeometry.luau), and [EnemyGeneratorFocusRules.luau](../../src/server/Modules/EnemyGeneratorFocusRules.luau).
- Related: [shield design](../DESIGN.md#shield-generator-the-campfire-reinvented), [CampConstructionSystem](CampConstructionSystem.md), [MapRevealSystem](MapRevealSystem.md).

- Enemy shield hits: `DamageShield` scales each hit's raw damage by the current level's `GENERATOR.LEVELS[n].enemyShieldDamageMultiplier` through [ShieldFuelRules.ResolveEnemyShieldDamage](../../src/shared/Modules/ShieldFuelRules.luau). Level 1 is 0.35 (a SwordAlien hit costs 1.05 % instead of 3 %); levels 2–5 are 1. Callers are EnemySystem sword strikes and EnemyProjectileSystem rifle hits ([spec](../specs/first-raid-shield-pressure.md), QA I19).

## Remotes and data

Fuel is accepted through server overlap/drag integration, not a client AddFuel packet. Validation checks opening/run state, positive finite fuel, registered item, intake overlap, grinder capture priority, nearby enemy blocking, and acceptance capacity/readiness; required opening corpses need a prior pickup revision. Last-interactor class modifiers affect credit. [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau)

Sends `GeneratorFuelBurst { position }` to clients and `GeneratorFuelRejected { reason }` to the last interactor for blocked attempts. Marker attributes include `Level`, `FuelPercent`, `RechargePercent`, `ShieldCenter`, `ShieldRadius`, and `IsActive`. Server callbacks expose level/power/fuel changes; state is run-local. Intermediate levels drain; the maximum level regenerates after the damage delay only while fuel remains above zero. [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau), [Network.luau](../../src/shared/Modules/Network.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `GENERATOR.LEVELS`, starting/first-active levels, startup/restart fuel requirements and percentages, maximum fuel, max-level shield capacity/regeneration, intake interval, `VISUALS`, `FUEL_INTAKE`, `COLLISION`, and `PRESENTATION`; `RUN.STATE_REPLICATION_INTERVAL_SECONDS`, `RUN_OPENING` construction/corpse-fuel/phase/oxygen-reserve attributes, `MAP_GENERATION` readiness/reveal attributes, `CRAFTING.GRINDER`, and enemy tag/path-label settings. Audio clients also read `AUDIO.GENERAL` and `AUDIO.GENERATOR_AMBIENCE`. [Server](../../src/server/Systems/ShieldGenerator.luau), [VFX](../../src/client/Controllers/GeneratorFuelVfxController.luau), [ambience](../../src/client/Controllers/GeneratorAmbienceController.luau)

## Known issues

- Settings step 9: [GeneratorFuelVfxController](../../src/client/Controllers/GeneratorFuelVfxController.luau)
  scales each fuel burst at emission using the current local Performance Mode.
  Audio stays in the SFX mix; fuel acceptance and server visuals are unchanged.
  Sources: [GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau),
  [AudioMixer](../../src/shared/Modules/AudioMixer.luau), [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Confirm authored generator templates, intake geometry, fuel particles, and sound sources. Client effects warn/disable when required assets are missing or invalid; successful server fuel consumption does not imply presentation succeeded. [GeneratorFuelVfxController.luau](../../src/client/Controllers/GeneratorFuelVfxController.luau), [GeneratorAmbienceController.luau](../../src/client/Controllers/GeneratorAmbienceController.luau)

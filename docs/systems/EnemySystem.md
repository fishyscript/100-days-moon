# EnemySystem

## Purpose

Owns live enemy creation, targeting/navigation, attack coordination, damage reactions and conversion into carryable fuel corpses. Melee attacks resolve here; RifleAlien shots delegate to [EnemyProjectileSystem](EnemyProjectileSystem.md). [Implementation](../../src/server/Systems/EnemySystem.luau). Related: [raids](RaidDirector.md), [player melee](MeleeSystem.md), [ranged weapons](RangedWeaponSystem.md), [opening QA](../OnboardingCombatQA.md).

## Code

- [EnemySystem.luau](../../src/server/Systems/EnemySystem.luau) exposes `Spawn`, enemy resolution/alive/damage/capacity APIs, enemy-defeat subscriptions and opening-corpse registration/fallback APIs. Its timed loop updates live records; terminal runs destroy tracked models.
- [EnemyFactory.luau](../../src/server/Modules/EnemyFactory.luau) supplies rigs, equipment and collision setup. [EnemyCombatRules.luau](../../src/server/Modules/EnemyCombatRules.luau) bounds final ranged aim correction and full-reaction cooldown; [EnemyCoordinationRules.luau](../../src/server/Modules/EnemyCoordinationRules.luau) handles combined attack limits and melee slot leases.
- [EnemyGeneratorFocusRules.luau](../../src/server/Modules/EnemyGeneratorFocusRules.luau) governs shield-breach commitment; [EnemyStuckRules.luau](../../src/server/Modules/EnemyStuckRules.luau) measures no-progress escalation. The consumer repaths, changes retry side and requests a jump as recovery progresses. [Movement implementation](../../src/server/Systems/EnemySystem.luau).
- [EnemyHUDController.luau](../../src/client/Controllers/EnemyHUDController.luau) chooses an aimed enemy, a briefly focused enemy, or a nearby threat targeting the local user; it reads health from the replicated Humanoid and updates the authored target panel.
- [CombatDamageController.luau](../../src/client/Controllers/CombatDamageController.luau) validates display-only damage cues and feeds [CombatDamageStore.luau](../../src/shared/UI/Foundation/CombatDamageStore.luau); [CombatDirectionRules.luau](../../src/shared/Modules/CombatDirectionRules.luau) resolves a camera-relative horizontal angle.

## Remotes and data

- No client request remote directly calls `EnemySystem.Damage`. Its trusted server callers must supply positive finite damage during an active run; the method reports applied/killed/healthRatio, aggro and optional knockback. [Damage API](../../src/server/Systems/EnemySystem.luau).
- Enemy melee checks attack validity again at contact and calls `RunState.CanPlayerTakeDamage`; actual health loss sends owner-only `CombatDamageFeedback {sourcePosition, kind=Melee}`. The packet is display-only and also serves projectiles. [Strike resolution](../../src/server/Systems/EnemySystem.luau), [schema](../../src/shared/Modules/Network.luau).
- Models replicate `EnemyId`, `EnemySourceId`, `EnemyState`, `EnemyDead`, `TargetUserId`, health, shield-target eligibility and generator-focus attributes. Enemy/corpse tags distinguish live models from remains; the HUD follows the live tag. [Server](../../src/server/Systems/EnemySystem.luau), [factory](../../src/server/Modules/EnemyFactory.luau), [HUD](../../src/client/Controllers/EnemyHUDController.luau).
- Death cancels attacks/navigation/source projectiles, ragdolls the model and registers a rigid-carry external world item with `{kind="EnemyCorpse", corpseId, enemyType, fuelValue}`. Sack storage moves that existing model to server storage and restores through a registered restorer. Opening remains carry separate identity/required-fuel attributes and notify the opening system. These are run-local identities, not enemy-owned datastore records. [Corpse lifecycle](../../src/server/Systems/EnemySystem.luau).

## Config

- [GameConfig.ENEMIES](../../src/shared/Config/GameConfig.luau) owns enemy types/definitions, runtime/template/tag/collision names, living cap, aggro/update/path/raycast settings, `GENERATOR_BREACH_FOCUS`, `STUCK_RECOVERY`, `COORDINATION`, `HIT_REACTION`, `PRESENTATION` and `HUD`. [Server consumer](../../src/server/Systems/EnemySystem.luau), [HUD consumer](../../src/client/Controllers/EnemyHUDController.luau).
- Coordination currently caps combined attackers per player at 3 with a 0.25-second shared attack-start floor; melee inner slots use leases and a separate cap. [Config](../../src/shared/Config/GameConfig.luau), [rules](../../src/server/Modules/EnemyCoordinationRules.luau).
- Additional reads include `RANGED_WEAPONS` projectile definition linkage, `RAIDS.SCHEDULE`/presentation source attribute, `GENERATOR.FIRST_ACTIVE_LEVEL`, `RUN_OPENING.CORPSE_FUEL`, and `HUD.DIRECTIONAL_DAMAGE` in the damage-cue client. [Server](../../src/server/Systems/EnemySystem.luau), [damage controller](../../src/client/Controllers/CombatDamageController.luau).

## Known issues

- (verify) Exercise authored enemy navigation, windup/marker timing and combined melee/rifle pressure on multiple players; static rules do not establish in-game fairness or path recovery. [AI/attacks](../../src/server/Systems/EnemySystem.luau).
- (verify) Check shield breach commitment and restored-shield behavior for raid enemies versus POI enemies with `canTargetShield=false`; preserve opening corpse identity through drag, loss and recovery. [Focus rules](../../src/server/Modules/EnemyGeneratorFocusRules.luau), [corpse code](../../src/server/Systems/EnemySystem.luau).
- (verify) Confirm the configured EnemyTargetPanel hierarchy and directional cue on touch screen sizes. [Enemy HUD](../../src/client/Controllers/EnemyHUDController.luau), [damage cue](../../src/client/Controllers/CombatDamageController.luau).

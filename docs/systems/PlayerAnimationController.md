# PlayerAnimationController

## Purpose

Configures the local astronaut's standard Roblox Animate slots and layers optional crouch, interaction, landing and damage clips. It also recovers stale locomotion playback once the character is grounded and stationary. [Controller](../../src/client/Controllers/PlayerAnimationController.luau). Related: [life/death animation](PlayerLifeSystem.md), [SprintSystem](SprintSystem.md), [LowGravitySystem](LowGravitySystem.md), [melee swing](MeleeSystem.md).

## Code

- [PlayerAnimationController.luau](../../src/client/Controllers/PlayerAnimationController.luau) waits for the character Humanoid, server-created Animator and authored `Animate`, patches standard animation children, switches run/sprint IDs on `IsSprinting`, and disposes character tracks/connections on replacement.
- [PlayerAnimationConfig.luau](../../src/shared/Config/PlayerAnimationConfig.luau) owns overrides, normalization and fallback IDs. Blank optional action slots can remain unavailable; Sprint and crouch have explicit fallback slots. Death is consumed separately by [PlayerLifeSystem](../../src/server/Systems/PlayerLifeSystem.luau), and pickaxe/Knife swings by combat consumers.
- [PlayerMovementRules.luau](../../src/shared/Modules/PlayerMovementRules.luau) centralizes grounded-stationary checks, horizontal speed and normalized animation-ID matching. Idle recovery restarts stock Animate once when a stale configured locomotion track is observed after the stationary grace. [Recovery consumer](../../src/client/Controllers/PlayerAnimationController.luau).

## Remotes and data

This controller registers no network request or persistence. It observes local Humanoid health/state/running signals, Animator playback, player/character `IsCrouching`, player `IsSprinting`, and local ProximityPrompt triggers. `PlayInteract()` / `PlayDamage()` expose optional one-shot presentation; health loss has a local damage animation cooldown. [Lifecycle and API](../../src/client/Controllers/PlayerAnimationController.luau).

## Config

- [GameConfig.PLAYER_ANIMATIONS](../../src/shared/Config/GameConfig.luau) supplies Animate readiness timeout, fades, crouch movement threshold, idle recovery poll/grace/movement/speed thresholds and damage cooldown. [Runtime reads](../../src/client/Controllers/PlayerAnimationController.luau).
- Asset IDs and fallbacks live in [PlayerAnimationConfig](../../src/shared/Config/PlayerAnimationConfig.luau), independently of these runtime timings. The current Death, Damage and Interact overrides are blank; the controller's optional action loader and the server death fallback decide the resulting presentation. [Client](../../src/client/Controllers/PlayerAnimationController.luau), [server](../../src/server/Systems/PlayerLifeSystem.luau).

## Known issues

- (verify) Check authored rig/Animate hierarchy and asset playback permissions in Studio, including walk/sprint-to-idle, lunar landing, character replacement and idle recovery while an action clip plays. Missing Animate/Animator branches warn and skip affected setup. [Controller](../../src/client/Controllers/PlayerAnimationController.luau).

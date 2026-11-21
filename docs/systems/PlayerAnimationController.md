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

## Idle repair retries (2026-11-21)

- **Report:** the human sometimes sees the player walking in place while standing still.
- **Not reproduced** in a Studio session driven by script (locked screen, so tracks were read,
  not watched): walk-stop, sprint-stop with the sprint cleared at 0 to 1 s, jumps inside and
  outside the shield, four slopes in low gravity, and an anchored root mid-walk all ended on Idle
  or IdleAlt with no repair needed. Both idle clips bend the legs together (no stepping).
- **Hardened instead**, at the two weak points a code read found:
  - The repair ran once per stop (`idleRecoveryRestarted`), so a walk that came back after it (a
    late `Running` event, a low-gravity bounce) stayed on until the player moved. It now checks
    again at most every `IDLE_RECOVERY_RETRY_SECONDS` (1) while the player stays still
    (`lastIdleScanAt`, `lastIdleRestartAt`; `PlayerMovementRules.ShouldRestartAnimate` takes the
    time since the last restart).
  - `IDLE_HORIZONTAL_SPEED_THRESHOLD` was 1, above stock Animate's 0.75 studs/s walk threshold, so
    between the two the repair fought a real slow walk. It is 0.5 now.
  - An anchored root (crafting, raid cinematics) counts as no move input, so held keys can't block
    the repair.
- **Checked in Studio:** `PlayerMovementRulesTests` (26 cases; the offline runner can't run this
  suite because its Enum stand-ins don't match). A forced stale walk was cleared at once, a second
  one inside the window was cleared about 1 s later (before: never), and normal walking and
  stopping caused no restarts.
- **Open:** the human's case is still unconfirmed (verify): when it happens (after a jump, sprint,
  crafting, a cutscene, on a phone, or on another player's character) decides whether more is
  needed.

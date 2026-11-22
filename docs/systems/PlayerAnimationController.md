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

## Other players walking in place (fixed 2026-11-22)

- **Report** (human, playtest 2026-11-22): "when I'm playing with someone else, it always looks like
  the other person is walking in place when they don't move. On the client it's good, not on the
  server though."
- **Cause, proved in Studio:** the controller edited `AnimationId` on Animate's own Animation
  children: once at spawn (stock IDs to ours) and on every sprint toggle (`RunAnim` between the Run
  and Sprint clips). A track loaded from an Animation whose ID changes while it plays can't be
  stopped for anyone else. The owner's `Stop()`, with or without `Destroy()`, never reaches the
  server, so the server and every other client keep playing it. Probes on Animate's replicated
  `climb`/`jump` Animations stayed playing on the server after the client stopped them; a probe
  whose instance was replaced instead stopped. A real walk with the `RunAnim` ID edited mid-walk
  (what a sprint toggle did) left the sprint clip at weight 0.55 on the server while the player
  stood still, and nothing on the owner's client. The server's copy of an idle player also kept the
  stock idle (`507766388`) from before the spawn patch.
- **Fix** ([controller](../../src/client/Controllers/PlayerAnimationController.luau)):
  `replaceAnimation` never edits a loaded Animation. It parents another Animation with the new ID
  in the same set and unparents the old one; each set keeps one Animation per clip ID
  (`animationVariants`), so sprint toggles swap two instances. Stock Animate reloads the set when
  its children change, and old tracks still stop for everyone.
- The idle repair's restart now also stops every track Animate loaded (from its children or a
  retired Animation, `isAnimateTrack`), since a restarted Animate forgets them. That includes an
  emote or the stock tool pose at that moment (the tool pose comes back after the restart).
- **Checked in Studio** (game place, fast mode, solo, 2026-11-22): six sprint toggles while running
  used two `RunAnim` instances and left the server's playing tracks equal to the owner's after
  stopping; at spawn the server matched the owner too (no stale stock idle). Studio's HTTP queue was
  stalled, so no clip loaded (`Length` 0) and the check read replicated track state, not motion.
- **Not verified:** two real clients watching each other (verify), and the Land one-shot: a review
  agent suspected script-set `Looped = false` may not replicate, but with no clips loading it
  couldn't be checked (verify on a two-client test that a remote player's landing doesn't loop).

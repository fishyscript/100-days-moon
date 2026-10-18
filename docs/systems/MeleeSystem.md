# MeleeSystem

## Purpose

Owns server-authoritative Space Knife and pickaxe damage against living enemies. The client starts swing presentation and requests contact; the server resolves the actual unobstructed enemy surface and applies damage through [EnemySystem](../../src/server/Systems/MeleeSystem.luau). Related: [enemy lifecycle](EnemySystem.md), [ranged combat](RangedWeaponSystem.md), and [opening combat QA](../OnboardingCombatQA.md).

## Code

- [MeleeSystem.luau](../../src/server/Systems/MeleeSystem.luau) validates requests, reserves the shared tool swing cooldown, selects the closest valid enemy, applies the expedition class melee multiplier, and records accepted tutorial/analytics actions.
- [MeleeController.luau](../../src/client/Controllers/MeleeController.luau) handles mouse/right trigger and the touch contextual action, local trails/audio, target readiness, hit-marker timing with a fallback, and confirmed hit/kill feedback. Pickaxe contact is supplied to `InteractionController.SetPickaxeStrikeResolver` so mining and striking share the tool interaction path.
- [MeleeWeaponRules.luau](../../src/shared/Modules/MeleeWeaponRules.luau) selects Knife/pickaxe profiles; [MeleeHitRules.luau](../../src/shared/Modules/MeleeHitRules.luau) is shared target geometry; [ToolSwingCooldown.luau](../../src/server/Modules/ToolSwingCooldown.luau) supplies the server cooldown reservation. Animation IDs come from [PlayerAnimationConfig](../../src/shared/Config/PlayerAnimationConfig.luau).

- Studio-only diagnostics: with Workspace attribute `QA_MeleeDiagnostics = true` (`GameConfig.MELEE.DIAGNOSTICS_ATTRIBUTE_NAME`) in Studio, the client ([MeleeController](../../src/client/Controllers/MeleeController.luau)), server and [EnemyHUDController](../../src/client/Controllers/EnemyHUDController.luau) print one `[MeleeDiag]` line per swing start, impact, request and accepted focus: acquisition stage and reason, distance/angle, SENT or NOT_SENT, server result and health. Off by default; no extra work when off ([qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md), I17/I18).

- Close-range fallback: [MeleeHitRules.ResolveTargetSurface](../../src/shared/Modules/MeleeHitRules.luau) normally needs a head-origin ray to hit the target. If both rays miss and the head is inside the target's bounding box (padded by `MELEE.INSIDE_TARGET_BOX_PADDING_STUDS`), it returns the box face nearest the root, and reach/cone checks still apply. Client and server share the rule. The fallback is refused if either ray's non-target hit lies inside the target's box, or if a cast from the head to the fallback surface hits anything else, so walls still block (QA I17; review fix `cd38439`).

- Enemy health panel: after accepted melee feedback, [EnemyHUDController](../../src/client/Controllers/EnemyHUDController.luau) shows the enemy actually hit for the focus hold window, ahead of the aimed enemy, then falls back to aim, ordinary focus and nearest threat (QA I18, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

## Remotes and data

- [Network.luau](../../src/shared/Modules/Network.luau) defines `MeleeRequest {sequence, target, hitPosition}` and `MeleeFeedback {sequence, accepted, reason, target?, healthRatio, killed}`. `MeleeSystem.Init()` registers the request listener; there is no melee-owned persistent record.
- The handler rate-limits the player, requires `RunState.CanPlayerAct(player, "Combat")`, an equipped supported item, no dragged item, and a cooldown reservation. It independently checks living enemy identity, finite hit coordinates, surface line of sight, body-facing cone and reach; the client point does not extend reach. The server may replace the requested target with a closer valid enemy. [Server validation](../../src/server/Systems/MeleeSystem.luau).
- Pending sequence entries expire locally. Rejected feedback produces rejection presentation; accepted feedback drives hit stop, visor feedback, camera impact, haptics and enemy focus. Crafting, a raid cutscene, equipment changes, character removal and focus loss cancel or suppress local actions. [Client lifecycle](../../src/client/Controllers/MeleeController.luau).

## Config

- Settings step 9: [MeleeController](../../src/client/Controllers/MeleeController.luau)
  gives GraphicsQuality the swing trail's desired state, allowing Performance
  Mode to suppress it without re-enabling an inactive swing when toggled off.
  Melee impacts use the shared CameraShake gate. See
  [HUD settings](HUDController.md#settings-applied-step-9).

- [GameConfig.MELEE](../../src/shared/Config/GameConfig.luau) contains Knife damage/reach/cone/cadence, `PICKAXE` profiles and item types, `SERVER_*` geometry/cooldown tolerances, request limits, target update/aim-assist settings, animation marker/fallback timing, pending timeout, touch labels and `FEEDBACK` presentation settings. The direct consumers are [MeleeSystem](../../src/server/Systems/MeleeSystem.luau) and [MeleeController](../../src/client/Controllers/MeleeController.luau).
- Current base values are Knife 25 damage / 0.65 seconds / 8 studs and pickaxes 15 damage / 0.9 seconds / 9.5 studs. Server tolerance adds 1 stud and 5 degrees of total cone width; damage can be modified by class. [Definitions](../../src/shared/Config/GameConfig.luau), [damage application](../../src/server/Systems/MeleeSystem.luau).
- Client presentation also reads `AUDIO.COMBAT`, crafting HUD/lock names and `RAIDS.PRESENTATION.UFO.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME`; enemy lookup uses `ENEMIES.TAG_NAME`. [Consumer](../../src/client/Controllers/MeleeController.luau).

## Known issues

- (verify) Check authored Knife `Hit` timing, fallback timing and pickaxe windup against moving enemies with touch, mouse and right trigger. The controller has a single-send guard and fallback path, but this note records source inspection only. [Swing implementation](../../src/client/Controllers/MeleeController.luau).
- (verify) Check server/client target readiness near reach/cone boundaries and walls under latency, including the server's closest-target substitution. [Validation](../../src/server/Systems/MeleeSystem.luau), [geometry rules](../../src/shared/Modules/MeleeHitRules.luau).

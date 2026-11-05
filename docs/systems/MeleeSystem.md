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

## Hold to attack (2026-11-05)

Release list item 6: "As the mining system has a hold down mouse button to auto mine,
I would recommend adding this to the attacking system as well."
- **What already repeated:** pickaxes repeat while held through InteractionController's
  mining hold, which also strikes an enemy in reach through the pickaxe strike resolver.
  The Energy Rifle repeats through `RangedWeaponController`'s `fireHeld`.
- **The gap:** the Space Knife swung once per click or tap.
- **What changed:** holding the knife's attack (mouse button 1, gamepad R2, or a touch
  hold on the primary button) now keeps swinging.
  - It swings at once, then again each time the cooldown (`MELEE.SWING_COOLDOWN_SECONDS`,
    0.65 s, plus `HOLD_REPEAT_SLACK_SECONDS`, 0.05 s) ends while an enemy is in reach. The
    slack keeps packet jitter from landing a repeat inside the server's 0.1 s grace;
    clicks by hand rarely hit the exact cadence, but a hold always does. Like the mining
    hold, it doesn't swing at air after the first swing.
  - A `task.delay` wakes it at the end of the cooldown. The capped target refresh in
    `Start` resumes it when an enemy comes into reach, so there's no per-frame work.
  - It stops on release (InputEnded, or touch End or Cancel), an opened menu, a focused
    text box, an unplugged controller, a hidden or inactive touch button, and
    `resetState`. `resetState` runs on equip change, death, cutscenes, crafting and
    losing window focus.
  - **Touch:** `InteractionController.AddPrimaryToolHoldHandler` offers a touch press on
    the primary button to each tool controller, for non-pickaxe tools with no world item
    targeted. The first handler to return true owns the hold.
    - A claimed touch is marked like a mining hold (`_touchMiningActivation`), so its
      release doesn't also run the tap path. A review found that the first version
      re-fired the tap on release: an extra swing at air after a kill, or a pickup if
      loot was under the crosshair.
    - A knife tap now swings once, on press.
    - `IsPrimaryToolButtonBlocked()` lets the tools stop when the button hides.
  - **Rifle on touch:** the Energy Rifle claims touch holds too, so holding the primary
    button keeps firing at its normal cadence. Its mouse and R2 hold already existed, and
    its own `FireButton` stays hidden. Unplugging a controller also stops a rifle hold.
- **Server:** unchanged. `MeleeSystem` still validates every request and reserves the
  cooldown.
- **Studio:** desktop Play with the knife marked equipped on the client. A 3 s left-button
  hold at an alien gave 6 swings at the 0.65 s cadence and none after release. After the
  review fixes, it gave 5 swings at 0.70 s and none after release, with no errors.
  - The server answered every other one with `Cooldown`, but only because it saw the real
    pickaxe (0.9 s); with a real knife both sides use 0.65 s.
- **(verify):** touch holds on a phone (knife and rifle; the Studio tools can't simulate
  touch), gamepad R2 hold, and a real crafted knife.
- Sources: [controller](../../src/client/Controllers/MeleeController.luau),
  [interaction](../../src/client/Controllers/InteractionController.luau),
  [rifle](../../src/client/Controllers/RangedWeaponController.luau).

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
- Client presentation also reads `AUDIO.COMBAT`, crafting HUD/lock names and `RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME`; enemy lookup uses `ENEMIES.TAG_NAME`. [Consumer](../../src/client/Controllers/MeleeController.luau).

## Known issues

- (verify) Check authored Knife `Hit` timing, fallback timing and pickaxe windup against moving enemies with touch, mouse and right trigger. The controller has a single-send guard and fallback path, but this note records source inspection only. [Swing implementation](../../src/client/Controllers/MeleeController.luau).
- (verify) Check server/client target readiness near reach/cone boundaries and walls under latency, including the server's closest-target substitution. [Validation](../../src/server/Systems/MeleeSystem.luau), [geometry rules](../../src/shared/Modules/MeleeHitRules.luau).

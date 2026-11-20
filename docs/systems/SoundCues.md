# SoundCues and EffectPool (feedback players)

## Purpose and code

Two small client-only players added in the 2026-10-26 polish pass (the
human asked for many small and large sounds and effects; chat, 2026-10-26).

- [SoundCues](../../src/shared/Modules/SoundCues.luau) plays one-shot sounds
  by name from [SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau),
  in both places. `SoundCues.play(name, options)` is 2D (UI and the local
  player's own body and suit); `SoundCues.playAt(name, position | part,
  options)` is 3D, on a pooled `Attachment` voice under `Workspace.Terrain`
  or on the given part. Each cue keeps a small round-robin pool of voices
  (`voices`), a `minInterval`, a pitch jitter and an optional `startAt`.
  3D cues are not started beyond `rollOffMax * CULL_DISTANCE_SCALE` from the
  camera. A cue with an empty `assetId` is silent, so code is wired before
  uploads land. `SoundCues.has(name)` tells callers whether a cue is real,
  for fallbacks to older authored sounds. `SoundCues.preload()` runs from
  both [client](../../src/client/init.client.luau) and
  [lobby](../../src/lobby/client/init.client.luau) bootstraps, right after
  `AudioMixer.Start()`. The lobby passes `false`, so it skips the 3D cues it
  never plays.
- Every voice sits under `SoundService` or `Workspace`, so
  [AudioMixer](../../src/shared/Modules/AudioMixer.luau) routes it into the
  SFX group and the Sound Effects slider applies.
- [EffectPool](../../src/shared/Modules/EffectPool.luau) plays frequent
  effect templates from `ReplicatedStorage.Shared.EffectTemplates` without
  cloning per play: each template keeps `PoolSize` copies (default 4) in
  `Workspace.EffectPool`, parked at `PARK_HEIGHT`. `play(name, cframe,
  {tint})` stops the copy's previous run and replays it with
  `VFXEmit.emit`. Emitters with the `Tint` attribute take `options.tint`.
  Template lights are registered with
  `GraphicsQuality.SuppressInPerformanceMode`, and switched off through
  `GraphicsQuality.SetEnabled` when each play ends. Without that, VFXEmit's
  direct `Enabled` writes left GraphicsQuality wanting the light on, and
  turning Performance Mode off lit every pooled light where it last played
  (review, 2026-11-05). Burst counts scale through `VFXEmit`. Effects beyond `MAX_VIEW_DISTANCE` (260 studs) from
  the camera are skipped. Config:
  [EffectPoolConfig](../../src/shared/Config/EffectPoolConfig.luau).

## Effect templates in the repo

Unlike the Studio-authored `Shared.Assets.VFX` templates
([VFXEmit](VFXEmit.md)), the polish templates are generated as Rojo model
files, so they are reviewed and versioned like code.
[vfxmodel.py](../../tools/vfx/vfxmodel.py) has the helpers, the approved
texture IDs (the raid landing set, so the pass needed no image uploads) and
the palette. Each area's effects are in `tools/vfx/effects_<area>.py`, and
[build_effects.py](../../tools/vfx/build_effects.py) writes them all to
`src/shared/EffectTemplates/*.model.json`. Edit the Python, rerun, and let
Rojo sync. Rojo reads every property the helpers write (checked with a
probe template in Studio, 2026-10-26: NumberSequence with envelopes,
ColorSequence, NumberRange, enums, Vector2/Vector3, and Float64
attributes).

## Sounds

The sounds come from the [sound-effects workflow](../assets/sound-effects.md).
Volumes in `SoundCueConfig` are loudness-matched from the decoded takes
(RMS per take, measured with Blender's audaspace, 2026-10-26), then
hand-adjusted for a few hits and alerts.

## Where the cues play

Wired by four area builders on 2026-10-26 and finished on 2026-11-05 (session
log, both dates). Nothing here has been heard in a Studio playtest yet
(verify).

- **UI, both places**
  ([UIFeedbackConfig](../../src/shared/Config/UIFeedbackConfig.luau)): HUD
  panels, banner (`day_start`, `raid_alarm`), results, hotbar, crafting and
  the fabricator menu, Foundation UI objective and recap cues, and the lobby
  party queue, class shop and Index screens.
  - [HUDNotificationView](../../src/client/UI/HUD/HUDNotificationView.luau)
    chimes for new rows only. When several rows appear together, only the
    most urgent kind plays (`NOTIFICATIONS.KIND_PRIORITY`).
    `NOTIFICATIONS.QUIET_KINDS` keeps a notice silent where another sound
    already marks the moment: `raid`, `raid-survived`, `rescue` (Good only),
    `rescue-bonus`, `training` and `oxygen-hint`. `oxygen-low` (30%, 2026-11-05)
    is deliberately not quiet: the warning loop hasn't started at 30%.
  - [HotbarController](../../src/client/Controllers/HotbarController.luau)
    plays `sack_store` for stores and `ui_error` for refused input.
    `ClaimItemCue` keeps a pickup from playing both `item_acquired` and the
    equip sound (`HOTBAR.ITEM_CUE_DEDUPE_SECONDS`).
- **Mining and items**
  ([WorldFeedbackConfig](../../src/shared/Config/WorldFeedbackConfig.luau),
  `MiningConfig.PRESENTATION`):
  - [MiningPresentationController](../../src/client/Controllers/MiningPresentationController.luau)
    plays each impact family's hit and break cues, falling back to the
    authored Studio sounds only for a silent cue. Those sounds are pooled
    (`AUTHORED_SOUND_VOICES`), not cloned per hit.
  - Buried Supplies outcrops use a presentation-only `Outcrop` family: rock
    cues pitched down, extra dust, no sparks.
  - Breaks play `OreBreak`, tinted with the ore colour; depletion plays the
    larger `OreDeplete` instead.
  - `pickaxe_swing` plays on a full miss only, because
    `tools/bug-reports/run-tool-audio-tests.mjs` requires strikes to play
    only their contact sound.
  - [InteractionController](../../src/client/Controllers/InteractionController.luau)
    plays item land, grab and eat. Eat plays only when Hunger rises soon after a local
    eat request (the window is in `WorldFeedbackConfig.EAT`).
  - [LootCacheController](../../src/client/Controllers/LootCacheController.luau)
    plays `cache_open` with `CacheOpen` and `CacheOpenFlash`, silent for caches
    that stream in already open.
  - [FabricatorArmController](../../src/client/Controllers/FabricatorArmController.luau)
    plays `craft_complete` with `CraftComplete` only for a craft that started
    live.
- **Combat**
  ([CombatFeedbackConfig](../../src/shared/Config/CombatFeedbackConfig.luau)):
  - the new
    [CombatFeedbackController](../../src/client/Controllers/CombatFeedbackController.luau)
    gives a small camera knock from `CombatDamageFeedback`. There is no hurt
    sound: the human dropped `player_hurt` as unnecessary (2026-11-05);
  - melee and ranged hits play `hit_confirm` and `alien_hit`, and an empty
    trigger plays `rifle_empty`;
  - the new
    [EnemyPresentationController](../../src/client/Controllers/EnemyPresentationController.luau)
    plays `alien_hurt` and `alien_death`, pitched by enemy type, with
    `AlienHit` and `AlienDeath`;
  - an explosion on the dome plays `shield_hit` with `ShieldRipple`;
  - each combat effect's bright flash and light sit in a separate
    `AlienHitFlash`, `AlienDeathFlash` or `ShieldRippleFlash` template,
    skipped while `ReducedHudMotion` is on (the same split as the cache and
    craft flashes);
  - the raid drop plays `raid_drop_impact`. Rescues have no polish cue: the
    human removed `rescue_chime` on 2026-11-05, so RescueSystem's own rescue
    sound plays again.
  - [EnemySystem](EnemySystem.md) skips its replicated hit and kill sounds
    while `SERVER_HIT_SOUNDS_ENABLED` is false, so hits don't sound twice.
- **Ambience**
  ([AmbienceConfig](../../src/shared/Config/AmbienceConfig.luau)):
  - the new
    [MoodLightingController](../../src/client/Controllers/MoodLightingController.luau)
    blends its own `MoodGrade` ColorCorrectionEffect, plus `MoodBlur` in the
    cinematic look only, from oxygen, generator fuel, raids, the time of day,
    death and the run result. Intensity is lower in Performance Mode.
  - the new
    [AmbienceFXController](../../src/client/Controllers/AmbienceFXController.luau)
    runs the `suit_ambience` loop outside the dome and the `distant_rumble`.
    It also runs two camera-following particle boxes for the misty moonlight
    look ([WorldLightingSystem](WorldLightingSystem.md)): self-lit glowing
    motes that drift up and twinkle (`AmbientMotes`, 40 a second in high
    quality, 10 in Performance Mode), and low ground mist (`AmbientMist`, flat
    soft sheets, 4 or 1 a second). Each mist sheet is emitted on its own
    ground point, found by one Terrain ray at a random spot ahead of the camera;
    ground higher than the camera gets none. Both thin out inside the dome. Both
    stop, and clear, outside normal play (cinematics, the run intro, death) and
    under the `NeutralTerrain` and `NoAtmosphere` lighting diagnostics. Walking through the dome gets a grade flash but no
    sound: VisorController's helmet sound already marks the crossing, so the
    uploaded `dome_pass` cue is unused (review, 2026-11-05).
  - the new
    [MovementFeedbackController](../../src/client/Controllers/MovementFeedbackController.luau)
    plays jump and landing sounds and dust.
  - [VitalsHUDController](../../src/client/Controllers/VitalsHUDController.luau)
    plays the oxygen refill cue, which waits `OXYGEN.REFILL_DELAY_SECONDS` so
    it lands after the visor opens. Draining through `OXYGEN.LOW_NOTICE_RATIO`
    (30%) shows "Oxygen Low" once, with the normal Problem sound; it re-arms above
    35% ([Oxygen](Oxygen.md#low-oxygen-warnings-2026-11-05)). Critical oxygen shows
    an "Oxygen Critical" notification every `OXYGEN.CRITICAL_REPEAT_SECONDS` (10). Low generator
    fuel shows a "Generator Fuel Low" one every `GENERATOR.LOW_FUEL_REPEAT_SECONDS`
    (20), from
    [GeneratorAmbienceController](../../src/client/Controllers/GeneratorAmbienceController.luau).
    Both are in `NOTIFICATIONS.QUIET_KINDS`, so they make no sound. The human
    asked for notifications instead of audio (2026-11-05), replacing the
    `oxygen_critical` and `generator_low_fuel` cues.

Offline tests: `tools/ambience/run-ambience-tests.mjs`,
`tools/vfx/run-mining-feedback-tests.mjs`, and the HUD, class-shop and
fabricator-menu harnesses, which stub `SoundCues`.

## Known issues

- (verify) The human picked 8 takes by ear (chat, 2026-10-26): `ui_click`,
  `ui_confirm`, `ui_error`, `notify_good`, `notify_problem`,
  `item_acquired`, `countdown_tick` and `teleport_launch`. Claude picked the
  rest from decoded measurements; the human re-picks them after the playtest.
- (verify) At each raid drop, RaidPresentationController's cold RaidGrade
  sweep stacks on MoodLightingController's pink `MOOD.RAID` grade and
  breathing pulse. The review (2026-11-05) expects the cinematic look to go
  a muddy grey-mauve for the sweep. Judge it in a playtest before
  retuning `MOOD.RAID` and `MOOD.RAID_BREATH`.
- (verify) Roblox's default jump and landing sounds would double
  `jump_pushoff` and `land_thud`. Whether they still play depends on the
  Studio-authored `DisableDefaultRobloxCharacterSounds` flag that
  [FootstepClient](../../src/client/FootstepClient.client.luau) reads.
- `minInterval` is per cue, not per position, so two 3D plays of one cue
  within it drop the second; callers needing simultaneous hits use
  `voices` and a short interval.
- (verify) The first play of a freshly preloaded sound ran about
  0.13-0.17 s late in Studio for the shield collapse (session log,
  2026-10-26).

## Exploration phase 2 slots (2026-11-20)

From [exploration-phase-2](../specs/exploration-phase-2.md#step-6-first-part-tapes-analytics-and-sound-slots-2026-11-20). Blank slots in [SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau), silent
until their takes are picked and uploaded (takes in
[sound-effects](../assets/sound-effects.md#sounds)):
- One-shots: `burrower_bite`, `burrower_dig`
  ([BurrowerPresentationController](../../src/client/Controllers/BurrowerPresentationController.luau),
  with the step 2 `burrower_scrape`, `burrower_rumble`, `burrower_erupt`), and `burrower_hurt`,
  `burrower_death`, `nest_core_hit`, `nest_core_destroyed`.
- **Per-type enemy cues:** `CombatFeedbackConfig.ENEMY.CUES_BY_TYPE` maps `BurrowerAlien` and
  `NestCore` to their own hurt and death cues.
  [EnemyPresentationController](../../src/client/Controllers/EnemyPresentationController.luau) plays the
  type's cue at its natural pitch once it has an asset, and the generic `alien_hurt` / `alien_death`
  at the type's pitch until then.
- Loop: `LOOPS.lava_vent_hiss`, on the Lava Tube's vent
  ([LavaTubeSystem](LavaTubeSystem.md#step-6-tape-analytics-and-the-vent-hiss-2026-11-20)).

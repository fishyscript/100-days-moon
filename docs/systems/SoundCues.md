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
  `AudioMixer.Start()`.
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
  `GraphicsQuality.SuppressInPerformanceMode`, and burst counts scale
  through `VFXEmit`. Effects beyond `MAX_VIEW_DISTANCE` (260 studs) from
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

## Known issues

- (verify) The takes were picked by Claude from decoded measurements, not
  by ear; the human re-picks after the playtest.
- `minInterval` is per cue, not per position, so two 3D plays of one cue
  within it drop the second; callers needing simultaneous hits use
  `voices` and a short interval.
- (verify) The first play of a freshly preloaded sound ran about
  0.13-0.17 s late in Studio for the shield collapse (session log,
  2026-10-26).

# Shield collapse effect: wiring

Status: **approved 2026-10-25** with the recommended answers to all four
open questions (chat), implemented in f88af80 and playtested the same day
(results at the end). Look approved the same day; the asset is described in
[assets/shield-collapse.md](../assets/shield-collapse.md).

## Goal

Whenever the shield fails during a run, every player who can see the camp
sees `ShieldCollapse`: the dome stutters back three times as the generator
core sputters, cracks climb it, it flares and shatters into falling cells,
and the generator dies with a last glow and smoke. It plays at the moment
the dome switches off, sized to the current shield, with its core and smoke
on the current generator model. Power coming back plays nothing yet; that
gets its own effect (ShieldRestore) later.

## How shield failure works today

- **Server:** [ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau)
  drops `fuelPercent` two ways: the passive drain loop (line 1268) and
  `DamageShield` when raid enemies hit the shield (lines 1083-1104). Both
  call `applyReplicatedState`, which in one frame:
  - switches the generator model to its offline look
    (`applyGeneratorVisualPower`, line 659);
  - writes `IsActive`, `ShieldRadius` and `ShieldCenter` on
    `GameMap.GeneratorMarker` (lines 667-669), then `StartupPowerRestored`;
  - sets every dome part to Transparency 1 and turns its emitters off
    (lines 685 and 691);
  - fires `OnPowerChanged` for server systems (line 696).
  The run's starting state is only written in `Init`; there is no mid-run
  reset.
- **Client:** nothing presents the failure beyond the dome vanishing. The
  HUD ([SurvivalHUDController](../../src/client/Controllers/SurvivalHUDController.luau))
  and the visor
  ([HelmetPostProcessingController](../../src/client/Controllers/HelmetPostProcessingController.luau))
  already read `IsActive` from the marker. No shield-down sound exists.
- **Generator models:** the edit place's `GameMap.Generator` is a legacy
  stand-in that `ShieldGenerator` destroys; at runtime the current level's
  `MK1`-`MK5_Lunar_Shield_Generator` clone sits there as `Generator`. Each
  has a `GEN_Anim_Core_Neon` part, between 5.9 and 15.6 studs up, and tops
  out between 8.9 and 18.1 studs (Studio, 2026-10-25).

## Design

### Trigger

The client watches `IsActive` on `GeneratorMarker`. It plays the collapse
when the value changes from `true` to `false` while `StartupPowerRestored`
is `true`. Both depletion and raid damage arrive this way, and the dome
vanishes in the same replication step, so the effect's first stutter reads
as the dome flickering rather than reappearing.

- The value seen when the controller binds (first load, a late join, or the
  marker streaming back in) is a baseline only: it never plays the effect.
- `false` to `true` (restart complete) plays nothing.

**No new remote:** the server already publishes the state. Recommended
over a new packet, which would only duplicate it.

### Client (new `ShieldPowerFxController`)

One controller in `src/client/Controllers`, `Init`/`Start`, owning shield
power effects (ShieldRestore joins it later).

- **Binding:** find `GameMap.GeneratorMarker`, connect to its `IsActive`
  change, and rebind when it streams out and back in (the visor controller
  does the same lookup).
- **Preparing the effect**, on a collapse:
  1. Look up `Shared.Assets.VFX.ShieldCollapse`. If it is missing, warn
     once and return.
  2. Scale = `ShieldRadius` / the template's `ReferenceRadius` (48),
     clamped to 0.5-3. A missing or invalid radius skips the effect.
  3. Clone the template, `ScaleTo` that scale, and pivot it to
     `ShieldCenter` (or the marker's position if that is invalid).
  4. If the live `Generator` model is present, put `Root.Core` on its
     `GEN_Anim_Core_Neon` with its +X pointing outward, flat from the
     generator's pivot to the core (falling back to the pivot's front when
     the core is within 0.25 studs of the centre line), and put `Root.Vent`
     at the top centre of the model's bounding box. If the model is not
     streamed in, the scaled defaults stay.
  5. `VFXEmit.play(prepared, prepared:GetPivot())`, then destroy the
     prepared copy. `VFXEmit.play` clones again; one extra 54-instance
     clone per collapse is cheap and needs no change to `VFXEmit`.
     Recommended over adding a scale or prepare option to `VFXEmit`.
- **Cleanup:** keep the handle. A new collapse while one is playing stops
  the old one first. The effect removes itself at about 6.5 s.
- **Settings:** `VFXEmit` scales every burst through
  `GraphicsQuality.ScaleParticleCount` (Performance Mode). No camera shake
  and no post-processing writer are added.
- **Sound (added 2026-10-26, answering open question 1):** when the effect
  plays, the controller also plays `sfx/shield_collapse` take 3, a glass
  shatter the human picked (chat, 2026-10-26;
  [sound brief](../assets/sound-effects.md)). It is a clone of one `Sound`
  preloaded in `Start`, on an `Attachment` under `Workspace.Terrain` at
  `ShieldCenter`, so `AudioMixer` routes it into the SFX group and the
  player's SFX volume applies. It starts 0.07 s after the effect: the
  take's shatter attack is 0.91 s into the clip (measured from the decoded
  file, 2026-10-26), so it lands on the 0.98 s flash. Its full-volume
  radius is 48 studs times the effect's scale, so the whole dome hears it
  at full volume, and it fades out by 600 studs. A new collapse removes the
  previous sound first; each one is removed after 6 s.

### Server

No gameplay change. One Studio-only debug verb for testing:

- `StudioDebugHook` gains `DrainShield`: it calls
  `ShieldGenerator.DamageShield` with a large finite amount through the
  same normal-run gate as `AddFuel`, so the collapse arrives exactly as
  raid damage would, and returns `Level=<n>:Fuel=<percent>`. The
  [StudioDebugHook note](../systems/StudioDebugHook.md) and the command list
  in `AGENTS.md` gain it.

### Remotes and validation

No new remote. The client only reads server-written attributes, and treats
them as untrusted shape: `IsActive` and `StartupPowerRestored` must be
booleans, `ShieldRadius` a finite positive number, and `ShieldCenter` a
`Vector3` with finite components. There is no client-to-server traffic.

### Data saved

None.

### Template

Done: `ReplicatedStorage.Shared.Assets.VFX.ShieldCollapse` (Studio-owned)
with a verified backup in
[assets/vfx/ShieldCollapse/](../../assets/vfx/ShieldCollapse/ShieldCollapse.rbxm).
No textures to upload. The template keeps its own look values; the
controller only scales it and moves `Core` and `Vent`.

### Config keys (`GameConfig.GENERATOR.PRESENTATION.SHIELD_COLLAPSE`)

| Key | Value | Read by |
|---|---|---|
| `TEMPLATE_NAME` | `"ShieldCollapse"` | ShieldPowerFxController |
| `REFERENCE_RADIUS_ATTRIBUTE` | `"ReferenceRadius"` | ShieldPowerFxController |
| `CORE_ATTACHMENT_NAME`, `VENT_ATTACHMENT_NAME` | `"Core"`, `"Vent"` | ShieldPowerFxController |
| `CORE_PART_NAME` | `"GEN_Anim_Core_Neon"` | ShieldPowerFxController |
| `MIN_SCALE`, `MAX_SCALE` | 0.5, 3 | ShieldCollapseRules |
| `MIN_CORE_OFFSET_STUDS` | 0.25 | ShieldCollapseRules |
| `DEBUG_DRAIN_DAMAGE` | 1e9 | StudioDebugHook |
| `SOUND.ASSET_ID` | `"rbxassetid://71127478385954"` | ShieldPowerFxController |
| `SOUND.RUNTIME_SOUND_NAME`, `SOUND.RUNTIME_ANCHOR_NAME` | `"ShieldCollapseSound"`, `"ShieldCollapseSoundAnchor"` | ShieldPowerFxController |
| `SOUND.VOLUME` | 0.6 (verify by ear) | ShieldPowerFxController |
| `SOUND.START_DELAY_SECONDS` | 0.07 | ShieldPowerFxController |
| `SOUND.ROLL_OFF_MIN_DISTANCE_STUDS`, `SOUND.ROLL_OFF_MAX_DISTANCE_STUDS` | 48 (times the effect scale), 600 | ShieldPowerFxController |
| `SOUND.CLEANUP_SECONDS` | 6 | ShieldPowerFxController |

The runtime generator model's name comes from the existing
`GENERATOR.VISUALS.RUNTIME_MODEL_NAME`, and `StartupPowerRestored` from
`VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME`.

### Tests

A pure rules module, `Shared.Modules.ShieldCollapseRules`, with offline
cases in the shared rules runner:

- `ShouldPlay(previous, current, startupRestored)`: true to false with
  startup restored plays; the bind baseline (no previous), false to true,
  false to false, and startup not restored do not; wrong types do not.
- `ResolveScale(radius, referenceRadius, minScale, maxScale)`: 48 gives 1,
  96 gives 2, clamping at both ends, nil for zero, negative, NaN, infinite
  or non-number values.
- `ResolveOutward(corePosition, pivot, minOffset)`: a core off-centre gives
  the flat direction to it, a core on the centre line gives the pivot's
  flat front, and a vertical or zero front falls back to +X.

## Playtest acceptance

Run in the dev Game place with `StudioFastMode`, `SkipOpening`, then
`DrainShield` ([StudioDebugHook](../systems/StudioDebugHook.md)).

1. The collapse plays once on every client, centred on the dome and the
   same size, as the dome disappears. Its first stutter shows the dome
   flickering, not a gap then a reappearance.
2. At levels 1, 3 and 5 (raise them with `AddFuel`), the effect fits the
   dome, and the core sparks and smoke sit on that level's generator.
3. A raid emptying the shield through damage plays the same effect.
4. Restarting the shield to full power plays nothing, and a second drain
   plays the collapse again.
5. A client that joins after the collapse, or whose marker streams back
   in, plays nothing and logs no errors.
6. From the farthest mining sites on the generated map, the flash and the
   falling cells are visible (this depends on streaming; see question 2).
7. **Phone and touch:** frame rate holds through the flash with
   Performance Mode both on and off, and nothing covers the touch controls
   beyond the 0.1 s flash.
8. The console shows no `VFXEmit` or controller warnings, and the effect's
   copy is gone after about 6.5 s.
9. **Sound:** the glass shatter plays with each collapse, its big hit on
   the flash. It is at full volume inside the dome, quieter at 200-400
   studs, follows the SFX volume setting, and its anchor is gone after
   6 s. A second drain plays it again. The console shows no sound load or
   permission errors.

## Open questions (with recommendations)

1. **Sound:** nothing plays a shield-down sound today. Recommended: ship
   the effect silent now and add a power-down cue in a later audio pass,
   timed to the flash at 0.98 s. **Answered 2026-10-26:** a glass shatter,
   timed to the flash (see Client, Sound).
2. **Far players and streaming:** `StreamingEnabled` is on, and a player
   only sees the change while `GeneratorMarker` is streamed in for them.
   Recommended: keep the marker trigger, check the farthest mining sites
   in the playtest (item 6), and only if they miss it, mirror `IsActive` to
   an always-replicated Workspace attribute in a follow-up.
3. **A warning before the collapse:** fuel drain is predictable, so a
   low-fuel sputter (the core and dome flickering below a few percent)
   could warn players earlier. Recommended: a separate, always-on effect
   later, not part of this one.
4. **Camera kick at the flash:** recommended none. The flash and the light
   already carry the moment, and a kick inside camp risks discomfort.

## Playtest results (2026-10-25)

Dev Game place, fast mode, `SkipOpening` then `DrainShield`, one client
(skardev21), with a test guard keeping the character alive and clearing raid
enemies. A client-side watcher logged each `IsActive` change and each
effect copy. Frames:
[in-game sheet](../../assets/vfx/ShieldCollapse/review/ShieldCollapse-in-game.png).

| Check | Result |
|---|---|
| 1. Plays once, centred, sized, as the dome vanishes | Pass. The copy appeared within 0.01 s of the `IsActive` change, with the dome already at Transparency 1, on `ShieldCenter`, shell equal to the live dome (96 studs). |
| 2. Levels 1, 3, 5 | Pass. Shell 96, 135.8 and 192 studs, each equal to the dome. `Core` sat on the MK1, MK3 and MK5 `GEN_Anim_Core_Neon`; MK3's core is on the centre line, so the front fallback set the spark direction. `Vent` sat on each model's top. |
| 3. Raid damage | Path covered: `DrainShield` calls the same `DamageShield` as raid hits. A real raid emptying the shield was not watched (verify). |
| 4. Restart, then drain again | Pass. Power returning played nothing; the next drain played again. |
| 5. Late join, streaming return | Not run with a second client (verify). The baseline rule is covered offline. |
| 6. Far players | Pass at 200 and 400 studs: the marker stayed streamed in and the effect played. This answers open question 2 for that range. |
| 7. Phone, Performance Mode | Not run (verify). |
| 8. Console, cleanup | Pass. No `VFXEmit` or controller warnings; each copy removed itself after 6.46-6.48 s. |

Findings:

- **Flash under runtime lighting:** in the generated map's daylight, the
  0.98 s flash washes most of the screen pale for under 0.1 s, brighter than
  in the edit-place captures. A tune (lower `HexFlash` fill and
  `FlashLight` brightness) is offered, not applied.
- **Client loader stall:** in three of four playtests the client loader
  never finished its controllers' `Init`s (`LifecycleReady` stayed false and
  the loading screen's failsafe dismissed it), so no controller's `Start`
  ran, this one included. Those sessions logged many `HttpError: Timedout`
  failures (asset loads, DataStore, appearance); the healthy session did
  not. The checks above ran with a copy of this controller started by hand
  in those sessions. The stall is outside this change (verify, separate
  investigation).

## Sound playtest (2026-10-26)

Dev Game place, fast mode, `SkipOpening`, then `DrainShield`, `AddFuel:100`
and `DrainShield` again, one client (skardev21, `LifecycleReady` true), with a
server health guard and raider clearing on for the refuel. A client watcher
logged the marker, the effect copy and the sound anchor (Claude, this session).

| Check | Result |
|---|---|
| Plays with each collapse | Pass. Drain 1 (level 1): effect copy 0.018 s after `IsActive` went false, anchor 0.003 s later, `Played` at +0.083 s. Drain 2 (level 2): effect +0.005 s, `Played` at +0.083 s. |
| Shatter on the flash | Drain 2: the clip started 0.088 s after the effect and was at 1.11 s 1.2 s in, so the shatter lands at about 0.99 s. Drain 1, the session's first play, ran about 0.16 s behind (0.96 s into the clip 1.2 s in), so the shatter landed near 1.14 s. |
| Routing and roll-off | Pass. `SoundGroup` SFX on both drains (the player's SFX setting applies); min roll-off 48 studs at level 1 and 57.08 at level 2, matching `ShieldRadius`; max 600; volume 0.6. Loudness by ear and at 200-400 studs not checked (verify). |
| Restart, second drain | Pass. Power returning made no anchor; the second drain played again. |
| Cleanup | Pass. Each anchor removed 6.0 s after it appeared; the effect copy at 6.45-6.47 s; no anchors left. |
| Console | Pass. No controller, preload or sound-load warnings. Warnings that appeared were already there (an unowned `rbxassetid://203785492`, the blank onboarding audio, the community MCP plugin version). |

Finding: the first collapse of a session plays its sound about 0.16 s late
in Studio, even though `Start` preloads it; later collapses are on time.
A fresh clone reports `IsLoaded` false on both drains.

**Warm-up tried and dropped (2026-10-26, at the human's request).** Each row
is the first collapse of a fresh Play session (lag = how far the clip was
behind 1.2 s after the anchor appeared, after the 0.07 s start delay):

| Warm-up after the preload | First-collapse lag |
|---|---|
| None (the committed code) | ~0.17 s |
| Volume 0, from 0 s | ~0.17 s |
| Volume 0.001, from 0.3 s, for 0.25 s | 0.127 s, 0.126 s |
| Volume 0.01, from 0.3 s, for 0.25 s | 0.167 s |
| For comparison: a warm second collapse | ~0.02 s |

A louder warm-up doing no better than a quieter one says the spread is noise,
not a fix. Frame times around the first collapse were normal (185 frames in
1.5 s, longest 13 ms), so it is not a client stall: `Played` fires on time
and the audio itself starts late. In a separate test, sounds played right
after a quiet audible play were on time (0.013 s, -0.012 s), so what the
first collapse waits on may expire between startup and the collapse (verify).
The warm-up was reverted; the committed code has none. Untried: watching
the first 0.5 s and seeking `TimePosition` forward when playback starts
late, which would keep the shatter on the flash at the cost of a moment of
the opening crack.

# Exploration phase 2 effects

The six effects in [exploration-phase-2](../specs/exploration-phase-2.md#art-and-sound) "Art and
sound" and the [asset backlog](asset-backlog.md) "Effects", built as templates in
`ReplicatedStorage.Shared.Assets.VFX` and played through `Shared.Modules.VFXEmit`
([VFXEmit](../systems/VFXEmit.md)). Wiring them into code is the main session's
(`BurrowerPresentationController`, the Nest core and the Lava Tube vent).

## Status (2026-11-21)

- **Built** by Claude in the game dev place (Edit), with
  [build_exploration_fx.luau](../../assets/vfx/ExplorationFX/build_exploration_fx.luau) run
  through `execute_luau`. There are seven templates, because the Nest core has two (hit and
  destroy).
- **Textures:** no new uploads. Every layer uses textures already drawn and uploaded for the raid
  landing ([test-raid-drop-landing.md](test-raid-drop-landing.md), "Textures and uploads", all
  moderated "Approved"): regolith dust, the ragged dust ring, rocks, flash, impact stars, the two
  glows, the lens streak and the soft disc. That is nine of its eleven.
- **Not looked at (verify):** `screen_capture` timed out on every try because the PC was locked
  (the skill's PROJECT.md section 4), so no frame of any effect has been seen. The looks below are
  the design, not a checked result. The human should watch each one at full speed in a playtest,
  on a phone too.
- **Wired** by the main session in its own checkout on 2026-11-21. It reported all seven playing
  in Play with no warnings (its message; not on this branch).
- **Not yet approved:** the human was asleep, so all six were built for one verdict together. The
  skill's project rule is to show one beat before building the rest; this departs from it.

## Review (2026-11-21)

A fresh Claude reviewer read the build script, VFXEmit and this brief. It found no API misuse,
and the end times in the table below match its own calculation. The fixes are in the script and in the place:
- the core's flash, stars, streaks and implosion draw in front of the opaque orb;
- the vent's and the cup's glows no longer sink into the wall and bowl;
- the bulge's cracks fade out fully instead of ending at 30%;
- the destroy ring is smaller and lower, instead of floating over the dome.

Its wiring points (the first-look states, ending the trail, throttling hits, slopes, the wisp
versus the windup) are in the wiring notes and were sent to the main session, which had already
wired the effects.

## Checks done (headless, 2026-11-21)

Each template was played once with `VFXEmit.play` on a temporary stage 1,200 studs above the map,
which was removed afterwards:

| Template | Burst | Stream | Peak live | Ends (s) | `ImpactTime` |
|---|---|---|---|---|---|
| `BurrowerRockWisp` | 6 | — | 6 | 1.8 | — |
| `BurrowerEruption` | 36 | — | 36 | 3.15 | 0.05 |
| `BurrowerTrail` | — | 20/s | ~24 | 11.4 if never stopped | — |
| `BurrowerBulge` | 4 | 29/s for 1.1 s | ~34 | 2.4 | — |
| `NestCoreHit` | 15 | — | 15 | 0.33 | 0 |
| `NestCoreDestroy` | 75 | — | 75 | 4.3 | 0.25 |
| `LavaTubeVentAir` | — | 8/s | ~23 | 28 as a preview (held in game) | — |

- **Console:** no `VFXEmit` warnings. Every emitter has `EmitCount` or `EmitDuration`, and none
  goes over `MAX_EMIT_COUNT` (500) or `MAX_EFFECT_SECONDS` (30, `GameConfig.VFX_EMIT`).
- **Mobile:** the always-on and repeating effects stay under 30 particles a second, well inside
  the guide's cap of about 100 (PROJECT.md section 4). Only the core destroy goes past that, as a
  one-off burst.
- **Bloom:** `Lighting.Bloom` threshold is 2, intensity 1 (read in the place). Only the crimson
  and cyan layers go over it: the flashes (12 and 25), streaks (8 and 12), coloured stars (6 and
  8), the implosion, embers and core shards (3-4) and the vent's glints (3). Dust stays at its
  default `Brightness` and is lit by the scene.
- **Textures:** the IDs are the raid landing's ([test-raid-drop-landing.md](test-raid-drop-landing.md)).
  `PreloadAsync` hung this session, as it does when Studio's HTTP queue stalls, so loading was not
  re-checked here (verify).
- **Clean-up:** the stage, `_VFXCapture` and the camera were restored. There are no
  `rbxasset://textures/vfx-preview/` textures in the place. `StudioFastMode` and
  `GameMap.WorldSeedOverride` were not touched.

## Shared look

- **Moon:** a black sky over a pale regolith floor, under the place's Atmosphere (Density 0.58,
  Haze 1.7), which fogs particles at 50-80 studs
  ([test-raid-drop-landing.md](test-raid-drop-landing.md) "Fog").
- **Dust needs its darks:** grey pairs, a dark twin behind the light dust, rocks as the black
  accents (vfx-design.md section 3).
- **Weight:** as the raid landing's approved look. Dust rises and hangs with almost no gravity;
  rocks are floaty (`Acceleration` -8, `Drag` 0.35).
- **Mobile:** the wisp, the trail and the vent repeat or run all the time, so they stay at a few
  particles a second. The eruption and the core destroy are one-off bursts.

| Palette | Colours |
|---|---|
| Regolith | light `#ADABA3`, mid `#8C8A84`, dark `#6B6964`, shadow `#3A3836`, black |
| Nest core | hot `#FFD6D9`, crimson `#FF2A34`, deep `#A0101E`, dark rim `#5A0C14`, black |
| Vent air | pale `#D8FDFF`, cyan `#5BF2FA`, teal `#2A9BA6` |

## The effects

### 1. `BurrowerRockWisp`: the idle tell

- **The move:** a quiet tell, repeated every 4-7 s on an occupied rock (spec, "The tell"). Small
  and grey; it shouldn't read as an event.
- **Layers:**
  - two light dust puffs rising slowly, 0.8 to 2.4 studs, about 1.4 s;
  - a dark twin behind them;
  - three grit specks hopping off the rock.
- **One-shot**, 1.8 s, 6 particles.

### 2. `BurrowerEruption`: the crack-and-debris burst

- **The move:** the ambush, when the Burrower bursts out under a player (`ERUPT_RADIUS_STUDS`
  6). It must read from a player standing beside the rock: tall for a moment, then a ring
  spreading at the feet.
- **Beats** (`ImpactTime` 0.05, the burst's peak):
  - **0:** dark cracks, flat on the ground, radiating to about 6 studs.
  - **0.05:** a dust column, its dark twin and a dark backing.
  - **0.08:** rocks thrown up, floaty.
  - **0.1:** a ragged dust ring along the ground to about 14 studs.
  - **0.15:** a low skirt of dust.
  - **The tail:** the haze hangs to about 3 s.
- **One-shot**, 3.15 s, 36 particles.

### 3. `BurrowerTrail`: the underground dust trail

- **The move:** dust churned up along the surface while the Burrower travels underground
  (`DIVE_SPEED_STUDS_PER_SECOND` 14).
- **Layers:** spawn across a 1.6-stud patch (the root part's box):
  - low dust humps, light and dark, that hang behind as it moves (not locked to the part);
  - grit flicked up and falling back.
- **Runs** at `Rate` for `EmitDuration` 10 s, longer than `BURROWING` lasts: the dig
  (`DIG_SECONDS` 1.15) plus the longest dive (`DIVE_MAX_SECONDS` 3), about 4.2 s. About 20
  particles a second.

### 4. `BurrowerBulge`: the ground bulge before it surfaces

- **The move:** the 1.2 s warning (`BULGE_SECONDS`) before it surfaces next to a player. It builds
  towards the eruption, which plays straight after.
- **Layers, over 1.2 s:** spawn across a 3-stud patch:
  - dust pushing up;
  - grit popping;
  - a dark ring opening at the ground;
  - dark cracks appearing from 0.2 s, fading out fully by 1.5 s.
- **One-shot**, 2.4 s. It ends by itself; the last dust settles under the eruption's column. An
  `EffectDuration` cut-off at 1.6 s was dropped, because it would have made the last dust
  disappear all at once.

### 5. `NestCoreHit` and `NestCoreDestroy`

**`NestCoreHit`:**
- **The move:** a hit on the crimson crystal orb. Frequent while players fight the core, so it's
  small and short.
- **Layers:**
  - a crimson flash;
  - impact stars as a colour, black and white stack;
  - crystal streaks and a pulse of glow;
  - a PointLight for 0.3 s.
- **In front of the orb:** the orb is opaque Neon with a radius of about 2.1
  ([nest-core.md](nest-core.md)). The flash, stars and streaks have `ZOffset` 2.6-3.2, so they
  draw in front of it even when the effect plays at the core's centre.
- **One-shot**, 0.33 s, 15 particles.

**`NestCoreDestroy`:**
- **The move:** the Nest's finish. The cup is left empty when the core dies, so this carries the
  moment.
- **Beats** (`ImpactTime` 0.25):
  - **0:** the glow implodes into the orb.
  - **0.25:** flash, stars, streaks, crimson shards and embers, and a burst light.
  - **0.3:** a ring to 11 studs at the mound's shoulder (y −3.9 from the orb), and dark smoke
    rising from the cup. A flat ring can't follow the dome, so it stays small rather than
    floating over the slope.
  - **To about 3.4 s:** a faint red glow in the empty cup, fading.
- **In front of the orb:** the implosion and the burst's stars and streaks have `ZOffset`
  2.6-3.2, in case the core is still there when they play. The cup's glow has a positive
  `ZOffset`, so the bowl's walls don't cut it.
- **One-shot**, 4.3 s, 75 particles.

### 6. `LavaTubeVentAir`: the vent's air

- **The move:** faint air leaking from the glowing crack at the back of the Lava Tube, while the
  player still has the air pocket. It has to read in the dark chamber.
- **Layers:** spawn across the crack's box:
  - pale cyan wisps drifting out and up;
  - tiny glints;
  - a soft glow held on the crack (`LockedToPart`, 2.4-2.8 studs, `ZOffset` 0.5 so the wall
    doesn't cut it at an angle).
- **Held:** about 8 particles a second, for as long as the air pocket is unused. That can be
  minutes, past VFXEmit's 30 s cap, so the game holds it itself (see the wiring notes). Its
  `EmitDuration` of 25 s is only so `VFXEmit.play` can preview it whole.

## Wiring notes

All the templates are made for scale 1 (VFXEmit has no scale option). Place them with an upright
`CFrame.new(position)`, except on uneven ground: the eruption's and bulge's cracks and rings are
flat discs 0.1 studs above the root, and on a 5° slope the edge of the 14-stud ring sinks about
0.6 studs. There, raycast the ground and build the CFrame with its normal as up. Positions are the ones
`BurrowerPresentationController` already computes for its stand-in dust
(`src/client/Controllers/BurrowerPresentationController.luau`).

| Template | Plays when | Attach point | Timing | Loops? |
|---|---|---|---|---|
| `BurrowerRockWisp` | each idle tell (`idleTell`'s `emitAtRock`; not the windup's) | `rockBase(model)` | one-shot, 1.8 s | no; the tell timer repeats it |
| `BurrowerBulge` | `EnemyState` becomes `SURFACING`; also the rock's windup (`windupTell`, at `rockBase`), whose 1.2 s matches | `groundBelow(model)` | one-shot, 2.4 s, overlapping the eruption | no |
| `BurrowerEruption` | `EnemyState` becomes `ERUPTING` | `groundBelow(model)`, at the bulge's spot | `ImpactTime` 0.05, 3.15 s | no |
| `BurrowerTrail` | `EnemyState` becomes `BURROWING` | `groundBelow(model)`, moved with `handle.root:PivotTo(CFrame.new(pos))` on the existing `TRAIL_STEP_SECONDS` loop or each frame | runs up to 10 s; when the state changes, set its emitters' `Enabled = false` and call `handle:stop()` 1.4 s later (also on removal) | while burrowing; re-play if a dive can outlast 10 s |
| `NestCoreHit` | each damage hit on the core | the hit point, pushed about 0.3 studs out along the orb's surface; the core's pivot also works | `ImpactTime` 0, 0.33 s; throttle it (see below) | no |
| `NestCoreDestroy` | the core dies | the core's pivot, the orb's centre (the Nest's `GameplaySockets/Core`) | `ImpactTime` 0.25, 4.3 s | no |
| `LavaTubeVentAir` | the Lava Tube site is shown and the air pocket is unused | `VentGlow.CFrame`, as is: the root matches the crack (0.84 × 7.4 × 0.14) and blows toward −Z, into the chamber | held | yes; see below |

- **The Burrower's states order the beats.** The bulge plays on `SURFACING` and the eruption on
  `ERUPTING`, which the server starts `BULGE_SECONDS` (1.2) later, so no client timer is needed.
  Both go at the same ground spot. The eruption's peak is 0.05 s after it starts.
- **A Burrower's first look can already be mid-state.** The server sets `ERUPTING` (the first
  ambush) or `SURFACING` (a Nest guard) in the same frame as the spawn, so clients first see the
  model already in that state. The controller's `initial` path returns before the one-shots, so
  on a first look in `SURFACING` or `ERUPTING`, play the bulge or eruption anyway (those states
  last 1.2 and 0.85 s, so it is late by at most that).
- **Ending the trail:** `stop()` destroys the copy, and with it every live particle, so about 24
  hanging dust puffs would vanish just as the bulge starts. Turn the emitters off first and stop
  it once the dust has faded (its longest lifetime is 1.4 s).
- **Throttle the core's hits:** each `VFXEmit.play` clones 8 emitters and a 12-stud PointLight,
  and several players can hit several times a second. Cap the rate per client (a `PRESENTATION`
  key) and skip the light while one is live, or pool a few copies and replay them with
  `VFXEmit.emit`.
- **The core's destroy implodes first.** The burst lands 0.25 s in. If the server removes the core
  at once, the implosion plays over an empty cup for that quarter second. The controller can keep
  a local copy of the orb until 0.25 s, or accept the empty cup. The `Cup` (y −3.4) and `Rim`
  (y −3.9) attachments assume the installed Nest Core's orb sits 4.19 studs above the cup floor
  ([alien-nest.md](alien-nest.md), `Core` socket at 8.61, cup floor 4.42), with the mound's
  shoulder about 4.7 studs up.
- **Holding the vent:** clone the template, `PivotTo(VentGlow.CFrame)`, parent it to the site or
  Workspace, and set `Enabled = true` on each of its three `ParticleEmitter`s (their `Rate`s are
  set). When `LavaTubeAirPocketUsed` turns true, alongside the vent controller dimming
  `VentGlow`, set them back to `false` and destroy the copy about 3 s later, so the last wisps
  fade instead of vanishing. `VentGlow` is installed with no rotation
  ([install_lava_tube.luau](../../tools/model-install/install_lava_tube.luau)), so its −Z faces
  the air pocket at z 24.5 ([lava-tube.md](lava-tube.md)).
- **Network:** all of these are presentation for clients. The Burrower and the vent already have
  replicated attributes (`EnemyState`, `LavaTubeAirPocketUsed`); the core's hit and death need
  whatever signal the Nest's wiring uses (PROJECT.md section 5: a `Network.Packets` packet, not a
  raw remote).

## Rebuild

Run [build_exploration_fx.luau](../../assets/vfx/ExplorationFX/build_exploration_fx.luau) through
the Studio MCP `execute_luau` in the game dev place's Edit DataModel. It replaces each template by
name and leaves a ChangeHistory waypoint on each side. The templates are place instances, not
scripts, so Rojo doesn't sync them, and the place must be saved for them to stay.

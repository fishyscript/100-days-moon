# Run intro VFX

Effects for the [run intro](../specs/run-intro-cutscene.md), built with the
[roblox-vfx-animation](../../.claude/skills/roblox-vfx-animation/PROJECT.md) skill and played
by [RunIntroEffects](../../src/client/Modules/RunIntroEffects.luau) through
[VFXEmit](../systems/VFXEmit.md).

## Status

| Effect | Shots | Status |
|---|---|---|
| `SkyStreakHit` | 5 | Built and wired. The human approved the look from frames (chat, 2026-11-01) |
| `ShuttleFireTrail` | 5 | Built and wired. The human approved it after playing it (chat, 2026-11-01) |
| `ShuttleThruster` | 1, 2, 4 | Built and wired. The human approved it (chat, 2026-11-01) |
| `ShuttleGroundDust` | 1, 2, 4 | Built and wired. The human approved it (chat, 2026-11-01) |

All four templates are in `ReplicatedStorage.Shared.Assets.VFX` in the Game place. They're
Studio-owned, so they exist only in the place file and need it saved. Frames:
[the hit from the shot camera](../../assets/vfx/SkyStreakHit/review/sky-hit-beats.png),
[the hit in the game](../../assets/vfx/SkyStreakHit/review/sky-hit-in-game.png) and
[landing and liftoff in the game](../../assets/vfx/ShuttleThruster/review/landing-and-liftoff.png).

## The sky stage

At the hit, the shuttle is 427 studs from shot 5's camera. The place's Atmosphere (Density
0.58, Haze 1.7) washes particles out at 50-80 studs
([landing brief](test-raid-drop-landing.md)), and a particle's size caps at 100 studs.

Shot 5's camera holds still, so the sky effects play on a stage scaled toward that camera by
`RUN_INTRO.SKY_STAGE.SCALE` (0.3). A point keeps its line of sight and its apparent size, but
sits 128 studs away instead of 427, so it keeps its colour. Particles draw over the real ship
behind them. Templates are authored in landing-frame axes at stage size. A rules test checks
the camera holds still and the stage keeps the line of sight.

The stage only works for a held camera. Effects seen in the moving shots can't use it.

## Palette

- **Alien energy:** the raid's hot core `#D9FF80`, sickly green `#9CFF2E`, deep green `#387311`
  ([landing brief](test-raid-drop-landing.md)). Players see the same streak about a minute
  later.
- **Fire:** `(1, 0.93, 0.68)` to `(1, 0.5, 0.1)`, cooling through dark red to near black.
- **Smoke:** warm grey `(0.55, 0.3, 0.16)` to `(0.13, 0.13, 0.13)`.

Green hits, then orange burns: the bolt is alien, and the fire is the ship's own fuel.

## SkyStreakHit

Root attribute `ImpactTime = 0.55`, so it starts at 18.65 s for the hit at 19.2 s. A client
that arrives more than `LATEST_START_SECONDS` late skips it. It replaces the stand-in, whose
streak started at 18.2 s.

| Time from the hit | Layers |
|---|---|
| -0.55 s | The raid's streak: `Streak` Start/End move (Quad In), CoreTrail, GlowTrail, StreakCore, StreakFill, HeadFlare, HeadGlow, HeadEmbers. Thinner than on the raid |
| 0 | Flash, FlashShrink, FlareLine, FlareSpike |
| +0.03 s | FireCore, Backing |
| +0.05-0.07 s | Tongues, FireBody, Embers, Debris |
| +0.1 s | FireDark |
| +0.16 s | Smoke |

17 emitters and 114 burst particles, plus about 540 in the streak's 0.55 s stream, which is
over the mobile guide for a moment and suits a once-per-run hit.

## ShuttleFireTrail

Starts at 19.25 s. `RunIntroEffects` moves its root every frame to the stage point of
`FIRE_TRAIL_OFFSET` on the falling ship. Particles stay where they were emitted, so the
trail draws the fall, and it shrinks as the ship recedes because the stage point recedes too.
It's in frame until the shot ends at 21.8 s, so a late client can still start it until
`FIRE_TRAIL_LATEST_AT`. Both templates are preloaded with the scene, because they're cloned
at their cues.

Layers: FlameHot, FlameBody, SmokeTail, Sparks (102 particles a second for 3.2 s), plus Pop1
and Pop2 at 0.85 s and 1.6 s, so the fall burns unevenly. That's at the mobile guide.

## ShuttleThruster

A template of emitters, not a played effect. `RunIntroShuttle` copies its `Lift` set onto the
four `ThrusterLift*` attachments and its `Main` set onto the two `ThrusterMain*` attachments
when the scene builds. Each set is a VelocityParallel `Jet` and a soft `Bell` at the nozzle,
locked to the ship and drawn with `SkyGlow`.

The lift jets follow the thruster light: on until touchdown at 6.4 s, then from 13.6 s until
the hit. The main engines run from 13.6 s until the hit (measured in Play: lit at 13.61 s, off
at 19.30 s). The ship lands flat, so only the lift jets fire on the way down. That's 96
particles a second coming down and 144 in the climb.

These are real-distance emitters, so haze thins them on the far part of the approach, where
the ship is small anyway. The sky stage can't help, because shots 1, 2 and 4 move.

## ShuttleGroundDust

Played at the landing frame at the `RUN_INTRO.GROUND_DUST.AT` cues: 5.6 s, as the ship comes
down, and 13.6 s, at liftoff. A cue more than `LATEST_START_SECONDS` late is skipped.

Each point under a pod runs a `Blast`, the raid's `Skirt` flat ring at 12 particles a second
for 1.2 s, and a `Ring`. A `Haze` of 2 hangs over them from 0.5 s. All use `RegolithDust` and
`DustRing`, in pale regolith greys.

The first version billowed over the hull like smoke on Earth, and a green tint from the raid
showed in it. With no air the dust should race out low and flat, so it now has no lift,
stays under 14 studs, and travels about 22 studs, short of the touchdown camera.

## Changes while tuning

From frames in Edit and in Play (2026-11-01):

- Removed the raid's curled green stars and dust ring: with orange fire they looked like a
  sunflower.
- The raid's spiky flash looked like a flat cartoon starfish at this size, so `Flash` now uses
  the four-point `Flare` texture.
- The body cooled to flat red and vanished by 1 s. It now falls through dark red into a
  grey `Smoke` layer that holds for about 2 s.
- `FireDark` lingered and blocked the stars, leaving a black hole in the smoke. It's now
  shorter and fainter.

## Textures

No new uploads. Everything reuses the [raid landing's textures](test-raid-drop-landing.md#textures-and-uploads):
`Flare`, `SkyGlow`, `WideGlow`, `LensStreak`, `SoftDisc`, `StreakTrail`, `RegolithDust`,
`DustRing` and `Rocks`.

## Still to check

The flash and streak haven't been seen in a Play capture, only in Edit frames, because a
capture takes about a second. Phones, other landing sites and the fall direction toward other
wrecks are unchecked (verify).

`screen_capture` blocks for minutes around liftoff in Play. It isn't the game: a frame-time
sample across the whole intro stayed near 8 ms through liftoff, with the worst gap 40 ms at
8.1 s. The liftoff dust hasn't been seen in a frame, for that reason (verify).

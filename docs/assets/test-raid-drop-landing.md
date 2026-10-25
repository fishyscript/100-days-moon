# Test_RaidDropLanding (raid landing effect)

The once-per-raid alien landing: a glow in the sky, a streak down, an impact
flash, a dust column, a ground ring and about 3 s of hanging dust. It is a
candidate replacement for the temporary `RaidDropFX`
([RAID_TEMPORARY_ASSETS](../RAID_TEMPORARY_ASSETS.md)). Wiring it into raids
is [specs/raid-landing-fx.md](../specs/raid-landing-fx.md). Built
2026-10-25 by Claude with the
[roblox-vfx-animation](../../.claude/skills/roblox-vfx-animation/PROJECT.md)
skill. The human approved the impact beat, then the full landing (chat,
2026-10-25).

## Where it lives

- **Template:** `ReplicatedStorage.Shared.Assets.VFX.Test_RaidDropLanding`
  in the Game place (114300851838412). It is Studio-owned: `Shared` keeps
  unknown instances, so Rojo leaves it alone, and it exists only in the
  place file ([PROJECT.md](../../.claude/skills/roblox-vfx-animation/PROJECT.md)
  section 1).
- **Plays through** `Shared.Modules.VFXEmit` (`VFXEmit.play(template, cframe)`).
  The template's front (-Z) must face the camp: the sky point sits 40 studs
  to its right, 42 up and 15 behind, so the streak crosses the screen as
  seen from camp instead of coming straight at the viewer.
- **Textures:** drawn with numpy in headless Blender by
  [job.py](../../assets/vfx/Test_RaidDropLanding/job.py). The final PNGs are
  in [textures/](../../assets/vfx/Test_RaidDropLanding/textures/). Rerunning
  the job redraws them byte for byte (checked 2026-10-25).

## Look

- **Seen from:** camp, 50-80 studs away. Captured from a camera 67 studs out:
  [beats 1-3](../../assets/vfx/Test_RaidDropLanding/review/Test_RaidDropLanding-beats1-3.png),
  [all beats](../../assets/vfx/Test_RaidDropLanding/review/Test_RaidDropLanding-all-beats.png).
- **Palette:** hot core `#D9FF80`, sickly green `#9CFF2E`, deep green
  `#387311`, regolith greys `#ADABA3` to `#6B6964`, black.
- **Fog:** the place's Atmosphere (Density 0.58, Haze 1.7) washes particles
  at camp distance. Black layers turn faint navy and pale greens turn mint,
  so black reads only as rocks and shadow inside the dust, not against the
  sky. Source: captures, 2026-10-25.
- **Weight:** dust rises and hangs with no gravity. Rocks fall at
  `Acceleration` -18, close to an Earth feel. Whether the Moon should read
  floatier is open (verify with the human; PROJECT.md section 4).

## Timeline

Times are effect seconds from `VFXEmit.play`. The impact is at 1.18 s; the
effect ends and removes itself at about 5.0 s.

| Time (s) | Beat | Layers (emitter: count) |
|---|---|---|
| 0-1.0 | Sky glow | SkyHalo, SkyHaloDeep, SkyCore (1 each), SkyFlicker (14/s), SkyGather (50/s, converging streaks), SkyImplode at 0.82 |
| 0.95-1.2 | Streak | `Streak` Start/End move, 0.25 s Quad In; CoreTrail, GlowTrail; StreakFill and StreakCore (360/s each); HeadFlare, HeadGlow, HeadEmbers |
| 1.18-1.23 | Impact | Flash, FlashShrink, FlareLine (1 each), FlareSpike at 1.19; StarsColour 3, StarsBlack 2, StarsWhite 1, Backing 1 at 1.21; ScatterStreaks 18, ScatterBlack 8 at 1.23; ImpactLight (PointLight, Brightness 14, Range 45, 0.6 s) |
| 1.2-1.25 | Dust column and ring | GroundGlow 1; ColumnDust 12, ColumnGlow 1; Debris 12 rocks; ColumnDark 3; RingEnergy 1, RingDust 1 (to 66 studs), Skirt 14 |
| 1.4-5.0 | Dust hangs | HangHaze 4; column and skirt dust run at TimeScale 0.8 and fade out by about 4.4 s |

Totals: 30 particle emitters, 2 trails, 1 light, about 384 particles. That is
over the mobile emission guide for a moment, which suits a once-per-raid
burst (vfx-craft.md section 5). `VFXEmit` scales every burst through
GraphicsQuality on a running client.

## Textures and uploads

Eleven textures, uploaded as Decals under the group that owns the place
(751477154). Use each upload's **imageId**, not its decal ID.

| File | Kind | Used by | Image ID |
|---|---|---|---|
| `Flare.png` (512) | light, four-point flare | SkyCore, SkyFlicker, SkyImplode, HeadFlare | (pending) |
| `SkyGlow.png` (256) | light, round glow | FlashShrink, HeadGlow, HeadEmbers, StreakFill, StreakCore | (pending) |
| `WideGlow.png` (256) | light, wide glow | SkyHalo, SkyHaloDeep, ColumnGlow, GroundGlow | (pending) |
| `LensStreak.png` (256) | light, horizontal streak | SkyGather, FlareLine, FlareSpike, ScatterStreaks, ScatterBlack | (pending) |
| `SoftDisc.png` (256) | solid soft disc | Backing | (pending) |
| `StreakTrail.png` (512) | trail strip, head at top | CoreTrail, GlowTrail | (pending) |
| `ImpactFlash.png` (512) | drawn spiky flash | Flash | (pending) |
| `ImpactStars.flipbook.png` (4x4) | drawn spike burst | StarsColour, StarsBlack, StarsWhite | (pending) |
| `RegolithDust.flipbook.png` (4x4) | mottled heavy dust | ColumnDust, ColumnDark, Skirt, HangHaze | (pending) |
| `DustRing.flipbook.png` (4x4) | ragged dust ring | RingEnergy, RingDust | (pending) |
| `Rocks.flipbook.png` (2x2, Random) | four angular rocks | Debris | (pending) |

Until the IDs are in, every emitter and trail points at
`rbxasset://textures/vfx-preview/59e8d55e-<name>.png`, which shows only in
Studio on the computer that drew them. Replace every preview address before
the effect ships ([tools.md](../../.claude/skills/roblox-vfx-animation/references/tools.md),
"Leftovers").

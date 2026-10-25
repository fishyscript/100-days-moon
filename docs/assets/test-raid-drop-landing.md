# RaidLanding (raid landing effect, built as Test_RaidDropLanding)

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

- **Template:** `ReplicatedStorage.Shared.Assets.VFX.RaidLanding` in the
  Game place (114300851838412), renamed from `Test_RaidDropLanding` on
  2026-10-25 when wiring was approved. Its root carries `ImpactTime = 1.18`,
  which the raid controller reads. It is Studio-owned: `Shared` keeps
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
- **Weight:** dust rises and hangs with no gravity. Rocks are floaty, as
  approved on 2026-10-25 ([spec](../specs/raid-landing-fx.md) decision 3):
  10 rocks, `Acceleration` -8, Speed 18-32 in a 60° cone, Drag 0.35, life
  2.6-3.4 s. A first try at Speed 14-24 in a 40° cone bunched them into dark
  blobs inside the dust; the wider spread fixed it (capture, 2026-10-25).

## Timeline

Times are effect seconds from `VFXEmit.play`. The impact is at 1.18 s; the
effect ends and removes itself at about 5.0 s.

| Time (s) | Beat | Layers (emitter: count) |
|---|---|---|
| 0-1.0 | Sky glow | SkyHalo, SkyHaloDeep, SkyCore (1 each), SkyFlicker (14/s), SkyGather (50/s, converging streaks), SkyImplode at 0.82 |
| 0.95-1.2 | Streak | `Streak` Start/End move, 0.25 s Quad In; CoreTrail, GlowTrail; StreakFill and StreakCore (360/s each); HeadFlare, HeadGlow, HeadEmbers |
| 1.18-1.23 | Impact | Flash, FlashShrink, FlareLine (1 each), FlareSpike at 1.19; StarsColour 3, StarsBlack 2, StarsWhite 1, Backing 1 at 1.21; ScatterStreaks 18, ScatterBlack 8 at 1.23; ImpactLight (PointLight, Brightness 14, Range 45, 0.6 s) |
| 1.2-1.25 | Dust column and ring | GroundGlow 1; ColumnDust 12, ColumnGlow 1; Debris 10 rocks; ColumnDark 3; RingEnergy 1, RingDust 1 (to 66 studs), Skirt 14 |
| 1.4-5.0 | Dust hangs | HangHaze 4; column and skirt dust run at TimeScale 0.8 and fade out by about 4.4 s |

Totals: 30 particle emitters, 2 trails, 1 light, about 382 particles. That is
over the mobile emission guide for a moment, which suits a once-per-raid
burst (vfx-craft.md section 5). `VFXEmit` scales every burst through
GraphicsQuality on a running client.

## Textures and uploads

Eleven textures, uploaded as Decals under the group that owns the place
(751477154). Use each upload's **imageId**, not its decal ID.

| File | Kind | Used by | Decal ID | Image ID |
|---|---|---|---|---|
| `Flare.png` (512) | light, four-point flare | SkyCore, SkyFlicker, SkyImplode, HeadFlare | 82450244281120 | 126954945301712 |
| `SkyGlow.png` (256) | light, round glow | FlashShrink, HeadGlow, HeadEmbers, StreakFill, StreakCore | 76158013509431 | 131050098679151 |
| `WideGlow.png` (256) | light, wide glow | SkyHalo, SkyHaloDeep, ColumnGlow, GroundGlow | 122142697164910 | 129002332518454 |
| `LensStreak.png` (256) | light, horizontal streak | SkyGather, FlareLine, FlareSpike, ScatterStreaks, ScatterBlack | 135627938576056 | 94941864878153 |
| `SoftDisc.png` (256) | solid soft disc | Backing | 96582088629493 | 99138917142970 |
| `StreakTrail.png` (512) | trail strip, head at top | CoreTrail, GlowTrail | 113490877752620 | 135278241334869 |
| `ImpactFlash.png` (512) | drawn spiky flash | Flash | 96069758530877 | 97789049891982 |
| `ImpactStars.flipbook.png` (4x4) | drawn spike burst | StarsColour, StarsBlack, StarsWhite | 119317305838088 | 120388300738420 |
| `RegolithDust.flipbook.png` (4x4) | mottled heavy dust | ColumnDust, ColumnDark, Skirt, HangHaze | 78419927890358 | 81132481843803 |
| `DustRing.flipbook.png` (4x4) | ragged dust ring | RingEnergy, RingDust | 90374087926557 | 138903219197077 |
| `Rocks.flipbook.png` (2x2, Random) | four angular rocks | Debris | 95953618583467 | 125243741169540 |

Uploaded 2026-10-25 by the human with `upload.mjs` (all 11 moderated
"Approved"). The script could not resolve the image IDs, so they were read
in Studio with `InsertService:LoadAsset(decalId)` and each Decal's
`Texture`. The template's 30 emitters and 2 trails now use
`rbxassetid://<imageId>`; no `vfx-preview` address is left in the place.
The first preload right after upload failed with "Asset content
representation is being generated"; a later `PreloadAsync` returned
Success for all 11, and captures at 1.25 s and 2.4 s match the preview
look.

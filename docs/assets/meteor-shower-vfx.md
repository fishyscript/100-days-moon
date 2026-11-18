# Meteor shower effects

The look and sound of a meteor ([MeteorShowerSystem](../systems/MeteorShowerSystem.md#presentation),
[spec](../specs/exploration-content.md)). Built by Claude in a side session, 2026-11-18. Played by
[MeteorShowerController](../../src/client/Controllers/MeteorShowerController.luau) from
`GameConfig.METEOR.PRESENTATION` ([MeteorConfig](../../src/shared/Config/MeteorConfig.luau)).

## Status (2026-11-18)

| Piece | State |
| --- | --- |
| `MeteorImpact` template | Built in the game dev place (`ReplicatedStorage.Shared.Assets.VFX.MeteorImpact`) and captured in edit mode ([preview](../../assets/vfx/MeteorRing/meteor-preview.png)); `TEMPLATE_NAME` points at it. Not seen in a playtest `(verify)`. |
| Ring textures | Drawn ([MeteorRing.png](../../assets/vfx/MeteorRing/MeteorRing.png), [MeteorRingFill.png](../../assets/vfx/MeteorRing/MeteorRingFill.png)); **waiting for the human's OK to upload** (2 images). `RING_TEXTURE` and `FILL_TEXTURE` are empty, so the Neon discs stay until then. |
| `meteor_whistle` | 3 takes; **waiting for the human's pick**. The cue slot is wired with a blank ID (silent). |
| Impact sound | Still the reused `raid_drop_impact` at pitch 1.15. A meteor impact of its own would cost one more audio upload from the monthly quota; not made. |

## MeteorImpact

Made from the raid landing (`RaidLanding`, [test-raid-drop-landing](test-raid-drop-landing.md)), so
it uses that brief's uploaded textures and needed no new upload. The whole build is one
`execute_luau` script (recorded in the session log, 2026-11-18); the changes from the raid landing:

- **No sky gather.** The raid pod's 0.95 s portal (`SkyPoint`, `SkyGatherShell`) is removed: a
  meteor falls out of the black, it is not summoned.
- **Streak:** starts at once and lasts 0.45 s (Quad In) from `(26, 72, 10)` studs above the impact in
  the effect's frame (the controller plays it at `CFrame.lookAt(ground, ground + facing)`). Head and
  tail emitters at 0.6 size, trail attachments 0.55 apart.
- **Impact:** every attachment offset, particle size, speed and acceleration × 0.42: the raid ring
  of about 66 studs comes to about 28, against the meteor's 20-stud damage circle and its 2 s ground
  ring. Light range × 0.6. All delays shifted so the impact is at **0.45 s** (`ImpactTime`).
- **Colour:** energy layers tinted toward `(255, 58, 22)` by 0.85 and baked in, so
  `TINT_BLEND` is 0. Red-leaning on purpose: the place's ColorCorrection tint (`#a2e9ff`) turns
  orange into yellow-green (seen in the first capture with `(255, 132, 48)`).
- **Matter stays matter:** dust, rocks and dark accents (`ColumnDust`, `ColumnDark`, `HangHaze`,
  `Skirt`, `RingDust`, `Debris`, `ScatterBlack`, `StarsBlack`, `Backing`) keep the raid landing's
  regolith colours; `ColumnDust` and `Skirt` get a short red flush for their first 8 % of life.
  A longer warm start went green under the grade.

Captured in edit mode, player's-eye view from about 30 studs (2026-11-18): the streak head reads as
a hot orange star with a white core at 0.38 s; the spiky burst at 0.62 s is about 10–14 studs wide;
by 1.3 s it is a grey dust column with rocks and a low skirt. Edit-mode lighting is darker than the
game's (runtime `WorldLightingConfig`), so brightness in play is `(verify)`.

## Ring textures

[make_ring.mjs](../../assets/vfx/MeteorRing/make_ring.mjs) writes two white-on-transparent SVGs,
rasterised at 512 px with headless Chrome; the Decal's `Color3` tints them (`RING_COLOR`,
`FILL_COLOR`):

- `MeteorRing`: a solid outer band, a dashed inner band of 16 dashes and four inward chevrons.
- `MeteorRingFill`: a disc, faint in the middle and dense at a sharp rim, so its growing edge
  reads as the countdown.

With both IDs set, the controller draws each as a Decal on the top face of a hidden part lying on
the ground plane and tweens the fill part's Size from `FILL_START_SCALE` to full over the warning,
as it did the Neon disc.

## Whistle

`meteor_whistle` plays at the ring the moment it appears, 2 s before the impact (2.2 s takes: the
tail overlaps the impact a little). 3D, roll-off 20–300.

Sources: Studio MCP builds and captures in the game dev place (114300851838412), 2026-11-18;
`MeteorConfig.luau`; `MeteorShowerController.luau`.

# ShieldCollapse (shield failure effect)

The effect for the moment the shield fails: the dome stutters back three
times as the generator core sputters, fractures climb the dome, it flares
once and shatters into its own falling cells and glass slivers, and the
generator dies with a last glow and a thin column of smoke. Built
2026-10-25 by Claude with the
[roblox-vfx-animation](../../.claude/skills/roblox-vfx-animation/PROJECT.md)
skill. The human approved the flicker beat, then the crack and shatter beat,
then the full effect (chat, 2026-10-25). Wiring it into the game is
[specs/shield-collapse-fx.md](../specs/shield-collapse-fx.md).

## Where it lives

- **Template:** `ReplicatedStorage.Shared.Assets.VFX.ShieldCollapse` in the
  Game place (114300851838412). It is Studio-owned: `Shared` keeps unknown
  instances, so Rojo leaves it alone
  ([PROJECT.md](../../.claude/skills/roblox-vfx-animation/PROJECT.md)
  section 1).
- **Backup:** [ShieldCollapse.rbxm](../../assets/vfx/ShieldCollapse/ShieldCollapse.rbxm)
  (11,181 bytes, 54 instances), written 2026-10-25 with
  `SerializationService:SerializeInstancesAsync` and sent over a one-shot
  localhost POST; the file's size and hash matched Studio's. To restore,
  use Studio's Insert from File, or `SerializationService:DeserializeInstancesAsync`
  on the file's bytes.
- **Plays through** `Shared.Modules.VFXEmit` (`VFXEmit.play(template, cframe)`).
  `Root` is the `PrimaryPart`, so the pivot is the shield centre on the
  ground.
- **Built at the level-1 shield size:** radius 48 studs, stored as the
  root attribute `ReferenceRadius = 48`. `Model:ScaleTo` scales it for
  bigger shields: parts, attachment offsets, particle size, speed and
  acceleration all scale; `PointLight.Range` stops at 60 (checked in
  Studio 2026-10-25).
- **Points the wiring must move** (they sit on the edit place's legacy
  generator, which the runtime replaces with the MK1-MK5 models):
  - `Root.Core` (2.5, 7.4, 0): the core's sputter, sparks, last glow,
    cough and lights. Sparks and the cough leave along the attachment's +X.
  - `Root.Vent` (0, 16, 0): the smoke column.
  - `Root.Apex` (0, 30, 0): the flash light. It scales with the dome and
    needs no move.

## Look

- **Seen from:** inside camp, 22 studs from the generator, and from a mining
  site about 125 studs out:
  [inside camp](../../assets/vfx/ShieldCollapse/review/ShieldCollapse-inside-camp.png),
  [from 125 studs](../../assets/vfx/ShieldCollapse/review/ShieldCollapse-from-125-studs.png).
  Captured with the live dome hidden and the generator in its offline look,
  as at the real moment.
- **Palette:** hot white-blue `#E6EEFF` (thin shapes only), shield cobalt
  `#5067FF`, dome blue `#5E9CFF`, generator cyan `#5BF2FA`, dying steel
  `#27325C` to navy `#0B1022`, short-circuit red-orange `#FF5219` (sparks
  only), regolith greys `#ADABA3` to `#4A4946`.
- **Inside the dome**, a `ForceField` Ball is nearly invisible (back faces),
  so the stutters and flash come from particles laid flat on the dome
  surface (`HexShell`, sphere surface, `ShapePartial` 0.5 for the upper
  half only). The `ForceField` shells (`Flicker1`-`Flicker4`) add volume
  from outside.
- **Colour correction:** the place's tint (`#A2E9FF`) turns orange into
  yellow-green, so the spark accent is pushed to red-orange.
- **Fog:** the Atmosphere (Density 0.58, Haze 1.7) dims the cracks from
  125 studs; the flash and the falling cells carry the far read.

## Timeline

Times are effect seconds from `VFXEmit.play`. The effect ends and removes
itself at about 6.5 s.

| Time (s) | Beat | Layers (emitter: count) |
|---|---|---|
| 0, 0.28, 0.53 | Core sputters | CoreGlow1-3 (1 each), CoreSparks1-3 (12, 8, 5), CoreLight1-3 (PointLight, Brightness 5, 3.5, 2), CoreFlare 1 at 0 |
| 0.03, 0.31, 0.56 | Dome stutters | Flicker1-3 (`ForceField` shell, Transparency 0.05, 0.3, 0.55 snapping to 1) |
| 0.05, 0.33, 0.58 | Dome cells | HexEdge1-3 (40, 26, 14), HexFill1-3 (20, 12, 5), one hundredth of a second later |
| 0.80-0.95 | Cracks climb | Crack1 (20, wall ring), Crack2 (16, upper wall ring), Crack3 (16, crown cap), Crack4 (8, top); all die by about 1.0 s |
| 0.98 | Flash (peak) | HexEdgeFlash 36 (Brightness 10), HexFlash 50, Flicker4 shell, FlashLight (Brightness 6, Range 60, 0.45 s) |
| 1.00-1.01 | Shatter | ShardStreaks 30, ShardsGlow 55 (die by 2 s), ShardsSolid 45 (cool to navy, to about 4.2 s), PanelFall 30 (whole cells, to about 3.4 s) |
| 1.12-1.15 | Generator dies | CoreEmber 1 (1.3 s), CoreLastSparks 4, CoreLightFade (1.2 s), CoreCough 3 |
| 1.15-2.95 | Smoke | VentSmoke (5/s for 1.8 s, each 2.2-3 s at TimeScale 0.85) |
| 1.25-2.05 | Shard rain | ShardRain (30/s for 0.8 s, from the crown) |
| 1.40-2.30 | Base dust | BaseDust (26/s for 0.9 s, around the dome's foot) |

Totals: 29 particle emitters, 5 lights, 4 `ForceField` shell pairs, about
516 particles, peaking near 300 around the flash. That is over the mobile
emission guide for a moment, which suits an event that happens a few times
a run (vfx-craft.md section 5). `VFXEmit` scales every burst through
GraphicsQuality on a running client.

## Textures

No uploads. Every texture is already in use in the place:

| Texture | Image ID | From | Used by |
|---|---|---|---|
| Hex outline | 88862945092741 | live dome | HexEdge1-3, HexEdgeFlash |
| Filled hex | 81352237508836 | live dome | HexFill1-3, HexFlash, PanelFall |
| Electric arc | 112300961388738 | live dome | Crack1-4 |
| Blade sliver | 10813501858 | live dome | ShardsGlow, ShardsSolid, ShardRain |
| Wide glow | 129002332518454 | RaidLanding | CoreGlow1-3, CoreEmber |
| Four-point flare | 126954945301712 | RaidLanding | CoreFlare |
| Lens streak | 94941864878153 | RaidLanding | CoreSparks1-3, CoreLastSparks, ShardStreaks |
| Regolith dust (4x4) | 81132481843803 | RaidLanding | CoreCough, VentSmoke, BaseDust |

The RaidLanding uploads are listed in
[test-raid-drop-landing.md](test-raid-drop-landing.md#textures-and-uploads).

## In the game

Wired 2026-10-25 by
[ShieldPowerFxController](../../src/client/Controllers/ShieldPowerFxController.luau)
([spec](../specs/shield-collapse-fx.md)). Playtested the same day on the real
MK1 and MK5 generators at runtime lighting:
[in-game sheet](../../assets/vfx/ShieldCollapse/review/ShieldCollapse-in-game.png).
It fits the dome at levels 1, 3 and 5 (scale 1, 1.41, 2), and the cells,
slivers and smoke read as in the edit-place captures. The falling cells come
out paler under the game's brighter lighting. The 0.98 s flash washes most of
the screen pale for under 0.1 s in daylight; a tune is offered in the spec,
not applied. Source: [playtest results](../specs/shield-collapse-fx.md#playtest-results-2026-10-25).

## Open (verify)

- On a phone, and with Performance Mode on.
- The flash in daylight, at full speed, by eye.

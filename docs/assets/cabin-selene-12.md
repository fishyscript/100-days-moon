# Cabin Selene 12

The crew bay and cockpit inside the [Selene 12](shuttle-selene-12.md), for shots 2 and 3 of
the [run intro](../specs/run-intro-cutscene.md#cabin-set): "CabinCrew" and "Cockpit" in
`RUN_INTRO.SHOTS` ([RunIntroConfig](../../src/shared/Config/RunIntroConfig.luau)). It replaces
the timing-pass stand-in built by [RunIntroCabin](../../src/client/Modules/RunIntroCabin.luau).

## Status

**In the cutscene in the dev place** (2026-11-05). The human approved the sample ("Looks right",
chat, 2026-11-05). It's uploaded as Model asset `82523748447035`
([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)) and installed by
`install_cabin` (owner `CabinInstaller = "Cabin_2026_11_05_v1"`) at
`ReplicatedStorage.Shared.Assets.Cinematics.RunIntro.Cabin_Selene12`. The fit residual was
about 1e-6 studs, with no size warnings. In a Play, the client used the model with its 6 marker
lights and 0.85 glass, the player's copy sat on `Seat_1` and the pilot on `PilotSeat`, and frames
of both cabin shots looked right. Save the place to keep the install. Not yet checked: bulky
avatars against the harness bars, the pilot's knees against the console, phones. Script:
[build.py](../../assets/models/cabin-selene-12/build.py). The FBX round trip passed
([mesh-report.json](../../assets/models/cabin-selene-12/mesh-report.json)
`export_roundtrip_fbx`).

Renders, all in `assets/models/cabin-selene-12/`:

| File | View |
|---|---|
| [render-cabin-crew.png](../../assets/models/cabin-selene-12/render-cabin-crew.png) | CabinCrew start key, 70° vertical FOV, 16:9 |
| [render-cabin-crew-phone.png](../../assets/models/cabin-selene-12/render-cabin-crew-phone.png) | The same, at the 844 × 390 phone aspect |
| [render-cockpit.png](../../assets/models/cabin-selene-12/render-cockpit.png) | Cockpit start key, 62° vertical FOV |
| [render-overview-cutaway.png](../../assets/models/cabin-selene-12/render-overview-cutaway.png) | Three-quarter view with the roof and near wall cut away |
| [render-seat-detail.png](../../assets/models/cabin-selene-12/render-seat-detail.png) | An empty crew seat and an occupied one |
| [render-bay-reverse.png](../../assets/models/cabin-selene-12/render-bay-reverse.png) | From the hatch toward the bulkhead and cockpit |
| [sheet.png](../../assets/models/cabin-selene-12/sheet.png) | CabinCrew, Cockpit, overview and seat detail |

## Look

- It uses the shuttle's approach. The interior is one continuous parametric skin, and the
  ribs, liner panels, overhead lockers, side consoles and overhead panel are sampled from it
  ([build.py](../../assets/models/cabin-selene-12/build.py) `Interior`). This avoids the looks
  the human rejected: boxes stacked "made up of parts in studio", soft toy rounding and chunky
  proportions ([shuttle brief](shuttle-selene-12.md#look)).
- The palette is the camp-machine family's ([shield-generator palette](../../assets/models/shield-generator/palette.json),
  [POI palette](../../assets/models/poi-v4/palette.json)): Bone liner panels and charcoal frames
  and seams, Sand lockers and roof spine, Sage seat pads and bulkheads, Orange accents, and
  Cyan lights. Screens are dark Solar glass with one Cyan readout band each.
- Crew seats are moulded U-section shells that wrap quilted pads. They hang from the wall on a
  cantilevered tray with struts, so the floor runs underneath. Each has an over-the-shoulder
  harness: two steel bars from a hub behind the headrest down to an orange chest yoke.
- The cockpit narrows toward the nose. It has two pilot seats on pedestals, a dashboard with a
  footwell, a throttle pedestal, side consoles, an overhead switch panel, and a wide window
  frame with two mullions.
- The renders use interior point lights only, at the light attachments below, because the
  game's Moon has no global light. They cull back faces as Roblox does. Cycles adds bounce
  light that Roblox doesn't, so the game will look flatter (verify in Studio).
- The Moon in the cockpit render is a preview copy of `CABIN.MOON`. It isn't part of the model.

## Size and contract

- 1 Blender unit = 1 stud, Z up, cockpit -Y, origin on the floor centre. The Roblox conversion
  is `(-Bx, Bz, By)`, so the cockpit is Roblox -Z, matching `RUN_INTRO.CABIN`.
- Bounds: X ±8.02, Y 0 to 10.16, Z -13.12 to 13.14 in Roblox axes
  ([mesh-report.json](../../assets/models/cabin-selene-12/mesh-report.json)). The crown is at
  10.14, against the stand-in's 10.
- 11,466 triangles against 12,000, and 11 meshes against 16. Each mesh has one colour. The
  cockpit window glass is its own mesh, `CAB_Window_Glass`. Everything else is static and
  merges by colour into `CAB_Cabin_<Colour>`
  ([mesh-report.json](../../assets/models/cabin-selene-12/mesh-report.json)).
- The skin and wall sheets are single-sided and face inward. The build fails if a skin face
  points outward (`check_winding`).
- There are no collision boxes. The cabin is a set, and the stand-in's parts don't collide either
  ([RunIntroCabin](../../src/client/Modules/RunIntroCabin.luau)).

Attachment markers, in [markers.json](../../assets/models/cabin-selene-12/markers.json) in both
Blender and Roblox coordinates:

| Name | Roblox position | Notes |
|---|---|---|
| `Seat_1` to `Seat_6` | X ±6.1, Y 1.4, Z 5, 1.8, 8.2 | Same order and positions as `CABIN.SEATS`, facing across the bay. Marks the seat top; the root goes `CREW.SEATED_ROOT_HEIGHT` above it |
| `PilotSeat` | (-2.8, 1.6, -9.2) | `CABIN.PILOT_SEAT`, facing -Z |
| `CopilotSeat` | (2.8, 1.6, -9.2) | New, and empty in the story |
| `BayLight` | (0, 9.4, 5) | `CABIN.LIGHTS[1]` |
| `BayLightFore`, `BayLightAft` | (0, 9.4, 1.8), (0, 9.4, 8.2) | New, under the other two ceiling panels |
| `CockpitLight` | (0, 8.8, -8.5) | `CABIN.LIGHTS[2]` |
| `ConsoleLight`, `HatchLight` | (0, 3.4, -10.9), (0, 7.4, 12.3) | New, optional glow lights |
| `Window` | (0, 5.5, -13.1), facing -Z | Window centre, for the backdrop |

## Changes from the stand-in

Measured against `RUN_INTRO.CABIN` in [RunIntroConfig](../../src/shared/Config/RunIntroConfig.luau):

- **Seats and pilot seat:** unchanged.
- **Console:** the rear face moved from Z -10.8 to -11.15, with a footwell under it, so the
  pilot's knees clear it. It now runs from Z -12.96 to -11.15 (1.8 deep, centre -12.05,
  against 2 deep at -11.8). The glareshield is at Y 2.97 with a Sage cap to 3.04, against the
  stand-in's 2.6 top.
- **Window:** still Y 3 to 8 on the nose wall, with the glass at Z -13.1. It follows the narrowed
  nose, so it's about 11.9 wide at the sill and 9.5 across the top, against the stand-in's full
  16. Mullions are at X ±3.3.
- **Cockpit width:** it narrows by 19% toward the nose, to 13 studs.
- **Bench:** the top is still at 1.4 over Z -1 to 11. It's now a tray on struts that reaches
  the wall, not a 1.8-wide block.
- **Doorway:** still 5 wide at Z -4 with its top at Y 8, now with chamfered top corners.
- **Lights:** six attachments, against two lights in config. The two existing lights sit on
  their config positions.

## Open questions (verify)

- **Harness bars** are lowered on all six seats and merged with the rest, so empty seats show
  lowered bars too. Raising or hiding them per seat would need six more meshes. Bulky avatars
  may clip the bars (verify with real crew clones).
- **Seat backs:** the pad face is 0.72 behind the seat point, so suit backpacks may sink into
  it a little (verify).
- **Pilot's knees** clear the console lip by about 0.15 with the preview dummy. Check with the
  real sit animation (`CREW.SIT_ANIMATION`).
- **Glass:** the installer sets its transparency, as the stand-in does (`CABIN.GLASS_TRANSPARENCY`).

## Rebuild

```powershell
python -B assets/models/poi-kit/run_build.py assets/models/cabin-selene-12/build.py [--quick --geometry-only --no-export]
```

`--quick` renders at half size on the CPU. Final renders use OptiX if it's available. Without
`--no-export`, the build writes `Cabin_Selene12.blend`, `.fbx` and `.glb` to the same folder.

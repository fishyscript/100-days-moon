# Shuttle Selene 12

The ship that drops the crew in the [run intro](../specs/run-intro-cutscene.md), and the
intact version of the Crashed Cargo Lander wreck ([POI art](poi-v4.md)). It's seen in shots
1 to 5, then falls out of sight.

## Status

**In the cutscene in the dev place** (2026-10-31). The human approved the sample ("Looks
right", chat, 2026-10-31). Uploaded as Model asset `107081871974625`, group 751477154
([uploaded-assets.json](../../tools/model-install/uploaded-assets.json)), and installed at
`ReplicatedStorage.Shared.Assets.Cinematics.RunIntro.Shuttle_Selene12`. Results are in the
[spec](../specs/run-intro-cutscene.md#shuttle-swap-results-2026-10-31). Script:
[build.py](../../assets/models/shuttle-selene-12/build.py). Renders:
[sheet.png](../../assets/models/shuttle-selene-12/sheet.png).

## Look

- Camp-machine family: the palette and panel language of the [fabricator](fabricator.md) and
  [grinder](grinder.md), which the human liked ([POI art](poi-v4.md)).
- Sand hull, sage skirt, charcoal frames and orange stripe, as the spec asks. The heat shield
  climbing the nose, the waist rail and the pod fins are additions, and the wreck has none of
  them.
- Built to avoid what the human rejected on 2026-10-18: boxes stacked "made up of parts in
  studio", soft rounded shapes, and chunky proportions
  ([asset feedback in the spec](../specs/run-intro-cutscene.md#assets)). The hull is one
  continuous skin, and panels, frames and windows are sampled from it.
- The pods are closed at the front. An intake made no sense on an airless moon, and lift
  nozzles underneath explain how the ship lands flat. The first pass had jet intakes.

## Size and contract

- 1 Blender unit = 1 stud, Z up, nose -Y, origin on the ground under the hull centre.
  Roblox conversion `(-Bx, Bz, By)`, so the nose is -Z, matching the landing frame in
  [RunIntroConfig](../../src/shared/Config/RunIntroConfig.luau).
- Hull 14 × 12 × 62, from the timing-pass stand-in. With the nose probe and the ramp flat at
  rest, the bounds are in [mesh-report.json](../../assets/models/shuttle-selene-12/mesh-report.json).
- 11,946 triangles against 12,000, and 16 meshes against 16 ([mesh-report.json](../../assets/models/shuttle-selene-12/mesh-report.json)).
- Attachment points for thrusters and the ship's lights are in
  [markers.json](../../assets/models/shuttle-selene-12/markers.json).

| Part | Meshes | Why it's separate |
|---|---|---|
| `SEL_Hull_*` | Sand, Sage, Charcoal, Bone, Orange, Glass, Steel, Cyan | Everything that moves with the ship |
| `SEL_Ramp_*` | Charcoal, Sand, Yellow | Turns about its hinge. Exported flat |
| `SEL_EnginePodL_*` | Charcoal, Sand, Orange, Steel | Breaks away in shot 5, leaving its pylon on the hull |
| `SEL_Beacon_Crimson` | Crimson | Blinks. Holds the beacon lens and the red nav light |

`EnginePodL` is the Blender +X pod, which is Roblox -X, matching the stand-in's first pod.

## Changes from the spec

- **No palette texture.** The one-colour-per-mesh rule stays, as in every installer, so
  nothing new has to be uploaded. Parts that don't move merge by colour.
- **No separate `Leg_*` or right pod.** That's how 16 meshes is reached. Nothing in the
  timeline moves them, but the legs can't retract in flight.
- **Fewer colours.** Seams share the window colour, and the door handles use Orange.
- **Shorter ramp.** The stand-in's 14-stud ramp would stand above the roof when closed. The
  model's is 10.3 studs and opens to 13.5°, so `RUN_INTRO.SHUTTLE.RAMP` and the crew's walk
  out change at the swap.

## Lighting

The Moon has no global light, so the ship carries its own, set in `RUN_INTRO.SHUTTLE` and
added by [RunIntroShuttle](../../src/client/Modules/RunIntroShuttle.luau). The template has
Attachments for them but no PointLights, so they stay tunable without a reinstall. The
sheet's moon lighting is only a Cycles approximation.

The wash started at brightness 3 and bleached the sand hull nearly white in Studio. At 1.2,
with a warmer colour, the sage, sand and orange read correctly. A thruster light was added
because the belly was black during liftoff.

# Shuttle Selene 12

The ship that drops the crew in the [run intro](../specs/run-intro-cutscene.md), and the
intact version of the Crashed Cargo Lander wreck ([POI art](poi-v4.md)). It's seen in shots
1 to 5, then falls out of sight.

## Status

**Sample, waiting for the human's verdict** (2026-10-31). Not exported, not uploaded, not in
Studio. Script: [build.py](../../assets/models/shuttle-selene-12/build.py). Renders:
[sample-sheet.png](../../assets/models/shuttle-selene-12/sample-sheet.png).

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
- Hull 14 × 12 × 62, from the timing-pass stand-in. With the nose probe and open ramp the
  bounds are 27.7 × 75.9 × 18.1 ([mesh-report.json](../../assets/models/shuttle-selene-12/mesh-report.json)).
- Separate parts: `Ramp` on its hinge, four `Leg_*`, two `EnginePod_*`, `Beacon`.

| Budget | Spec | Sample |
|---|---:|---:|
| Triangles | 12,000 | 14,470 |
| Meshes | 16 | 63 |

## To do after a yes

- **Meshes:** the kit uses one material per mesh, which can't reach 16. The moving parts need
  a shared palette texture, as the spec's "one shared palette" allows, with Neon and Glass
  kept apart.
- **Ramp:** the stand-in's 14-stud ramp would stand above the roof when closed. The model's is
  10.2 studs and opens to 13.6°, so `RUN_INTRO.SHUTTLE.RAMP` and the crew's walk out change at
  the swap. The closed ramp hasn't been rendered yet.
- **Lighting:** the sample's moon renders are a Cycles approximation. The Moon has no global
  light, so the ship's own lights have to be set up and checked in Studio (see the spec's
  risks).

# Intro shuttle wreck

The torn rear half of the Selene 12, falling after the hit in the run intro's sky shot ("TheHit",
shot 9). It replaces the fireball stand-in that `RunIntroEffects` builds today.

## Status (2026-11-21)

- **Made by the human** from section 4's text prompt in
  [prompts.md](../../assets/concepts/models-to-make-2026-11-20/prompts.md). Source:
  `assets/models/intro-shuttle-wreck/IntroShuttleWreck_source.glb` (5,050 triangles, one material,
  2048 px base colour, packed metallic-roughness and normal maps; no emissive map).
- **Cleaned** by Claude: welded, turned, sized and given attachment points. The geometry and
  texture are the generator's.
- **Approved** by the human in chat on 2026-11-21 ("Looks right, upload"), after a review sheet
  that pointed out the differences from the Selene 12 below.
- **Uploaded** by the human: Model asset **74818331075137** (`tools/model-install/uploaded-assets.json`,
  key `ShuttleWreck_Selene12`).
- **Installed** by Claude in the game dev place on 2026-11-21, in Edit:
  - `ReplicatedStorage.Shared.Assets.Cinematics.RunIntro.ShuttleWreck_Selene12`;
  - `Shuttle_Selene12` and `Cabin_Selene12` beside it are untouched;
  - the hull reads CollisionFidelity Box;
  - the pivot and the three attachments are where the spec puts them.
- **Wired 2026-11-21** by the main session ([RunIntro](../systems/RunIntro.md#the-falling-wreck-2026-11-21)).
  Checked on a Play client by building the intro's effects and stepping them through the fall; the
  full intro wasn't watched on screen (Studio's locked screen).
- **Pivot fixed** on 2026-11-21. The main session's Play check found `Hull.PivotOffset` turned
  −90° about X, so the model's pivot looked along the hull's +Y and the wreck fell on its side.
  The installer had set it to identity before CollisionFidelity was applied; the rotation is the
  same as the Open Cloud import's, and why it stayed is not known (verify). It was reset to identity
  in place in Edit and re-read: the pivot looks (0, 0, −1), up (0, 1, 0), and every attachment sits
  at its spec position in pivot space. The installer now sets it again after the fidelity wait and
  fails, before and after the swap, if the pivot or an attachment is off (`spec.pivot`).

## Look

- The Selene 12's colours: sand hull, sage skirt, an orange stripe, charcoal trim and nozzles,
  with a scorched torn front of bent ribs and peeled panels.
- Rounder than the boxy Selene 12 ([sheet](../../assets/models/shuttle-selene-12/sheet.png)). Its
  engine pods are smaller, tucked against the hull, with no pylons or tail fins.
- It's a hollow shell, open at the torn end (dark inside).
- The prompt asked for the orange-hot scorch as emissive, but the generator wrote no emissive map.
  The glow comes from a light at `Trail` instead (below).

## The cleanup

[build_wreck.py](../../assets/models/intro-shuttle-wreck/build_wreck.py), in
`intro-shuttle-wreck.blend`:

- **Welded:** the generator splits vertices along UV seams. That leaves 34 pieces (hull, ribs,
  panels), kept as they are.
- **Turned** so the torn end faces −Y (Roblox −Z, where the ship's nose was), engines +Y.
- **Scaled** to `LENGTH` 5 studs, from the torn tip to the nozzles.
- **Pivot:** centred on its bounding box.
- **Shading:** smooth, with edges over 30° sharp.
- **Exported** through the creature kit's [export_fbx.py](../../assets/models/creature-kit/export_fbx.py)
  as one object, `ISW_Hull`, with 1024 px maps.

## Size

| | |
|---|---|
| Size (Roblox X × Y × Z) | **1.71 × 1.22 × 5.00 studs** |
| Triangles | 5,047 (target about 5,000) |
| Objects | 1 MeshPart |

- **Why 5 studs:** the stand-in sits on the sky shot's near stage
  (`RUN_INTRO.SKY_STAGE.NEAR_SCALE` 0.12), drawn in front of the horizon ridges at a fraction of
  the distance. It's `FIREBALL.DIAMETER` 5 studs across. The wreck replaces it at the same length.
- **How the shot sees it** (the review, 2026-11-21):
  - TheHit and TheFall keep the camera at the landing, behind the ship (`RunIntroConfig` SHOTS).
  - With the ship's rotation applied, the wreck's long axis is 7–12° off the line of sight for the
    first half of the fall, and at most 35° by impact.
  - So it's seen almost end-on, from the engines: the 1.71 × 1.22 rear plus 0.6–2.9 studs of
    foreshortened hull. That's about a third of the 5-stud ball's disc.
  - Keep it at 5 studs or larger; don't shrink it toward the ship's true 3.7 (`0.12 ×` the real rear
    half of about 31 studs, [shuttle-selene-12.md](shuttle-selene-12.md)).
- **The torn end faces away from the camera** all the fall. Its ribs and scorch, which the review
  sheet shows, are hidden by the hull.

## Template contract

`ReplicatedStorage.Shared.Assets.Cinematics.RunIntro.ShuttleWreck_Selene12`: next to the intro's
`Shuttle_Selene12`, on the path in `RUN_INTRO.TEMPLATE_PATH`, where client code reads templates.
Built by [install_shuttle_wreck.luau](../../tools/model-install/install_shuttle_wreck.luau) from
[shuttle-wreck-install-spec.json](../../tools/model-install/shuttle-wreck-install-spec.json)
([build_wreck_install_spec.py](../../tools/model-install/build_wreck_install_spec.py)).

- **`Hull`** (PrimaryPart):
  - the MeshPart with its SurfaceAppearance, centred on the model's pivot, with `PivotOffset`
    identity, so the pivot is the hull's own frame (facing −Z, +Y up, like `Shuttle_Selene12`);
  - anchored; not colliding, touching or queryable; casts a shadow;
  - CollisionFidelity Box.
- **Attachments under `Hull`** (Roblox, relative to the pivot; the ship faces −Z, so left is −X):

| Attachment | Position | Use |
|---|---|---|
| `Trail` | −0.05, 0, −1.90 | The torn edge's centre, 0.6 studs in from the tip. The fire and smoke trail (`ShuttleFireTrail`) and the orange glow light go here |
| `EngineLeft` | −0.47, 0.39, 2.50 | Left nozzle (optional smoke) |
| `EngineRight` | 0.46, 0.39, 2.50 | Right nozzle |

## Wiring notes (for the main session)

In `RunIntroEffects.New`, instead of building the `Fireball` part:
- Clone the template from `Shared` + `TEMPLATE_PATH` (the same path `RunIntroShuttle` uses for
  `Shuttle_Selene12`), named `ShuttleWreck_Selene12`.
- Parent it under `effects.parent` with `Hull.Transparency = 1` until the fall, so the intro's
  preload (`RunIntroStandIn.GetPreloadAssets`, which preloads the scene) loads its mesh and maps. An
  unparented copy isn't preloaded and pops in at 43.2 s; returning it from `Effects.GetTemplates` also
  works.
- Put the stand-in's `PointLight` (`FIREBALL.LIGHT_RANGE`, `LIGHT_BRIGHTNESS`, `COLOR`) under
  `EngineLeft`, on the end the camera sees, beside the fire trail. Keep a reference to it in the
  `Effects` record: `Effects.Update` finds the light with `fireball:FindFirstChildOfClass("PointLight")`,
  which returns nil for a light under an attachment, and the light would silently never turn on.

In `Effects.Update`, while falling (`HIT_AT` to `IMPACT.AT`):
- Use `wreck:PivotTo(stageFrame(effects, ship.Position, SKY.NEAR_SCALE) * ship.Rotation)`.
  `stageFrame` keeps only the landing frame's rotation, so the ship's own rotation has to be added
  for the wreck to point where the ship does. The ball didn't need this.
- Toggle the hull's transparency and the stored light where the fireball's are toggled.
- An extra slow tumble on top of `ship.Rotation` is optional.

The fire trail:
- **Keep it on the sky stage, as it is:** `ShuttleFireTrail` at `FIRE_TRAIL_OFFSET`, the real ship's
  left pod pylon, from `FIRE_TRAIL_AT`. Seen from the camera it lands at about 0.12 × that offset
  from the wreck's centre, (−0.72, 0.96, 2.16), just above the left engine pod, on the visible end.
- **Don't emit from `Trail`:** that point is inside the hull, which is open only at the torn end.
  The particles would stay hidden for about 0.3 s, then come out of the engine end, between the
  wreck and the camera, drawn over it. `Trail` marks the torn edge for a view from the front.

Other notes:
- `ship.Position` is the ship's origin: on the ground under the hull's centre. In the ship's frame
  the real rear half's centre is about (0, 8.4, +15.5). Centring the wreck on `ship.Position` puts it
  about a quarter of a ship forward (about 1.9 stage studs) and about one hull height low (about
  1 stage stud). That's mostly along the line of sight, and the hit flash plays at the same
  origin, so it doesn't show.

## Rebuild

```powershell
python -B tools/model-install/build_wreck_install_spec.py
```

In Blender, with `intro-shuttle-wreck.blend` open:
[build_wreck.py](../../assets/models/intro-shuttle-wreck/build_wreck.py) rebuilds from the GLB, then
[render_wreck.py](../../assets/models/intro-shuttle-wreck/render_wreck.py) renders
[review-sheet.png](../../assets/models/intro-shuttle-wreck/review-sheet.png). After a re-upload,
insert the model into Workspace as `ShuttleWreck_Selene12` with a `SourceAssetId` attribute. Then
run `out/install_shuttle_wreck.generated.luau` through the Studio MCP in Edit mode.

## Open (verify)

- How it reads in the shot at night, against the ridges, and on a phone.
- Whether the trail should move to the wreck or stay on the sky stage.
- Whether 5 studs or the true 3.7 looks right next to the earlier shots.

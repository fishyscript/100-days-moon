# Alien Nest mound

The mound for the Alien Nest site in the [exploration phase 2 spec](../specs/exploration-phase-2.md#the-alien-nest).
The Nest Core enemy that sits in its cup has its own brief: [nest-core.md](nest-core.md).

## Status (2026-11-20)

- **Made by the human** with an image-to-3D tool from section 1 of
  [prompts.md](../../assets/concepts/models-to-make-2026-11-20/prompts.md), then cleaned up by
  Claude. The human approved the look in chat on 2026-11-20 ("All look right").
- **Uploaded** by the human with `upload_fbx_open_cloud.py`: Model asset **123925634609986**
  (`tools/model-install/uploaded-assets.json`, key `AlienNest_Mound`).
- **Installed** by Claude in the game dev place (114300851838412) as
  `ServerStorage.Assets.POIs.AlienNest_Mound`. Before it was parented,
  `POIAssetRegistry.ValidateTemplate("AlienNest", model)` passed. `POIAssetRegistry.Build()` in
  Edit then listed it as the Nest's only variant, so it replaces the code-built placeholder once
  the phase 2 flags are on. A short Play with the flags off (seed 104729) reached Ready with no
  POI or world-generation warnings about it, and no Nest was placed.
- **Not wired:** `POICatalog`, `NestSystem` and the flags are the main session's step.

## Source and cleanup

[build_nest.py](../../assets/models/alien-nest/build_nest.py) (Blender) works from
[AlienNest_Mound_source.glb](../../assets/models/alien-nest/AlienNest_Mound_source.glb): 2,836
triangles, one material (2048 px base colour, packed metallic-roughness and normal maps), at
unit scale (0.96 × 0.96 × 0.28).

- **Welded:** every vertex was split along the UV seams (264 islands). Welding leaves the mound
  and 24 egg pods, which are open-backed shells sitting on the surface (all within 0.05 studs of
  it, none floating). They stay as they are.
- **Filled:** one 4-edge hole at the foot of the mound (left side).
- **Scaled 23×:** 22.0 studs across, like the placeholder's 22-stud base. That leaves flat
  ground for sockets at 13 studs and beyond in the 30 × 30 footprint.
- **Placed:** centred on its base, base at y = 0, front −Z. Faces shade smooth with edges over 35°
  sharp.
- **Exported:** one object, 1024 px maps through the creature kit's
  [export_fbx.py](../../assets/models/creature-kit/export_fbx.py) (metalness and roughness split
  for Open Cloud), plus a top-surface height map that the spec builder uses for colliders and
  checks.

## Prefab contract

`ServerStorage.Assets.POIs.AlienNest_Mound`, built by
[install_alien_nest.luau](../../tools/model-install/install_alien_nest.luau) from
[alien-nest-install-spec.json](../../tools/model-install/alien-nest-install-spec.json)
([build_nest_install_spec.py](../../tools/model-install/build_nest_install_spec.py)).

- **Model:** attributes `PrefabSchemaVersion = 1`, `POIId = "AlienNest"`, `VariantId = "Mound"`.
  The name follows the registry's `{POIId}_{VariantId}` rule (`POIAssetRegistry.luau`).
- **`PlacementRoot`** (PrimaryPart) at the origin on the ground. **`Footprint`** is 30 × 1 × 30,
  centred 0.5 up, unchanged from `NEST.PLACEHOLDER`, so world generation needs no new check.
- **`Visuals.Mound`:**
  - one MeshPart, 22.02 × 6.54 × 21.99 studs, 2,838 triangles;
  - a SurfaceAppearance with colour, normal, roughness and metalness maps;
  - anchored, not colliding, touching or queryable.
- **`Collision`:** 25 invisible parts, anchored, colliding, queryable, not touching, Slate.
  - **Dome:** 5 stepped cylinders (`MoundTier2`–`MoundTier6`). Each top is at or below the
    visual surface at its edge, so nobody floats above the mound. None rises above the cup floor
    (4.42), so the innermost tier is the floor the core rests on.
  - **Round the cup:** 8 `Lip` boxes (radius 2.96–3.46, tops 5.4–5.5) for the cup's thin lip,
    and 8 `Shoulder` boxes (radius 3.46–4.7, tops 4.6–4.7) outside it. Each box's top is the lowest
    surface point anywhere under it, corners included, so nobody floats on a corner. The lip starts
    just outside the core's cage (radius 2.91, `core-report.json`), so no part of the core is inside
    a collider and every hit on it lands on the enemy.
  - **Walkway:** 4 pitched `Ramp` boxes, 4 studs wide, up the smooth resin channel on the front
    (−Z) at 18°, 38°, 45° and 17°. That's walkable under the default `MaxSlopeAngle` of 89°,
    which the game doesn't change. The ramp ends on the front shoulder, at the lip.
  - The first ramp box sinks about 1 stud into the ground at its foot, where terrain covers it.
- **Sockets:** 1-stud invisible markers at `CFrame.new(position) * CFrame.Angles(0, yaw, 0)`, in
  the six required folders plus `GameplaySockets`:

| Socket | Position (x, y, z) | Yaw | Note |
|---|---|---|---|
| `Entrances/Entrance_01` | 0, 0.5, −14.5 | 180 | as the placeholder |
| `LootSpawns/Loot_01` | **−6.5**, 1, −13.5 | 0 | on the front pad; **moved 6.5 studs left** of the placeholder's spot so the cache doesn't stand across the foot of the ramp |
| `GameplaySockets/Core` | 0, **8.61**, 0 | 0 | the Nest Core's pivot (its orb's centre) with the bottom of its cage at the cup floor's lowest point, 4.42: 4.42 + 4.186 ([nest-core.md](nest-core.md)). The cup is a bowl (5.1 studs at radius 2, 5.9 at 2.9), so the outer claws of the cage's base sink up to about 1.4 studs into its sides, which is the look the human approved. The placeholder had 7 |
| `GameplaySockets/Guard_01` | 13, 0.5, 0 | 0 | as the placeholder |
| `GameplaySockets/Guard_02` | −13, 0.5, 0 | 0 | as the placeholder |
| `GameplaySockets/Guard_03` | 0, 0.5, 13 | 0 | as the placeholder |
| `GameplaySockets/Drop_01`–`04` | ±10.5, 0.5, ±10.5 | 0 | as the placeholder |

- **Buried spawns:** Guard and Drop sockets stay 0.5 studs above the ground. The buried-spawn
  bug (NestSystem puts an alien's root at the socket) is a code fix
  ([NestSystem](../systems/NestSystem.md), "Known bug: Nest aliens spawn buried"); the sockets
  weren't raised to make up for it.
- **Checks in the spec builder:**
  - the footprint and its 10-stud apron;
  - every socket clear of every collider and not under the mound surface;
  - the authored core's orb and cage, and the 4.6-stud code stand-in ball, clear of the
    colliders;
  - the supply cache's 6.0 × 4.5 box ([supply-cache.md](supply-cache.md), larger than poi-v4's
    4.4 × 3.8 rule) and the 4 studs in front of its front face clear of the mound and the
    colliders;
  - the budgets: 2,838 of 12,000 triangles, 1 of 40 objects, 25 of 40 colliders.

## Wiring notes

Wired 2026-11-21 by the main session, buried-spawn fix included
([NestSystem](../systems/NestSystem.md#the-authored-mound-and-core-wired-2026-11-21)).

- **Placement:** with the flags on, the registry's variant list for AlienNest is
  `AlienNest_Mound` alone, so the placeholder isn't built. `NEST.PLACEHOLDER` stays in config and
  is only used with no variant. Its `Core` and `Loot_01` positions differ from the prefab's.
- **The core:** the authored Nest Core is installed (`Enemies.NestCore`), so EnemyFactory uses it
  instead of the code stand-in. If the stand-in ever came back, its ball would float about 2 studs
  above the cup, because the socket is set for the authored core's base.
- **The prefab has no `Core` part**, unlike the placeholder's 4-stud ball. Nothing inside the
  mound needs enclosing.

## Rebuild

```powershell
python -B tools/model-install/build_nest_install_spec.py
```

In Blender, with `alien-nest.blend` open: [build_nest.py](../../assets/models/alien-nest/build_nest.py)
cleans the mound and exports it. [render_nest.py](../../assets/models/alien-nest/render_nest.py)
renders [review-sheet.png](../../assets/models/alien-nest/review-sheet.png), with colliders,
sockets, the core's orb and cage base, the cache box and a 5-stud figure. The spec builder reads the Nest
Core's `core-report.json` for the Core socket, so rebuild the core first if it changes. After
a re-upload, insert the model into Workspace as `AlienNest_Mound`, then run
`out/install_alien_nest.generated.luau` through the Studio MCP in Edit mode.

## Review fixes (2026-11-21)

A fresh reviewer found these in the first install; all were fixed and the mound re-installed:
- the core's lower claws sat inside the `Lip` boxes, so hits there would land on invisible
  colliders;
- the cache's front-clearance check sampled a strip at its front face instead of the 4 studs out;
- ring box corners stood up to 0.29 studs above the surface.

## Open (verify)

- Walking the ramp to the core in a Play test, and how the stepped dome feels underfoot. Each tier
  step is about 1 stud.
- How it reads in game light, and on phone, tablet and desktop.
- The terrain under the footprint on the host crater (`MAXIMUM_SLOPE_DEGREES` 12): whether the
  flat base sits on it without gaps.

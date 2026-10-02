# POI expansion references — 2026-09-20

Status: all three reference designs approved by the user on 2026-09-20; Blender builds authorized. Generated using the built-in imagegen tool. The user also requested a pulsing glow on the Crimson center vein when the models are later implemented in Studio.

After reviewing the first Blender models, the user requested a more dramatic Crimson Impact closer to its reference and clarified that the crimson formations will not be mineable. The revised model is maintained separately at `assets/models/crimson-impact-09-v2`; Studio implementation still awaits model approval.

## Review sequence

1. User approves these reference designs, with revisions if requested.
2. Build the approved designs in Blender and show rendered model previews.
3. Wait for user approval of the Blender builds.
4. Import and implement approved models in the Game Studio place.

No Blender models, game scripts or Studio instances were changed during this reference stage.

## Approved map plan

12 total POIs, exactly 10 astronauts distributed across six sites, leaving six sites without astronauts:

| Type | Placements | Rescue sites | Astronaut total |
| --- | ---: | ---: | ---: |
| Existing Selene cargo lander | 3 | 2 | 4 |
| Abandoned drill site | 3 | 2 | 4 |
| Rover convoy wreck | 4 | 2 | 2 |
| Crimson anomaly | 2 | 0 | 0 |

Keep existing rescue rewards and two existing cave connections. Select rescue sites deterministically by world seed. Implementation remains pending the user's staged art approvals.

## Reference sheets

- [Borealis Drill 03](borealis-drill-03-reference.png): damaged derrick, enterable control shelter, sample equipment and cave approach. Existing target footprint: 88 x 68 studs.
- [Wayfarer Convoy 06](wayfarer-convoy-06-reference.png): damaged six-wheel rover with enterable cabin, detached wheel and overturned cargo trailer. Existing target footprint: 108 x 72 studs.
- [Crimson Impact 09](crimson-impact-09-reference.png): fractured meteorite, angular crimson mineral growth, survey equipment and open cave approach. Existing target footprint: 112 x 92 studs.

These are concept artwork, not Blender renders or verified engineering layouts. The generated surface detail is richer than the existing Selene model; translate the approved shapes and palette into the game's existing clean low-poly geometry. Exact scale, collision, sockets and cave clearances must be verified during authoring and integration. Terrain shown is context. Cave dressing applies only at the existing cave connections; repeated sites must not imply additional enterable caves.

[Full generation prompts](prompts.md).

# Wayfarer Convoy 06

Approved-concept art asset: a stranded six-wheel lunar rover with its front-right
wheel detached, an open side hatch and ramp, a modeled cabin, and a separate
overturned four-wheel cargo trailer. The ivory/navy/orange/cyan palette and broad,
faceted shapes follow the project's existing Selene Cargo 12 art family.
The hatch has a bent, torn skin flap with exposed backing, alongside three sparse
impact marks and the snapped suspension/hitch components.

This is a Blender/export deliverable. It has not been imported into Roblox,
registered with World Generation, given collision, or published.

## Files

- `Wayfarer_Convoy_06.blend`: native editable components, named collections,
  materials, lights, and three presentation cameras. Saved before export joins.
- `Wayfarer_Convoy_06.fbx`: 14 named mesh modules, common origin, embedded palette.
- `Wayfarer_Convoy_06.glb`: the same modules with an embedded palette.
- `Wayfarer_Palette.png`: shared 128 x 128 color palette, also supplied separately.
- `preview-hero.png`, `preview-rear.png`: exterior views of the source model.
- `preview-interior.png`: cabin cutaway with `Rover_Roof` hidden for visibility.
- `preview-export.png`: a fresh GLB import rendered with the source lighting.
- `mesh-report.json`: measured export counts and world bounds.
- `validation.json`: FBX and GLB reimport checks and render evidence.
- `build_rover.py`, `geometry.py`, `presentation_export.py`: reproducible authoring.
- `verify_exports.py`: actual export reimport validation, preserving the `.blend`.
- `refresh_interior.py`: targeted refresh of the reviewed cockpit-facing cutaway.

## Model structure

The export contains **30,136 triangles in 14 modules**; the native scene preserves
790 editable art components. The modules are cabin shell, glazing, removable roof, chassis, exterior
details, left wheels, right wheels, broken suspension, detached wheel, hatch/ramp,
cabin interior, trailer shell, trailer undercarriage, and cargo/debris. The rover
has five attached wheels and one detached wheel; the trailer has four wheels.

The cabin includes two forward seats, control sticks and pedals, a four-screen
dashboard, an orange rear bench with under-seat storage, two tall rear lockers,
and a first-aid panel. The open side entrance leads into a real interior volume;
the central aisle is clear of cargo. Ramp approaches are separated from the wheel
and the trailer cargo spill. The roof can be hidden in Blender for inspection.

Presentation plinth, backdrop, loose presentation rocks, cameras, and lights are
excluded from FBX and GLB. Prop cases and broken mechanical debris are included.

## Scale and later integration

- Source axes are Blender Z-up, forward -Y. Export conversion is handled by Blender.
- Intended scale is **2 Roblox studs per source unit**. Importer conversion must
  be verified with a known dimension before relying on this in Studio.
- The footprint budget is 54 x 36 source units, or 108 x 72 studs. The actual
  exported envelope is recorded in `mesh-report.json` and remains inside it.
- The hatch is modeled with approximately 4.7 units of clear width and 5.0 units
  of headroom above the threshold (about 9.4 x 10 studs at the intended scale).
- The ramp has approximately 4.55 units between its low rails and a 23.3-degree
  slope. Its upper surface meets the cabin threshold. The center gap between the
  two front seats is approximately 3.5 units; the main cabin aisle is wider.
- These are source geometry dimensions, **not a Roblox traversal proof**. After
  separately approving Studio import, verify the real player capsule, steps,
  mobile movement, camera clearance, landing surface, and collision proxies.
- Use deliberate simple floor/ramp/wall colliders during integration. Do not
  assume one automatic convex collision hull per decorative module preserves the
  open door or cabin. Decorative details should not become accidental obstacles.
- Exact World Generation socket fit, orientation, placement height, terrain
  intersection, POI registration, collision, and player traversal remain pending.
- The trailer and debris make the combined footprint asymmetric around the rover
  origin. Use the measured complete envelope when centering on a future socket.
- Portable exports use one shared color material. Source emission and material
  metallic differences are preview styling; no dynamic lighting is bundled.

## Rebuild and verify

Run from this folder using Blender 4.4:

```powershell
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' --background --threads 4 --python build_rover.py
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' --background --threads 4 --python verify_exports.py -- --skip-interior
```

The build saves editable art first, renders the three source views, then joins
copies per collection and exports. `-- --skip-renders` builds just the native
scene, exports, palette, and mesh report. Verification imports each export into
an empty scene and checks module names/counts, triangles, finite geometry/UVs,
UV layers, linked textures and decoded pixels, and world bounds. It then renders
the reimported GLB in the same presentation scene for visual inspection.

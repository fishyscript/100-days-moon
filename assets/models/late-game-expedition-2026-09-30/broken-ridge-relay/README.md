# Broken Ridge Relay

Editable offline art for the approved damaged relay concept. New geometry uses a 48-unit concave reflector with 84 individually thickened remaining panels, a large exposed-rib wedge, broken rim remnants, receiver tripod, elevation axle/backbone, stout truss pedestal, enterable control shelter, broken mast and two damaged solar wings.

## Files

- `Broken_Ridge_Relay.blend`: editable source; `Visuals`, `Collision`, `Markers` and excluded `Presentation` collections. Palette and used terrain presentation images are packed. One authoring unit is intended as one Roblox stud, Z up, front -Y, ground anchor at origin.
- `build.py`: standalone full rebuild with Blender 4.4; local bundled textures only. Run `blender --background --threads 3 --python build.py`.
- `Broken_Ridge_Relay.glb` and `.fbx`: near art with embedded palette image. No presentation rocks, ground, lights or cameras.
- `Broken_Ridge_Relay_LOD1.glb` / `_LOD2.glb`: separate simplified art. Interiors, labels, small fittings and rails disappear in mid; far further reduces rib density while preserving the dish silhouette, solid approach decks, shelter and pedestal.
- `Broken_Ridge_Relay_Collision.glb`: 16 separate box proxies; 192 triangles. JSON lists the same source transforms, approaches, clearances, footprint and semantic markers.
- `Relay_Palette.png` and `textures/`: exported palette and locally bundled repository lunar regolith maps used for presentation context.
- `hero.png`, `reverse.png`, `layout.png`, `interior.png`, `detail.png`: final authoring views. `reimport.png`, `lod1.png`, `lod2.png`: fresh independent GLB import views.
- `validate.py`, `export-validation.json`, `mesh-report.json`, `validation.log`: independent audit and actual delivered counts/hashes.

## Delivered budgets

| Art | Triangles | Export mesh objects |
|---|---:|---:|
| Near GLB / FBX | 52,596 | 49 |
| Mid LOD1 | 23,476 | 31 |
| Far LOD2 | 7,786 | 17 |

The source retains 1,871 separately editable components. Export meshes are batched by logical assembly and material so each bolt does not become a separate imported object. Art has 10 used materials and explicit `PaletteUV`; solid color palette UV coordinates are intentional.

## Checked evidence

Fresh GLB, FBX, both LODs and collision imports have finite geometry, finite normals, unique names, UV layers and zero zero-area triangles. Art textures resolve after import; presentation objects are excluded. Near bounds are approximately 77.3514 x 67.8854 x 55.6580 authoring units. GLB versus FBX bounds differ by at most 0.0000062 units, confirming matching export scale between those formats.

All 84 authored reflector panels are closed with positive signed volume after normal correction, so inner and outer surfaces have outward winding. Thin geometry bevels are clamped; collinear text cap slivers are removed before export. Near and both LOD reimport renders were inspected, including intact solid approach decks in far.

Door clear opening is 8.45 wide by 9.18 high. Main approach is 9 wide, west approach 8 wide; approach ramps reach the shelter floor level. The west service route has an open T junction. Conservative radius-1.25 corridor samples at 1.5, 3 and 5.5 units above route floors find no obstruction among non-floor collision proxies. An 11.1-long elevation axle and 3.2-wide backbone physically connect the pedestal bearing to the reflector socket.

This is offline modeling/export evidence. Roblox import scale, avatar traversal, collision behavior, socket registration, LOD switching and gameplay integration still require engine work. No scripts, Studio instances, live place, asset uploads, commits or publication were changed by this delivery.

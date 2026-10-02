# POI Blender model review

The three concept sheets were approved on 2026-09-20. These are the resulting Blender models, ready for visual review before Studio implementation.

[Download all three current models](POI_Blender_Models_2026-09-20_v2.zip). This combined bundle includes the revised Crimson Impact, editable Blender scenes, FBX/GLB exports, textures, renders, authoring scripts and validation reports. All three native scenes were reopened successfully in Blender 4.4.3 for this delivery.

| Model | Editable file | Main export | Optional cave dressing |
| --- | --- | ---: | ---: |
| Borealis Drill 03 | [Blender scene](borealis-drill-03/Borealis_Drill_03.blend) | 11 modules, 24,648 triangles | 2 modules, 1,004 triangles |
| Wayfarer Convoy 06 | [Blender scene](wayfarer-convoy-06/Wayfarer_Convoy_06.blend) | 14 modules, 30,136 triangles | None |
| Crimson Impact 09, revision 2 | [Blender scene](crimson-impact-09-v2/Crimson_Impact_09_v2.blend) | 13 modules, 16,916 triangles | 1 module, 932 triangles |

## Borealis Drill 03

Damaged drill tower, open control shelter, sample racks, power unit and spilled hopper. The shelter roof is independently editable for interior inspection.

![Borealis model](borealis-drill-03/preview-hero.png)

[Interior](borealis-drill-03/preview-interior.png) · [Rear](borealis-drill-03/preview-rear.png) · [Export render](borealis-drill-03/preview-export.png) · [Asset notes](borealis-drill-03/README.md)

## Wayfarer Convoy 06

Six-wheel rover with a detached wheel, damaged hatch skin, a broad boarding ramp, modeled cabin and overturned cargo trailer.

![Wayfarer model](wayfarer-convoy-06/preview-hero.png)

[Interior](wayfarer-convoy-06/preview-interior.png) · [Rear](wayfarer-convoy-06/preview-rear.png) · [Export render](wayfarer-convoy-06/preview-export.png) · [Asset notes](wayfarer-convoy-06/README.md)

## Crimson Impact 09

Revision 2 brings the model closer to the approved reference with a taller, thicker crystal crown, branching growth, fractured meteor shell, irregular layered impact ridges and stronger luminous fissures. The crimson formations are decorative and non-mineable. The center vein exports as its own mesh and emission material, separate from the static crystal highlights. A three-second Blender material pulse is keyed at frames 1, 37 and 73. The Studio visual effect must be recreated during integration; it is not embedded Roblox behavior.

![Crimson model revision 2](crimson-impact-09-v2/preview-hero.png)

[Bright vein](crimson-impact-09-v2/preview-vein.png) · [Dim vein](crimson-impact-09-v2/preview-vein-dim.png) · [Cave arch](crimson-impact-09-v2/preview-cave.png) · [Export render](crimson-impact-09-v2/preview-export.png) · [Asset notes](crimson-impact-09-v2/README.md) · [Revision bundle](Crimson_Impact_09_v2_Bundle.zip)

The original Crimson folder and original three-model bundle remain available for comparison; they contain revision 1. The current combined bundle linked above and separate Crimson revision 2 bundle both contain the current Crimson model.

## Review boundary

The native scenes keep editable component geometry. FBX and GLB exports contain joined art assemblies with shared palette textures. Presentation ground, lights and cameras are excluded. Both cave surrounds are separate optional exports so repeated sites can exist without additional cave entrances.

Validation evidence is in each asset's `validation.json`. All ten exported FBX/GLB files pass actual reimport checks for geometry, module names, bounds, UVs and palette textures. Closed-surface normal review found and corrected inward faces in Borealis and Crimson. Both optional cave formats also pass sampled through-opening rays. Art checks do not establish Roblox collision, socket clearance or generated-world traversal; those require the actual Studio templates after model approval.

The next stage, after the user's approval, is to implement these assets into Game Studio, recreate the Crimson center-vein pulse, and apply the approved map plan: 12 POIs, exactly 10 astronauts across six sites, six sites without astronauts, and only the existing two cave connections. No game scripts or Studio instances were changed during this modeling stage.

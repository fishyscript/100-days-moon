# Aster Relay 07

An abandoned lunar communications outpost for **100 Days on the Moon**.
The large damaged reflector, exposed orange tower, pressure shelter, and detached
solar array give the POI a readable silhouette. A lit entry leads to a small
console area and emergency bunk. Crates, tanks, loose cables, and warning signs
provide close-up detail.

## Files

- `Aster_Relay_07.blend` — editable original, grouped by assembly; includes lights,
  three cameras, a removable roof, and a separate presentation ground patch.
- `Aster_Relay_07.fbx` — assembled art export for a Studio import pass, with a
  shared embedded palette texture. Camera, lights, guides, and presentation
  terrain are excluded.
- `Aster_Relay_07.glb` — portable version of the same assembled mesh modules.
- `Aster_Palette.png` — the shared 128 x 128 base-color palette. If an importer
  does not resolve the embedded texture, assign this image as the mesh texture.
- `preview-hero.png`, `preview-rear.png`, `preview-interior.png` — Blender renders;
  the interior image deliberately hides the `Habitat_Roof` collection.
- `mesh-report.json` — measured export triangle counts and bounds.
- `build_outpost.py`, `props.py` — reproducible Blender authoring scripts.
- `validation.json`, `verify_exports.py`, `preview-export.png` — FBX/GLB
  round-trip checks and a render of the reimported GLB.

The exported outpost has **11 mesh assemblies and 26,004 triangles**, excluding
the removable presentation terrain. Both formats reopened in Blender with
matching module names and triangle counts, one UV layer per mesh, and resolved
base-color textures. This is export validation, not Roblox runtime validation.

## Editing in Blender

The initial view uses camera **01 HERO**. Select an assembly in the Outliner or
leave camera view with Numpad 0 to orbit. Hide `Habitat_Roof` to inspect the
interior. `Presentation_Terrain` contains the lunar ground and rubble;
`Presentation_Lights_Cameras` contains only presentation objects. These two
collections are intentionally separate from the structural model.

The original keeps individual components, text, and bevel modifiers editable.
The import files evaluate the modifiers and combine meshes per assembly.
Every exported mesh has the same ground origin, so the assemblies can be
recombined without manually aligning them.

## Scale and Roblox handoff

Blender coordinates use **Z up**, **front -Y**, with a ground origin at `(0,0,0)`.
FBX/GLB export converts to Y up. Authoring units are deliberately generic.
An initial scale of approximately **2 Roblox studs per authoring unit** gives
the doorway about 5 studs of clear width and 6 studs of clear height.
Inspect the imported model's dimensions and adjust the model uniformly rather
than relying on an importer's automatic unit conversion.

The opening is built from separate cheeks and a lintel; there is no solid
wall across the passage. Front steps rise to the raised interior floor.
This is visual geometry: traversal, collision proxies, LOD, and performance
still need to be checked against the actual game avatar in Studio.

Exports use a single base-color palette material for simple import. The cyan
and amber Blender emission, metallic response, and lights are presentation
choices and are not claimed to reproduce automatically in Roblox. Add any
runtime lighting deliberately through the game's presentation conventions.

This is a **new standalone art concept**, not a replacement for an existing
registered POI. `POICatalog` currently has no communications outpost entry.
The guide empties are art references, not runtime socket Parts. The asset has
not been imported, registered, saved, or published in Roblox Studio. Integration
requires the usual POI identity, footprint, collision, socket, and generation
validation work. No gameplay or source configuration was changed.

## Rebuild

From this repository root in PowerShell:

```powershell
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' --background --threads 8 --python assets/models/aster-relay-07/build_outpost.py
```

The script recreates this artifact's Blender file, renders, and import files.
It runs in a separate background Blender process and does not edit an open scene.

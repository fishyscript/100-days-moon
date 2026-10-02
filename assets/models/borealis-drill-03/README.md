# Borealis Drill 03

An editable damaged lunar extraction station, built from the approved Borealis
reference in the ivory / graphite / orange / cyan Selene asset family.

## Deliverables

| File | Purpose |
| --- | --- |
| `Borealis_Drill_03.blend` | Native editable source, separate parts and modifiers, named collections, cameras and lighting |
| `Borealis_Drill_03.fbx` / `.glb` | Core POI: tower, enterable shelter and equipment; **no cave portal** |
| `Borealis_Drill_03_Cave_Optional.fbx` / `.glb` | Separate optional open portal and rock dressing |
| `Borealis_Palette.png` | Shared 128 x 128 palette, also embedded in portable exports |
| `preview-hero.png` | Complete source presentation, including optional cave dressing |
| `preview-rear.png` | Reverse source view, including optional cave dressing |
| `preview-interior.png` | Control shelter cutaway; only its roof collection is hidden |
| `preview-export.png` | Freshly imported GLB meshes, both core and optional, rendered in the source presentation |
| `mesh-report.json` | Export assembly counts, bounds, triangles and scale/access guidance |
| `validation.json` | Round-trip checks and source walking-aisle ray samples |

The core has **11 assemblies / 24,648 triangles**. Optional cave dressing adds
**2 assemblies / 1,004 triangles**, for **13 assemblies / 25,652 triangles** total.
Each exported assembly uses one shared textured material and one UV layer.
Native parts retain individual materials and remain editable. Portable exports
are evaluated and joined by collection only after saving the editable `.blend`.

## Scale and access

- Z up; front is -Y; ground is Z=0. All export modules share this origin.
- Intended import scale: **2 Roblox studs per Blender unit**. Verify importer
  scale against the doorway instead of assuming FBX units map automatically.
- Main artwork footprint: approximately **31.1 x 18.4 source units**
  (62.1 x 36.8 studs); top of tower Z=21.95 (43.9 studs).
- Including optional cave dressing: approximately **35.2 x 25.9 source units**
  (70.4 x 51.7 studs), within the 88 x 68 stud planning envelope.
- Clear shelter entrance: **5.0 source units wide**, at least **4.2 high**
  above the floor (10 x 8.4 studs). Shelter floor Z=0.55.
- Ramp rises 0.46 over a 3.44-unit run, with a 0.09-unit outer lip.
- The central approach and aisle are clear. Consoles, storage, tall lockers
  and the workbench sit against the perimeter. The nearest sample racks and
  generator remain outside the doorway/ramp lane. Cables route around the rear.
- Loose ore and portal rocks intentionally extend slightly below the ground
  plane to avoid visibly floating on level ground.

## Collections

`Drill_01_Footings`, `Drill_02_Frame`, `Drill_03_DriveTrain` and
`Drill_04_ServiceDamage` hold the tower. The solid drive shaft, flanged couplings,
hydraulic rams, ladder, cable runs and damaged boom are separate editable parts.
The ivory spindle housings are supported by four tapered rails and heavy feet.

`Shelter_05_FloorRamp`, `Shelter_06_Walls`, `Shelter_07_RemovableRoof` and
`Shelter_08_ReachableInterior` hold the shelter. Hide the removable roof collection
to inspect or edit the interior. Screens and labels are decorative art only.

`Site_09_PowerCables`, `Site_10_SampleRacks` and `Site_11_TippedHopper` hold
support equipment. `OptionalCave_12_Portal` and `OptionalCave_13_RockSkirt` are
**optional, separate assembly exports**. `Presentation_*` collections are only
for renders and are excluded from every export.

## Rebuild and validate

From this folder, using Blender 4.4:

```powershell
& 'C:/Program Files/Blender Foundation/Blender 4.4/blender.exe' --background --threads 4 --python build_drill.py
& 'C:/Program Files/Blender Foundation/Blender 4.4/blender.exe' --background --threads 4 --python verify_exports.py
```

To rebuild geometry without previews, append `-- --skip-renders` to the build
command. `render_previews.py` can then refresh all three source previews without
rebuilding or modifying the saved `.blend`. Render threads are fixed to four.

The validator freshly imports **both FBX and GLB for both export sets**. It checks
assembly names and triangle counts, finite mesh/UV data, linked and resolvable
palette images, exactly one material and UV layer, absence of cameras/lights,
and matching bounds. Closed source solids receive outward-normal recalculation.
The validator checks signed volumes of closed connected mesh components in both
source and reimports, using a disposable positional weld for GLB hard-edge seams.
Open or nonmanifold components are reported and skipped rather than arbitrarily
flipped. It also loads the editable source and casts 21 downward
rays across three lanes of the ramp/aisle to check walking surfaces and sampled
head clearance to Z=4.8, with outer lanes 3.5 units apart. These samples support source-level access checks; they
are not a continuous collision proof or a Roblox traversal test.

Each optional-cave reimport also receives 15 through-depth rays over a 3.5-unit
wide passage, sampled up to 4.2 units high and through 10 units of depth, to
confirm the exported arch remains open, without a backing plane.

## Integration caveats

**No Roblox Studio import, gameplay integration, collision setup, asset upload,
or publishing has been performed.** The user's later approval is required before
Studio import. This folder contains artwork and authoring/validation scripts only.

The current cave entrance and socket transforms have **not** been inspected or
verified against this artwork. Preserve those existing transforms at the future
integration stage. The optional portal's position is an art-preview placement,
not an instruction to move any existing cave, socket or entrance. Repeated drill
sites should use the core export alone unless a particular site is explicitly
assigned an existing cave entrance.

The optional portal is an open arch with local rock dressing, not a new cave
interior or terrain excavation. The arch has no backing plane in the source or
exports. The lunar ground plinth, scattered presentation gravel, lights and
cameras are likewise excluded. Verify portal alignment, collision, mobile avatar
entry, interactions, streaming and lighting separately during approved Studio
integration. Joined visual assemblies may need simple authored collision proxies.

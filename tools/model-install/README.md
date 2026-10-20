# Shield generator Studio installation

Offline tooling for **dev place `114300851838412`**, Studio **Edit mode**.
Nothing here edits game scripts, publishes a place, imports meshes, or runs animations.
The generated install command defaults to `MODE = "import"`.

## Morning procedure

1. Finish the model jobs, then rebuild from the repo root:

   ```powershell
   python -B tools/model-install/build_generator_install_spec.py
   python -B -m unittest discover -s tools/model-install -p test_build_generator_install_spec.py -v
   ```

   Read the printed available/missing levels and inspect
   `generator-install-spec.json`. A level needs `mesh-report.json`, `pivots.json`
   and `README.md`; its FBX is reported separately. Incomplete levels are skipped.
   Invalid existing metadata stops the build. MK2–MK5 inherit MK1's palette and
   merge any level-specific palette entries. Rebuild after the artists finish;
   generated commands are snapshots, not live readers of disk metadata.

2. Open the dev place, stop Play, and save a local pre-install place copy.
   The library must already contain exactly the five configured old templates.
   Do not rename/delete the legacy `Workspace.GameMap.Generator`.

3. Use Studio's native **File > Import / Import 3D** for each available FBX:

   | Level | File relative to repo | Top-level Workspace Model |
   |---|---|---|
   | MK1 | `assets/models/shield-generator/Shield_Generator_MK1.fbx` | `Shield_Generator_MK1` |
   | MK2 | `assets/models/shield-generator/mk2/Shield_Generator_MK2.fbx` | `Shield_Generator_MK2` |
   | MK3 | `assets/models/shield-generator/mk3/Shield_Generator_MK3.fbx` | `Shield_Generator_MK3` |
   | MK4 | `assets/models/shield-generator/mk4/Shield_Generator_MK4.fbx` | `Shield_Generator_MK4` |
   | MK5 | `assets/models/shield-generator/mk5/Shield_Generator_MK5.fbx` | `Shield_Generator_MK5` |

   Suggested importer settings:

   - Enable **Import Only As Model**, **Add to Workspace**, **Anchored**,
     **Insert Using Scene Position**, and **Set Pivot to Scene Origin**.
   - Keep object names/hierarchy. Disable **Merge Meshes**, **Import as Package**,
     rig/avatar processing, and negative-face inversion. Select **No Rig** if shown.
   - **Scale Unit = Studs**, scale multiplier **1** if available; no automatic
     resize-to-avatar/normalization. Keep the exporter orientation metadata:
     front `-Y`, up `+Z`; importer **World Forward/World Up** mapping is **(verify)**.
   - Keep **Use Imported Pivot** enabled; the installer reconstructs animation
     pivots from JSON regardless. Enable **Ignore Vertex Colors** so palette colors
     are not multiplied by imported colors. Textures are unnecessary.
   - Use the experience's owning creator/group. Enable **Upload to Roblox** for
     durable asset-backed meshes. Inspect import errors and permissions.

   These controls are described in the [official importer documentation](https://create.roblox.com/docs/studio/importer).
   Exact UI labels, hierarchy preservation, scale multiplier availability and
   output transforms in this Studio version remain **(verify)**. Do not merge,
   rescale, tilt or individually move parts after import. Whole-model translation
   and quarter-turn yaw are handled by the fitter.

4. Inspect the native results. One top-level Model per file, unique names,
   one MeshPart per reported object, persistent nonempty MeshIds. MK1's source
   geometry is **31 objects / 7,984 triangles / 10 × 8.85 × 7.19 studs** in
   Roblox X/Y/Z, from its `mesh-report.json`. Imported oriented-box envelopes can
   be larger than those vertex bounds **(verify)**.

5. An agent reads `out/manifest.json` and executes the files listed under
   `commands.install_shield_generators` in order via Studio MCP `execute_luau`,
   targeting the confirmed dev **Edit** instance. Pass the **complete file text**
   as the tool's `code` argument; do not require a Script or paste a disk path.
   Use a unique `operation_id`. If a tool wait times out, inspect its request
   status before retrying; a timeout does not mean the install stopped.

   Typical single-command payload:

   ```text
   execute_luau(
     code=<contents of tools/model-install/out/install_shield_generators.generated.luau>,
     instance_id=<confirmed dev Edit instance>,
     operation_id=<new unique ID>
   )
   ```

   No Studio tool is called by the Python builder. The script yields between
   staged levels; it does not yield during the actual swap. Missing imports
   preserve their old levels. A malformed present import aborts the whole batch.
   All selected replacements must pass preflight before anything is swapped.

6. Run the manifest's `commands.verify_shield_generators` sequence. Its actual
   verification command is read-only and returns `PASS` or `FAIL`, per-level
   reports, and warnings. Investigate every failure and bounding-envelope warning.
   Check all five levels visually: front orientation, colors, indicators,
   core lights, and the legacy preview's ground placement **(verify)**.
   Triangles in reports are source metadata, not a fresh mesh topology measurement.

7. Save the dev place locally, reopen it, and verify again **(verify)**. Then
   playtest startup, powered/offline transitions and upgrades MK1 through MK5,
   including phone, tablet and desktop views **(verify)**. Inspect the console.
   This tool does not publish. Do not treat successful Edit checks or stand-ins
   as mesh persistence, runtime power-gating, or mobile acceptance.

## Stand-in procedure

Set `MODE` to `"standin"` in `install_shield_generators.luau`, then rebuild.
Run install and verify as above without importing anything. Available levels
get plain anchored Parts matching each reported AABB, palette and object name.
Each visual Part has `StandIn=true`; the template has `InstallMode="standin"`.
Original unavailable levels remain. These boxes test the contracts, root
placement, pivots, cloning and power-reaction wiring; they do not resemble the
final mesh silhouettes closely enough for art approval.

Playtest the normal generator lifecycle **(verify)**. Animation attributes and
Attachments are authoring metadata only: no new runtime animator is installed.
Restore before ending the experiment, or change `MODE` back to `"import"`,
rebuild, import the FBXs and install over the stand-ins. Repeated installations
preserve the first originals; they never replace a populated backup slot.
With no native imports, import mode does not remove existing stand-ins.

## Restore

Run `out/restore_shield_generators.generated.luau` using its manifest sequence,
in the same dev Edit instance. It first checks every backup/current pair,
then moves the original instances back and deletes the owned replacements,
including stand-ins and the replacement legacy Visual. Other models are never
deleted just because they have a matching name or `StandIn` attribute.

The legacy Visual's original name `Visual` is restored. Original template names,
properties, hierarchies, transforms, PrimaryParts and instance identities are
preserved because originals were moved, not reconstructed. The dated backup
folder is removed only when empty; `ModelBackups` is retained. Run restore twice:
the second result should be `NO CHANGES` **(verify)**. Missing recovery originals
or an unfamiliar current replacement cause refusal before mutation.

Consumed native import Models are not restored; import the FBXs again if needed.
The saved place copy from step 2 is the recovery path if the Studio process
crashes during a transaction. In-process errors use a reverse move journal.

## Axis, pivots and orientation fit

Sources: `assets/models/shield-generator/README.md`, `pivots.json`,
`mesh-report.json`, and `build_mk1.py:658`–`661`. The exporter uses
`axis_forward='-Y'`, `axis_up='Z'`, `apply_unit_scale=False`, `global_scale=1.0`.
The authoring convention is right `+X`, front `-Y`, up `+Z`, one unit per stud.

The requested map is `A(Bx,By,Bz) = (-Bx,Bz,By)`: `-Y` becomes Roblox `-Z`;
`+Z` becomes `+Y`. Swapping Y and Z alone has determinant -1 and reflects
geometry. Negating X makes the determinant +1, preserving handedness. This
means Blender's labelled `+X` maps to Roblox `-X`; do not quietly remove that
sign to preserve a screen-space interpretation of "right."

Bounds convert all signs and reorder min/max. Pivot positions use A. For
authored local axes X/Y/Z, the pivot's right/up/look vectors are
`A(X), A(Y), -A(Z)`. CFrame's third matrix column is **back**, the negative of
look. This keeps the motion descriptions in their original *local* axes:
for example hinge rotation about local X remains about the converted Blender X.
Every group member, including `pivots.followers` (MK1 bezel bolts), receives
the same world pivot. `PivotOffset = part.CFrame:ToObjectSpace(pivot)` and
`AnimPivot.CFrame = PivotOffset`, so both `part:GetPivot()` and the Attachment's
WorldCFrame equal that pivot. See [BasePart pivot semantics](https://create.roblox.com/docs/reference/engine/classes/BasePart#PivotOffset).

For each named imported MeshPart, its CFrame position is the centre of its
Size bounding box **(verify against native importer geometry)**. The fitter
evaluates 0/90/180/270-degree yaw, each with and without an X reflection.
Each candidate gets the best translation (mean expected-minus-rotated centre),
then RMS and maximum Euclidean centre residuals across all objects.
Lowest RMS wins; **any maximum residual over 0.05 studs refuses installation**.
A reflected winner or indistinguishable candidates also refuse. Reflection is
diagnostic only: a CFrame cannot unmirror mesh geometry. Nothing is auto-scaled.
The selected proper rigid transform is applied to every original part CFrame.
The root stays at canonical `(0,0,0)`; no artist model pivot is trusted.

**(verify)** Native importer bounding-box centres may differ from Blender's
world vertex-AABB centres for oblique/non-box meshes. The strict 0.05 gate
deliberately refuses that case; inspect/re-export with baked geometry bounds
through the asset job if it occurs, then rebuild. Do not loosen the threshold
or snap individual parts to force a pass. Imported oriented Size-box envelopes
can overestimate world vertex bounds; size differences are reported as warnings,
while stand-in sizes must match exactly within tolerance.

## Runtime contract and legacy placement

Verified source references:

- `src/shared/Config/GameConfig.luau:2673`–`2689`:
  `GENERATOR.VISUALS` defines folder names, root/reactive names, and the five
  names. The builder reads these with a narrow regex rather than copying them.
- `src/server/Systems/ShieldGenerator.luau:260`–`314`:
  required library/models, Archivable, root PrimaryPart, script exclusion,
  and unexpected-child rejection. These tools additionally reject duplicate
  names and enforce exactly five direct children and anchored BaseParts.
- `ShieldGenerator.luau:317`–`342`, `:543`–`564`:
  runtime anchors all visual BaseParts and disables their collisions/queries/
  touch. Lights/emitters/beams/trails are power gated; BaseParts/Sounds opt in
  via `GeneratorPowerReactive`. The installer opts Neon parts in and puts one
  cyan PointLight on a core-centred Attachment below the core MeshPart/Part.
  Its brightness/range scale with level using `LIGHT_CONFIG` at the top of
  the install template.
  `GameConfig.luau:2711`–`2712` selects SmoothPlastic and RGB multiplier 0.12
  while offline; remembered materials/colors return when powered.
- `ShieldGenerator.luau:419`–`477`, `:595`:
  an authored `GameMap.GeneratorVisualAnchor.CFrame` is retained. If absent,
  the anchor takes the legacy `Generator.Root.CFrame` directly. The runtime
  template is `PivotTo`'d to it. The preview clones MK1 with its 0.1-stud
  zero-offset root, pivots to that same CFrame, removes only the cloned
  GeneratorRoot and keeps that origin as WorldPivot. No half-height offset
  or old-art bounding-box-centre adjustment is introduced.

No anchor or ShieldOrigin is created or modified here. The legacy Generator,
Root (including ShieldOrigin), FuelIntake, Collision and CoreLightAnchor remain.
Their native placement and the source-described old-template convention were
not inspected in Studio **(verify)**; guards check the required objects.

## Exactly what changes in the place

- Available selected templates in `ServerStorage.Assets.HighFidelityPipeline`
  are replaced. The folder still contains exactly the five configured Models.
  Every new model has its root, flattened art parts, animation Attachments,
  one core light/Attachment, required asset/setup attributes, installer ownership,
  spec hashes, timestamp and orientation diagnostics. No Script instances.
- Each replaced original is moved once to
  `ServerStorage.ModelBackups.ShieldGenerators_Pre2026_10_20`.
  Unavailable levels stay in the library until replaced in a later run.
- If MK1 is replaced, the original `Workspace.GameMap.Generator.Visual` is
  moved to the same backup as `GameMapGeneratorVisual`; a rootless MK1 art
  clone takes its place. No other legacy children are changed.
- After successful commit, consumed top-level native import Models are
  destroyed. The installer clones their MeshParts first, strips descendant
  imported appearance/joint/effect objects, clears texture/material variants,
  and applies the palette. It does not modify Roblox's uploaded mesh assets.
- Re-running over this tool's installations discards those replaced copies
  while keeping the first backups. Missing imports cause no replacement.
- For oversized specs only, loader commands create a temporary
  `ServerStorage.ShieldGeneratorInstallSpec_<hash>` Folder of StringValues.
  This is separate from the read-only verifier and outside the library.
  Run `cleanup_spec.generated.luau` after all install/verify/restore commands
  that need it, before saving. `out/manifest.json` gives exact order; each
  command is at most 150,000 UTF-8 bytes by default. Reload chunks if needed
  after cleanup. No loadstring, Script, globals, or shared REPL state is used.

## Files and validation limits

- `build_generator_install_spec.py`: standard-library-only builder; deterministic
  JSON, source hashes, per-level hashes and safe Luau literal injection.
- `generator_install_common.luau`: shared build-time types and checks; not runnable.
- `install_shield_generators.luau`, `restore_shield_generators.luau`,
  `verify_shield_generators.luau`: templates; run generated copies only.
- `generator-install-spec.json`, `out/*.generated.luau`, `out/manifest.json`:
  rebuildable handoff artifacts.
- `test_build_generator_install_spec.py`: axis/bounds/pivot tests, real MK1
  shape, five-level fixtures, partial palettes, invalid metadata, missing
  levels, deterministic output, chunk transport and stale-chunk cleanup.

Offline Python tests exercise the builder. StyLua parsing/format checks do not
execute or typecheck engine calls. The three generated commands also passed
offline `luau-lsp 1.68.1 analyze --platform=roblox` using the existing local
`tmp/class-menu-flow/globalTypes.d.luau` definitions, without executing Luau.
All 13 Python tests passed. A forced oversized spec produced nine commands
(five loader chunks, three operations and cleanup), each below 50,000 bytes;
all nine passed the same offline type analysis.
**(verify)** Current native Studio type checking,
all install/restore/error paths, mesh persistence/permissions, import orientation,
native visual comparison, power gating, and device playtests remain unexecuted.
The tools store pivots and motion descriptions; they do not implement animation.

## Camp machines (fabricator and grinder)

The same pipeline installs the remade camp machines into
`Workspace.GameMap.CraftArea`. Source: `build_camp_install_spec.py` and the
four `*_camp_*` templates in this folder.

1. Rebuild and test from the repo root:

   ```powershell
   python -B tools/model-install/build_camp_install_spec.py
   python -B -m unittest discover -s tools/model-install -p "test_build_*_install_spec.py" -v
   ```

   The builder reads `assets/models/fabricator/` and `assets/models/grinder/`
   (`mesh-report.json`, `pivots.json`, `markers.json`, palette) and the
   `CRAFTING` names in `GameConfig`, then writes `camp-install-spec.json` and
   the generated commands listed in `out/manifest.json`.
2. Import `assets/models/fabricator/Fabricator.fbx` and
   `assets/models/grinder/Grinder.fbx` with native **Import 3D** (same
   settings as above). The top-level Models must be named `Fabricator` and
   `Grinder`.
3. Run `install_camp_machines.generated.luau` in the Edit command bar, then
   `verify_camp_machines.generated.luau`. `restore_camp_machines.generated.luau`
   puts the old machines back.

What it changes:

- Each import is scaled with the shared `normalizeImportScale` (the native
  importer read the FBX as centimetres), fitted to the Blender bounds, and
  rebuilt with the runtime contract: `Root` PrimaryPart, `Collision`,
  `HoverPart`, `Console` with the moved ProximityPrompt and the build plate for
  the fabricator; `VisualHitbox`, `Collision` and `Hopper` for the grinder.
- Fabricator arm parts get the `Anim*` attributes and `AnimPivot`
  Attachments that `FabricatorArmRig` reads (20 groups).
- `GameMap.Cams.FabricatorMarker` moves to the new front, 10.7 studs out and
  looking at the machine. Its old CFrame is kept in the
  `CampMachineOriginalCFrame` attribute.
- The old machines move to `ServerStorage.ModelBackups.CampMachines_Pre2026_10_20`.
- `MODE = "standin"` in `install_camp_machines.luau` builds Part stand-ins
  instead of using imports; `preview_camp_standin_animation.luau` then plays
  the arm clip on the server for 120 s after an accepted craft (Play only).

Installed 2026-10-20 in mode `import` (`CampMachineInstaller =
CampMachines_2026_10_20_v3`). **(verify)** The meshes failed to load in Studio
the same afternoon (`HttpError: Timedout` on every asset fetch), so the
installed machines have not been seen rendered yet.

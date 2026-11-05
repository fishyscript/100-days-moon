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

## Enemy rigs (aliens)

`build_enemy_install_spec.py` reads both `alien-rig-1` and `alien-rig-2`
metadata into `enemy-install-spec.json` and the
`*_enemies.generated.luau` commands (templates `install_enemies.luau`,
`verify_enemies.luau`, `restore_enemies.luau`, shared
`enemy_install_common.luau`). Target:
`ServerStorage.Assets.Enemies.{SwordAlien,RifleAlien,BruteAlien}`; originals
move to `ServerStorage.ModelBackups.Enemies_Pre2026_10_21`; owner attribute
`EnemyRigInstaller = "Enemies_2026_10_24_v2"`. Both this owner and the older
`Enemies_2026_10_21_v1` are recognized: upgrading a v1 installation preserves
the first originals in the same backup. Restore accepts either owned install
and restores the saved instances regardless of their rig schema. Sources:
[remake spec](../../docs/specs/alien-remake.md), `build_enemy_install_spec.py`,
`enemy_install_common.luau`, and `restore_enemies.luau`.

1. `python -B tools/model-install/build_enemy_install_spec.py --rig-version auto`
   (the default). Per type, this prefers
   `assets/models/aliens-v2/<slug>/rig-<Name>.json` and the matching
   `mesh-report-<Name>.json` / `Alien_<Name>.fbx`, where slug/name are
   `scythe/Scythe`, `brute/Brute`, and `lancer/Lancer`. A missing v2 rig prints
   a **fallback** notice and reads `assets/models/aliens/rig-<Name>.json`.
   A present but invalid or incomplete v2 rig fails instead of falling back.
   `--rig-version 1` forces all legacy rigs; `--rig-version 2` requires all
   three v2 rigs. Each enemy records its `schema`, `rigType`, `hipHeight`
   and selected `sourceFBX`. Missing FBXs are reported separately; metadata
   alone can generate stand-ins.
2. Import the `sourceFBX` selected for each enemy with Import 3D
   (top-level Models `Alien_Scythe`,
   `Alien_Brute`, `Alien_Lancer`; separate named MeshParts, no merging, no
   rig, studs).
3. Set `MODE = "import"` in `install_enemies.luau`, rebuild, run
   `install_enemies.generated.luau` in the Edit command bar, then
   `verify_enemies.generated.luau`. `restore_enemies.generated.luau` puts the
   old rigs back.

Both schemas build an invisible, non-colliding `HumanoidRootPart` PrimaryPart,
leader body meshes, massless non-colliding details attached by `DetailWeld`
WeldConstraints, and an `EquipmentWeld` from the handle to its limb.
Legacy rigs retain six parts, six Motor6Ds, standard R6 joint rotation
frames and an R6 Humanoid with zero HipHeight.

Rig 2 builds exactly 15 body leaders (`LowerTorso`, `UpperTorso`, `Head`,
and left/right `UpperArm`, `LowerArm`, `Hand`, `UpperLeg`, `LowerLeg`, `Foot`)
and 15 Motor6Ds (`Root`, `Waist`, `Neck`, and left/right `Shoulder`, `Elbow`,
`Wrist`, `Hip`, `Knee`, `Ankle`). Its Humanoid is R15 with the authored
HipHeight checked within 0.01 studs. Joint C0/C1 are translation-only offsets
to each authored pivot in part0/part1 space. Imported leaders must have baked,
world-aligned rest axes; a rotated leader is refused, not individually snapped.
Only torso, head, upper legs and lower legs collide. Scythe's `SwordHandle`
and Lancer's `CannonHandle` attach to `RightLowerArm`; Brute's `ClubHandle`
attaches to `RightHand`. Lancer has exactly one `Muzzle`, with its authored
position and look direction. The verifier checks the schema topology, exact
Motor6D count/frames, mesh/stand-in types, collision/mass flags, weld endpoints,
Archivable descendants and script exclusion. Owner and source attributes remain;
new installs also record `RigSchema`.

`MODE = "import"` remains the default. `MODE = "standin"` builds Parts from
reported mesh bounds for offline/contract experiments. The shared uniform-scale
normalization, 0.05-stud rigid fit, dev-place/Edit guards, staged preflight and
journaled rollback are retained. The fixture at
`assets/models/aliens-v2/_fixture/` is test-only and is never selected as a live
enemy source. Source: installer templates and `test_build_enemy_install_spec.py`.

Installed 2026-10-25 in the dev place: the three remade rigs (`alien-rig-2`,
`EnemyRigInstaller = Enemies_2026_10_24_v2`, import mode) from the Open Cloud
Model uploads, `verify_enemies` PASS. Their 16 clips were uploaded with
`upload_fbx_open_cloud.py --animations` and wired into `GameConfig.ENEMIES`;
asset IDs are in the [aliens brief](../../docs/assets/aliens.md).

Offline validation:

```powershell
python -B -m unittest discover -s tools/model-install -p "test_build_*_install_spec.py" -v
python -B -m unittest discover -s tools/model-install -p "test_upload_fbx_open_cloud.py" -v
stylua --check tools/model-install/enemy_install_common.luau tools/model-install/install_enemies.luau tools/model-install/verify_enemies.luau tools/model-install/restore_enemies.luau
luau-lsp analyze --platform=roblox --definitions=tmp/class-menu-flow/globalTypes.d.luau tools/model-install/out/install_enemies.generated.luau tools/model-install/out/verify_enemies.generated.luau tools/model-install/out/restore_enemies.generated.luau
```

If Rokit launchers fail, existing binaries are under
`C:/Users/sreek/.rokit/tool-storage/johnnymorganz/stylua/2.5.2/stylua.exe`
and `.../luau-lsp/1.68.1/luau-lsp.exe`. The enemy tests additionally use the
existing `tmp/class-integration/luau-cli/luau.exe` when available, with an
offline Instance/rigid-transform double for installation, verification,
upgrade, rollback and restore; otherwise that test explicitly skips.
**(verify)** Real imported mesh orientation, engine animation/physics, upload
acceptance, save/reopen and mobile gameplay still require native checks.

## Supply cache

`build_cache_install_spec.py` reads `assets/models/supply-cache/markers.json`
(schema `cache-markers-1`) and `mesh-report.json` and writes
`cache-install-spec.json` plus the `*_cache.generated.luau` commands
(templates `install_cache.luau`, `verify_cache.luau`, `restore_cache.luau`,
shared `cache_install_common.luau`). Target:
`ServerStorage.Assets.Caches.SupplyCache`; owner attribute
`SupplyCacheInstaller = "SupplyCache_2026_10_21_v1"`. Brief:
[docs/assets/supply-cache.md](../../docs/assets/supply-cache.md).

1. `python -B tools/model-install/build_cache_install_spec.py`
2. Import `assets/models/supply-cache/SupplyCache.fbx` with Import 3D
   (top-level Model `SupplyCache`, same settings as above).
3. Set `MODE = "import"` in `install_cache.luau`, rebuild, run
   `install_cache.generated.luau`, then `verify_cache.generated.luau`.
   `restore_cache.generated.luau` removes the install.

What it builds: `Root` PrimaryPart, a `Collision` folder with one invisible
box, the `PromptAnchor` Attachment on the front face, `StatusStrip` with its
`StatusLight` PointLight, and the lid parts carrying `AnimGroup = "Lid"`
plus the `AnimPivot` Attachment on the rear hinge that `LootCacheController`
rotates 105°. The stand-in (template default) is installed in the dev place
now (unsaved).

## Selene 12 shuttle

`build_shuttle_install_spec.py` reads `assets/models/shuttle-selene-12/mesh-report.json`
and `markers.json` (schema `shuttle-markers-1`) and writes `shuttle-install-spec.json` plus
the `*_shuttle.generated.luau` commands (templates `install_shuttle.luau`,
`verify_shuttle.luau`, `restore_shuttle.luau`, shared `shuttle_install_common.luau`).
Target: `ReplicatedStorage.Shared.Assets.Cinematics.RunIntro.Shuttle_Selene12`; owner
attribute `ShuttleInstaller = "Shuttle_2026_10_31_v1"`. Brief:
[docs/assets/shuttle-selene-12.md](../../docs/assets/shuttle-selene-12.md).

1. `python -B tools/model-install/build_shuttle_install_spec.py`
2. The human uploads with
   `python -B tools/model-install/upload_fbx_open_cloud.py --only Shuttle_Selene12`. An agent
   inserts the asset as `Workspace.Shuttle_Selene12`.
3. Run `install_shuttle.generated.luau`, then `verify_shuttle.generated.luau`.
   `restore_shuttle.generated.luau` removes the install and any folders it leaves empty.

What it builds: an invisible `Root` at the origin as PrimaryPart, the thruster and light
Attachments on it, and flat MeshParts with a `ShuttlePart` attribute of `Hull`, `Ramp`,
`EnginePodL` or `Beacon`. Everything is anchored and non-interactive. The ramp is installed
flat, and `RunIntroShuttle` poses it about `RUN_INTRO.SHUTTLE.RAMP.HINGE`. There are no
PointLights in the template: the client adds them from `RUN_INTRO.SHUTTLE`, so they stay
tunable from config. `MODE = "standin"` builds bounds-only Parts to test the path without
an upload.

## Selene 12 cabin

`build_cabin_install_spec.py` reads `assets/models/cabin-selene-12/mesh-report.json`
and `markers.json` (schema `cabin-markers-1`) and writes `cabin-install-spec.json` plus
the `*_cabin.generated.luau` commands (templates `install_cabin.luau`, `verify_cabin.luau`,
`restore_cabin.luau`, shared `cabin_install_common.luau`). Target:
`ReplicatedStorage.Shared.Assets.Cinematics.RunIntro.Cabin_Selene12`, beside the shuttle; owner
attribute `CabinInstaller = "Cabin_2026_11_05_v1"`. Names come from `RUN_INTRO.CABIN`
(`TEMPLATE_NAME`, `WINDOW_PART`, `GLASS_TRANSPARENCY`, `MODEL_LIGHTS`). Brief:
[docs/assets/cabin-selene-12.md](../../docs/assets/cabin-selene-12.md).

1. `python -B tools/model-install/build_cabin_install_spec.py`
2. The human uploads with
   `python -B tools/model-install/upload_fbx_open_cloud.py --only Cabin_Selene12`. An agent
   inserts the asset as `Workspace.Cabin_Selene12`.
3. Run `install_cabin.generated.luau`, then `verify_cabin.generated.luau`.
   `restore_cabin.generated.luau` removes the install, and its folders only if they're empty
   (the shuttle normally keeps `RunIntro`).

What it builds: an invisible `Root` at the cabin origin (floor centre, cockpit toward -Z) as
PrimaryPart, with one Attachment per marker: `Seat_1` to `Seat_6`, `PilotSeat` and
`CopilotSeat` looking along their facing, the six `*Light` markers, and `Window` looking -Z.
The 11 flat MeshParts carry `CabinPart = "Cabin"` or `"Window"`. All are anchored and
non-interactive. The opaque shell casts shadows; Neon strips and Glass (screens and window)
don't. `CAB_Window_Glass` is Glass at `CABIN.GLASS_TRANSPARENCY`, which `RunIntroCabin` also
re-applies. There are no PointLights: the client adds them from `CABIN.MODEL_LIGHTS`. The
builder fails if a config light names a missing marker, or if a marker's Blender and Roblox
copies disagree.

Every merged mesh is centred on X = 0, so the shared `fitImport` can't tell a mirrored fit from
the true one and would refuse it as ambiguous. `fitCabin` tries only the four proper yaws,
with the same 0.05-stud gate. It can't detect a mirrored upload, so look at the room from
inside after installing **(verify)**.
The window glass is a single sheet with zero depth, which the builder accepts on one axis only.
`MODE = "standin"` builds bounds-only Parts. They overlap almost the whole room, so they test
the contract, not the look.

## POI sites (V4)

The POI installer replaces the eight `ServerStorage.Assets.POIs.<POIId>_V3`
templates with V4 art while keeping the runtime `V3` variant and socket
contract. Sources: [POI remodel spec](../../docs/specs/poi-remodel.md),
`build_poi_install_spec.py`, `poi_install_common.luau`, and
`src/server/Modules/POIAssetRegistry.luau`.

1. Rebuild and test from the repo root:

   ```powershell
   python -B tools/model-install/build_poi_install_spec.py
   python -B -m unittest discover -s tools/model-install -p "test_build_poi_install_spec.py" -v
   ```

   The builder reads `markers.json` (`poi-markers-1`), `mesh-report.json`
   and `README.md` from every site in its `SITES` table, merges the shield
   generator and POI palettes, and reads the Crimson tag from
   `GameConfig.POI_VISUALS.CRIMSON_PULSE.TAG`. Each available site reports
   objects, triangles, colliders, sockets and FBX availability. Incomplete
   folders print **MISSING** and are skipped; invalid complete metadata
   fails the build. A missing FBX is reported separately and does not
   prevent generating metadata/stand-in commands. Rebuild after asset work
   finishes: `poi-install-spec.json` includes source hashes and per-site
   spec IDs, and generated commands are snapshots.
2. In dev place **114300851838412**, stop Play and save a local pre-install
   place copy. Use **File > Import 3D** for each available
   `assets/models/poi-v4/<slug>/<POIId>.fbx`, with the same importer settings
   as the morning procedure above: separate named MeshParts, no merging,
   scene position/origin, studs, no rig, and durable uploaded meshes owned
   by the experience's creator. The top-level Workspace Model must be
   named exactly `<POIId>`:

   | Slug | POIId / import Model |
   |---|---|
   | `crashed-cargo-lander` | `CrashedCargoLander` |
   | `abandoned-drill-site` | `AbandonedDrillSite` |
   | `rover-convoy-wreck` | `RoverConvoyWreck` |
   | `crimson-impact-anomaly` | `CrimsonImpactAnomaly` |
   | `buried-research-habitat` | `BuriedResearchHabitat` |
   | `broken-ridge-relay` | `BrokenRidgeRelay` |
   | `broken-mass-driver` | `BrokenMassDriver` |
   | `crimson-containment-site` | `CrimsonContainmentSite` |

3. Follow `out/manifest.json` → `commands.install_pois`, then
   `commands.verify_pois`, in listed order in the Edit command bar. Run
   generated copies, not the templates. The default is `MODE = "import"`.
   Missing native imports are skipped without replacing their current
   templates. If chunking is needed, the manifest lists
   `load_poi_spec_*.generated.luau` before each operation; these loaders
   create `ServerStorage.POIInstallSpec_<hash>`. Run the POI cleanup in
   `targets.pois.cleanupAfterAllCommands` after all commands and before
   saving. The verifier itself is read-only and prints **PASS/FAIL for
   every site**; incomplete source metadata, missing installations and
   stale per-site spec IDs are failures, so a partial install cannot be
   mistaken for eight-site acceptance.
4. `commands.restore_pois` restores the first originals from
   `ServerStorage.ModelBackups.POIs_Pre2026_10_21` and deletes only this
   tool's owned installs (`POIInstaller = "POIs_2026_10_21_v1"`). It checks
   all eight slots even when source metadata is now missing; slots that
   had no original are removed. Foreign current models block a conflicting
   restore. Consumed imports are not recreated; reimport for another install.

What changes in the place:

- A detached clone of each import is normalized to Blender scale and fitted
  with the shared rigid yaw fitter. The **0.05-stud** maximum residual gate,
  mirrored-fit rejection and ambiguity check remain in force. Originals and
  native imports remain intact on a failed preflight or commit. Moves are
  journaled and rolled back on failure; imports and previous owned installs
  are discarded only after every replacement passes validation.
- Each prefab has origin `PlacementRoot` as PrimaryPart, a centered
  `Footprint` at `(0, -0.25, 0)` sized `(width, 0.5, depth)`, `Visuals`,
  `Collision`, and the six required socket folders plus `NarrativeProps`
  and `GameplaySockets`. Optional cave art/boxes live in the respective
  `OptionalCave` subfolders. Colliders apply yaw about Y, then box-local X
  pitch; socket yaw keeps its authored sign under `(-Bx, Bz, By)`.
- Art is anchored, non-colliding/non-queryable/non-touching, palette colored,
  shadow casting, and texture-free. MeshParts use Automatic render fidelity
  and Box collision fidelity. Colliders are invisible, collidable/queryable
  and shadowless; markers are invisible and noninteractive. Object names
  ending in `CenterVein_Crimson` receive the configured Crimson pulse tag.
  No scripts, prompts or click detectors are inserted.
- `validatePOI` checks hierarchy, flags, palette, tags, attributes, part
  counts, all geometry corners against the footprint plus 10-stud apron,
  socket/geometry placement radii, Archivable and reserved runtime state,
  both before and after replacement. First backups are preserved on reruns.
- `MODE = "standin"` in `install_pois.luau`, followed by rebuilding, creates
  bounds-only Parts with `StandIn = true`. This is for contract checks only:
  run restore afterward; do not leave stand-ins in the place.

`default.project.json` no longer maps the eight POI RBXMs or the four
`ReplicatedStorage.ExpeditionPOILODs` RBXMs. Both folders retain
`$className: "Folder"` and `$ignoreUnknownInstances: true`, so future Rojo
syncs leave Studio-owned templates alone. The old asset files remain in
the repo. This installer does not delete existing Studio LOD children;
confirm their state during the transition. Missing LOD variants fall back
to near visuals in `src/client/Controllers/POILODController.luau`.

Dry run 2026-10-21 (Claude, dev place, Edit mode): with a single-site spec
(`python -B tools/model-install/build_poi_install_spec.py --only
crashed-cargo-lander`; `--only` takes a comma-separated slug list) and
`MODE = "standin"`, `install_pois` built the cargo lander as 83 parts (38
stand-in objects, 35 colliders, 8 sockets) and moved the original to
`ModelBackups.POIs_Pre2026_10_21`; `verify_pois` printed PASS for it and
FAIL "Metadata MISSING" for the seven sites absent from that spec, as
designed; `restore_pois` put the original back and removed the empty backup
folder. A second dry run with `--only crimson-impact-anomaly,broken-mass-driver
--chunk-bytes 30000` exercised the chunked path: two `load_poi_spec_*`
commands, stand-in install (Crimson anomaly 60 parts with its `OptionalCave`
pieces and the `CrimsonCenterVein` tag, mass driver 78 parts with pitched
ramps), verify PASS for both, restore, and the loader cleanup, leaving no
staging or spec folders behind. The full eight-site spec is one 146 KB chunk
at the default `--chunk-bytes 150000`.

**(verify)** Run all eight native imports/install/verify/restore paths,
including reruns and rollback, and save/reopen to confirm mesh persistence
and permissions. Check registry startup without warnings and generation
reaching `Ready` with seed `104729`; walk paths/entrances, collision ramps,
cave variants, astronaut/cache access and Crimson pulse. Compare phone,
tablet and desktop views at all three LOD distances, including any retained
legacy LOD children. Offline builder tests and type analysis do not prove
these Studio behaviors or visual acceptance.

## Upload through Open Cloud

Instead of File > Import 3D, the twelve FBX files (three aliens, the cache,
eight POI sites) can be uploaded as group-owned Model assets with
`upload_fbx_open_cloud.py`. Studio's `AssetService:CreateAssetAsync` would
avoid the key, but on 2026-10-24 it returned "CreateAssetAsync and
CreateAssetVersionAsync are not available yet", even from a local plugin.

1. The human creates a group API key (Creator Dashboard, group owner view,
   Open Cloud > API Keys) with only the **Assets** system, **Read** and
   **Write**, an IP restriction and a short expiry, and runs it from their
   own terminal. The key never goes into chat or a file:

   ```powershell
   $env:ROBLOX_API_KEY = "<key>"
   python -B tools/model-install/upload_fbx_open_cloud.py
   ```

   Asset IDs land in `uploaded-assets.json`; finished models are skipped on
   a re-run. Model paths come from the generated specs: rebuild the enemy
   spec after new v2 art arrives. Existing completed model IDs are skipped even
   if a spec now selects a different FBX; remove only the model entries you
   intend to re-upload from the results file first. The uploader does not
   automatically replace existing assets. The group ID is the dev place's
   `game.CreatorId`.

   Add `--animations` to also discover every
   `assets/models/aliens-v2/{scythe,brute,lancer}/anims/*.rbxmx` (JSON clip
   sources are ignored). They use `assetType: "Animation"`, MIME
   `model/x-rbxm`, display names such as `Moon Scythe idle`, and the same
   group owner. Animation IDs are stored separately under
   `"animations": {"Scythe/idle": "<id>", "Lancer/toolHold": "<id>"}`;
   completed clips are skipped individually. `--only` accepts a comma-separated
   mix of exact import names and `Body/clip` animation keys:

   ```powershell
   python -B tools/model-install/upload_fbx_open_cloud.py --animations --dry-run
   python -B tools/model-install/upload_fbx_open_cloud.py --animations --only Alien_Scythe,Scythe/idle,Lancer/toolHold
   ```

   Dry runs need no key, make no network requests and do not write the results
   file. Key handling remains environment-variable-only. This tool records IDs;
   it does not update GameConfig or publish a place. Source:
   `upload_fbx_open_cloud.py` and [Roblox's Assets usage guide](https://create.roblox.com/docs/cloud/guides/usage-assets).
   **(verify)** Roblox acceptance of externally authored animation files needs
   a real upload; the guide notes that edited `.rbxm`/`.rbxmx` may not upload
   or function.
2. An agent inserts each asset in Edit mode with `InsertService:LoadAsset`,
   renames the inner Model to its import name (`Alien_Scythe`,
   `SupplyCache`, `CrashedCargoLander`, ...) and parents it to Workspace.
   The Open Cloud importer keeps one MeshPart per Blender object, but reads
   FBX units as centimetres and shrinks a model further when a part would
   exceed the 2048-stud MeshPart limit (POI sites arrived about 29x and 42x).
   `normalizeImportScale` in `model_install_common.luau` therefore accepts
   any uniform scale; the 0.05-stud rigid-fit gate still rejects a bad one.
3. Run the install and verify commands as usual. The generated commands can
   be served from `out/` over a local HTTP server and run with `loadstring`
   from the Studio MCP instead of pasting them.

Studio applies a MeshPart `CollisionFidelity` change only after the part is
in the DataModel, and drops a value set while the clone is unparented, so
`install_pois.luau` stages inside `ServerStorage.DetachedPOIStaging`,
re-applies Box and waits up to 15 s before validating. Every exit path
destroys the staging folder.

Installed this way on 2026-10-24: all three enemies, the cache and the eight
POI sites, each verifier PASS. Asset IDs are in the
[aliens](../../docs/assets/aliens.md), [supply cache](../../docs/assets/supply-cache.md)
and [POI](../../docs/assets/poi-v4.md) briefs.

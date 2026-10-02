# Expedition runtime assets

Nineteen native RBXM roots are saved under `native/` and mapped by
`default.project.json`: four approved POIs, four LOD libraries, five biome
outcrop families (intact/exposed/spent), and six recovered foods. The stranded
excavator is excluded. Source art remains in the original September 30 packs.

The 33-group / 391-mesh import bundle passed Blender FBX bounds and UV checks.
`normalization.json` records the measured native import scale and orientation;
its temporary staging offsets are removed from runtime models. All nineteen
native roots passed native serialization round trips. Four near prefabs have
21/49/12/14 visual meshes with 77/16/51/56 independent collision proxies.
Marker and collision flags pass; all geometry fits inside its footprint.

The original FBX dropped packed texture paths. `extract_texture_contract.py`
recovered original GLB image bytes; `uploaded-textures.json` records their
native IDs. `unpack_roughness.py` extracted the glTF green roughness channel
into three Roblox grayscale maps. Seven mixed-map assemblies were split into
fourteen replacement meshes without changing geometry; the user imported the
repairs and they are installed in the final native assets. Both original
imports are preserved under `ServerStorage.ExpeditionImportedSources`.

Runtime source implements the 3072-stud map, four unique endgame hosts,
mining/depletion with food-heavy finite rewards, six food registrations and
POI visual LOD selection. Fresh Play seed 104729 reaches Ready with sixteen POIs,
two caves and 46 outcrops. Native client LOD fixtures pass for all four libraries;
2,208 ground-skirt probes have no gaps. Two ground loot markers were raised above
voxel Terrain and the corrected native models were re-exported and round-tripped.
The ordinary server Script tests also passed: all six food storage/release/consume
paths, one complete mining cycle with finite rewards, and rejection at 44 locked
caches. Seeds 104729, 151091449 and 9302026 passed native manifest/sampler checks;
repeating 104729 preserved its digest. These seeds fitted 46, 46 and 49 caches.
See `native-server-checks.json`, `play-verification.json` and
`checkpoint-verification.json` for results and remaining manual gameplay checks.

The measured seed-104729 startup took about 13 seconds to Playable and 24 seconds
to full Ready, exceeding the existing 10/22-second warning targets. Full combat,
touch controls, actual network streaming stress and device performance remain
release QA; native API and fixture tests do not establish those results.

Preparation tools are in `tools/expedition-integration/`; geometry and texture
manifests here preserve provenance. Scripts never modify Studio script Source.
To verify rules offline: `node tools/expedition-integration/run-rules-tests.mjs`.
This uses presentation and RNG doubles and is not a substitute for engine tests.

For Play checks, keep the confirmed Game place running in Server mode. Import
`ExpeditionPlayQA.rbxmx` beneath ServerScriptService, then manually enable its
Script in Properties. It is a finite, disabled test artifact outside both normal
Rojo projects. Its source is `tools/expedition-integration/ExpeditionPlayQA.server.luau`;
rebuild it with `rojo build tools/expedition-integration/play-qa.project.json -o
assets/models/expedition-runtime/ExpeditionPlayQA.rbxmx`.

Results are recorded under `ServerStorage.ExpeditionIntegrationChecks`. This
launcher waits for the running world and a living, active player. The runner
tests six food storage/release/consumption paths and consumes one accessible
outcrop in the temporary Play session. It then checks native rules and four seeded
manifests without replacing Terrain. It does not move the player or camera. Full
combat, actual network streaming stress and touch input still need manual QA.
The Script's State attribute and Output report progress and success/failure.
Command Bar requires use a separate module environment with uninitialized system
state even when the world is Ready. Repeating the old Play Command Bar command
cannot fix this; use the normal server Script. Edit mode supports pure checks only,
and its cached modules can retain older settings.

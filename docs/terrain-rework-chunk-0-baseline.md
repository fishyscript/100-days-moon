# Terrain rework — chunk 0 baseline

Captured 2026-09-26. Chunk 0 is complete for beginning the reveal prototype.
No gameplay source, balance values, persistent authored assets, commit, or publish was changed.
Chunk 1 has not started.

## Target and preserved source

- User-confirmed Studio target: **Game**, place **114300851838412**, universe **10474440707**, place version **1446**.
- Experience owner: group **751477154**, **FishyStudio**.
- Repository: `C:\Users\sreek\100-days-moon`, branch `main`, HEAD `c34ebca6ba6745e14e144387dd4c0bfa5f0138b3`.
- The starting tree had **277 status entries**. The baseline is the complete current working tree, not clean HEAD.
- Local evidence directory: [chunk0-2026-09-26](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/).
- `working-tree-files.zip`: **1,520 files**, 266,183,789 bytes. Every archived entry was checked against its recorded length and SHA-256.
- Archive SHA-256: `F60618B269C0727A90867B293824C8CC1B31AFE3AED5A70D295CD8FF223CE38E`.
- Also preserved: file hash manifest, Git status, index copy, binary staged/unstaged patches, and a successful Rojo build.
- Source/Studio parity: **247/247** mapped shared/server/client scripts matched LF-normalized byte lengths and Adler32 fingerprints, including the Server bootstrap root. This was not an audit of every Studio UI or server-shared script.
- Independent final verification found all **1,519** original manifest files outside the plan identical and none missing.
- No separate checkout was needed for this baseline-only pass. Implementation must preserve this dirty baseline when choosing its checkout.

The archive excludes ignored files and is **not a saved Studio place**. Persistent Studio-authored assets remain owned by the Edit place; the Rojo build is not a backup of those authored branches.

## Current asset inventory

Full paths, MeshIds, dimensions, template names and texture IDs are in `studio-rocks-inventory.json`, `studio-resources-inventory.json`, and `studio-materials-inventory.json` in the evidence directory.

The active rock source is `ServerStorage.Assets.Rocks`, not the legacy `MapDecor.Rocks` shell.

| Category | Authored sources |
| --- | ---: |
| Formation_Low | 7 |
| Formation_Medium | 3 |
| Formation_Tall | 4 |
| Loose_Upright | 15 |
| Loose_Medium | 7 |
| Loose_Small | 10 |
| **Total** | **46** |

There are 46 MeshParts and 46 SurfaceAppearances in that library. Runtime validation found **46 valid sources, 0 invalid**, signature `843b7400`.

Resources contain all **45 required templates** for the nine minerals: Large, Medium, Small, Fragment and Chunk. They use 221 MeshParts across the wider resource hierarchy and currently have no SurfaceAppearances. Preserve the authored **Rosalight** name for the catalog resource **Rosalite** and each template's direct GameplayCollider. Carbon_Meteorite is separate.

Existing terrain MaterialVariants are **LunarRegolith** (Slate), **LunarBasalt** (Basalt), and **LunarEjecta** (Rock), each at 14 studs per tile with color, normal, roughness and metalness maps. Their complete IDs were recorded.

The current persistent models are Studio-authored production sources under the policy in [WorldAssetManifest](WorldAssetManifest.md). We verified Roblox ownership for the import probe's mesh and two maps below; this is not an ownership/licensing audit of every library asset.

## Mesh/material loading check

Created a fresh MeshPart from existing mesh **140292677897168**, using the matching authored SurfaceAppearance:
color **74429465705496**, normal **122373325166532**. Roblox metadata identifies all three as group **751477154 / FishyStudio**, matching the experience owner.

The mesh fetch succeeded. A temporary, lit Edit-mode probe rendered the mesh/material combination; it was then removed. The raw imported mesh bounds were approximately 981 × 741 × 902 studs, so the probe explicitly used the authored 14.856 × 11.224 × 13.652-stud size. This makes scale verification a mandatory part of the later Blender sample import.

[Visible probe](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/mesh-texture-probe.jpg)

An initial direct texture PreloadAsync check returned failure. It is not valid proof of broken PBR assets: Roblox documents that SurfaceAppearance and MaterialVariant rely on processed texture packs and are unsupported by this preload method. The visible probe was used instead. [Roblox ContentProvider documentation](https://create.roblox.com/docs/reference/engine/classes/ContentProvider)

**Limit:** this proves loading an existing group-owned mesh/material combination in Studio. It does not prove a new Blender-file upload, moderation outcome, or loading in a published server. No new Roblox asset was uploaded. The new sample kit's import and ownership must be verified in chunk 2 before expanding art production; no user action is currently needed.

## Fixed-seed runtime baseline

Seed **104729**, generation version **8**, asset set **6**, party size **1**.
Manifest digest **16a0c29b** remained the same across all four fresh Play sessions.

The first session is the primary timing baseline:

| Measure | Result |
| --- | ---: |
| Playable | 14.6211 s |
| Full Ready | 19.9259 s |
| Slowest chunk | 0.0715 s |
| L1 content ready | 14.5583 s |
| L2 content ready | 14.6211 s |
| L3 content ready | 15.8509 s |
| L4 content ready | 16.9799 s |
| L5 content ready | 19.0893 s |
| Terrain chunks | 324 |
| Formations / deposits / POIs / caves | 45 / 133 / 12 / 2 |
| Imported rocks placed / published parts | 174 / 183 |
| Overlap rejected / surface rejected / envelope rejected | 5 / 0 / 0 |
| Missing categories | 0 |
| Optional surface decor omissions | 6, within configured target |

Subsequent Ready times were 18.1625 s, 18.6333 s and 18.5743 s. These are local reruns, not independent hardware benchmarks. The first run exceeded the existing **10-second Playable** warning target. That pre-existing warning is recorded for comparison.

## Cameras and visual evidence

All fixed views use a 70-degree FOV and unmodified runtime lighting. ScreenGui HUDs were hidden in the disposable client. A temporary camera override ran after the normal camera controller; simply assigning Camera.CFrame was immediately overwritten.

| View | Camera position | Look-at position | Image |
| --- | --- | --- | --- |
| Camp | -68, 58, 63 | -24.5, 34, 0 | [Camp](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/camp.jpg) |
| Basin | 99, 36, 62 | 128, 10, 96 | [Basin](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/basin.jpg) |
| Ridge | 148, 55, -141 | 204, 30, -195 | [Ridge](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/ridge.jpg) |
| L1 reveal edge | 66, 42, 16 | 116, 33, 16 | [Before upgrade](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/reveal-edge.jpg) |
| Same view at L2 | 66, 42, 16 | 116, 33, 16 | [After upgrade](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/reveal-edge-level2.jpg) |

These intentionally preserve the current dark look. Camp was captured with the generator active; later first-session views include depleted-shield conditions. They are camera/geometry references, not a controlled comparison of identical encounter/lighting states. The basin and ridge cameras can sit beyond the player's unlocked radius to document existing terrain.

The boundary view clearly records the current opaque-looking wall and seams. After the actual upgrade that old edge is gone, exposing the terrain beyond.

## Local graphics sample

Hardware: Intel Core i5-12400F, NVIDIA GeForce RTX 4060.
Client viewport: **1364 × 768**. Same fixed camp camera, 1-second settling plus 6-second samples.

| Studio rendering quality | Average FPS | Median frame | P95 frame | P99 frame |
| --- | ---: | ---: | ---: | ---: |
| Level01 | 165.05 | 6.015 ms | 7.558 ms | 8.181 ms |
| Level21 | 165.01 | 6.013 ms | 7.224 ms | 7.959 ms |

Both quality assignments succeeded. The sampled view appears limited near the same frame-rate ceiling. This is a static, post-death desktop viewport measurement, with HUD hidden; it is **not** active combat, traversal, sustained thermal load, or physical-mobile proof. Whole-Studio reported memory was about 2.54 GB and is not a standalone client budget. Later performance claims need representative gameplay and real-device validation.

## Reveal transition and checks

- GeneratorRevealRulesTests: **26 cases passed**.
- LevelBoundaryRulesTests: **19 cases passed**.
- WorldGenerationReportTests: **234 cases passed**, after normal bootstrap reached Ready, using the runtime-report bridge.
- Rojo game build: **passed**.
- Normal opening fuel intake activated level 1.
- Controlled level 1 → 2 check: real Coal nodes were mined through the client MiningRequest packet and the existing server validation handler. The resulting registered fragments/chunks were moved into the actual intake.
- The generator changed **Level 1 → 2**, ExplorationRadius **128 → 256**, and reveal hint **Landing Basin → Ejecta Fields**. Level-2 content was already ready. No balance values, module source, or generator level attribute were manually changed.

**Test controls:** test commands repositioned the player and fuel drops. In the successful transition run, non-player humanoids were temporarily anchored and moved away, preventing the opening encounter from draining the shield or killing the player during the check. This verifies the fuel/reveal integration path, not an unassisted combat/mining playthrough, touch input, or mining animation. All test controls disappeared on Stop.

Earlier attempts failed because the test player died or faced outside the server's mining cone. Those were test setup failures, not evidence of a broken reveal implementation. Server Command Bar requires have a separate cache: the directly required ShieldGenerator was uninitialized even while the live marker was level 1. Do not use that cache to fake a live transition.

## Reproduction commands

From the repository root:

```powershell
rojo build default.project.json --output .superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk0-2026-09-26/baseline-source.rbxlx
git diff --check -- docs/superpowers/plans/2026-09-22-terrain-and-reveal-rework.md docs/terrain-rework-chunk-0-baseline.md
```

In the confirmed Game Studio Edit context for the pure suites, and in Server Play after Ready for the report suite:

```luau
local tests = game.ServerScriptService.Server.Tests
print(require(tests.GeneratorRevealRulesTests).Run())
print(require(tests.LevelBoundaryRulesTests).Run())
-- Normal bootstrap and its publishers must be running:
print(require(tests.WorldGenerationReportTests).Run())
print(game.ServerStorage.MapGenerationRuntimeReport:Invoke())
```

For repeatable screenshots, use the positions above with CFrame.lookAt and a temporary client BindToRenderStep after the game's camera controller. For the fuel check, use the normal opening cells and Coal drops; observe GeneratorMarker.Level/ExplorationRadius and GameMap.WorldRevealLevelReady_2. Preserve source rules and stop the disposable session afterward.

## Existing warnings and limits

- First-run Playable time exceeded the 10-second target.
- Existing audio warnings: emergency alarm group-owned asset ID missing, plus RADIO_INTERFERENCE, MOTION_PING and ALIEN_SCREECH.
- Studio player profiles use ProfileStore.Mock. The vendored library still performs its API-availability probe; its generic console line about saving is not evidence that real player profiles were used.
- Authored assets are inventoried but were not exported as a complete local place backup.
- No published-server, new-asset moderation, phone/tablet, touch-input or final art-quality claim is made.

Studio was returned to **Edit**. The probe was destroyed, camera restored to the initial CFrame, both rendering quality settings restored to **Level21**, and GameMap retained only its original diagnostic/seed attributes.

## Handoff

**Ready for chunk 1:** yes — prototype the reveal replacement on the current terrain, then stop at user checkpoint 1. No answers are needed before beginning that chunk. Production asset uploads and published validation remain later explicit steps. The current baseline exposes enough contrast/visibility constraints to evaluate the proposed dust, ground-following edge and upgrade pulse in the real renderer.


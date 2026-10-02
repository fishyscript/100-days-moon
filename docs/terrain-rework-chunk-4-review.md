# Chunk 4 — regional geology and full ore set

Status: accepted by the user on 2026-09-27 ("looks great, continue on to the next chunk"). Game place: 114300851838412. Chunk 5 owns the remaining integrated gameplay/mobile/performance checks. No commit, push or publish.

## What changed

- Installed twelve regional geology prototypes across the six existing rock categories and forty-five ore templates: nine resources × Large, Medium, Small, Fragment and Chunk.
- Geology, host rocks and distant ore surfaces share the accepted rough regolith, bedrock and basalt maps at 12 studs per tile, with white tint and no metalness map. Regional selection remains deterministic and retains existing placement, overlap, envelope and count/part limits.
- All 45 ore templates retain their previous invisible GameplayCollider dimensions and PrimaryPart contract. Gameplay Rosalite still resolves to authored Rosalight names. Organics and Carbon_Meteorite templates were not replaced.
- All 27 mineable templates have Near/Far mineral layers and OreRevealReady. Production spawning and stage replacement apply OreReveal; depletion removes it. The approved 60–100-stud blend remains. All 18 pickup forms stay fully readable and outside the fade.
- Four saved MaterialVariants bind the rough maps to Rock, Slate, Basalt and CrackedLava. TerrainWriter validates them before mutation and can restore overrides and colors on rollback.
- Saved 57 native RBXMX leaves, real uploaded IDs, normalized Studio snapshot and evidence under assets/models/lunar-rework/chunk4/native. default.project.json preserves the existing Model/Folder hierarchy and unknown siblings. ASSET_SET_VERSION is 7; GENERATION_VERSION remains 9.
- Prior ore templates and the accepted chunk-2 display are preserved in ServerStorage.LunarTerrainChunk4_PreviousAssets. Raw import and normalized staging remain separately in ServerStorage. The old lit display was removed from Workspace.

## Native texture and source proof

The imported LunarChunk4All57.glb has SHA-256 487ae0b063f19274db73112a0b2e6f18568ee722e07d1edf9ad3e86370d4983e. Native image and visual-mesh ownership checks resolved to FishyStudio, group 751477154.

All 18 intended imported images were readable at the intended dimensions. Four 4×4 windows per image matched exactly: 1,152 pixels, comparing RGBA for color/normal and native G to source R for packed roughness. This is a bounded native pixel check, not a native full-image hash. The offline GLB proof compares every embedded pixel.

Native mesh inspection verified 102 visual meshes, 35,396 faces and 106,188 UV edges. Importer-added metalness bindings were removed. Normalized host/Far/geology surfaces reuse the verified rough-pass IDs used by Terrain; new mineral color IDs are retained.

Independent source decoding checked 57 Models, 360 instances, 4,344 properties, 696 enum labels and all 45 PrimaryPart references. Live Edit inspection after Rojo sync confirmed 12 geology models, 27 nodes and 18 pickups with zero PrimaryPart errors. Full and scoped Game Rojo builds pass. Independent source review found no actionable mapping/collider mismatch.

## Engine proof

| Synced suite | Result |
| --- | --- |
| RegionalRockAppearanceTests | 84 checks |
| ImportedRockPublisherTests | 340 expectations, six preflights, seven deterministic comparisons, overlap/envelope rejections and cleanup |
| TerrainMaterialPaletteTests | 16 apply/restore checks |
| OreRevealActivationTests | Six opt-in cases |
| OreRevealRulesTests | 40 cases |

MCP-required modules can have separate state from the running game. Actual bootstrap/progression were checked through the running Studio review bridge and replicated state, not inferred from a second RunState instance.

Two normal Play starts reached Ready for seed 104729, generation 9, asset set 7, digest 3cd74708. All five reveal levels became ready, all four production material overrides were active and 125 mineable nodes were present. First start: playable 22.882s / ready 32.458s. Clean warm restart: playable 13.505s / ready 19.043s; slowest generation chunk 0.0544s. The warm result still exceeds the 10-second playable target; performance is not signed off.

A real Coal node completed Large → Medium → Small → depleted using nine client MiningRequest packets through normal running-server validation. Each stage started at 75 health and took three hits. Reveal eligibility survived replacement; bottom-anchor drift was below 0.000062 studs. Eight accepted feedback messages were captured; one acknowledgement was absent despite the observed stage change. This verifies the network/server lifecycle, not a manual mouse/touch swing.

Immediate live inspection observed three Coal_Fragment (fuel 3 each) and three Coal_Chunk (fuel 15 each), with new art, colliders and no OreReveal tag. That inspection is in session tool output; saved mining JSON records stages/feedback rather than drop objects. A later query occurred after the drops had gone and is not independent drop-count proof.

Live Lunacite alpha: 0 at 120/100 studs, 0.156 at 90, 0.499 at 80, 0.998 at 60 and 1 at 30. Near/Far transparencies matched; the host stayed opaque. These are engine-state checks; a seamless-looking transition still needs visual acceptance.

## Remaining review

Studio is back in Edit. Stopping Play discarded the anchored character, health override, camera experiments, depleted test node and temporary runtime attributes. The warm restart verified normal 100 health and an unanchored character before the final stop.

The screenshot camera did not reliably follow requested inspection views. No full five-region appearance or chunk-4 phone-emulator acceptance is claimed. Prior chunk-2 phone checks covered sample ores only. Physical-device performance and a continuous expedition remain pending. Existing seed 23/25 cargo-host failures remain documented baseline limits.

User gate 4: start Play, inspect the rough terrain/rocks, approach and retreat from several ores, and mine one through its stages. Confirm the regional feel, near readability and unobtrusive fade. No new import or Rojo reconnect is required.

The user accepted gate 4 and authorized chunk 5. See native/evidence for retained import and engine results.


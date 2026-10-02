# Selene Cargo 12 Implementation Plan

> **For agentic workers:** Use the established native Studio import and repository asset workflow. Track the steps below. The user has approved implementation in the current Game Studio.

**Goal:** Replace the cargo location's temporary Aster visuals with Selene Cargo 12.

**Architecture:** Preserve the existing CrashedCargoLander_V3 gameplay shell and socket transforms. Import the 13 mesh modules, normalize scale, replace collision with curated proxies, validate a staged template, and serialize the completed template into the repository. Keep the other three role templates unchanged.

**Tech Stack:** Blender FBX, Roblox Studio importer/MCP, native .rbxm serialization, Rojo 7.7.0.

**Spec:** assets/models/cargo-lander-12/README.md and the user's approved cargo-lander selection.

## Constraints and review focus

- Game place 114300851838412 only. No script source writes through Studio.
- Preserve dirty unrelated work and all existing POI footprints/socket transforms.
- Preserve two cargo rescues, one food spawn, and one enemy role.
- Test spawn volumes and rescue grounding rays to avoid roofs/equipment.
- Test rear ramp, central aisle, and side hatch with collision queries and avatar traversal.
- Validate all mesh/collider corners against the footprint and terrain apron.
- Verify uploaded mesh/texture fetches in a fresh client and five POIs/two caves in a fresh world.
- Save native template to repository; publishing requires separate user instruction.

## Task 1: Import, fit, and replace the cargo template

- [x] Import Selene_Cargo_12.fbx into Game, with separate modules, textures, anchoring, and scene-origin pivot.
- [x] Inspect measured mesh dimensions and preserve baseline metadata from all four role templates.
- [x] Convert collider-manifest.json OBBs into Roblox coordinates; fit art without obstructing preserved sockets.
- [x] Validate staged shell with POIAssetRegistry.ValidateTemplate; query socket, floor, ramp, and doorway clearance.
- [x] Archive the current cargo template off the active registry and install the validated replacement with rollback on validation failure.

## Task 2: Persist and verify

Files: assets/models/cargo-lander-12/CrashedCargoLander_V3.rbxm, default.project.json, src/shared/Config/MapGenerationConfig.luau, assets/models/cargo-lander-12/README.md, assets/models/cargo-lander-12/studio-validation.json.

- [x] Serialize the complete template as native .rbxm and map only the cargo path in default.project.json.
- [x] Advance ASSET_SET_VERSION from 4 to 5; preserve GENERATION_VERSION 7.
- [x] Build default.project.json with the installed Rojo 7.7.0 binary; run git diff --check for the edited paths.
- [x] Run WorldAssetTemplateInstaller.Validate and ChamberContentTests.Run in Game.
- [x] Start fresh Play, verify five POIs with exactly one Selene, both caves and all five rescues, mesh/texture preload, and WorldGenerationReportTests.Run.
- [x] Test avatar entry; stop Play and leave the edited Game ready to inspect.
- [x] Record actual results, including any pre-existing map-regression failure. Do not adjust unrelated scenery pins.

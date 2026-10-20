# RaidUFOPresentationSystem

## Purpose

Publishes the shared raid carrier/cutscene timeline and presents synchronized local UFO motion and camera shots. Server cinematic movement locks enforce participant confinement independently of client presentation. [Publisher](../../src/server/Modules/RaidUFOSystem.luau), [movement](../../src/server/Systems/RaidCinematicMovementSystem.luau). Related: [RaidDirector](RaidDirector.md), [Spectate integration](PlayerLifeSystem.md), [asset contract](../RAID_TEMPORARY_ASSETS.md).

## Code

- Raid intro banner and first-shot hook: [Banners (2026-10-19)](HUDController.md#banners-2026-10-19), implemented by [HUDBanner](../../src/client/UI/HUD/HUDBanner.luau) and [RaidCutsceneController](../../src/client/Controllers/RaidCutsceneController.luau).

- [RaidUFOPresentationSystem.luau](../../src/server/Systems/RaidUFOPresentationSystem.luau) is an early bootstrap wrapper for `RaidUFOSystem.Init()`. The substantive [RaidUFOSystem.luau](../../src/server/Modules/RaidUFOSystem.luau) validates/publishes an owned runtime template, creates carrier state, starts/completes cutscenes, schedules exit and clears state.
- [RaidCutsceneTimeline.luau](../../src/shared/Modules/RaidCutsceneTimeline.luau) builds absolute server timestamps for fades, carrier shots and gameplay return. [RaidUFOMotion.luau](../../src/shared/Modules/RaidUFOMotion.luau) is the client pose/beam evaluation used by [RaidUFOPresentationController.luau](../../src/client/Controllers/RaidUFOPresentationController.luau), which clones carriers and plays synchronized spatial enter/hover/exit audio.
- [RaidCutsceneController.luau](../../src/client/Controllers/RaidCutsceneController.luau) validates replicated plans, seeks the current server-time phase for late arrivals, owns the cinematic camera/input overlay and suspends conflicting crafting, interaction, spectate and helmet presentation. [CinematicVisibilityLease.luau](../../src/client/Modules/CinematicVisibilityLease.luau) suppresses gameplay UI while preserving marked cutscene overlays.
- [RaidCinematicMovementSystem.luau](../../src/server/Systems/RaidCinematicMovementSystem.luau) snapshots the root's Anchored state, clears sprint and assembly velocity, enforces anchoring while a living participant is cinematic-locked, and restores the previous state on release/character replacement.

## Remotes and data

- No UFO client request remote or datastore is registered. The server publishes `Workspace.Runtime.RaidUFOState` (configured names), root cutscene timestamps/raid ID/carrier count/active/revision and child carrier entry/exit/control-point/hover/camera attributes. Revisions commit each state update. [Publisher](../../src/server/Modules/RaidUFOSystem.luau).
- The source asset is configured as `ServerStorage.Assets.Enemies.UFOSmall`; it must be an Archivable Model with PrimaryPart and a VFX BasePart and no BaseScript descendants. The server publishes `ReplicatedStorage.RaidPresentationAssets.UFOSmallRuntimeTemplate` using owned-instance checks. [Asset validation](../../src/server/Modules/RaidUFOSystem.luau), [configured names](../../src/shared/Config/GameConfig.luau).
- The client publishes its local `RaidCutsceneActive` attribute, reads authoritative raid/participant state and avoids replaying completed plans. Malformed/missing plans or camera-owner failure disable/cancel local presentation; server movement remains governed by `RunState.IsCinematicActive`. [Cutscene consumer](../../src/client/Controllers/RaidCutsceneController.luau), [movement owner](../../src/server/Systems/RaidCinematicMovementSystem.luau).

## Config

- [GameConfig.RAIDS.PRESENTATION.UFO](../../src/shared/Config/GameConfig.luau) owns asset/runtime/state names, carrier cap, entry/hover/staged-exit geometry/timings, beam/motion settings, attribute mappings and Studio-fast variants. `UFO.CUTSCENE` owns timeline durations, camera position/FOV/target limits, overlay values, readiness timeout and local/server flag names. [Server reads](../../src/server/Modules/RaidUFOSystem.luau), [motion client](../../src/client/Controllers/RaidUFOPresentationController.luau), [camera client](../../src/client/Controllers/RaidCutsceneController.luau).
- UFO audio uses `AUDIO.GENERAL` sound names/timing; Studio fast mode reads `STUDIO_TEST.ATTRIBUTE_NAME`. The movement helper reads `RUN.PLAYER_READY_TIMEOUT_SECONDS` while waiting for a character root. [UFO client](../../src/client/Controllers/RaidUFOPresentationController.luau), [movement helper](../../src/server/Systems/RaidCinematicMovementSystem.luau).

## Known issues

- (verify) Check current source UFO template, VFX beam axis, carrier camera framing and synchronized sound seeking with one/two carriers and late clients. Template validation is source evidence, not visual acceptance. [Publisher](../../src/server/Modules/RaidUFOSystem.luau), [client](../../src/client/Controllers/RaidUFOPresentationController.luau).
- (verify) Test camera/input/UI restoration after malformed state, hitches, run cancellation and conflicting camera ownership; include a dead spectator and a character replaced while server-locked. [Cutscene cleanup](../../src/client/Controllers/RaidCutsceneController.luau), [movement cleanup](../../src/server/Systems/RaidCinematicMovementSystem.luau).

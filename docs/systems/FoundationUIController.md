# Game Foundation UI

## Purpose

Mount the shared React Foundation UI for the survival game, hydrating profile/tutorial/recap data and wiring server commands. The [game adapter](../../src/client/Controllers/FoundationUIController.luau) selects `"Game"`; [LobbyFoundationUIController](LobbyFoundationUIController.md) selects `"Lobby"`. Related UI history: [UI_BATCH1_IMPLEMENTATION](../UI_BATCH1_IMPLEMENTATION_2026-09-15.md) and [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [FoundationUIController](../../src/client/Controllers/FoundationUIController.luau): priority 35; calls `FoundationUIClient.Mount` and retains its cleanup callback.
- [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau): creates root/overlay ScreenGuis, mounts React, listens to snapshots, tracks uint16 revisions, gates tutorial sync behind loading exit, and cleans packet listeners/roots on owner or GUI destruction.
- [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) composes place-specific presentation using shared components/theme; [CombatDamageOverlay](../../src/shared/UI/Foundation/CombatDamageOverlay.luau), [CombatDamageStore](../../src/shared/UI/Foundation/CombatDamageStore.luau), [RaidCutsceneOverlay](../../src/shared/UI/Foundation/RaidCutsceneOverlay.luau), and [RaidCutsceneStore](../../src/shared/UI/Foundation/RaidCutsceneStore.luau) support combat/cutscene presentation.
- Server counterparts: [PlayerDataSystem](PlayerDataSystem.md), [TutorialProgressSystem](TutorialProgressSystem.md), [RunSettlementSystem](RunSettlementSystem.md), and [LobbyRejoinSystem](LobbyRejoinSystem.md).

## Remotes and data

[FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) consumes `ProfileSnapshot`, `TutorialSnapshot`, `RunRecapSnapshot`, `PendingRunRecapSnapshot`, and `RejoinSnapshot` from [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau). Callback commands send settings, tutorial actions, recap-ready, pending-recap acknowledgement, or rejoin intent; only server systems can mutate saved progress/rewards. Profile/settings Sync runs at mount. Game tutorial Sync waits for loading exit and retries after authorization/participant attributes become eligible.

The [client](../../src/shared/UI/Foundation/FoundationUIClient.luau) mirrors tutorial status/replay/entry attributes, suppresses initial-hydration completion effects, and plays authored completion sounds/haptics for later progress. The React/packet snapshot state is local memory; saved reduced motion and progress live in [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau).

## Config

The [adapter](../../src/client/Controllers/FoundationUIController.luau) reads no config directly. [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) reads `FOUNDATION.HUD` names/audio/haptics/loading polling, `FOUNDATION.TUTORIAL` version/attributes/sync cooldown, `AUDIO.TUTORIAL`, HUD loading/crosshair display orders, and raid-cutscene display order from [GameConfig](../../src/shared/Config/GameConfig.luau) / [FoundationConfig](../../src/shared/Config/FoundationConfig.luau). [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) additionally consumes responsive/guidance/theme/UI settings for its individual views.

## Known issues

- (verify) Mobile layout, loading-to-tutorial timing, reduced motion, recap interaction, and overlay layering require current client testing. This note establishes mount/network ownership only.
- [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) rejects a second root mount; cleanup depends on owner/GUI lifetime, so any remount changes must preserve listener teardown.
- Field Manual cue: once per client session, after the loading screen exits (`loadingComplete` from [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau)), the "?" button pulses three times (`FIELD_MANUAL.ATTENTION_PULSE_*` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau)). It stops when the button is tapped or the manual opens, and is skipped with reduced motion. This points players at the manual, which already lists the mission goals (QA I38, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

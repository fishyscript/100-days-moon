# Lobby Foundation UI

## Purpose

Mount the shared Foundation UI in lobby mode for profile/settings, pending recap acknowledgement, and legacy rejoin presentation. The [lobby controller](../../src/lobby/client/Controllers/FoundationUIController.luau) delegates to the same implementation as the game [FoundationUIController](FoundationUIController.md).

## Code

- [Lobby FoundationUIController](../../src/lobby/client/Controllers/FoundationUIController.luau): priority 35; `Init` calls `FoundationUIClient.Mount("Lobby", script)`.
- [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau): creates the React root, owns snapshot listeners/command callbacks, and cleans them up with its owner/UI lifetime.
- [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) branches on place kind for presentation. See [LobbyRejoinSystem](LobbyRejoinSystem.md), [LobbyTutorialStatusSystem](LobbyTutorialStatusSystem.md), and [LobbyPlayerDataSystem](LobbyPlayerDataSystem.md) for server authority; older release context is in [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Remotes and data

[FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) listens to profile, tutorial, run recap, pending recap, and rejoin snapshots defined in [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau), applying uint16 revision ordering. Lobby mount sends Settings Sync, PendingRunRecap Sync, and Rejoin Sync; callbacks send reduced-motion settings, recap acknowledgement with run/revision, and rejoin commands. UI state is client memory; persistence is handled by the server systems above.

## Config

The [adapter](../../src/lobby/client/Controllers/FoundationUIController.luau) has no direct config reads. [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) and [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) use `FOUNDATION.HUD`, `FOUNDATION.TUTORIAL`, HUD display/loading settings, and shared theme/UI configuration from [GameConfig](../../src/shared/Config/GameConfig.luau) and [FoundationConfig](../../src/shared/Config/FoundationConfig.luau).

## Known issues

- (verify) Mobile settings, recap blocking, and compatibility with legacy rejoin routes need target-lobby UI verification. [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) permits only one mounted root per client; accidentally mounting both adapters would error.
- This note records static wiring, not current Studio or live UI acceptance.

# Lobby PlayerDataSystem

## Purpose

Start the shared profile service in the lobby before queueing, classes, rejoin checks, and tutorial status consume it. [PlayerDataSystem](../../src/lobby/server/Systems/PlayerDataSystem.luau) is a priority-1 adapter; [PlayerDataSystem](PlayerDataSystem.md) documents the shared persistence contract in full.

## Code

- [Lobby adapter](../../src/lobby/server/Systems/PlayerDataSystem.luau): `Init` calls `PlayerDataService.Init`.
- [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau), [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau), and [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau): shared profile ownership, normalization, mutations, and save confirmation.
- Consumers: [LobbyClassShopSystem](LobbyClassShopSystem.md), [LobbyRejoinSystem](LobbyRejoinSystem.md), [LobbyTutorialStatusSystem](LobbyTutorialStatusSystem.md), and [LobbyPartyQueueSystem](LobbyPartyQueueSystem.md). Related release context: [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Remotes and data

The adapter registers no handlers itself. The shared [service](../../src/server-shared/Data/PlayerDataService.luau) handles `SettingsRequest`, sends `ProfileSnapshot`, and owns persisted currency, stats, reduced motion, tutorial, class/stock state, settlement ledgers, and pending recap data from [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau).

## Config

No direct `GameConfig` reads in the [adapter](../../src/lobby/server/Systems/PlayerDataSystem.luau). The shared service reads `FOUNDATION.PROFILE`, `FOUNDATION.TUTORIAL`, and class rules/config; see [PlayerDataSystem](PlayerDataSystem.md) and [FoundationConfig](../../src/shared/Config/FoundationConfig.luau).

## Known issues

- (verify) Cross-place session handoff and durable delivery need published-server testing. [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) explicitly uses ProfileStore's mock store in Studio, so a Studio check cannot prove production persistence.

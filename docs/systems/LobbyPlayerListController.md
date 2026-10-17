# Lobby party roster

## Purpose

Show the server's current party roster with leader kick/disband and member leave actions. [LobbyPlayerListController](../../src/lobby/client/Controllers/LobbyPlayerListController.luau) is presentation; [LobbyPartyQueueSystem](LobbyPartyQueueSystem.md) remains membership authority.

## Code

- [LobbyPlayerListController](../../src/lobby/client/Controllers/LobbyPlayerListController.luau): priority 110; registers the roster listener before waiting for avatar/UI, normalizes snapshots, tracks request timeout, and suppresses actions during the class menu.
- [LobbyPlayerListView](../../src/lobby/client/UI/LobbyPlayerListView.luau): binds authored `LobbyPlayerList`, clones rows, displays names/headshots, computes layout/touch targets, and renders allowed actions.
- [LobbyRosterRules](../../src/lobby/client/Modules/LobbyRosterRules.luau): bounded username formatting and local action labels (`Disband`, `Kick`, `Leave`).
- Test sources: [LobbyPlayerListViewTests](../../src/lobby/client/Tests/LobbyPlayerListViewTests.luau) and [LobbyRosterRulesTests](../../src/lobby/client/Tests/LobbyRosterRulesTests.luau). Related historical evidence: [LOBBY_UI_VERIFICATION](../LOBBY_UI_VERIFICATION.md).

## Remotes and data

The [controller](../../src/lobby/client/Controllers/LobbyPlayerListController.luau) receives `PartyRosterState` and sends `PartyRosterRequest` Sync or Remove with a target user ID; [Network](../../src/shared/Modules/Network.luau) defines both. It rejects invalid active snapshots (duplicate/invalid IDs, missing local member/leader, capacity bounds), while the [server](../../src/lobby/server/Systems/PartyQueueSystem.luau) rechecks membership/leader permissions for mutations. Display names can fall back to packet usernames in the [view](../../src/lobby/client/UI/LobbyPlayerListView.luau). This UI writes no persistent data.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `LOBBY_QUEUE.PLAYER_LIST_UI` supplies authored names, username limits, thumbnail size, colors, row/panel sizing, safe margins, scrolling, and action targets; the [controller](../../src/lobby/client/Controllers/LobbyPlayerListController.luau) also uses party bounds, `LOBBY_QUEUE.UI` wait/request timeouts, and `LOBBY_CLASSES.ACTIVE_ATTRIBUTE`.

## Known issues

- (verify) Authored `Container/TopH/MainH/PlayerTemplate` hierarchy, long display names, six-player scrolling, and touch actions need verification against the current target lobby. [View](../../src/lobby/client/UI/LobbyPlayerListView.luau) asserts these nodes; available tests were not run here.

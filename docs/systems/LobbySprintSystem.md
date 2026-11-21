# Lobby sprint

## Purpose

Provide lobby sprint input with server-owned walk speed and queue-selection locking. [LobbySprintSystem](../../src/lobby/server/Systems/LobbySprintSystem.luau) applies speed; [LobbySprintController](../../src/lobby/client/Controllers/LobbySprintController.luau) supplies keyboard, gamepad, and touch intent.

## Code

- [LobbySprintSystem](../../src/lobby/server/Systems/LobbySprintSystem.luau): priority 76; tracks character/humanoid lifecycle, clears intent on death/respawn/queue selection, and reapplies expected WalkSpeed when it changes.
- [LobbySprintController](../../src/lobby/client/Controllers/LobbySprintController.luau): priority 25; Shift/L3 hold, touch toggle, CAS button aligned beside the Roblox jump button, and intent clearing on menu/queue/focus/character changes.
- [LobbySprintSystemTests](../../src/lobby/server/Tests/LobbySprintSystemTests.luau) is the available server test source. Related queue ownership: [LobbyPartyQueueSystem](LobbyPartyQueueSystem.md).

## Remotes and data

[Network](../../src/shared/Modules/Network.luau) defines `SprintRequest {enabled: boolean}`. The [server](../../src/lobby/server/Systems/LobbySprintSystem.luau) rate limits enable requests, always permits disabling, and requires a tracked living humanoid with no active queue selection. It publishes `IsSprinting`; state is run-local and is not saved. The [client](../../src/lobby/client/Controllers/LobbySprintController.luau) also suppresses sprint while the class menu is active.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau): `LOBBY_MOVEMENT.WALK_SPEED` / `SPRINT_SPEED`; `NETWORK.REQUEST_WINDOW_SECONDS` / `MAX_REQUESTS_PER_SECOND`; queue-selection and class-menu active attribute names; `MOBILE_ACTION_BUTTONS.MIN_TOUCH_SIZE_PIXELS`, and `SPRINT_JUMP_GAP_PIXELS`; the mobile button's icon is the game's `HUDConfig.TOUCH_BUTTONS.ICONS.Sprint` (since 2026-11-21; the old `SPRINT_IMAGE` read as a third arm, QA I35). Reads are in the [server](../../src/lobby/server/Systems/LobbySprintSystem.luau) and [controller](../../src/lobby/client/Controllers/LobbySprintController.luau).

## Known issues

- (verify) Touch toggle/button placement needs target-device testing. The [controller](../../src/lobby/client/Controllers/LobbySprintController.luau) hides the CAS button when the Roblox jump button is absent or hidden.
- Static WalkSpeed enforcement in the [server](../../src/lobby/server/Systems/LobbySprintSystem.luau) is not proof of exploit-resistant character displacement. No runtime test was run in this documentation pass.

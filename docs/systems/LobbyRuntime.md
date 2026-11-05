# Lobby runtime

## Purpose

Load the lobby's server systems and client controllers in a deterministic lifecycle order. The lobby is a separate Rojo place, mapped by [lobby.project.json](../../lobby.project.json). See [LOBBY_UI_VERIFICATION](../LOBBY_UI_VERIFICATION.md) for earlier UI evidence.

## Code

- [Server bootstrap](../../src/lobby/server/init.server.luau) requires direct ModuleScript children of `Systems`, sorts by `Priority` then name, runs every `Init` synchronously, then spawns each `Start`. Require/Init failures stop bootstrap; Start failures warn.
- [Client bootstrap](../../src/lobby/client/init.client.luau) applies the same ordering to `Controllers`. It first requires `FoundationNetwork`, `Network`, and `ClassNetwork` so packet readers exist before controller dependencies yield.
- [LobbyPlayerDataSystem](LobbyPlayerDataSystem.md), [LobbyPartyQueueSystem](LobbyPartyQueueSystem.md), [LobbyClassShopSystem](LobbyClassShopSystem.md), and [LobbyFoundationUIController](LobbyFoundationUIController.md) describe the main entry paths.

## Remotes and data

Bootstrap creates no gameplay handlers or persistent records itself; packet definitions come from [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau), [Network](../../src/shared/Modules/Network.luau), and [ClassNetwork](../../src/shared/Modules/ClassNetwork.luau). Individual systems own validation.

## Config

The bootstraps read module `Priority`, rather than `GameConfig`. [lobby.project.json](../../lobby.project.json) maps `src/lobby/server`, `src/lobby/client`, shared code, and server-shared data; authored UI ancestors preserve unknown descendants.

## Known issues

- Settings step 9: [client bootstrap](../../src/lobby/client/init.client.luau)
  starts shared AudioMixer and GraphicsQuality once after network registration
  and before controllers load. The lobby applies saved volume and local
  lighting settings through the same modules as the game, without a new
  settings screen. See [settings contract](HUDController.md#settings-applied-step-9).

- [lobby.project.json](../../lobby.project.json) sets `Workspace.StreamingEnabled` to false, so the whole lobby loads at join. Nothing in `src/lobby` uses streaming APIs (code review, 2026-10-30). The reason for the change isn't recorded, and phone memory hasn't been measured (verify).
- (verify) Authored `ClassUI`, `PartySizeSelection`, `LobbyPlayerList`, queue zones, and templates must exist in the target lobby; the project mapping preserves authored descendants but does not supply every instance. Check the [mapping](../../lobby.project.json) and each consumer's assertions.
- Static source documentation only; lifecycle timing and packet arrival have not been exercised in Studio in this documentation pass.
- **Wrong Rojo sync (2026-10-20).** Connecting the lobby place to the
  game's Rojo (`default.project.json`, port 34872) copies game-only
  instances into the lobby and sets `StarterPlayer.LoadCharacterAppearance`
  to false, which spawns block avatars. It also adds the game's
  `ReplicatedFirst.LoadingScreen`, which errors in the lobby. The lobby
  project now sets `LoadCharacterAppearance = true` and clears
  `ReplicatedFirst`, so reconnecting to the lobby Rojo (port 34873) undoes
  both. Other game leftovers (`GameHUD`, raid Lighting effects, game
  sounds, `ServerStorage.Assets`) still need moving by hand. The
  2026-10-20 cleanup put them in
  `ServerStorage.GameSyncLeftovers_20261020` (chat, 2026-10-20).

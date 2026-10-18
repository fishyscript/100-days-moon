# Lobby playlist

## Purpose

Play the authored lobby music folder in deterministic order on each client. [LobbyPlaylistController](../../src/lobby/client/Controllers/LobbyPlaylistController.luau) is a small adapter to the shared playlist implementation.

## Code

- [LobbyPlaylistController](../../src/lobby/client/Controllers/LobbyPlaylistController.luau) creates a priority-90 lifecycle controller.
- [OrderedSoundPlaylistController](../../src/shared/Modules/OrderedSoundPlaylistController.luau) discovers the SoundService folder, orders direct Sound children by finite order attribute then name/serial, advances on track end, and responds to folder/track additions/removals. Invalid/missing order values and duplicate orders warn.
- [LobbyRuntime](LobbyRuntime.md) loads the adapter. Related authored-place mapping: [lobby.project.json](../../lobby.project.json).

## Remotes and data

No packets or persistence. The [shared implementation](../../src/shared/Modules/OrderedSoundPlaylistController.luau) operates on local playback of authored `Sound` instances in SoundService; track properties and asset permissions remain authored content.

## Config

The [adapter](../../src/lobby/client/Controllers/LobbyPlaylistController.luau) passes `GameConfig.AUDIO.LOBBY_PLAYLIST` (`FOLDER_NAME`, `ORDER_ATTRIBUTE_NAME`) from [GameConfig](../../src/shared/Config/GameConfig.luau) to the shared implementation. It does not provide a numeric asset playlist.

## Known issues

- Settings step 9: the [lobby bootstrap](../../src/lobby/client/init.client.luau)
  starts [AudioMixer](../../src/shared/Modules/AudioMixer.luau), routing the
  playlist to MusicVolume through its local Music SoundGroup. Track volumes,
  fades and playback order remain authored. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Target-place folder contents, track audibility, permissions, and end-to-next-track behavior require a listening test. Source inspection of [OrderedSoundPlaylistController](../../src/shared/Modules/OrderedSoundPlaylistController.luau) cannot confirm uploaded audio access.

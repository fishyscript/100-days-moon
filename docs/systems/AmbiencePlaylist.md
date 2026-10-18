# AmbiencePlaylist

## Purpose

Plays the game ambience folder as an ordered, repeating client playlist. This is background playback alongside the separate spatial camp/shield sounds in [CampPresentationSystem](CampPresentationSystem.md). Source: [AmbiencePlaylistController](../../src/client/Controllers/AmbiencePlaylistController.luau).

## Code

[AmbiencePlaylistController](../../src/client/Controllers/AmbiencePlaylistController.luau) creates a priority-90 controller through [OrderedSoundPlaylistController](../../src/shared/Modules/OrderedSoundPlaylistController.luau). The helper binds the configured direct child Folder under SoundService, stops existing child Sounds when binding, orders tracks by finite numeric order then name/serial, starts the first, and advances/wraps on `Sound.Ended`. Each track is forced non-looped and starts at time zero. Folder/track additions/removals are observed, including removal of the current sound.

## Remotes and data

No remote or persistence. The helper consumes authored `Sound` instances and numeric ordering attributes. Missing/invalid orders play after ordered tracks and warn; duplicate orders warn and use name ordering. A wrongly typed folder warns; a missing folder can arrive later through `SoundService.ChildAdded`. Source: [OrderedSoundPlaylistController](../../src/shared/Modules/OrderedSoundPlaylistController.luau).

## Config

`GameConfig.AUDIO.AMBIENCE_PLAYLIST.FOLDER_NAME` is `Ambience`; `ORDER_ATTRIBUTE_NAME` is `order`. Track asset IDs/volume are authored on Sounds, not specified by this controller. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau), [controller](../../src/client/Controllers/AmbiencePlaylistController.luau), [helper](../../src/shared/Modules/OrderedSoundPlaylistController.luau).

## Known issues

- Settings step 9: [AudioMixer](../../src/shared/Modules/AudioMixer.luau)
  routes playlist Sounds to local Music and applies MusicVolume without
  changing their authored volumes or this controller's playback order.
  It starts in [both client bootstraps](HUDController.md#settings-applied-step-9).

- (verify) Check SoundService.Ambience contents, permissions, loudness and audible wraparound in the target place. This note documents source logic only.
- The helper advances on `Ended`; no load timeout or failed-track skip is implemented. Verify how unavailable audio behaves before relying on unattended playlist progress. Source: [playTrack](../../src/shared/Modules/OrderedSoundPlaylistController.luau).

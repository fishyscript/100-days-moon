# Lobby Settings

Status: **approved 2026-11-08** (chat: "Approve as is"), built the same day; see
[LobbySettings](../systems/LobbySettings.md). Requested in chat on
2026-11-08: "can you implement the game settings into the lobby settings button? The
only setting that should be in the lobby one should be music volume and sfx on / off".

## Goal

The LobbyHUD Settings button (`SideButtons.SettingsBH.Button`, `LobbyHUDConfig` key
`Settings`) opens a settings panel in the game's style. The panel has two settings:
**Music** (a volume slider) and **Sound Effects** (on or off).

## What already exists

- **Saved settings:** the profile's `Settings` table (`MusicVolume`,
  `SoundEffectsVolume`, 0–1, default 1) is saved in both places
  ([ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau)). The server
  copies it to player attributes ([PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau)).
- **Changes from the client:** they go through
  [PlayerSettingsClient](../../src/shared/Modules/PlayerSettingsClient.luau) and
  `FoundationNetwork`'s `SettingsRequest`. The server validates and rate-limits them,
  and both places already mount this (the lobby through `FoundationUIController`).
- **Playback:** [AudioMixer](../../src/shared/Modules/AudioMixer.luau) is started by the
  lobby client. It already applies both volumes to the music and sound-effect
  SoundGroups whenever they change.
- **The game's panel:** `HUD.SettingsF` (artist-built, in the game place) with rows
  `MusicH`, `SoundsH`, `PerformanceH` and `CameraShakeH`, driven by
  [HUDPanels](../../src/client/UI/HUD/HUDPanels.luau). That code is game-only, so the
  lobby can't require it.

So **no new remotes, saved data or server code**: the lobby panel only edits the two
settings the lobby already loads, saves and plays.

## Decisions

| # | Question | Recommendation | Why |
|---|----------|----------------|-----|
| 1 | Where the panel's UI comes from **(decide)** | **Copy the game's `HUD.SettingsF`** into the lobby's StarterGui as its own ScreenGui, `LobbySettingsUI`. Copy and paste works between two Studio windows, so you can do it, or open the game place and I'll copy it. Then I delete `PerformanceH` and `CameraShakeH`, and turn `SoundsH` into a toggle row by copying the artist's `PerformanceH` toggle and relabelling it "Sound Effects". | It's the "game settings" look the request asks for, with the artist's art. A toggle row already exists in the game panel, so nothing new is drawn. |
| 2 | What turning Sound Effects back on does **(decide)** | **Restores the last volume above 0** that this session saw (the saved one at join, or the game slider's value). If it was 0 from the start, it uses the default, 100%. | A player who set 40% in the game and mutes in the lobby gets 40% back, not a jump to full. |
| 3 | What the game shows after a lobby change | The game slider reads the same saved value, so off shows 0% and on shows the restored volume. | One setting, shared by both places. |
| 4 | Music slider behaviour | Like the game's: the volume changes live while dragging and saves on release. Tapping the track jumps there. | Matches the game panel and `PlayerSettingsClient`'s preview and commit. |

## What players see

- **Opening:** the Settings button opens `LobbySettingsUI` with the click cue, and
  pressing it again closes the panel (`LobbyHUDController.SetHandler("Settings", …)`).
- **Closing:** the artist's close button, gamepad B, or opening the shop, quests, Daily
  Rewards, class menu or party picker. Opening Settings closes the quests panel the same
  way the shop does now.
- **Music:** the slider knob follows the finger or mouse, and the music volume changes as
  it moves.
- **Sound Effects:** the toggle shows the artist's on and off art. Turning it off mutes
  UI clicks and other effects at once.
- **Motion** (values in config; reduced motion shows end states): the panel scales in
  (0.2 s Back Out) and out (0.12 s), buttons squeeze when pressed, and the toggle pops.

## Client split

- **`src/lobby/client/Controllers/LobbySettingsController.luau`:** attaches to the HUD
  button. It handles open and close, gamepad B, closing when other screens open, and
  the restore volume (decision 2).
- **`src/lobby/client/UI/LobbySettingsView.luau`:** binds `LobbySettingsUI` by name and
  draws the slider and toggle from `PlayerSettingsClient`. It does nothing if the
  ScreenGui is missing.
  - **Slider:** previews with `BeginPreview` and `Set` while dragging, then `Commit`s on
    release.
  - **Toggle:** sets 0 or the restore volume, then `Commit`s.
- **`src/shared/Config/LobbySettingsConfig.luau`:** GUI and row names, motion and the
  restore default.

The server is unchanged, since its existing `SettingsRequest` handling already checks
types, NaN and range and rate-limits.

## Playtest acceptance

1. The Settings button opens the panel with two rows. The close button, gamepad B,
   pressing Settings again, and opening the shop all close it.
2. Dragging Music changes the lobby music while dragging. After a rejoin the slider
   and the volume are where they were left.
3. Sound Effects off mutes the button clicks. On restores the earlier volume (decision
   2). The game place's slider shows the same value.
4. Phone: the slider drags with touch, the toggle is easy to tap, and the panel fits on a
   phone-sized screen (Studio device emulation screenshot).

## Risks

- **Copied UI:** if the game's `SettingsF` changes later, the lobby copy doesn't follow.
  It's a one-time copy, like the shop's look.
- **Mute vs. volume:** "off" is stored as volume 0, so the game shows a slider at 0
  rather than an off switch. That's decision 3.

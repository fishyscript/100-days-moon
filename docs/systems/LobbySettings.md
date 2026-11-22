# Lobby Settings

## Purpose

The LobbyHUD Settings button opens a two-row settings panel: **Music** volume and
**Sound Effects** on or off. Spec: [lobby-settings](../specs/lobby-settings.md)
(approved 2026-11-08, "Approve as is").

## UI

- **`StarterGui.LobbySettingsUI`** (Studio-authored, lobby place). It holds the game's
  `HUD.SettingsF`, which the human copied over from the game place on 2026-11-08.
- **ScreenGui settings:** `DisplayOrder` 20, between LobbyHUD (0) and the shop (30).
  `ResetOnSpawn` and `IgnoreGuiInset` are on, and `Enabled` is off until opened.
- **Rows** (Studio edit, 2026-11-08):
  - `MusicH` keeps the game's slider (`Line` with the `NavigatorB` knob).
  - The game's `PerformanceH` toggle row was renamed `SoundsH` and relabelled "Sound
    Effects". Its `Buttons.OnB` and `OffB` hold `GreenV`, `GreyV` and `RedV` art values.
  - The game's `SoundsH` slider and `CameraShakeH` were deleted.
  - `Template` stays hidden.
  - `MusicH` and `SoundsH` have LayoutOrder 1 and 2, and the list's `CanvasSize` is 0,
    so it doesn't scroll into empty space.
- **Empty space:** the panel art was sized for four rows, so there's space under the
  two.

## Code

- [LobbySettingsConfig](../../src/shared/Config/LobbySettingsConfig.luau): the GUI
  name, the HUD key `Settings`, the motion values and the Sound Effects restore default
  (`FoundationConfig` default, 1). Row and control names come from `HUDConfig.PANELS`,
  the game panel's names.
- [LobbySettingsView](../../src/lobby/client/UI/LobbySettingsView.luau):
  - **Slider:** it drags like `HUDPanels`. `PlayerSettingsClient.BeginPreview` and
    `Set` run while the knob is held, and `Commit` runs on release.
  - **Drag details:** a tap on the track glides the knob there, and there's a tick every
    10%. The track sinks the press so a touch doesn't scroll the list.
  - **Ending a drag:** it ends on release, when the window loses focus, or when the
    panel closes.
  - **Toggle:** shows the art values. On means `SoundEffectsVolume` is above 0.
  - **Phone floor:** the panel keeps the game panel's (`HUDConfig.PANELS.MIN_HEIGHT_PIXELS`).
  - **Motion:** opens with a scale-in (0.2 s Back) and closes with a scale-out (0.12 s).
    Buttons squeeze while held and the toggle pops. Reduced motion shows end states, and
    no UIScale is added where the artist has one.
- [LobbySettingsController](../../src/lobby/client/Controllers/LobbySettingsController.luau):
  - **Opening:** `LobbyHUDController.SetHandler("Settings", …)` toggles the panel.
    Opening it closes quests, the shop and Daily Rewards.
  - **Closing:** the close button, gamepad B, or the shop, Daily Rewards (their
    ScreenGuis' `Enabled`), quests (`LobbyHUD.QuestsF.Visible`), the class menu or the
    party picker opening.
  - **Sound Effects:** off saves volume 0. On restores the last volume above 0 that this
    session saw, or 1.
- **No server code, remotes or saved data:** the lobby already loads and saves
  `Settings.MusicVolume` and `SoundEffectsVolume` through `PlayerSettingsClient` and
  `PlayerDataService`, and `AudioMixer` applies them. The game place reads the same
  values.

## Studio check (2026-11-08, lobby dev place)

All in lobby Play, with simulated clicks and drags:
- **Opening:** the HUD Settings button opened the panel and closed the Daily Rewards
  popup.
- **Sound Effects:**
  - Off saved `SoundEffectsVolume` 0 on the server, showed the red Off art and set the
    SFX SoundGroup to 0.
  - On restored 1 with the green art.
- **Music:** dragging the knob to the middle saved `MusicVolume` 0.501, set the Music
  SoundGroup to match, and turned the list's scrolling back on.
- **Closing:** Close Settings closed the panel, and opening the shop closed it too.
- **Console:** no errors from this code.

## Known issues

- **(verify)** Phone size and touch dragging. Studio's device emulation wasn't run.
- **(verify)** The restore to a volume below 100%, such as 40% set in the game. Studio
  test code can't drive the client's own `PlayerSettingsClient`.
- **One-time copy:** if the game's `SettingsF` art changes, the lobby copy doesn't follow.

## Bigger panel (2026-11-21)

- `LobbySettingsConfig.PANEL_SIZE_SCALE` (1.3) grows the artist's `SettingsF` when
  LobbySettingsView binds ([LobbyPanelScale](../../src/lobby/client/UI/LobbyPanelScale.luau)).
  Studio: 0.228 x 0.462 to 0.296 x 0.600 of the screen.

## Tutorial row (2026-11-21)

- `LobbySettingsView` copies the artist's hidden `Template` row as `TutorialH` (LayoutOrder 3,
  under Sound Effects) and binds it to `TutorialSkipClient` ([skip-tutorial](../specs/skip-tutorial.md)).
  - Off asks first: the title becomes "Lose 50 StarDust?" (or "Skip the Tutorial?" once the
    reward was paid) and Off reads YES.
  - A second tap within 4 s skips.
  - Once skipped, it reads "Tutorial Skipped" and On does nothing, since a lobby choice can't follow
    the player into the run.
- Closing the panel cancels an open confirm. Destroy removes the copied row.
- The artist may want to restyle the row; it reuses their template as is.
- Studio (Galaxy A06, 705 × 339): the row fits. The first warning, "Skip and Lose 50 StarDust?",
  shrank to about 10 px with the "?" clipped, so it was shortened.

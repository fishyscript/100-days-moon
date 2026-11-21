# Lobby HUD

## Purpose

Motion and actions for the artist's lobby HUD, `StarterGui.LobbyHUD` in the lobby place.
It is authored in Studio and isn't in [lobby.project.json](../../lobby.project.json).
Every button gets entrance, hover, press and release tweens. Invite opens Roblox's friend
invite prompt. Shop and the coin + open the lobby shop. Quest, Daily and Settings only
animate and click until their screens exist. Asked for in chat on 2026-11-07: "give all
the buttons the necessary tweens and stuff and implement the invite button".

## Code

- [LobbyHUDController](../../src/lobby/client/Controllers/LobbyHUDController.luau): priority 45.
  - **Binding:** binds `PlayerGui.LobbyHUD` and finds each button by its
    `LobbyHUDConfig.BUTTONS` path. A missing button is skipped with one warning.
  - **Rebinding:** ResetOnSpawn is on, so the HUD is replaced on respawn. The controller
    rebinds when the ScreenGui is destroyed or reparented, the same pattern as
    [IndexController](../../src/lobby/client/Controllers/IndexController.luau).
- **Motion:**
  - The controller adds a `LobbyHUDMotionScale` UIScale to each button. If the artist has
    already put a UIScale on a button, it gets no scale motion. The scale sits on the
    button, not on its `...BH` holder, so the side column's UIListLayout never reflows.
  - **Entrance:** buttons pop in one after another (Back easing), down the side column
    and then across.
  - **Hover:** the button grows to 1.06 and its icon turns. The side icons tilt, the coin
    `Plus` turns 90°, and the Settings gear turns 45°. A tap fires MouseEnter too, so
    hover is skipped when the last input was touch.
  - **Press:** the button dips to 0.9 and turns its icon, so phones also see the turn.
    Release springs back with Back easing.
  - **Release:** the controller watches the press's own `InputObject` state, so a finger
    that slides off before lifting still releases the button. A touch release also
    clears hover, so a tap can't leave a button grown.
  - **Gamepad:** selection counts as hover.
  - **Reduced motion:** with the `ReducedHudMotion` player attribute set, values change
    without tweening.
- **Sounds:** `ui_hover` (pointer and gamepad only) and `ui_click` play through
  [SoundCues](SoundCues.md). A refused press plays `ui_error` and wiggles the button.
- **Hiding:** while `ClassMenuActive` or `LobbyQueueSelectionActive` is set on the player,
  the buttons shrink and the ScreenGui disables. When both clear, it pops back in.
  - [IndexController](../../src/lobby/client/Controllers/IndexController.luau) also
    toggles `LobbyHUD.Enabled` for the same menus, so the live value may be its hide
    rather than the artist's choice.
  - The authored `Enabled` is therefore read from `StarterGui.LobbyHUD`.
- **Invite:**
  1. `SocialService:CanSendGameInviteAsync`, then `PromptGameInvite` with an
     `ExperienceInviteOptions.PromptMessage` from config.
  2. If the check fails or returns false, the press is refused.
  3. Presses stay locked until `GameInvitePromptClosed` fires, or for
     `INVITE.BUSY_TIMEOUT_SECONDS`.
  4. Invites bring the friend into this lobby server.
- **Coins:** `CurrencyH.Holder.CoinsValueT` shows the player's saved Star Dust with
  thousands separators ("15,201"), or `...` until the profile loads.
  - The value is the `StarDust` player attribute, which `setSafeAttributes` in
    [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) refreshes on
    every `PublishSnapshot`. The server owns it, and the HUD only displays it.
  - A change counts up or down to the new value and pops the label through a
    `LobbyHUDCoinsScale` UIScale.
  - The first value, a rebind and reduced motion all snap instead.
  - Added on 2026-11-07 after the user said "Yes, wire coins".
- **Shop:** the Shop button and the coin + call
  [ShopLink](../../src/lobby/client/Modules/ShopLink.luau)`.Open` with the page in
  `LobbyHUDConfig.SHOP_PAGES` (`Featured` and `Coins`), the lobby shop's hookup from
  [lobby-shop](../specs/lobby-shop.md).
  - When no shop is listening, `Open` returns false and the press is refused with the
    error cue and wiggle.
  - Verified 2026-11-07 in lobby Studio Play with the shop session's `ShopController`:
    each button opened its page, with no console errors.
- **The "!" frames (2026-11-08):** `ShopBH`, `QuestBH` and `DailyBH` each have an
  `AlertF`, built in the lobby place by
  [add-lobbyhud-alerts](../../tools/ui/add-lobbyhud-alerts.luau) (human, chat:
  "Add the exclamation marks on the daily button … and permanently on the shop").
  - A red circle (#FF3B3B, navy stroke) with a white "!", 30% of the button, centred
    at (0.84, 0.16), in the shop's alert style. It starts hidden, with no UIScale.
  - Re-running the script replaces them. The place must be saved after it runs.
- **The Shop button's "!":** `SideButtons.ShopBH.AlertF` shows while
  `ShopLink.GetAlert()` is true. Since 2026-11-08 that's always
  (`ShopUIConfig.UI.HUD_ALERT_ALWAYS`). Before, it was an unbought Starter Pack or
  today's deal, while the player hasn't opened Featured this session.
  - The controller reads the alert at bind, then follows `ShopLink.OnAlertChanged`.
  - **Pulse:** while shown, it pulses 1 → 1.2 → 1 (0.3 s Back Out each way) every 1.6 s
    through a `LobbyHUDAlertScale` UIScale. A ±10° wiggle swaps sides each pulse.
  - **Reduced motion:** it stays still, and turning reduced motion on stops a running
    pulse.
  - **Config:** `LobbyHUDConfig.ALERT_PATHS.Shop` and `LobbyHUDConfig.ALERT` (shared
    motion).
  - **Optional:** a HUD without the frame still binds normally.
  - **Verified 2026-11-07** in lobby Play with a temporary `AlertF` added to `ShopBH`, only
    for that Play:
    - it showed on join;
    - it pulsed (scale up to about 1.22 with the Back overshoot, rotation −10.8°);
    - it hid with scale 1 and rotation 0 once the Shop button opened Featured.
- **The Quest button's "!":** `SideButtons.QuestBH.AlertF` shows while
  [QuestLink](../../src/lobby/client/Modules/QuestLink.luau)`.GetAlert()` is true, which
  means a daily quest is finished but unclaimed (docs/specs/lobby-quests.md).
  - It uses the same code and motion as the Shop "!", keyed by button. Each key has its
    own pulse token and tweens, with sources in `ALERT_SOURCES` and frames in
    `LobbyHUDConfig.ALERT_PATHS`.
  - The Quest button's press is wired by `QuestsController` through `SetHandler("Quest",
    ...)`.
  - Added 2026-11-08 at the quests session's request.
  - **(verify)** In Studio Play with a temporary `QuestBH.AlertF`: set the player attribute
    `StudioQuestsComplete` on the server to finish today's quests, and the "!" should show
    and pulse. Not run, because no Studio was connected.
- **The Daily button (2026-11-08):**
  - `DailyRewardsController` attaches through `SetHandler("Daily", ...)` to open the
    Daily Rewards screen ([LobbyDailyRewardSystem](LobbyDailyRewardSystem.md)).
  - Its "!" (`SideButtons.DailyBH.AlertF`, `ALERT_PATHS.Daily`) follows
    [DailyLink](../../src/lobby/client/Modules/DailyLink.luau): shown while today's claim
    waits.
- **Verified 2026-11-08** in lobby Studio Play with the new frames: the Shop and Daily
  "!" showed (a daily claim was waiting) and pulsed (scale up to 1.22, ±11°). The Quest
  "!" stayed hidden, with no quest finished.
- **`LobbyHUDController.SetHandler(key, handler)`:** attaches a screen to a button. Keys
  are the config keys `Shop`, `Quest`, `Daily`, `Coins` and `Settings`. The handler runs
  after the click cue and replaces any built-in handler for that key.

## Remotes and data

None. Invites are client-only Roblox APIs, and the controller saves nothing.

## Config

[LobbyHUDConfig](../../src/shared/Config/LobbyHUDConfig.luau) holds:
- `GUI_NAME` and the `BUTTONS` paths, plus the spin target and angle for each;
- `SCALE_NAME`;
- `MOTION`: scales, durations, easing, stagger, and the refuse wiggle;
- `COINS`: the label path, the attribute names, the loading text, and the count and pop
  timing;
- `INVITE`: the prompt message and the busy timeout.

The blocking attributes come from `GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE` and
`GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME`.

## Verification (2026-11-07, lobby place 92212675925524, Studio Play)

- All six buttons bound, and the entrance ended at scale 1.
- Mouse hover on Shop gave scale 1.06 and an icon at -8°. Mouse down on Invite gave 0.9,
  and release went back to the hover size.
- `ui_hover` and `ui_click` played on a real click.
- `CanSendGameInviteAsync` returned true in Studio. The Invite press opened a prompt: the
  next click was absorbed and `GameInvitePromptClosed` fired. The prompt itself didn't
  appear in MCP screen captures, so how it looks is **(verify)** in a real client.
- Setting `LobbyQueueSelectionActive`, and separately `ClassMenuActive`, hid the HUD
  (scale 0, Enabled false). Clearing it re-enabled the HUD and popped the buttons back in.
- Mouse down on Shop, dragged off and released over the world: the button went back to
  scale 1 with its icon level.
- No new console errors or warnings.
- **Coins**, with the attribute changed on the client only, so no saved data was touched:
  - the label showed `0` for the Studio account's real balance;
  - a change to 15201 counted through `7,394` and ended at `15,201`, with the pop
    settled back at 1;
  - `1,234,567` and a count down to `950` displayed correctly, and NaN showed `...`;
  - a replaced HUD showed `4,321` at once instead of the placeholder;
  - `ProfileReady` false showed `...`. Then `ProfileReady` true followed by `StarDust`
    (the server's order) snapped to `15,201` with no count.
- **Coin review fixes:**
  - The `ProfileReady` handler is deferred a frame. Without that, the server's order
    (ProfileReady just before StarDust) would make every join count up from a stale 0
    under Immediate signals.
  - The count can't show a negative number.
- **Not checked:** phone and tablet sizes, actual touch input, reduced motion, and
  sending a real invite to a friend.

## Known issues

- Since `LobbyHUD` ships in StarterGui, [IndexController](IndexSystem.md) no longer
  builds its own code HUD with the Index button. It warns "The place ships only one of
  LobbyHUD and IndexUI". The Index has no button until the artist adds `IndexB` (the
  Index's binding contract) or the controller looks for it elsewhere.
- Once IndexController binds (after `IndexB` and `IndexUI` exist), it disables the HUD at
  once when a menu opens, so the 0.12 s shrink won't be seen. One owner for
  `LobbyHUD.Enabled` would fix it.
- Quest, Daily and Settings now have screens: [LobbyQuestSystem](LobbyQuestSystem.md),
  [LobbyDailyRewardSystem](LobbyDailyRewardSystem.md) and
  [LobbySettings](LobbySettings.md) (2026-11-08).
- Whether the side buttons should hide while the shop is open is an open review question
  in the shop session's notes. If the human says yes, it belongs here, next to the class
  menu and party picker hide.

## The Index button (2026-11-21)

- **Asked** (human, chat): "there's no index button at the moment in the lobby. Add one."
- [LobbyIndexButton](../../src/lobby/client/UI/LobbyIndexButton.luau) copies the artist's
  `SideButtons.QuestBH` into `SideButtons.IndexBH` at the bottom of the column (the rows sort by
  child order, all LayoutOrder 0): the Index icon (`IndexConfig.UI.LAYOUT.ASSETS.INDEX_ICON`), the
  label "Index", the `DailyBH` tile (the icon is flat white and barely showed on the Quest tile's
  light orange), and the `AlertF` "!" moved into the button as `NewBadgeF` > `CountT` for the
  Index's NEW count. An `IndexBH` the artist adds later is used as it is.
- **Fit:** the column keeps its height and every side button shrinks to
  `IndexConfig.UI.HUD_BUTTON.ROW_SCALE` (0.8; 91 to 73 px at 1365 x 768). A full-size fifth button
  covered the coin counter, and 0.9 still overlapped it by 10 px; growing upward would reach the
  top bar on phones. Studio: the five buttons end at 507 px, the coins start at 522.
- This controller calls `Ensure` before binding and gives the button motion (`BUTTONS` key
  `Index`, a no-op handler); IndexController opens the Index on `Activated`.
- `LobbyHUD` has ResetOnSpawn on, so each copy gets the button again when it binds
  (`FITTED_ATTRIBUTE` stops a second fit on the same copy).
- **While the Index is open** the HUD steps aside, as for the class menu and party picker:
  IndexController sets `IndexConfig.UI.HUD_BUTTON.OPEN_ATTRIBUTE` (`LobbyIndexOpen`) on the local
  player, and it is in this controller's `BLOCKING_ATTRIBUTES`. Without it the side column showed
  through the Index's dim and the Settings gear overlapped the Index's Close button. Taps on the
  gear were already blocked by the dim (Studio click test, 2026-11-21).
- **Device check** (Studio device simulator, 2026-11-21): Galaxy A06 (705 x 339) and iPad Air
  (1178 x 819). The five buttons are clear of the coins on both, and the 1.3x Quests and Settings
  panels fit (Settings is the tallest, at 305 of 339 px on the phone).
- (verify) a colour Index icon to match the artist's set: needs a new image upload.

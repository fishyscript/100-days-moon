# HUD (new game HUD)

## Day clock (2026-11-05)

[HUDClock](../../src/client/UI/HUD/HUDClock.luau) counts down to the next day,
top left of `Main`: a small `NEXT DAY` title over an `m:ss` time, under the left
top `Line` and in line with the vitals bar. The human asked for it as item 1 of the
[release list](../qa/2026-11-05-release-list.md); see the
[spec](../specs/day-clock.md).
- **Clear of the top bar.** The Roblox buttons sit above that line, which
  [HUDResponsive](../../src/client/UI/HUD/HUDResponsive.luau) keeps below
  `GuiService.TopbarInset`. In a 1365x768 Play the top bar ended at y = 58 and the
  clock spanned y 82-136.
- **Style.** It copies the fonts and colors of the day counter's `T` and `DaysT`
  labels. In Studio neither label has a UIStroke, so neither does the clock. If
  the artist adds a `Main.DayClockH` frame with a `ClockT` label, that frame is
  used instead. A `DayClockH` without `ClockT` turns the clock off with one
  warning, rather than building a second frame with the same name.
- **Time source.** It counts from the server's `DayEndsAt` against
  `GetServerTimeNow`. It wakes once per shown second, or at the day-one reveal,
  never per frame. The time is clamped to the published `DayLengthSeconds`, and
  an end time more than `SKEW_SECONDS` past a day out is ignored. It holds at
  `0:00` until the next day starts, which is now a frame or so (see
  [DayCycle](DayCycle.md)).
- **Visibility.** It shows on the day counter's own reveal rule
  (`RunOpeningPresentationRules.ShouldShowDayCounter`) and only while a day is
  counting down. It registers the new `clock` group, which has the day group's
  stage rules and arrival slide. A separate group is needed because
  `applyVisibility` shows unregistered members of any registered group: sharing
  `day` would let the clock reveal `DaysHolder` before HUDDay registers it
  (review finding, 2026-11-05).
- **Motion.** The time bumps (`MOTION.CLOCK_TICK`) once per second in the last
  `FINAL_SECONDS`, except with reduced motion.
- **Phones.** On phones it takes the 1.3x scale with the vitals and hotbar
  (`RESPONSIVE.SCALED_PIECES`). HUDResponsive now drops the scale of a piece that
  leaves Main.
- **Tests.**
  - [run-clock-tests.mjs](../../tools/hud/run-clock-tests.mjs) runs 131 checks of
    the production module against the HUD engine doubles.
  - `DayClockRulesTests` (33) covers the pure rules.
  - The other HUD fixtures stub `HUDClock.Start`.
- **Studio.** Desktop 1365x768: it counted down, rolled over at 0:00, pulsed in
  the last 10 s, reset on `EndDay`, and logged no console errors. The human looked
  at it and said "Looks good" (chat, 2026-11-05). Phone and tablet rendering are
  (verify), because the device simulator wasn't switched.

## IsVisible (2026-11-02)

`HUDController.IsVisible()` returns `wholeVisible`, whether the gameplay HUD is
showing at all. World UI that follows the HUD reads it and listens to `Changed`,
instead of copying the HUD's hide conditions. The enemy health bars are the
first user. Sources: [controller](../../src/client/Controllers/HUDController.luau),
[EnemyHealthBarController](../../src/client/Controllers/EnemyHealthBarController.luau).

## Scheduled structure cleanup (2026-10-24)

`HUDVitals.structureChanged` coalesces rebinds with `task.delay(0, ...)`, retaining
its alive/generation guard. `HUDController` queues descendant removals in a reusable
module-level list and schedules one flush with `task.delay(0, flushRemovals)`;
the existing piece-state identity and detached-ancestry checks protect forgotten
pieces and descendants reattached before the flush. This avoids callbacks silently
dropped by `task.defer` at Roblox's re-entrancy cap: at depth 80 `task.defer` logs
"Maximum re-entrancy depth (80) exceeded" and never runs its callback, without throwing,
while `task.delay(0, ...)` and `task.spawn` still run (Studio client probe, 2026-10-24 bug
pass). Sources: [controller](../../src/client/Controllers/HUDController.luau),
[vitals](../../src/client/UI/HUD/HUDVitals.luau).

`HUDVitals.structureChanged` ignores anything inside the motion presentation proxy
(`HUDConfig.MOTION.PROXY_NAME`). HUDController clones `Fill`/`SlotNumberT` into that proxy
under each vital whenever the piece registers, so counting it as a structure change
rebinds, re-registers and rebuilds the proxy endlessly. Studio measured 579 proxy rebuilds
in 2 s with the vitals stuck mid-fade. The old `task.defer` latch had been hiding the loop by
freezing vitals rebinds after 80 rounds. With the guard, a Studio Play session showed zero
Bars descendant churn, visible vitals during a raid, and no re-entrancy errors in the
console. Source: [vitals](../../src/client/UI/HUD/HUDVitals.luau),
[vitals runner](../../tools/hud/run-vitals-tests.mjs) ("Motion presentation proxies rebuilt vitals").

Offline regressions replace `task.defer` with a silent-drop double and check vitals
rebinding, coalesced descendant cleanup, restored motion/input state, same-frame
reattachment and stale-owner safety. All twelve HUD runners pass; vitals reports
1008 checks and motion reports 98 assertions. The vitals silent-drop regression also
fails against the original `HEAD` module, with unrelated initial CoreGui assertions
skipped because `HEAD` predates the health-bar fix in the same pass.
Sources: [vitals runner](../../tools/hud/run-vitals-tests.mjs),
[motion tests](../../tools/hud/motion-tests.luau). Desktop was checked in Studio at
1365x768. Phone and tablet rendering remain (verify).

Generator world-panel presentation is documented in [ShieldGenerator: Status panel restyle (2026-10-19)](ShieldGenerator.md#status-panel-restyle-2026-10-19); its code-built view and style config are owned by [GeneratorStatusPanel](../../src/client/UI/GeneratorStatusPanel.luau) and `GameConfig.HUD.GENERATOR_BILLBOARD.STYLE`.

## Phone fit (2026-10-24)

[HUDResponsive](../../src/client/UI/HUD/HUDResponsive.luau) starts first in
`HUDController.Init`, so Main is fitted before the views measure it. It adds a
`HUDResponsiveScale` UIScale to `HotBar` and `Bars`, set to
`GameConfig.HUD.PHONE_HUD_SCALE` (1.3; the two touch at about 1.37) when the
short side is at most `PHONE_MAX_SHORT_SIDE_PIXELS`. It also resizes Main so
its top band clears the Roblox top bar, and sets the HUD's
`SafeAreaCompatibility` to `None` while bound. All of it is restored on unbind.
[HUDPanels](../../src/client/UI/HUD/HUDPanels.luau) gives `SettingsF` and
`GuideF` a pixel height floor (`MIN_HEIGHT_PIXELS`, capped at
`MAX_HEIGHT_SCALE`). [HUDHotbar](../../src/client/UI/HUD/HUDHotbar.luau) hides
slot numbers on touch and restores authored visibility on keyboard and gamepad.
Tests: [run-responsive-tests.mjs](../../tools/hud/run-responsive-tests.mjs),
[panels](../../tools/hud/panels-tests.luau),
[hotbar](../../tools/hud/hotbar-tests.luau). Phone and tablet rendering remain
(verify). `SafeAreaCompatibility` applies to the whole ScreenGui, so also check
that no other full-screen child of the HUD loses its notch extension (verify).

## Readability pass (2026-10-19)

Human request: bigger notifications that don't vanish in a burst (after the
first raid), bigger left hints on PC, a pickup prompt, a new-style center
marker, item name display and info card, and slower hunger.

- **Notifications.**
  - Pills draw at `NOTIFICATIONS.SIZE.SCALE` (1.75x the artist's size) and
    never under `MIN_HEIGHT_PIXELS` (27). Size history, all on 2026-10-19:
    - the readability pass set 1.4x and 22 px (a phone pill had been about
      8 px)
    - the human asked for 1.5x that, so 2.1x and 33 px
    - then said "now the notifications are too big", so it settled halfway
      at 1.75x and 27 px

    A 1202×641 desktop pill is 27 px tall.
  - The dot waits for the message to finish typing, then bounces in from its
    center: a UIScale tween, 0.4 s Bounce Out (`MOTION.NOTIFICATION_DOT`).
    The human asked for this because the dot used to pop in before the text
    finished. A retyped message hides the dot until it is typed again. An
    instant Update or reduced motion shows the dot right away. A Problem
    dot's blink waits for the pop to land.
  - Long messages may widen to `FIT.MAX_WIDTH_SCALE` (0.8) of the screen.
  - The queue rules are in "Notifications (step 5)" below.

  Sources: [view](../../src/client/UI/HUD/HUDNotificationView.luau),
  [store](../../src/shared/UI/HUDNotifications.luau).
- **Left hints.** 1.5x on PC; see "Hints (step 6)".
- **Center marker, item tag and info card.** These are in
  [HelmetPresentation](HelmetPresentation.md#aim-marker-item-tag-and-info-card-2026-10-19).
- **Studio check (Claude, 2026-10-19):** desktop 1202×641 and iPhone 17 Pro
  750×382. Covered:
  - the pickaxe tag and prompt
  - the info card
  - the idle dot
  - notification and hint sizes

  No console errors from these modules.

## End-of-run results (2026-10-18)

- `HUDController.Init` starts `HUDResults`. The controller keeps ownership of
  `Main.Visible` and `HUD.Enabled`: `SetResultsVisible` allows the results siblings
  to render while Main and its groups stay hidden. Hiding results restores normal
  stage/cinematic/crafting gates. Sources:
  [controller](../../src/client/Controllers/HUDController.luau),
  [view](../../src/client/UI/HUD/HUDResults.luau).
- `FoundationUIClient` remains the only `RunRecapSnapshot` listener and retains
  uint16 revision validation. Accepted game snapshots feed `RunRecapStore`;
  `RequestReady` is the only ready sender and latches before sending. Snapshot
  revisions, view rebinds and repeated activation cannot send a second ready.
  Hidden, owner cleanup and a terminal-to-new-run transition reset the store;
  `recapVisible` blockers and `HUDRunRecapVisible` remain. Sources:
  [owner](../../src/shared/UI/Foundation/FoundationUIClient.luau),
  [store](../../src/shared/UI/Foundation/RunRecapStore.luau),
  [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau).
- The view binds the artist's `ResultsDimF`, `ResultBannerF`, and `ResultsF`
  siblings. Won/Lost starts the two-second banner; early snapshots wait for
  RunState. The panel then displays five template-cloned stats, save/retry/ready/
  waiting labels, party-only ready counts, and inline retry status. Its button
  uses `Activated` and sends through the store. Countdown uses server time with
  a one-second timer, rounded up and clamped to zero. Source:
  [view](../../src/client/UI/HUD/HUDResults.luau).
- Once the panel shows, the view calls `CameraModeController.SetResultsOpen(true)`
  to free the mouse; it releases on hide and cleanup. A won run is still in
  first person, and Studio Play showed `MouseBehavior.LockCenter` under the
  panel before this (Claude, 2026-10-18). The claim is separate from
  `SetHudPanelOpen`, because HUDPanels closes its panels when results hide Main,
  and that call must not re-lock the cursor. Sources:
  [view](../../src/client/UI/HUD/HUDResults.luau),
  [camera](../../src/client/Controllers/CameraModeController.luau),
  [cursor test](../../tools/hud/hints-legacy-tests.luau).
- `HUDConfig.RESULTS` contains names, copy, colors, sizes, marks and countdown/
  banner timing. `MOTION.RESULTS_DIM`, `RESULTS_BANNER_OUT`, `RESULTS_PANEL`, and
  `RESULTS_ROW` drive the dim fade, banner exit, Back Out panel and staggered rows.
  Reduced motion settles animations immediately; the banner reading hold remains
  two seconds. Height is `max(0.55*vh, min(340, 0.9*vh))`: 594/422.4/340 px at
  desktop/tablet/phone reference sizes. `vh` is the HUD ScreenGui's height, the
  same box the size is written against. The camera viewport can read 1×1 at
  startup. Text constraints have an 11 px minimum. Every stat row is capped at
  `RESULTS.ROW_TEXT_SCALE` (0.049) × panel height, so all rows match. With
  TextScaled alone, only "Astronauts Rescued" shrank. The longest label fits up
  to about 0.052 × panel height (measured on the iPhone 17 Pro simulator).
  Sources: [config](../../src/shared/Config/HUDConfig.luau),
  [view](../../src/client/UI/HUD/HUDResults.luau),
  [approved spec](../specs/end-of-run-results.md).
- The game React recap, old `VisualSystem.ShowResult`, `MoonRuntime.Result`,
  result layout and unused Foundation recap sizing are removed. Survival's
  binding tolerates and hides the retired `GameHUD.ResultOverlay`. Claude
  removed that Studio instance on 2026-10-18; it's gone for good once the
  place is saved. The shared lobby renderer is named
  `MoonViews.PendingRecap`; its reveal helper and behavior are retained. Sources:
  [SurvivalHUDController](../../src/client/Controllers/SurvivalHUDController.luau),
  [VisualSystem](../../src/client/UI/VisualSystem.luau),
  [MoonRuntime](../../src/client/UI/MoonRuntime.luau),
  [FoundationConfig](../../src/shared/Config/FoundationConfig.luau),
  [MoonViews](../../src/shared/UI/Foundation/MoonViews.luau).
- Offline results and the required regression suites are recorded in the
  [QA report](../qa/end-of-run-results-2026-10-18.md).
- The visor reticle hides once `RunState` is Won or Lost. In a won run it sat
  at screen center over the stats; hiding it also gives desktop players the
  system pointer for Return to Lobby. Source:
  [HelmetVisorHUDController](../../src/client/Controllers/HelmetVisorHUDController.luau).
- Claude's Studio playtest checked desktop, iPad 6th gen and iPhone 17 Pro.
  Covered:
  - Lost and Won, banner then panel, with Main hidden
  - Saving, Retrying, Ready (party) and Waiting
  - two clicks send one `RunRecapReady`
  - row text the same size on every row
  - smallest phone text 12 px

  Not covered in Studio:
  - a real touch tap (the simulator ignores MCP mouse events; nothing Active
    covers the button)
  - live return and teleport

  The artist's arrows, row and close bar art load. An earlier "never loads"
  reading came from a stale Studio session, and a restart cleared it. Source:
  [QA report](../qa/end-of-run-results-2026-10-18.md#studio-playtest-claude).

## Touch action templates (2026-10-18)

- Game touch actions clone `HUD.TouchButtonTemplate` children into their existing
  buttons. `Back`, `Fill`, `Icon`, and `T` retain the artist's layout; labels use
  Title Case with 15/11 primary/secondary caps. Ready, NotReady, Blocked, Pressed
  and Sprint On use `HUDConfig.TOUCH_BUTTONS`; timing uses
  `MOTION.TOUCH_BUTTON_COLOR` and `MOTION.TOUCH_BUTTON_SCALE`. Sources:
  [approved spec](../specs/touch-action-buttons.md),
  [button view](../../src/client/UI/MobileActionButton.luau),
  [config](../../src/shared/Config/HUDConfig.luau).
- `TouchActionPresentation` returns action label, display label, state and
  optional reason. `HUDNotificationSources.TouchAction` emits touch-only Problem
  notices once per source/reason change. Upgrade advisories keep Pick Up ready;
  refusals display Blocked while preserving the original action handler. Sources:
  [presentation](../../src/shared/UI/TouchActionPresentation.luau),
  [notification source](../../src/shared/UI/HUDNotificationSources.luau),
  [interaction controller](../../src/client/Controllers/InteractionController.luau).
- Game-only `TouchJumpController` clones `HUD.JumpButtonTemplate` into GameHUD,
  follows the native jump rectangle/visibility, and suppresses native image and
  input without changing native `Visible`. Missing action templates fall back to
  text; missing Jump templates leave native Jump usable. Sources:
  [Jump controller](../../src/client/Controllers/TouchJumpController.luau),
  [button view](../../src/client/UI/MobileActionButton.luau).
- Offline coverage and the manual phone/tablet acceptance boundary are recorded
  in [the touch implementation report](../qa/touch-action-buttons-2026-10-18.md).
  Native touch layout, input interception and jump feel remain (verify); Studio
  was excluded by the implementation brief.
- **Held Jump fix (2026-11-14, chat: "the jump button isn't working on mobile").**
  The custom Jump held its jump by writing `Humanoid.Jump` on Heartbeat and
  PreSimulation. Roblox's ControlModule rewrites `Humanoid.Jump` at
  `RenderPriority.Input` every render step (it is the hidden native button's state),
  and the Humanoid reads it before PreSimulation, so those writes never jumped.
  A Studio check on the game place showed:
  - Heartbeat and PreSimulation writes: 0 studs of lift;
  - writes bound with `BindToRenderStep` at Input + 1, on PreRender or on
    PreAnimation: 7.49 studs.

  The hold now binds `TOUCH_BUTTONS.JUMP.HOLD_RENDER_STEP_NAME` at Input +
  `HOLD_RENDER_PRIORITY_OFFSET` and unbinds it on every stop path.
  [Tests](../../tools/hud/touch-jump-tests.luau): 79 checks. A press on a real
  phone remains (verify): Studio's touch emulation can't be driven over MCP.

## Purpose

Owns the artist's Studio-authored `StarterGui.HUD` at runtime
(`PlayerGui.HUD`). It decides which pieces of the new HUD may show, based on
the run's opening stage, and hides gameplay HUD content during cinematics, the
crafting menu and the end of a run. The results siblings have a separate
visibility allowance described above. Spec:
[specs/new-game-hud.md](../specs/new-game-hud.md).

## Code

- [HUDController](../../src/client/Controllers/HUDController.luau): finds
  `PlayerGui.HUD`, computes the stage and hide conditions, and exposes
  `GetRoot`, `GetStage`, `IsGroupVisible`, `RegisterPiece(group, piece)` and
  a `Changed` event for the view modules added in later build steps. A
  piece stays hidden until a view registers it, so the artist's placeholder
  content never shows. The 4 decorative `Main.Line` images, hotbar and
  vitals, day counter, notifications, hints and panels are wired (build steps 1–7),
  along with the crewmates view (step 10).
- [HUDHotbar](../../src/client/UI/HUD/HUDHotbar.luau): started by
  `HUDController.Init`, with the controller passed in to avoid a circular
  require. Binds the artist's `Main.HotBar` slots, hides `ItemIcon`, and
  hosts existing `HotbarItemPreview` views on each `SlotButton`. Reads the
  selected/unselected colors and transparencies from Slot1/Slot2 before
  rendering. `SlotNumberT` stays above the preview. Runtime helper labels
  are siblings under `Main`, outside the hotbar's `UIListLayout`.
- [HUDConfig](../../src/shared/Config/HUDConfig.luau): names, attributes,
  stage → visible groups, spectating and crafting-output group lists, and
  `LEGACY_ENABLED` flags for the old HUD pieces.
- `HUD` itself is not in Rojo (`StarterGui` keeps unknown instances,
  `default.project.json:486`). A copy for history is in
  [assets/ui/HUD.rbxm](../../assets/ui/HUD.rbxm) (saved 2026-10-18 from
  Studio).

## Stages and hide conditions

| Stage | When | Groups allowed |
|---|---|---|
| Opening | `Workspace.RunOpeningPhase` Blackout / CollectPickaxes / FirstContact | hotbar, notifications, drop, itemName |
| RestorePower | RestoreGenerator | + vitals |
| Full | NormalRun, or no phase and `GeneratorMarker.StartupPowerRestored` (same fallback as `RunOpeningPresentationRules.ShouldShowOperationalHud`) | + day, crewmates, hints, buttons, lines |

On top of that:
- **Spectating:** `RunParticipant == true` and `IsAlive ~= true`. Hides
  the hotbar, vitals, hints, drop and itemName groups.
- **Gameplay Main hidden** while any of these hold (the results siblings can
  keep the ScreenGui enabled through `SetResultsVisible`):
  - a cinematic is active: `Workspace.RaidCinematicActive`, or player
    `RaidCutsceneActive` / `GeneratorConstructionCameraActive`;
  - the crafting menu is open: `CraftingActive` or
    `CraftingPresentationActive`, unless `CraftingOutputInteractionActive`
    is set, in which case only the hotbar, notifications and hints show;
  - the run has ended: `RunState` is Won/Lost, or player
    `HUDRunRecapVisible`, which `FoundationUIClient` sets while the recap
    shows.

`CraftingFlowController` leaves `HUD` out of its layer suppression and
restore; HUDController owns `HUD.Enabled` (`isManagedHudLayer`).

## Hotbar data and lifecycle (step 2)

Source: [HUDHotbar](../../src/client/UI/HUD/HUDHotbar.luau),
[HotbarController](../../src/client/Controllers/HotbarController.luau), and
[HUDConfig.HOTBAR](../../src/shared/Config/HUDConfig.luau).

- `HotbarSlot{n}ItemType` supplies each preview; empty slots have none.
  `EquippedSlot` selects the authored style. Detail/caption wait until
  `EquippedItemType` matches the occupied slot, avoiding partial-replication
  captions. Touch/click `Activated` uses `HotbarController.RequestEquip`;
  number keys remain in the old controller, with its existing locks.
- The selected storage slot shows `SackCount/SackCapacity`, validated using
  `UpgradeCatalog` and `GameConfig.LOADOUT.STORAGE_SLOT`. A selected ranged
  weapon uses the same label for rounded charge/max-charge percent, with
  the existing catalog fallback. Geometry updates on size/position signals;
  when there is insufficient room below, the detail overlaps the slot's
  bottom edge using `HUDConfig.HOTBAR.DETAIL` values.
- The item-name label copies the drop hint's text style and sits above
  `Main.BottomDropH`. It uses the shared display-name rules, including the
  emergency knife name, shown in Title Case through
  [TitleCase](../../src/shared/Modules/TitleCase.luau) ("Energy Rifle"),
  and hides after `GameConfig.LOADOUT.PRESENTATION.NAME_HOLD_SECONDS`. No
  tweens yet.
- The view only rebinds when the hotbar's or drop hint's own artist pieces
  are added or removed under `Main`, so other views cloning rows that
  reuse names like `T` or `Drop` don't rebuild the previews.
- `HotbarController` exposes `RequestEquip`, `IsInputLocked`,
  `GetSlotItemType`, `GetItemDisplayName`, `GetSlotDetail`, and `Changed`.
  The event reuses its attribute and preview-source subscriptions, so late
  tool/preview replication refreshes the new view too.
- Optional labels register only while needed; unregistering prevents a
  later root visibility refresh from resurrecting an expired caption.
  Root/structure replacement disconnects bindings, destroys previews and
  helper labels, restores captured artist properties, and invalidates
  delayed work. `HUDHotbar.Start` also returns a cleanup function.

## Item icons (2026-10-18)

- Hotbar slots show flat white item icons in the artist's `ItemIcon`
  (`HUDConfig.HOTBAR.ITEM_ICONS`, keyed by loadout item type). The 3D
  `HotbarItemPreview` is now only a fallback for item types without an
  icon. This followed human feedback that the 3D renders looked bad. The
  preview-pop motion targets whichever of the two is showing.
- The icons are drawn by [item_icons.py](../../tools/ui/item_icons.py)
  (standard-library Python). Sources and a contact sheet are in
  [assets/ui/icons](../../assets/ui/icons). The style follows the artist's
  heart, apple, gear and guide icons: solid white silhouettes with
  cut-out details. A soft dark outline keeps them readable on the white
  selected-slot squiggle. Tiers are shown as pips (T2–T4 pickaxes, T1–T3
  bracelets).
- Covers all 9 `LoadoutItemType`s (`src/shared/Modules/GameTypes.luau:65`):
  Pickaxe, LunarTechPickaxeT2–T4, LunarBraceletT1–T3, SpaceKnife,
  EnergyRifle. Uploaded through Studio's `upload_image`. The first,
  outline-less upload (9 assets) is unused.
- The under-slot count/charge label registers with `arrivalOwnedByView`.
  Without it, the step-11 controller arrival slid it to the screen's
  top-left corner.
- Checked in Studio Play at desktop size (2026-10-18). All 5 slots showed
  their icons, the selected bracelet read on the white slot, and "2/5"
  sat under slot 2. Still (verify): phone and tablet size. The count
  label overlaps the bracelet's tier pips slightly.

## Colour item icons (2026-11-15)

Asked for in chat on 2026-11-15 ("I want the icons on the hotbar too"), after the fabricator v3
menu got its colour icons.
- `HUDConfig.HOTBAR.ITEM_ICONS` is now the colour set from
  [color_icons.mjs](../../tools/ui/color_icons.mjs) (`assets/ui/icons/color/png/`). It covers:
  - the hotbar items: a new plain starter pickaxe, Lunar Tech pickaxes T2–T4, bracelets T1–T3,
    the knife and the rifle;
  - the battery;
  - the fabricator-only upgrades and the Repair Hammer.

  The fabricator menu reads the same table, so there is one list of item icon IDs.
- The artist's `ItemIcon` is white (`ImageColor3` 1, 1, 1; read from `StarterGui.HUD.Main.HotBar`
  in the game place, 2026-11-15) and the hotbar never tints it, only the slot button. So the
  colours show as drawn on both slot states.
- The touch action buttons (Mine, Strike, Swing, Fire, Store) still use the flat white icons,
  `HOTBAR.FLAT_ITEM_ICONS`, because they tint them.
- **Tests:** `run-hotbar-tests.mjs` (646) and `run-touch-buttons-tests.mjs`, which now checks that
  the two sets differ.
- **Studio:** slot 1 showed the colour starter pickaxe, loaded (2026-11-15). Not checked: every
  tier on a phone.

## Vitals (step 3)

Source: [HUDVitals](../../src/client/UI/HUD/HUDVitals.luau),
[HUDConfig.VITALS](../../src/shared/Config/HUDConfig.luau), and
[VitalsHUDController](../../src/client/Controllers/VitalsHUDController.luau).

- `HUDController.Init` starts `HUDVitals` with the controller passed in.
  It registers `Main.Bars` as `vitals`, using the existing RestorePower /
  Full and spectating gates.
- Local Humanoid `Health / MaxHealth` drives `HealthH.Fill`; player
  `Hunger / MaxHunger` drives `HungerH.Fill`. Only authored Y size scales.
  `Oxygen / MaxOxygen` drives `OxygenH.Fill` X size; its position preserves
  the authored left edge and anchor. `OxygenH.SlotNumberT` displays the
  floored raw oxygen value, including larger tanks.
- Ratios clamp to 0–1. Missing or invalid values fall back to full;
  missing attribute maxima use `GameConfig` defaults. A missing Humanoid
  or nonpositive maximum also uses a full-safe ratio.
- Strictly below the configured thresholds (health 0.25, hunger 0.2,
  oxygen 0.25), the fill uses a steady `LOW_COLOR` tint at
  `LOW_TINT_ALPHA`. Each fill publishes `HUDVitalIsLow` for the step-11
  pulse. Recovery restores its captured color. There are no new tweens
  or frame loops.
- Character and Humanoid replacement, root replacement and relevant
  `Bars` structure changes rebind through events. Unbind restores captured
  fill properties, the oxygen label and the low-state attribute, disconnects
  bindings and invalidates queued work. `Start` returns cleanup.
- Offline coverage: [run-vitals-tests.mjs](../../tools/hud/run-vitals-tests.mjs).
  Checked in Studio Play at desktop size (2026-10-18). With client-side
  test values in the Restore Power stage: hunger filled from the bottom,
  oxygen drained toward the left with a red low tint and the raw number
  "18", and the old dials were hidden. Phone and tablet fit is (verify).

## Day counter (step 4)

Source: [HUDDay](../../src/client/UI/HUD/HUDDay.luau),
[HUDConfig.DAY](../../src/shared/Config/HUDConfig.luau),
[RunOpeningPresentationRules](../../src/shared/Modules/RunOpeningPresentationRules.luau),
and [SurvivalHUDController](../../src/client/Controllers/SurvivalHUDController.luau).

- `HUDController.Init` starts `HUDDay` with the controller passed in.
  `Main.DaysHolder.DaysT` displays `Workspace.CurrentDay` with the configured
  `%03d` format, using Survival's floor/clamp and missing-day fallback.
  The artist's `T`, layout and styling stay intact. `renderNumber` is the
  boundary for the step-11 digit roll; no motion is added in step 4.
- `DaysHolder` registers as `day` only while `ShouldShowDayCounter` passes.
  Its exact inputs are Workspace `RUN_OPENING.ATTRIBUTES.PHASE` and
  `DAY_ONE_REVISION`, local-player `ONBOARDING_PRESENTATION` completion
  revision/time attributes, `Workspace:GetServerTimeNow()`, and the normalized
  current day. Day one requires `NormalRun`, a positive matching revision
  and the configured delay after completion; later days require `NormalRun`.
  The controller still applies Full-stage and whole-HUD visibility rules.
- Attribute changes refresh the gate. A cancellable, revision-guarded
  `task.delay` rechecks the remaining completion delay once, including a
  bind partway through the delay. Root/artist-part replacement and cleanup
  disconnect listeners, invalidate queued work, unregister the group and
  restore captured `DaysT.Text`. Unrelated descendants do not rebuild it.
- With the legacy transition disabled, Survival immediately records the
  local day-one completion time/revision without waiting for animation or
  Foundation notice blockers. The disabled old counter acknowledges its
  reveal revision when the day-one gate passes. Both named old instances
  remain hidden in the tree; server day/raid timing is unchanged.
- Offline coverage: [run-day-tests.mjs](../../tools/hud/run-day-tests.mjs),
  including the existing day-order harness's disabled-transition checks.
  Checked in Studio Play at desktop size (2026-10-18). With client-side
  `CurrentDay` 12 and NormalRun, "DAY 012" showed between the top lines,
  and the old day panel and `DayTransition` stayed hidden. Phone and tablet
  fit is (verify).
- The old transition's "RESCUE BONUS" line showed `+1 DAY` / `+N DAYS`
  when the day jumped by more than one while `RescuedAstronautCount` was
  positive. That copy is handled in step 5 (notifications).

## Notifications (step 5)

Sources: [approved spec](../specs/new-game-hud.md#notifications),
[HUDNotifications](../../src/shared/UI/HUDNotifications.luau),
[HUDNotificationView](../../src/client/UI/HUD/HUDNotificationView.luau),
[HUDNotificationSources](../../src/shared/UI/HUDNotificationSources.luau), and
[HUDConfig.NOTIFICATIONS](../../src/shared/Config/HUDConfig.luau).

- `HUDController.Init` starts the view, which registers `Main.Notifications`
  as `notifications` and clones the artist's hidden `Bck` template. Newest
  rows use the lowest `LayoutOrder`; the existing layout's sort order is
  captured and restored on unbind. `TaskT` receives the full string once,
  then scheduled tasks advance `MaxVisibleGraphemes` at 40 characters/second.
  `ReducedHudMotion` reveals all text immediately. Tip/Good preserve the
  captured dot color; Problem uses the configured RGB 255/75/75. Fade,
  slide, blink and bump motion remain step 11.
- `Show(key, text, kind, seconds?)` refreshes/replaces a key; equal text
  refreshes its timer without restarting typing. Omitting seconds makes it
  persistent. `Update(key, text)` swaps persistent text without typing;
  `Clear(key)` removes it. Three rows show at most. Persistent records fill
  newest first, but leave one row for timed notices whenever any are waiting.
  Timed notices queue instead of evicting each other (2026-10-19). A timed
  notice's clock starts when it first shows and pauses while the HUD is
  hidden. It stays at least as long as it takes to type in and read
  (`NOTIFICATIONS.READ`). Problems go ahead of waiting tips and good news.
  Past `MAX_WAITING` waiting tips, the oldest is dropped. Lobby calls are
  no-ops.
- Root/template/layout replacement disconnects the old binding, cancels
  typing, destroys clones and restores captured layout properties. The
  logical queue survives root replacement. Existing controller rules keep
  notifications allowed while spectating and holding crafted output.
- [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau)
  publishes the `objective` key from cue IDs, with the opening-phase copy
  as fallback; absent objectives clear it. World Highlight, EdgeChevron and
  InteractPulse remain. [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau)
  owns the persistent `raid` count (`Update` after first show), raid-clear,
  training completion variants, opening knife/recovery, generator rejection
  and refined-material delivery. Its existing refined-material binder feeds
  both consumers from the same merged deltas and four-second spacing.
- Controller sources map existing codes/attributes through
  `HUDNotificationSources`: [Astronaut](../../src/client/Controllers/AstronautController.luau)
  rescue codes, [Hotbar](../../src/client/Controllers/HotbarController.luau)
  bracelet reasons, [Interaction](../../src/client/Controllers/InteractionController.luau)
  drag reasons, [MiningPresentation](../../src/client/Controllers/MiningPresentationController.luau)
  accepted-hit discovery, [Vitals](../../src/client/Controllers/VitalsHUDController.luau)
  oxygen hints, [RevealBoundary](../../src/client/Controllers/RevealBoundaryController.luau)
  edge state and [Survival](../../src/client/Controllers/SurvivalHUDController.luau)
  rescue day bonuses. The startup boundary pickaxe variant and astronaut's
  duplicate bracelet-full feedback are dropped. Accepted carries no longer
  publish `CARRYING` notices; refusal attribute publication remains.
- All new copy lives in `HUDConfig.NOTIFICATIONS.COPY`; dynamic material
  names use [TitleCase](../../src/shared/Modules/TitleCase.luau). Good/Problem
  default to 3.5 seconds, oxygen hints to 6 seconds, generator refusals to
  2 seconds. Bracelet progress uses the existing configured coal cost (3),
  rather than the spec's illustrative `3/5`. Old `GameConfig` and
  `FoundationConfig` strings remain unchanged.
- Map expansion uses a finite increase in the replicated generator
  `ExplorationRadius`, with initial/replacement baselines silent; preparation
  hints do not announce expansion. `FoundationApp` keeps the old hint
  subscription for its queue and rebinds map/marker replacements. The
  existing publication is in
  [MapRevealSystem](../../src/server/Systems/MapRevealSystem.luau); no server
  change is required.
- Offline coverage: [run-notification-tests.mjs](../../tools/hud/run-notification-tests.mjs),
  plus the existing onboarding and HUD suites. The new tests execute the
  production queue/view and source mappings with engine doubles; owner
  tests cover old visual gates and draining busy/completion timers.
- Pill width: the artist's `Bck` is sized for short tips, so each clone is
  widened to fit its message. The text is measured with
  `TextService:GetTextBoundsAsync` at the label's height. The pill and
  `TaskT` grow, while `MarkH`'s share shrinks so the dot keeps its size.
  Width is capped at `NOTIFICATIONS.FIT.MAX_WIDTH_SCALE` of the HUD, and
  rows are refit when the screen size changes.
- Checked in Studio Play at desktop size (2026-10-18). The objective tip
  "Collect a Pickaxe!" showed with the green dot and the old strip was
  hidden with its busy flag clear. A generator refusal showed red, typed
  out, and fit on one line at full size (`TextFits`). Phone and tablet fit,
  and live gameplay timing for each source, are (verify).
- Step cards (2026-11-08, tutorial overhaul Part 1): `HUDNotifications.Show`
  takes a fifth `spotlight` argument, and notices carry it (`Update` clears
  it). For a spotlight notice, once per text revision, the view pops a copy
  of the pill (`NOTIFICATIONS.SPOTLIGHT.GHOST_NAME`) on the HUD root at the
  screen centre. It holds it, glides it into the row's slot, then shows the
  row with its full text. Details:
  - The copy is cloned from the artist's template, not from the entering
    row, so it has its authored transparencies.
  - It is registered as a `notifications` piece, so the controller neither
    hides it as a stray child of `Main` nor leaves it up when the group hides.
  - Its pop is clamped to `SPOTLIGHT.MAX_WIDTH_SCALE` of the HUD.
  - The row stays hidden while the copy is up. New pills wait until it lands,
    and `HUDNotifications.SetHold` keeps their clocks from running meanwhile.
  - Reduced motion skips the copy.

  Only the tutorial's opening steps use this; see
  [FoundationUIController](FoundationUIController.md#tutorial-overhaul-part-1-2026-11-08).
- Lesson payoffs (2026-11-08, tutorial overhaul Part 2): the Day 1 lessons pop
  their cards and a timed "lesson-payoff" notice through the same spotlight.
  [GuidancePayoffs](../../src/shared/UI/GuidancePayoffs.luau) fires each payoff
  id; [HUDHotbar](../../src/client/UI/HUD/HUDHotbar.luau) bumps the storage slot
  (`LOADOUT.STORAGE_SLOT`) for `StoreOre`, and
  [HUDVitals](../../src/client/UI/HUD/HUDVitals.luau) flashes the oxygen fill in
  the tutorial colour and bumps its icon for the air payoffs
  (`DAY_ONE_LESSONS.BRACELET_SLOT_PAYOFFS` and `OXYGEN_BAR_PAYOFFS`). Both use
  the `ATTENTION` motion preset, skip reduced motion, and leave a low oxygen bar
  alone. See
  [FoundationUIController](FoundationUIController.md#tutorial-overhaul-part-2-2026-11-08).

## Hints (step 6)

Sources: [approved spec](../specs/new-game-hud.md#key-hints-and-drop-hint),
[HUDHints](../../src/client/UI/HUD/HUDHints.luau),
[HUDConfig.HINTS](../../src/shared/Config/HUDConfig.luau),
[DropHintRules](../../src/shared/Modules/DropHintRules.luau), and
[CameraModeController](../../src/client/Controllers/CameraModeController.luau).

- `HUDController.Init` starts `HUDHints`. It binds the four authored
  `Main.Shortcuts.Bck.T` rows in layout order and `Main.BottomDropH.Drop.T`,
  registering their holders as `hints` and `drop` only when eligible.
  The controller retains its stage, spectating, cinematic and crafting
  gates. The view changes text and holder visibility only; the step-2
  item-name label and drop-holder geometry stay intact.
- The four shortcut rows draw at `HINTS.ROW_SCALE` (1.5x) the artist's
  size, since they only show for keyboard players and read small on PC
  (2026-10-19). The rows' sizes are restored on unbind.
- Shortcut and drop text use config key names and Title Case labels.
  Cursor toggling and its hint share `GameConfig.CAMERA.CURSOR_TOGGLE_KEY_CODE`;
  store/eat/drop use their existing gameplay keys. `HUDConfig.GUIDE_KEY_CODE`
  supplies the Guide hint and the step-7 panel binding.
  `CameraModeController.IsCursorUnlocked()` and `CursorStateChanged` drive
  the Lock Cursor / Unlock Cursor copy.
- `DropHintRules` is the shared pure rule used by the new view and
  [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau): an
  active, alive participant outside crafting gets Drop Last for a selected
  storage bracelet with contents, otherwise Drop Item for an equipped
  droppable ground-tool definition. Empty/non-droppable states hide it.
  Preferred input, with last-input fallback, classifies keyboard/mouse,
  touch and gamepad identically for both consumers. New hints show only for
  keyboard/mouse; input, cursor and attribute events refresh them without
  a frame loop.
- Root/artist-part replacement restores captured text and removes old
  registrations/listeners. `Start` returns cleanup and invalidates deferred
  work so a stale root cannot become visible again.
- Offline coverage: [run-hints-tests.mjs](../../tools/hud/run-hints-tests.mjs).
- The invisible stand-in cursor button is visible only when a pointer is
  the preferred input, so it never sits over touch controls.
- Checked in Studio Play at desktop size (2026-10-18). The four rows read
  `[V] Unlock Cursor`, `[F] Store`, `[E] Eat`, `[G] Guide`. Pressing V
  flipped the first row to `[V] Lock Cursor`, set `MouseBehavior.Default`
  and turned on the stand-in button's `Modal`. The system mouse icon stays
  off by design, because the game draws its own cursor
  (`customCursorVisible`). The old cursor button and desktop prompts were
  hidden. Still (verify): phone/tablet hiding on a real touch device, and
  the drop hint with a real held item.
- The cursor row reads `[V/MMB] Unlock Cursor` / `[V/MMB] Lock Cursor` since
  2026-11-22 (human: "in the hints add that you can press middle mouse
  button to unlock cursor"; CameraModeController binds both). The keys come
  from `HINTS.CURSOR_TOGGLE_KEYS_FORMAT` in
  [HUDConfig](../../src/shared/Config/HUDConfig.luau). "Middle Mouse" in full
  shrank the TextScaled row to 11 px in Studio; `MMB` keeps it at 16 px (the
  other rows are 18 px). Layout unchanged. Hint tests: 322.

## Panels (step 7)

Sources: [approved spec](../specs/new-game-hud.md#guide-and-settings-panels),
[HUDPanels](../../src/client/UI/HUD/HUDPanels.luau),
[HUDController](../../src/client/Controllers/HUDController.luau),
[HUDConfig](../../src/shared/Config/HUDConfig.luau),
[PlayerSettingsClient](../../src/shared/Modules/PlayerSettingsClient.luau), and
[CameraModeController](../../src/client/Controllers/CameraModeController.luau).

- `HUDController.Init` starts `HUDPanels`, which registers `Main.ButtonsH`
  as `buttons`. The view owns the exclusive Guide/Settings open state;
  the controller only hides panels when the whole HUD is hidden. Button
  eligibility, root removal, and external `HUD.Enabled`/`Main.Visible`
  hiding close them without reopening on return. Spectators retain access.
- **Panel focus (2026-11-06).** The human asked that "when you open the settings or
  guide panel in the game, all other ui is invisible until you close it. Use the same
  fabricator enter / exit tweens" (chat). While a panel is open, HUDPanels sets the
  client-only `HUDConfig.ATTRIBUTES.PANEL_OPEN` (`HUDPanelOpen`) on the local player.
  - HUDController then reports every Main group as not visible, so pieces leave with
    `GROUP_OUT` (`HINT_HIDE` for hints) and come back with the same per-group arrivals
    as after the fabricator. Entering the fabricator cuts the HUD with `Main` hidden,
    so its exit arrivals are the motion reused; the 0.15 s fade-out is new.
  - `IsGroupEligible` is the old `IsGroupVisible` rule. An open panel stays while its
    buttons are eligible, since they hide behind it; `G` still toggles the Guide, and
    gamepad `ButtonB` (`PANELS.CLOSE_ACTION_NAME`) closes either panel.
  - `IsVisible` is false too, so world health bars fade and SpectateHUD hides.
  - Raid guidance, onboarding guidance and notices (as for the fabricator menu), item
    info, the day/raid banner (through its `PanelFocus` frame), the generator hologram
    (its own reveal) and the touch action buttons (`MobileActionButton`) hide on the
    attribute.
  - Kept on screen: the crosshair overlay and helmet reticle, which are the mouse
    pointer, and Roblox's thumbstick, jump button and menus, so the player can still
    move.
  - A gamepad open selects the panel's close button, since the button it came from
    hides; closing clears a selection left inside the panel. The `?` attention pulse
    waits until the buttons are back.
  - Sources: [HUDPanels](../../src/client/UI/HUD/HUDPanels.luau),
    [HUDController](../../src/client/Controllers/HUDController.luau),
    [HUDBanner](../../src/client/UI/HUD/HUDBanner.luau),
    [SurvivalHUDController](../../src/client/Controllers/SurvivalHUDController.luau),
    [RaidGuidanceController](../../src/client/Controllers/RaidGuidanceController.luau),
    [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau),
    [InteractionController](../../src/client/Controllers/InteractionController.luau),
    [MobileActionButton](../../src/client/UI/MobileActionButton.luau);
    tests in [panels-tests.luau](../../tools/hud/panels-tests.luau). Studio
    (2026-11-06): the Guide opened with `G` hid all of these and closing brought them
    back.
- Guide uses seven clones of one authored `H1`, with exact titles and body
  copy from `HUDConfig.GUIDE.SECTIONS`. All authored `H1` rows are hidden
  while bound; text styles remain intact. The existing list sorts clones
  by `LayoutOrder`. The canvas height follows the list layout's
  `AbsoluteContentSize`, because `AutomaticCanvasSize` doesn't grow for
  the artist's scale-sized rows. Touch scrolling exposes every row. Each
  body has a `UITextSizeConstraint` at `GUIDE_BODY_MAX_TEXT_RATIO` of the
  row height, so a short body doesn't scale up larger than the others. `G` uses `HUDConfig.GUIDE_KEY_CODE`, ignores a focused
  TextBox, and acts only while the buttons group is visible, or eligible behind an
  open panel.
- Each open panel's `CloseB.Modal` is true. `SetHudPanelOpen` separately
  requests cursor release from CameraModeController, keeping its transparent
  stand-in Modal button, mouse behavior, custom cursor and hint state in
  agreement. It does not change the manual cursor preference; closing
  restores that preference. V/MMB cannot relock an open panel. No movement
  actions are captured.
- Step 7 introduced `PlayerSettingsClient.Get`/`Set` for local values and
  `Changed`; `Commit` emits the separate `Committed` event. Step 8 connects
  this API to the shared server profile as described below.
  Defaults are MusicVolume 1, SoundEffectsVolume 1, PerformanceMode false
  (until a player sets it, the device default applies instead: on for
  touch-first devices, off for PC and console; see
  [PlayerDataSystem](PlayerDataSystem.md)),
  CameraShake true. Sliders clamp to 0–1, preserve the knob anchor and Y,
  and keep the knob within the track. Mouse/touch input events drive drag
  and track taps; only release commits a slider. The owning scroll view
  pauses scrolling during a drag and restores it on release/cancel. Toggle
  images come from the buttons' GreenV/RedV/GreyV StringValues; Template
  rows stay hidden. Step 7 added no packet, profile or settings effects.
- A runtime GuideB UIScale plays the existing Field Manual attention pulse
  once per client session on first visibility (three reversible 1.15×
  pulses, 0.18 seconds, Sine InOut). ReducedHudMotion skips/stops it;
  pressing Guide or opening it stops it. Other panel/button motion is step 11.
- Unbind/root replacement closes panels, releases the cursor request,
  cancels dragging/tweens/deferred binds, removes cloned rows/UIScale,
  restores captured presentation properties and disconnects listeners.
  `Start` returns cleanup. Local settings and consumed attention survive
  root replacement.
- Offline coverage: [run-panels-tests.mjs](../../tools/hud/run-panels-tests.mjs)
  executes the production view/settings/controller with engine doubles;
  [run-hints-tests.mjs](../../tools/hud/run-hints-tests.mjs) covers camera
  modal cooperation.
- Checked in Studio Play at desktop size (2026-10-18):
  - `G` opened the Guide with all 7 sections. The canvas grew to 507 px
    and scrolled to sections 5–7, and the body sizes matched.
  - `CloseB.Modal` was on and the mouse was free.
  - Clicking the gear opened Settings and closed the Guide. Defaults
    showed as 100% volumes, Performance OFF and Camera Shake ON.
  - Clicking Performance ON swapped the images. Clicking the music track's
    center moved the knob to 0.50.
- Still (verify): phone/tablet fit and touch scrolling/dragging on a real
  device.

## Settings saved (step 8)

Sources: [approved saved-data spec](../specs/new-game-hud.md#settings-saved-data-datastore-change),
[PlayerDataSystem](PlayerDataSystem.md),
[PlayerSettingsClient](../../src/shared/Modules/PlayerSettingsClient.luau),
[FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau),
[FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau), and
[FoundationConfig](../../src/shared/Config/FoundationConfig.luau).

- `FoundationConfig.SETTINGS` owns the defaults and volume limits;
  `HUDConfig.SETTINGS` references them. The schema remains 3, with additive
  `MusicVolume` (1), `SoundEffectsVolume` (1), `PerformanceMode` (false), and
  `CameraShake` (true) fields alongside unchanged `ReducedHudMotion`.
  [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau) and
  [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau)
  reconcile/normalize old profiles and publish all five settings through
  player attributes and `ProfileSnapshot`, using defaults before readiness.
- `FoundationUIClient.Mount` starts the shared settings binding in both
  Game and Lobby and destroys it on cleanup. `PlayerSettingsClient` reads
  the four attributes immediately and subscribes to changes. `Set` remains
  an optimistic local update; `Committed` queues the matching server action.
  [HUDPanels](../../src/client/UI/HUD/HUDPanels.luau) commits sliders on
  release and toggles on press. An active slider preview survives older
  snapshots and attribute updates; cancelling restores the latest
  authoritative value without committing. No lobby settings UI is added.
- The client queue coalesces pending changes to the same setting and keeps
  one mutation in flight until a ready `ProfileSnapshot` confirms its
  boolean or float32-canonical numeric value. Receipt of a snapshot starts
  the existing cooldown before the next mutation. Sync probes and timed
  retries recover missing responses and cooldown rejections; the response
  timeout is configured in `FoundationConfig.PROFILE`. Initial Sync and
  legacy reduced-motion requests carry `value = 0`. Committed intent stays
  separate from display state: outside an active drag, attributes win,
  including when they arrive after the snapshot.
- The server rejects malformed/unknown actions, non-boolean toggles, and
  non-finite or out-of-range volumes. Accepted changes publish immediately
  and schedule the existing debounced save. The save marker captures a
  frozen copy of all five expected settings; a partial or older saved table
  cannot confirm the current mixed change. Retry logging names all pending
  settings. See [PlayerDataSystem](PlayerDataSystem.md#settings-saved-step-8)
  for the complete packet and persistence contract.
- Step 8 stores and synchronizes preferences only. Audio routing,
  Performance Mode and Camera Shake are applied by step 9 below under the
  [approved spec](../specs/new-game-hud.md#settings-what-they-do-client-both-places).
- Offline coverage uses the production modules with engine doubles:
  [profile tests](../../tools/class-shop/run-profile-tests.mjs) and
  [settings client tests](../../tools/hud/run-settings-client-tests.mjs),
  alongside [panel tests](../../tools/hud/run-panels-tests.mjs). The other HUD runners
  import the canonical settings through the
  [config fixture](../../tools/hud/settings-config-fixture.mjs).
- Checked in Studio Play (2026-10-18). Defaults loaded as 1/1/false/true.
  Clicking the music track's center and Camera Shake OFF changed the
  server-written attributes to `MusicVolume` 0.502 and `CameraShake`
  false, so the client → packet → validation → attribute round trip
  works. Still (verify): real datastore saves and persistence across
  game/lobby rejoin (Studio uses the mock store), and phone/tablet input.
- Rollout: both places must ship together. The ByteNet packet layouts
  changed, so a client and server from different builds can't talk
  settings. The profile schema stays 3, so either place loads profiles
  saved by the other.

## Settings applied (step 9)

Sources: [approved settings spec](../specs/new-game-hud.md#settings-what-they-do-client-both-places),
[HUDConfig](../../src/shared/Config/HUDConfig.luau),
[AudioMixer](../../src/shared/Modules/AudioMixer.luau),
[GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau), and
[PlayerSettingsClient](../../src/shared/Modules/PlayerSettingsClient.luau).

- The [game bootstrap](../../src/client/init.client.luau) and
  [lobby bootstrap](../../src/lobby/client/init.client.luau) each call
  `AudioMixer.Start()` and `GraphicsQuality.Start()` once before loading
  controllers. Both consume `PlayerSettingsClient.Get/Changed`; Foundation
  still owns the step 8 attribute/network binding. These are local effects,
  with no new remotes, server changes or profile fields.
- Audio creates local `Music`/`SFX` groups whose volumes follow the two
  sliders. Configured `Ambience`/`LobbyPlaylist` folder descendants and
  `RaidAudio.theme` use Music; other ungrouped Sounds in Workspace,
  SoundService and PlayerGui use SFX, including late replicated Sounds.
  Existing custom groups remain owned by their authors. `Footsteps` nests
  under SFX with its effects intact; `LocalFootstepSourceMute` and its
  members remain untouched. Sound volumes and fades stay with their owners.
- Graphics scales positive burst counts by `PERFORMANCE.PARTICLE_SCALE`
  (0.4), rounds to the nearest integer and retains at least one particle:
  [mining](../../src/client/Controllers/MiningPresentationController.luau),
  [fuel](../../src/client/Controllers/GeneratorFuelVfxController.luau),
  [rifle explosions](../../src/client/Controllers/RangedExplosionController.luau),
  [raid drops](../../src/client/Controllers/RaidPresentationController.luau), and
  [reveal dust](../../src/client/Controllers/GeneratorRevealPresentationController.luau).
- Performance Mode suppresses [boundary dust](../../src/client/Controllers/RevealBoundaryController.luau),
  [shooting stars](../../src/client/NightSkyGFX.client.luau),
  [crimson pulses](../../src/client/Controllers/CrimsonPulseController.luau),
  [melee trails](../../src/client/Controllers/MeleeController.luau), and
  [muzzle lights](../../src/client/Modules/RangedShotPresentation.luau).
  Desired Enabled state and construction visibility are separate masks, so
  switching quality cannot resurrect a hidden effect. Lighting shadows and
  Bloom use local property observers; raid numeric Bloom tweens keep their
  own values while Enabled is suppressed. See [construction](CampConstructionSystem.md)
  and [lighting](WorldLightingSystem.md).
- [POI LOD](../../src/client/Controllers/POILODController.luau) uses the
  configured 120-stud near threshold in Performance Mode (normally 180),
  retaining hysteresis, the far threshold, missing-variant fallback and
  collision/reveal behavior. [Selection rules](../../src/shared/Modules/POILODRules.luau).
- [CameraModeController](../../src/client/Controllers/CameraModeController.luau)
  rejects impact requests when CameraShake is false and immediately clears
  the active envelope on that setting change. The six existing mining,
  melee, rifle and raid-drop trigger paths share this gate. Reduced motion
  still disables impacts; bob, landing, breathing and cinematic paths are unchanged.
- Offline verification: [settings effects runner](../../tools/hud/run-settings-effects-tests.mjs)
  exercises production audio/graphics modules and camera code with engine
  doubles, plus emit/owner/bootstrap integration checks.
- Checked in Studio Play (2026-10-18):
  - `SoundService.Music` and `SoundService.SFX` exist. `Ambience` and
    `RaidAudio.theme` route to Music, 89 other sounds route to SFX, and
    `Footsteps` is nested under SFX.
  - Setting MusicVolume 0.25 set the Music group volume to 0.25.
  - Performance Mode on turned local `GlobalShadows` off, and off
    restored it.
- Still (verify): real audibility and loudness balance, Camera Shake felt
  in play, lobby music, and particle counts in a raid on a phone.

## Crewmates (step 10)

Sources: [approved Crewmates spec](../specs/new-game-hud.md#crewmates),
[HUDCrewmates](../../src/client/UI/HUD/HUDCrewmates.luau),
[HUDController](../../src/client/Controllers/HUDController.luau), and
[HUDConfig.CREWMATES](../../src/shared/Config/HUDConfig.luau).

- `HUDController.Init` starts the view. It clones the hidden
  `Main.CrewmatesH.Crewmates.Template1` for each connected other player whose
  `RunParticipant` is true, including dead participants. A counter records
  observed player arrival order, retained through participant changes and
  root replacement. Only the cloned row's `LayoutOrder` changes; the artist's
  `InfoH` children retain their authored 1–6 ordering and hierarchy.
- Rows show `DisplayName` and floored `CrewHealth`, `Hunger`, and `Oxygen`.
  Player attribute signals update the stats without character lookups or
  per-frame work. `IsAlive ~= true` makes every row image and text gray with
  configured transparency and zeros the stats; recovery restores the captured
  artist colors/transparencies and current values. Health attributes are
  server-owned; see [PlayerLifeSystem](PlayerLifeSystem.md).
- Headshots request `HeadShot` / `Size48x48` inside `pcall`. The view caches
  success, failure and pending requests by UserId for its lifetime. Failed or
  unready requests keep the artist placeholder; there are no retry loops.
  Results arriving after a row/root replacement apply only to current rows,
  and results arriving after cleanup are ignored.
- `PlayerRemoving` removes the row and disconnects that player's listeners.
  `RunParticipant` becoming false removes the row while retaining the
  membership listener for later admission. The view registers `CrewmatesH`
  as `crewmates` only while rows exist, so solo/no connected teammate stays
  hidden. Existing controller rules allow it only in Full stage, retain it
  while spectating, and enforce the whole-HUD hide conditions.
- Root or authored subtree replacement rebuilds rows without leaking old
  instances or subscriptions. Incomplete artist trees wait for descendant
  events. `Start` returns cleanup that removes rows, unregisters the group,
  disconnects all player/root/service listeners and invalidates queued work.
- Offline verification executes production modules with engine doubles:
  [crewmates runner](../../tools/hud/run-crewmates-tests.mjs) covers filtering,
  order, headshot caching/failure, stats, death/recovery, removal, visibility,
  late hierarchy, root replacement and cleanup;
  [health mirror runner](../../tools/hud/run-crew-health-tests.mjs) covers
  server bind/update/death/respawn/rejoin/disconnect.
- Checked in Studio Play, solo (2026-10-18). The server wrote
  `CrewHealth`/`CrewMaxHealth` 100/100, and 83 after 17 damage. The
  crewmates panel stayed hidden. Still (verify): a 2–3 player Studio test
  (rows, headshots, far-away updates, dead gray, leave removal) and
  phone/tablet fit.

## Old HUD removed (2026-10-18)

The old HUD was deleted rather than flagged; `HUDConfig.LEGACY_ENABLED` no
longer exists. Source: this session's cleanup commit (see
[session-log](../session-log.md)).

- **Studio (Game place):** deleted `GameHUD.Hotbar`, `Status`, `DayPanel`,
  `HungerWarning`, `ActionFeedback`, `SackStorePrompt`, `EatPrompt`,
  `EnemyTargetPanel`, `RaidAlert`, `Click`, plus the whole `MoonHUD` and
  `DamageOverlayGui`. `GameHUD` keeps `DragControls`, `SprintButton`,
  `SpectateControls`, `ResultOverlay` and a hidden `GeneratorPanel`. That
  panel is the template for the generator's in-world screen. `GameHUD`
  stays enabled.
- **Rojo:** the `RaidAlert`, `Click` (ClickEffect) and `MoonHUD`
  (MoonHUDV2Controller) mappings and their files are gone.
- **What each owner keeps:**
  - `HotbarController`: number keys, equip requests, equip and store sounds,
    bracelet refusal notices, slot helpers, and `Changed`.
  - `VitalsHUDController`: oxygen warning audio and the oxygen upgrade hint.
  - `SurvivalHUDController`: the generator world screen, the result overlay,
    the rescue bonus notice, and day-one bookkeeping.
  - `EnemyHUDController`: target choice (`Focus`, `SetAimTarget`). A new
    target panel can read `chooseTarget`. (verify) It needs a design.
  - `AstronautController`: rescue notices only go through
    `HUDNotificationSources`.
  - `RaidPresentationController`: sounds, lighting and drop effects (no
    alert panel).
  - `RevealBoundaryController`: the world edge and the boundary
    notification.
  - `CameraModeController`: an invisible `CursorLockButton`, kept only for
    `Modal`.
  - `InteractionController`: desktop E/F prompts removed; keys and touch
    buttons are unchanged.
- **React Foundation layer:**
  - Deleted: the field manual, objective strip, personal and completion
    toasts, emergency transmission, raid callout and drop hint, plus
    AdaptiveGuidance's instruction pill.
  - Deleted modules: `DropActionHint`, `CombatDamageOverlay`,
    `CombatDamageStore`, `CombatDamageController` and `HUDControlRules`.
  - Notice hooks and timers still publish `FoundationPrimaryNoticeVisible`
    and the completion attributes.
- **Damage direction:** the server still sends `CombatDamageFeedback`.
  Nothing on the client listens until a new damage indicator is designed.
- **Fixed during the playtest:**
  - HUDPanels rebuilt itself in a loop, because its own `HUDMotionScale`
    counted as a structure change.
  - It now only reacts to `GuiObject` changes, like the other views.
  - That loop caused a startup burst of "Maximum event re-entrancy depth"
    warnings.

## Studio state

On 2026-10-18 the following changes were made in the Game place:
- `HUD.ResetOnSpawn` was set to false.
- The crewmate row's `InfoH` `LayoutOrder`s were set to 1–6.
- One Settings `Template` row was deleted and the other hidden.
- `StarterGui.GameHUD.Enabled` was set back to true. It had been off, which
  hid the touch buttons, sprint, spectate and results.
- The deprecated GameHUD children, `MoonHUD` and `DamageOverlayGui` were
  deleted (see above). The human needs to save the place.

## Known issues

- Step 2 checked in Studio Play at desktop size (2026-10-18), using
  client-side loadout attributes. The checks covered previews for every
  item, the selected style, the bracelet `3/5` and rifle `72%` detail, the
  Title Case item name above the drop hint, the old slots hidden, and no
  new console errors.
- (verify) Still to check: phone and tablet fit (especially the detail
  label under the hotbar), real touch equip, and native rendering/input
  for the new step-6 hints.
- Offline regression coverage is in
  [run-hotbar-tests.mjs](../../tools/hud/run-hotbar-tests.mjs) and
  [hotbar-tests.luau](../../tools/hud/hotbar-tests.luau). Engine doubles
  cover lifecycle, label registration/timing, layout math and input; they
  do not establish native rendering or touch behavior.
- `run-oxygen-refill-tests.mjs` tested the old oxygen dial and was deleted.
- `run-placement-tests.mjs` and `run-generator-upgrade-tests.mjs` fail the
  same way on the code before this cleanup. Neither is related to the HUD.
  Both were repaired on 2026-10-20 with harness-only fixes (see the
  [session log](../session-log.md)).

## Motion (step 11)

Sources: [approved motion table](../specs/new-game-hud.md#motion-agreed-in-the-tween-discussion-2026-10-18),
[HUDConfig.MOTION](../../src/shared/Config/HUDConfig.luau),
[HUDMotion](../../src/client/UI/HUD/HUDMotion.luau), and
[HUDController](../../src/client/Controllers/HUDController.luau).
This section supersedes the earlier notes that defer motion to step 11.

- `HUDMotion.new(root, player)` owns event-created TweenService work. Its
  handles support cancellation, immediate finish and completion callbacks.
  Overlapping property animations supersede one another across view scopes;
  separate properties, such as a vital's size and tint, can animate together.
  Group fades preserve the authored Frame/Image/Text/UIStroke transparencies,
  including existing strokes and partially transparent artwork. Shared scopes
  retain the original property baseline and lease the named runtime UIScale;
  final cleanup restores properties and removes only code-created scales.
  Superseding one child fade invalidates the aggregate completion without
  stopping unaffected descendants. Sources: [HUDMotion](../../src/client/UI/HUD/HUDMotion.luau).
- All timings, easing, stagger, scale and pixel distances are in `MOTION`.
  Pixel offsets use the root's AbsoluteSize relative to the configured
  reference size. `ReducedHudMotion` finishes active and delayed motion,
  and new motion applies its final state without creating a tween. Finite
  reversible feedback returns to its starting state; low-vital loops use
  TweenInfo repeats/reverses, with a steady red tint under reduced motion.
  No HUD motion uses a RunService/frame loop. Sources: [HUDConfig](../../src/shared/Config/HUDConfig.luau),
  [HUDMotion](../../src/client/UI/HUD/HUDMotion.luau),
  [HUDVitals](../../src/client/UI/HUD/HUDVitals.luau).
- Registration makes eligible pieces visible and interactive immediately.
  Hide transitions disable input immediately and finish their visual exit
  before hiding. Opening raises the hotbar; Restore Power staggers the vital
  arrivals; Full stage brings each line from its own screen edge, followed
  by the day, buttons, crewmates and keyboard hints. Root replacement cancels
  previous work and restores captured input/geometry. Sources:
  [HUDController](../../src/client/Controllers/HUDController.luau).
- The day view creates a clipped runtime digit display inside `DaysT` and
  copies its font, color, text scaling and strokes. `DaysT` retains the
  formatted value but its own text/strokes are hidden while the digits show.
  Only changed digits roll, from right to left with the configured stagger;
  outgoing digits leave above, incoming digits start below, and `DAY` bumps
  when the last digit lands. Interruptions settle the previous target before
  starting the next roll. Cleanup removes runtime digits and explicitly
  restores `DaysT` text and opacity, including when another motion scope
  still references it. Source: [HUDDay](../../src/client/UI/HUD/HUDDay.luau).
- Notification pills use runtime layout wrappers so the list layout controls
  each wrapper while its cloned artwork slides. The entrance completes
  before typing; the dot bounces in only after the text is typed, and a
  Problem dot then blinks with finite reversible tweens; Update swaps text
  and bumps without retyping. Clear and capacity eviction stop
  typing, animate out, and destroy only at the exit deadline. A returning key
  cancels its old exit and reuses the row. Motion deadlines are independent
  of individual opacity tween completion, so a wider HUD fade cannot stall
  typing or row removal. Source: [HUDNotificationView](../../src/client/UI/HUD/HUDNotificationView.luau).
- Exiting notification rows count toward the three-pill cap. New rows wait
  for a free slot; admission uses the latest unexpired snapshot and stays
  paused while the group is hidden. Sources:
  [HUDNotificationView](../../src/client/UI/HUD/HUDNotificationView.luau),
  [notification tests](../../tools/hud/notification-tests.luau).
- Hotbar selection/style, pointer press/release, item preview arrival,
  bracelet/charge detail changes and item-name lifetime use the shared
  helper. The item-name reading hold remains a content timer under reduced
  motion. Vital fills glide, health drops flash, and the low-state attribute
  drives reversible tint/icon pulses. Sources:
  [HUDHotbar](../../src/client/UI/HUD/HUDHotbar.luau),
  [HUDVitals](../../src/client/UI/HUD/HUDVitals.luau).
- Guide/Settings retain their input and cursor contracts while adding
  mouse-only hover, press/release, panel scale transitions, staggered row
  presentation, toggle squish and animated track taps. Slider dragging
  still follows input directly. Temporary presentation copies keep the
  original artist controls as the input targets; cleanup removes the copies
  and restores their originals. Button pop-ins scale only these inert visual
  copies: the original buttons keep their full hit area during the stagger,
  and pressing a button cancels its presentation copy immediately. Crewmates slide in, animate dead-state
  styling, and finish a leaving row's exit before removal. Sources:
  [HUDPanels](../../src/client/UI/HUD/HUDPanels.luau),
  [HUDMotionProxy](../../src/client/UI/HUD/HUDMotionProxy.luau),
  [HUDCrewmates](../../src/client/UI/HUD/HUDCrewmates.luau).
- Offline verification uses the production helper/controller with a
  deterministic tween clock in [run-motion-tests.mjs](../../tools/hud/run-motion-tests.mjs),
  alongside the existing view runners. The day and notification suites
  additionally cover changed-digit order, cleanup restoration, eviction
  exits, returning keys, reduced-motion settlement and cancelled callbacks.
  Sources: [motion tests](../../tools/hud/motion-tests.luau),
  [day tests](../../tools/hud/day-tests.luau),
  [notification tests](../../tools/hud/notification-tests.luau).
- The digit strip is sized to `DaysT.TextBounds` × `DAY_ROLL.CLIP_PADDING`
  and centered, and refits when the bounds change. Giving each digit a
  third of the label's full width spread "0 0 2" apart (human feedback,
  2026-10-18).
- Checked in Studio Play at desktop size (2026-10-18). The power-restored
  reveal landed every piece at its authored position. "DAY 002" spacing
  matched the artist's label. 009 → 010 rolled right to left, with the
  ones digit rising last. An earlier stalled playtest was Studio not
  rendering (tweens and screenshots stalled, asset downloads timed out),
  not the motion code. Still (verify): phone/tablet motion and touch
  feel.


## Banners (2026-10-19)

[HUDBanner](../../src/client/UI/HUD/HUDBanner.luau) is started by
[HUDController.Init](../../src/client/Controllers/HUDController.luau), with
its root getter and Changed signal passed in to avoid a controller require.
It owns an inert `PlayerGui.HUDBanner` ScreenGui, one display order above the
artist HUD, marked `RaidCutsceneOverlay = true` for
[CinematicVisibilityLease](../../src/client/Modules/CinematicVisibilityLease.luau).
The title, shadow, center-drawing brush line and dotted subtitle share one
component. No input handlers, remotes, server writes or saved data are added.

- Days: [HUDBannerRules](../../src/shared/Modules/HUDBannerRules.luau) baselines
  the current day/revision on startup and run identity changes (`ActiveRunId`).
  A missing initial CurrentDay waits for a baseline. Only observed increases
  during Active/NormalRun announce, with rescue jumps showing the latest day.
  Day 1 instead requires a new `DAY_ONE_REVISION` and positive
  `DAY_ONE_STARTED_AT`, waiting for NormalRun and consuming only a complete
  start snapshot. Existing Day 1 on join/rejoin is not replayed. Source:
  [DayCycle](../../src/server/Systems/DayCycle.luau).
- Raids: [RaidCutsceneController](../../src/client/Controllers/RaidCutsceneController.luau)
  sets local `HUDBannerRaidShotId` on entering `Shots`, after the opening black
  fade, and clears it at `FinalFadeOut`, later return phases, cancellation and
  cleanup. A shown shot ending starts the banner exit, including coalesced
  teardown and skipped phases. The banner otherwise has a four-second cap.
  The first-shot hook now identifies the single landing shot. Its server-owned impact and gameplay deadlines use `RAIDS.PRESENTATION.CUTSCENE`; the banner layout and visibility lease remain unchanged. Source: [landing cinematic spec](../specs/raid-landing-cinematic.md), [controller](../../src/client/Controllers/RaidCutsceneController.luau). Phone/touch restoration is (verify).
- First contact also takes the mandatory cutscene in
  [RaidDirector](../../src/server/Systems/RaidDirector.luau). `RaidNumber == 1`
  or RunOpeningPhase FirstContact selects "Fight Off the Aliens!"; later raids
  use "Defend the Shield!". If this client never receives a shot, RaidState
  Active with no local cutscene provides the fallback, once per RaidId.
- A raid replaces a day and prevents a new day from replacing it. RunState
  other than Active and `HUDRunRecapVisible` hide immediately and consume
  suppressed events. Cinematic HUD Main visibility does not gate this layer.
  Sources: [rules](../../src/shared/Modules/HUDBannerRules.luau),
  [view](../../src/client/UI/HUD/HUDBanner.luau).
- [HUDConfig.BANNER](../../src/shared/Config/HUDConfig.luau) owns copy, artist
  font/brush/dot assets, day green and raid red, viewport ratios, phone floors,
  4K caps, hold limits and all motion durations/easing. Center is at 30% screen
  height; width is capped at 90%. Engine text sizing supplies immediate layout
  while asynchronous custom-font measurement refines it without delaying display.
  TweenService owns motion; ReducedHudMotion settles instantly while retaining
  content holds. Replacement uses a short exit, with token-guarded callbacks
  and cleanup disconnecting all listeners.
- Offline coverage: [banner runner](../../tools/hud/run-banner-tests.mjs),
  [rule tests](../../tools/hud/banner-tests.luau), and
  [view tests](../../tools/hud/banner-view-tests.luau) exercise production code,
  copy, join baselines, replication order, Day 1, raid priority/de-duplication,
  return teardown, reduced motion, viewport sizing, replacement and cleanup.
  The notification, day, motion and expedition rules runners also pass.
  Studio dev Game Play rendered day and first-contact raid banners at
  1202 x 641 after synthetic client attribute changes, with HUD Main hidden
  for the raid; this proves native rendering, not natural Day 1 or raid progression. (verify) Phone/tablet native screenshots and
  natural first-contact/later-raid camera synchronization remain acceptance checks.


### Raid title typing (2026-10-20)

Raid entrances keep the full title assigned for measurement and reveal title and
shadow together with `MaxVisibleGraphemes`; the first grapheme appears immediately.
Revision/token-guarded `task.delay` steps draw the fixed-size brush through a
left-anchored clip. Only after the final grapheme do the existing subtitle fade
and dot bounce begin. Day entrances retain their rise and center-out brush tween.
Source: [HUDBanner](../../src/client/UI/HUD/HUDBanner.luau).

`HUDConfig.BANNER.MOTION` adds `TYPE_CHARS_PER_SECOND=30`,
`TYPE_LINE_STYLE=Enum.EasingStyle.Linear`, and
`TYPE_LINE_DIRECTION=Enum.EasingDirection.Out`. The current raid copy types in
about 0.77 seconds; the dot finishes about 1.17 seconds after entrance starts.
Source: [HUDConfig](../../src/shared/Config/HUDConfig.luau).

Replacement, hide, run change, recap, reduced-motion changes and cleanup invalidate
queued typing. A banner that fades out keeps the text typed so far (no pop to the
full title mid-fade); once it is hidden, or on an instant hide, settle or cleanup,
both labels return to `MaxVisibleGraphemes=-1` and the brush to full width
(Claude's review change, 2026-10-20).
Reduced motion shows all artwork immediately. Announcement rules, shot identity,
de-duplication and hold/cap behavior are unchanged. Sources:
[view](../../src/client/UI/HUD/HUDBanner.luau),
[rules](../../src/shared/Modules/HUDBannerRules.luau).

Offline verification: `node tools/hud/run-banner-tests.mjs` passes 25 rules and
251 view checks, including progressive title/shadow reveal, matching clip progress,
subtitle/dot sequencing, combining-mark replacement, forced stale callback,
recap/shot-end/run-change/reduced-motion/cleanup cancellation and day restoration.
The crewmates, day, hints, motion, notification, panels and results runners pass.
Touched-file StyLua passes. Fresh Rojo sourcemap plus `luau-lsp analyze --platform
roblox --definitions @roblox=tmp/class-menu-flow/globalTypes.d.luau` reports no new
HUDBanner diagnostics compared with HEAD: the same seven existing dynamic enum
lookup errors remain. Sources: [view tests](../../tools/hud/banner-view-tests.luau),
[banner runner](../../tools/hud/run-banner-tests.mjs), and the verification setup in
[FabricatorMenu](FabricatorMenu.md#verification-and-remaining-acceptance).
Native glyph/brush rendering and timing on phone/tablet/desktop remain (verify).
No Studio inspection or edits were performed for this change.

## Banner text fit (2026-10-24)

Banner labels wrap inside clipping CanvasGroups, so a box even a pixel under the
drawn text wraps its last word onto a line that never shows. Rendered glyphs can
run a pixel or two past `GetTextBoundsAsync`. [HUDBanner](../../src/client/UI/HUD/HUDBanner.luau)
now keeps sizes and spans in whole pixels, measures narrower than the banner may
grow, and pads each box by `BANNER.FIT_PADDING_RATIO`. The brush stroke follows
the unpadded text, so the padding stays invisible. [Tests](../../tools/hud/banner-view-tests.luau)
sweep every copy across phone, tablet, desktop and 4K viewports with fractional
glyph widths. Native rendering on a phone remains (verify).

## Notices step aside for the banner (2026-11-14)

Discord bug report, 2026-11-06 (mobile): the "Day N" banner overlapped the goal line and
notices at the top of the screen. TromsDev listed three fixes; the human chose fading the
notices while a banner shows (chat, 2026-11-14).

- [HUDBanner](../../src/client/UI/HUD/HUDBanner.luau)`.Start` takes an `onShowing` callback.
  It reports true when a day, raid or first-contact banner appears, and false once the banner
  starts to fade, is hidden or is stopped.
- HUDController keeps `bannerShowing`. While it is true, the groups in
  `HUDConfig.BANNER.HIDDEN_GROUPS` (only `notifications`: goal line, lesson cards, alerts,
  and a centred step card) are not eligible, so they leave with `GROUP_OUT`.
- Hidden notices keep their place: timed ones only count down while shown (HUDNotifications).
- [HUDNotificationView](../../src/client/UI/HUD/HUDNotificationView.luau): when the group
  comes back after being hidden (a banner, a panel, crafting), each row on screen replays
  its `NOTIFICATION_IN` entrance and its dot pops again.
- **Tests:** banner view (start/stop reports), notification view (rows replay their
  entrance on return) and the HUDController integration (notices leave and return with the
  banner callback).
- **Studio (2026-11-15, solo, fast mode, desktop viewport):** on EndDay the banner showed
  at 2.68 s, the notices left at 2.84 s and came back at 5.80 s as the banner began to fade
  (the objective row slid in from -4 to 0), and the banner was gone at 6.22 s. The console
  showed no errors. Phone and tablet sizes were not captured (locked screen), though the
  hide doesn't depend on layout.

## Generator health bar and critical countdown (2026-11-15)

From the approved [generator-health-and-oxygen-bubble](../specs/generator-health-and-oxygen-bubble.md).
- [GeneratorHealthController](../../src/client/Controllers/GeneratorHealthController.luau)
  (priority 61) shows the shared [WorldHealthBar](../../src/client/UI/WorldHealthBar.luau),
  labelled "Generator Health". It sits `HUDConfig.GENERATOR_HEALTH.OFFSET_STUDS` above
  `GameMap.GeneratorVisualAnchor`, shows only while health is below the maximum, and hides
  with the HUD.
- During Life Support Critical:
  - a persistent Problem notice ("Life Support Critical — Repair the Generator! m:ss") and
    the bar's label count down once a second;
  - `raid_alarm` plays once;
  - the notice clears on recovery.
- The results card reads Workspace `RunEndReason`: "GENERATOR DESTROYED", and "Generator
  Destroyed on Day N".
- **Copy pass:** the raid subtitle, raid callout, raid payoff, fuel payoff and loading
  tips say "Generator" and "air" instead of "Shield".
- **(verify)** The bar's height over each generator level, and phone sizes.

## Touch buttons that stayed white text (2026-11-21)

- **Asked** (human, chat, 2026-11-21, on mobile): "the buttons on mobile look so bad for the actual
  game. other than the jump button, for the sprint and equip and pick up and stuff like that, it's
  just white text."
- **Cause:** a load-order race. The client controllers start before StarterGui's `HUD` is copied into
  PlayerGui, so a button styled first found no `HUD.TouchButtonTemplate`, fell back to a plain text
  label (`TOUCH.FALLBACK_WARNING`, which Studio printed at startup) and never got the template.
- **Fix:** [MobileActionButton](../../src/client/UI/MobileActionButton.luau) remembers fallback
  buttons and watches PlayerGui; when the HUD or its template arrives it restyles them from the
  template and reapplies their state. Studio: a button made while the template was missing drew as
  text only, then got its back plate and icon when the template returned; on a Galaxy A06 all seven
  action buttons carried the template.
- The template's look itself (white icon and label on a dark plate, per
  [touch-action-buttons](../specs/touch-action-buttons.md)) is unchanged; a colour restyle is in the
  [plan](../specs/playtest-2026-11-21-plan.md#4-mobile-action-buttons).

## Less text in the first five minutes (2026-11-21)

- **Asked** (human, chat, 2026-11-21): "just looking through the first 5 minutes, there is way too much text on the players screen". Approved as the
  [plan's item 2](../specs/playtest-2026-11-21-plan.md#2-less-text-in-the-first-five-minutes).
- **Pills:** `HUDConfig.NOTIFICATIONS.MAX_VISIBLE` 3 → 2 (the objective and one timed notice). A
  shown timed notice now keeps its place: a problem goes ahead of waiting tips and good news but no
  longer pushes a pill off mid-read (`HUDNotifications` `timedRank`).
- **Quiet mode:** [DayOneLessons](../../src/shared/UI/Foundation/DayOneLessons.luau) turns on
  `HUDNotifications.SetQuietMode` while Guide Me is on, the saved lessons are known, the Day 1 lessons
  aren't finished and the run is on day `QUIET_LAST_DAY` (3) or earlier. Quiet hides good-news finds
  (keys starting `discovery:`, `index:`, `refined:`; `QUIET_GOOD_KEY_PREFIXES`); they still save and
  show NEW in the lobby Index. The day cap stops a lesson that waits on a craft from muting finds for
  the whole run.
- **Dropped from the plan:** one pill at a time while quiet. The full review found that any notice
  then pushed the lesson card off screen, so quiet only filters finds.
- **Lesson payoffs:** only "Air Drains Outside" and the raid warning show text
  (`FoundationConfig ... DAY_ONE_LESSONS.SHOWN_PAYOFFS`). The other six keep their done mark and world
  effects (`GuidancePayoffs`), and the next card waits `QUIET_PAYOFF_SECONDS` (2.5, long enough for the
  generator camera reveal) instead of `PAYOFF_SECONDS` (4) (`DayOneLessonRules.PayoffHoldSeconds`).
- **Day banner:** a plain day shows just "Day N" (`COPY.DAY_SUBTITLE` is empty; HUDBanner hides the
  subtitle row and sizes the banner to the title and stroke). Raid days keep "Raid When This Day Ends"
  and "Raid Incoming!". Studio: the day-2 banner read "Day 2" with no subtitle row (107 × 63); a raid
  banner still showed its subtitle.
- Not done from the plan: nothing; the intro captions are in [RunIntro](RunIntro.md), and the unused
  `EMERGENCY_TRANSMISSION` lines are gone from FoundationConfig.

## Settings: Tutorial row (2026-11-21)

- `HUDPanels` copies the hidden `Template` row in `SettingsF` as `TutorialH` (after Camera Shake)
  and binds it to `TutorialSkipClient` ([skip-tutorial](../specs/skip-tutorial.md)).
  - Off asks first, then skips (see [TutorialProgressSystem](TutorialProgressSystem.md#skip-tutorial-2026-11-21)).
  - After a skip, On / Off turns hints on or off for this server only.
- `bindToggle` now takes the row and a get/set pair, so the settings toggles and this row share the
  press motion.
- Closing Settings cancels an open confirm.
- **The buttons show during the opening** (human, chat, 2026-11-21: "Yes, allow it"). Before, the
  HUD hid its Settings button during the opening (pickaxe, bracelet, First Contact). Now the
  `buttons` group (Guide and Settings) is in the Opening and RestorePower stages too
  (`HUDConfig` `stageGroups`); cutscenes still hide the whole HUD.
  - The Guide's one-time attention pulse still waits for the Full stage (`HUDPanels`
    `refreshAvailability`).
  - The buttons now pop in when they register in the opening, not in the staged full-HUD reveal.
  - Studio (Galaxy A06): during Grab a Pickaxe the "?" and gear sit at the top right, clear of the
    pill. Settings opened and showed "Lose 50 StarDust?", and YES skipped (pill and arrow gone).
- Studio (desktop and Galaxy A06): the row fits under Camera Shake; the confirm, YES and On all
  behaved as specified. `panels-tests` covers the confirm, double tap, time-out, cancel, resend and
  hints override (560 checks).

## Clock status icons (2026-11-22)

- **Asked** (human, chat, 2026-11-22): "add a little moon signal next to clock if it's night and add
  a sun if it's day", then "also add a meteor shower symbol if there is a meteor shower".
- **What:** `HUDClock` builds a `StatusIcons` row inside `DayClockH` (also inside an artist-built
  clock), just past the end of the time's text and centred on its line:
  - `SkyIcon`: the sun while `Lighting.ClockTime` is from 6:00 to before 18:00, else the moon
    (`DayClockRules.IsSunUp`). [DayNightController](DayNight.md) moves the clock, so the icon flips
    at dusk, in a day change's short night, in a raid night and back at dawn.
  - `MeteorIcon`: shown while the Workspace boolean `MeteorShowerActive` is true
    ([MeteorShowerSystem](MeteorShowerSystem.md#remotes-and-data)).
  - A flip or a meteor arriving gets the clock's tick bump (`CLOCK_TICK`, skipped under reduced
    motion).
- **Layout:** the label's place comes from its own `Position`, `Size` and `AnchorPoint` against the
  clock frame's size, plus its `TextBounds` and `TextXAlignment`, so the final-seconds tick (a
  `UIScale` on the label) doesn't move the icons. The result is in Scale units of the clock frame,
  so the HUD's arrival `UIScale` doesn't apply twice. A text-bounds or frame-size change queues one
  layout `LAYOUT_DELAY_SECONDS` (0.1) later, so the arrival tween can't make it run every frame.
  Icon size: `SIZE_SHARE` of the time line's height (0.78 read as a speck in Studio, so 1).
- **Config:** `HUDConfig.DAY_CLOCK.STATUS_ICONS` (names, images, sunrise and sunset hours, sizes).
- **Icons:** drawn by [color_icons.mjs](../../tools/ui/color_icons.mjs) (`HudSun`, `HudMoon`,
  `HudMeteorShower`, sticker style), rasterised at 256 px with headless Chrome into
  `assets/ui/icons/color/png/`, and uploaded through Studio's `upload_image` (a temporary local
  server, since stopped). They aren't approved by the human yet (verify).

  | Icon | Asset ID |
  | --- | --- |
  | Sun | 84714646606291 |
  | Moon | 99418896086267 |
  | Meteor shower | 131944327527713 |

- **Tests:** `clock-tests` checks the icons, the sun/moon flips at 18:00 and 9:00, the meteor on
  and off, the layout maths (left, right alignment) and cleanup in an artist frame (172 checks);
  `DayClockRulesTests` covers `IsSunUp`.
- **Studio** (game place, 2026-11-22): the sun beside "0:21" on day 1; sun and meteor beside
  "RAID IN 0:23" during a debug shower; the moon in a raid night. On the Galaxy A06 (705x339) the
  sun and meteor sit beside the time at about the digits' height.
- **UI artist:** the row is added beside the artist's clock; they may want to restyle or move it.

## Settings: no guidance from day 10 (2026-11-22)

- **Asked** (human, chat, 2026-11-22): "there should be no more guidance after they make it to day 10".
- From `TUTORIAL.GUIDANCE_ENDS_ON_DAY` (10) of a run, `TutorialSkipClient` keeps `GuidanceEnabled`
  false, whatever the Tutorial row says. The row reads "Tutorial Done" (`SKIP.COPY.GUIDANCE_OVER`)
  with Off lit, and neither button does anything (`TutorialSkipRules`). Game place only; the lobby
  row is unchanged.
- Everything that reads `GuidanceEnabled` stops with it: the adaptive guidance pills and arrows
  (FoundationApp), FirstContact's presentation, the reveal boundary and the camera mode hook. The
  Guide panel (G) and the keyboard key hints on the left aren't guidance and stay.
- Studio (2026-11-22): on day 9 guidance was on and the row read "Tutorial"; `EndDay` to day 10
  turned `GuidanceEnabled` false, "Mine Coal 0/3" left the screen, and Settings showed
  "Tutorial Done" with Off lit. `panels-tests` covers day 9, day 10 and both buttons (575 checks).

## Camera sensitivity (QA hotfix 7, 2026-11-23)

- **Asked** (QA, via the human's brief, 2026-11-23): "camera sensitivity is too high" on mobile. A
  Camera Sensitivity slider in Settings, 0.2–2.0, saved per player, default 0.8 (1.0 = the old
  feel), PC controls unchanged.
- **Data:** `PlayerSettings.CameraSensitivity` (number), added without a `SchemaVersion` bump; Reconcile
  fills older saves with the default, and `normalizeData` clamps to the range and turns NaN, infinity
  or a non-number into 0.8. So existing players also start at 0.8 on touch.
  Sources: [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau),
  [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau).
- **Config:** `FoundationConfig.SETTINGS.DEFAULTS.CameraSensitivity = 0.8`,
  `MIN_CAMERA_SENSITIVITY = 0.2`, `MAX_CAMERA_SENSITIVITY = 2`, `CAMERA_INPUT_PATH`,
  `CAMERA_INPUT_WAIT_SECONDS` ([FoundationConfig](../../src/shared/Config/FoundationConfig.luau));
  `HUDConfig.SETTINGS.KEYS.CAMERA_SENSITIVITY`, `SETTINGS.RANGES` (each numeric setting's range),
  `PANELS.CAMERA_SENSITIVITY_ROW_NAME` (`CameraSensitivityH`) and `CAMERA_SENSITIVITY_TITLE`
  ([HUDConfig](../../src/shared/Config/HUDConfig.luau)).
- **Network:** `SettingsAction.SetCameraSensitivity = 7`; the server checks the `value` is finite and
  inside 0.2–2.0 and ignores anything else. `ProfileSnapshot` gained `cameraSensitivity`
  (`float32`); the server also publishes the `CameraSensitivity` player attribute
  ([FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau)).
  - **The ByteNet struct changed: publish the lobby and game places together.**
- **Client cache:** [PlayerSettingsClient](../../src/shared/Modules/PlayerSettingsClient.luau) clamps
  each numeric setting to its own range (`PlayerSettingsClient.Range`), rounds the sent value to
  float32 and confirms it against the snapshot, like the volumes.
- **UI:** [HUDPanels](../../src/client/UI/HUD/HUDPanels.luau) uses an authored `CameraSensitivityH` row
  if the artist adds one; until then it copies the Music row, retitles it "Camera Sensitivity", and
  orders it after Sound Effects (`LayoutOrder` one past Sound Effects when that slot is free,
  otherwise the same as Sound Effects). Sliders now map the track's 0..1 onto the setting's range,
  so volumes are unchanged. Dragging previews the speed live; release saves it.
  - **(verify)** in Studio on phone, tablet and desktop: the row sits under Sound Effects, and the
    list still shows every row down to Tutorial (the canvas isn't resized for the extra row).
  - **UI artist:** the row is a runtime copy; they may want to author it.
- **Applying it:** [CameraSensitivityController](../../src/client/Controllers/CameraSensitivityController.luau)
  requires `PlayerScripts.PlayerModule.CameraModule.CameraInput` (same client VM, so it gets the
  table the default cameras use) and wraps `CameraInput.getRotation` to multiply the returned
  `Vector2` by the setting only while the last input type is Touch (or, before any input,
  `PreferredInput` is Touch). Mouse and gamepad turns are unscaled. Each piece of the path waits
  `CAMERA_INPUT_WAIT_SECONDS`; if anything is missing or the table is read-only it warns once and
  leaves the camera alone. Game place only; the lobby camera keeps Roblox's speed.
  - **(verify)** in Studio that the current PlayerModule still calls `CameraInput.getRotation` through
    the module table each frame (reasoned from the PlayerModule source, not checked in this Studio).
- **Tests:** [camera-sensitivity-tests.mjs](../../tools/hud/camera-sensitivity-tests.mjs) (21 checks,
  also run by `settings-camera-tests.mjs`), `panels-tests` (row, title, order, 0.2–2.0 mapping;
  589 checks), `settings-client-tests` (range, default, NaN, float32 round trip; 81), and the
  `settings` suite of `tools/class-shop/run-profile-tests.mjs` (normalization, hostile values,
  endpoints, attribute and snapshot, action 7; 444). Not playtested in Studio.

## Bigger mobile sprint button (QA hotfix 7, 2026-11-23)

The touch Sprint button was a fixed 64 px (`HUD.CONTROLS.SECONDARY_DIAMETER`) to the left of Jump.
It now uses a new `"Thumb"` placement ([MobileActionButton](../../src/client/UI/MobileActionButton.luau),
[SprintController](../../src/client/Controllers/SprintController.luau)): same spot, sized to Roblox's
jump button (`THUMB_JUMP_SIZE_RATIO` = 1, never below 64 px), with `ACTION_GAP` between them. The
Drop button keeps `"Above"`. PC is unchanged. Seen in Studio on a Galaxy A06 (705×339): Sprint
matches Jump and doesn't overlap it. The settings row for Camera Sensitivity uses
`CAMERA_SENSITIVITY_ROW_LAYOUT_ORDER` 3 and the Tutorial row moved to 4, so neither ties with the
authored rows (all 2). Full review: no data-safety issues; fixed the row-order tie and the test that
couldn't catch it.

## Base Marker toggle (QA hotfix 5, 2026-11-23)

- **Asked** (QA, via the human's brief, 2026-11-23): a Settings switch to turn off the way-back-to-base
  marker ([ReturnWaypointController](../../src/client/Controllers/ReturnWaypointController.luau)).
  A saved On / Off setting `ReturnWaypoint`, default On, titled "Base Marker", built exactly like
  Camera Shake.
- **Data:** `PlayerSettings.ReturnWaypoint` (boolean), added without a `SchemaVersion` bump;
  Reconcile fills older saves and `normalizeData` keeps anything but `false` On (`~= false`).
  Sources: [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau),
  [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau).
- **Config:** `FoundationConfig.SETTINGS.DEFAULTS.ReturnWaypoint = true`
  ([FoundationConfig](../../src/shared/Config/FoundationConfig.luau));
  `HUDConfig.SETTINGS.KEYS.RETURN_WAYPOINT`, `PANELS.RETURN_WAYPOINT_ROW_NAME` (`ReturnWaypointH`),
  `RETURN_WAYPOINT_TITLE` and `RETURN_WAYPOINT_ROW_LAYOUT_ORDER` = 4; `TUTORIAL_ROW_LAYOUT_ORDER`
  moved from 4 to 5, so Camera Sensitivity (3) < Base Marker (4) < Tutorial (5) and none ties with
  the authored rows (all 2) ([HUDConfig](../../src/shared/Config/HUDConfig.luau)).
- **Network:** `SettingsAction.SetReturnWaypoint = 8`; the server reads `enabled` and rejects a
  non-boolean. `ProfileSnapshot` gained `returnWaypoint` (`bool`) at the end
  ([FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau)).
  - **The ByteNet struct changed again: publish the lobby and game places together.**
- **Attribute:** the server publishes the setting on load and on every change as the player
  attribute `ReturnWaypointConfig.ENABLED_ATTRIBUTE_NAME` ("ReturnWaypoint",
  [ReturnWaypointConfig](../../src/shared/Config/ReturnWaypointConfig.luau)), which the controller
  reads and which equals the setting name `PlayerSettingsClient` syncs. `profile-tests` and
  `settings-client-tests` fail if the two names drift apart.
- **UI:** [HUDPanels](../../src/client/UI/HUD/HUDPanels.luau) uses an authored `ReturnWaypointH` row
  if the artist adds one; until then it copies the `CameraShakeH` toggle row before binding,
  retitles it "Base Marker", sets `LayoutOrder` 4 and binds it with `bindSettingToggle`. Game place
  only; the lobby Settings panel has no such row (the lobby Tutorial row now uses order 5, still
  after its authored rows).
  - **(verify)** in Studio on phone, tablet and desktop: the row sits between Camera Sensitivity and
    Tutorial and turning it Off hides the marker outside the shield.
  - **UI artist:** the row is a runtime copy; they may want to author it.
- **Tests:** `settings` suite of `tools/class-shop/run-profile-tests.mjs` (default, normalization,
  attribute and snapshot, toggle round trip, wrong types rejected, action 8; 552 checks),
  `panels-tests` (row copied, title, order strictly between 3 and 5, Off commits; 607),
  `settings-client-tests` (default, wrong-type fallback, action 8 round trip, attribute name; 92),
  `FoundationDataTests` (new-profile default). Not playtested in Studio; no review run yet.

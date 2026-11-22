# Dev panel for the trailer maker

Status: **approved as written** (human, chat, 2026-11-22: "Approve as written").
- Asked (human, chat, 2026-11-22): "make a dev panel? The guy who is making a trailer for the game
  wants one since it would help him make the video easier. Include anything that would make it
  useful. Give it to only skardev21 for testing in the published game."
- skardev21's UserId is **9868189322**, looked up on 2026-11-22 with
  `Players:GetUserIdFromNameAsync` in Studio. The panel checks the id, not the name, because Roblox
  names can change.

## Goal

The trailer maker can set up and film any moment of a run in the published game on his own:
- clean frames with no UI;
- a free camera with smooth, repeatable moves;
- the day, raid, meteor shower, generator state or alien he wants, on demand;
- no dying in the middle of a take.

Nobody else can open it or use it. A run where it changed the game saves nothing, so his coins,
wins, best day, leaderboards and our analytics stay clean.

## Who gets it

- The allowlist lives in a **server-only** config, `src/server-shared/DevAccessConfig.luau`:
  `{ [9868189322] = "skardev21" }`. It isn't in ReplicatedStorage, so clients never see it.
- On join, each place's server sets the player attribute `DevPanelAllowed = true` for a listed
  player. The client builds the panel only when that attribute is true.
- The panel's client code ships to every client like any controller, but it does nothing without
  the server. The server checks the UserId again on **every** request.
- **In Studio every player gets the panel**, so we can build and test it. Live, only the list does.
- You won't see it in the live game yourself unless your own id is added. Test it in Studio; live,
  confirm that your account sees nothing, and skardev21 does the live pass.

## What's in it

Four tabs. The **Camera** tab changes only his own screen, so it works anywhere, any time, in both
places. The **Run**, **Aliens** and **Player** tabs change the game, so they exist only in the game
place and turn the run into a [dev run](#dev-runs).

Keys (no F-key is bound anywhere in `src/` today; F8 being unreserved by Roblox is unverified):
- **F8** opens or closes the panel.
- **F7** hides or shows all UI, with the panel open or closed.
- **F6** turns the free camera on or off.
- On touch, a small DEV button in a top corner opens the panel. While UI is hidden it fades to a
  faint corner button that brings the UI back.

### Camera tab (both places, his screen only)

- **Hide UI.** Hides:
  - every gui in PlayerGui: HUD, banners, raid arrows, and the enemy, ore, generator and beacon
    health bars;
  - Roblox's chat, player list and top bar;
  - ProximityPrompts and the touch controls;
  - tutorial guidance highlights and trails, by setting the existing client attribute
    `GuidanceEnabled` to false;
  - world billboards outside PlayerGui (the lobby best-day tags, the astronaut speech bubble) and
    player nametags, hidden locally.

  Hide UI stays hidden through cutscenes. Showing UI again puts back exactly what was there.
  It reuses `CinematicVisibilityLease`
  ([lease](../../src/client/Modules/CinematicVisibilityLease.luau)), which already covers guis
  created later. It needs a change so two holders can share it: today a second `Acquire` errors.
  The lobby gets a smaller version of the same thing.
- **Camera mode:** Normal (the game's first person), **Third person** (behind the character, with
  a zoom slider), or **Free**.
- **Free camera:**
  - Keyboard and mouse: WASD to move, E up, Q down, hold the right mouse button to look, scroll for
    speed, Shift faster, Ctrl slower.
  - Gamepad: left stick to move, right stick to look, triggers for up and down, bumpers for speed.
  - **Smoothing** slider, from snappy to a floaty glide, and an **FOV** slider from 20 to 100.
  - While the free camera is on, the game's own binds for those keys (Q drop, E interact, 1–5,
    Shift sprint) are blocked, the way cutscenes block them today.
  - His character stays where it was. Turn on god mode so it can't die while he's away.
  - Works with the game's camera owner (`CameraModeController`'s cinematic token). A cutscene that
    starts while the free camera is on still plays, and the free camera comes back afterwards.
    Today a cutscene that can't get the camera stays on black, so the controller needs a camera
    owner that cutscenes can push aside.
- **Hide my character**, locally, in Third person and Free modes.
- **Camera marks and moves**, for repeatable takes:
  - Save up to 6 marks (position, direction, FOV) and jump to any of them.
  - **Move** glides from one mark to another over 1–30 s with ease in and out.
  - **Orbit** circles the point the camera is looking at, with radius, speed and direction.
  - **Replay** runs the last move again for another take.
  - Marks last until he leaves the server; they aren't saved.
- **Time of day** (game place): a 0–24 slider and a Lock toggle. Off goes back to the real
  day/night. This is client-only because lighting already is: `DayNightController` writes
  `ClockTime` from replicated attributes
  ([DayNightController](../../src/client/Controllers/DayNightController.luau)), so it gets a local
  override attribute.
- **Depth of field:** on/off, focus distance, strength. This is a local effect under the camera.

### Run tab (game place, makes a dev run)

These run through the existing [StudioDebugHook](../systems/StudioDebugHook.md) commands, so they
take the same server paths a player would trigger.
- **Skip intro**, **Skip opening** (plays out the real opening quickly).
- **End day**; **Jump to day** 2–99. Jump to 99 then End day wins the run, for a victory shot.
- **Hold day timer:** the day doesn't end and raids don't start on their own. This is new: a
  `DayCycle` pause.
- **Start raid** (2 to the last raid in the schedule); **Start meteor shower**.
- **Generator:** add fuel (+N, or enough for the next level), **Break** it (Life Support
  Critical), **Repair**.
- **Sites:** start the nearest Signal Beacon, complete it, wake the Alien Nest, open the nearest
  supply cache, set off a Burrower ambush at the nearest ore rock.

### Aliens tab (game place, makes a dev run)

- **Spawn** Scythe (`SwordAlien`), Lancer (`RifleAlien`), Brute, Sapper or Burrower, 1–10 at a
  time, where the camera is looking. Option **Frozen**: they spawn posed and still (AI off), for
  hero shots. Uses `EnemySystem.Spawn` and `SetExternalControl`
  ([EnemySystem](../../src/server/Systems/EnemySystem.luau)).
- **Freeze all**, **Unfreeze all**, **Clear all aliens**.
- No more than 30 dev-spawned aliens alive at once.

### Player tab (game place, makes a dev run)

- **God mode:** no damage, and oxygen and hunger don't drain. Every damage path already asks
  `RunState.CanPlayerTakeDamage`
  ([RunState](../../src/server/Modules/RunState.luau)); the oxygen and hunger drains get the same
  check.
- **Heal and refill** health, oxygen and hunger.
- **Teleport:** to camp, to a site type (beacon, nest, lava tube, probe, ...), or to where the free
  camera is.
- **Give item:** weapons, tools and consumables, dropped at his feet. **Give upgrade:** Repair
  Hammer or a storage bracelet, through the real craft path (the hook's `CraftAndUse`).
- **Materials:** +N of a material to the shared pool.

A status line under the tabs shows a **DEV RUN** badge once the run is one, and the last command's
result.

## Dev runs

- The first Run, Aliens or Player command makes the run a **dev run**: a server-only flag, plus a
  replicated Workspace attribute `DevRun` for the badge. The Camera tab never does this.
- **Who can be in one.** These commands are refused while anyone not on the allowlist is in the
  server. The lobby queue lets anyone walk onto an open pad until it's full (`tryEnterZone` in
  [PartyQueueSystem](../../src/lobby/server/Systems/PartyQueueSystem.luau)), so without this rule a
  stranger's run could be jumped to day 99 and lose its rewards. In practice he plays solo (party
  size 1), or we add friends to the list as actors (they don't get the panel themselves).
- **Nothing saved, for anyone in it:**
  - No settlement: no StarDust, runs played, wins, best day, kills or astronauts returned, so no
    leaderboard changes either. `RunSettlementSystem.settle` and its departure listener skip the
    receipts ([RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau)). Leaving
    out only the profile write doesn't work: `SaveAndConfirm` waits for the run id and would retry
    forever.
  - From the moment it becomes a dev run, no Index discoveries, quest progress, tape StarDust or
    First Contact reward. Anything written before that moment stays.
  - Run, economy and onboarding analytics stop for that server.
- **The end screen still shows**, with rewards at 0 and a "Dev run: not saved" line, so a victory
  shot works. Today `publishTo` sends no recap to a player without a receipt, so this needs a
  receipt-free recap path (verify while building).
- No DataStore schema changes.

## Server / client split

- **Server, both places:** `DevAccess` (server-shared) reads the allowlist, sets
  `DevPanelAllowed`, and answers "may this player use the panel" (Studio: anyone).
- **Game server:**
  - `DevPanelSystem` (new) handles the remote, checks access and the crew rule, marks the dev run,
    and runs commands.
  - `DevRun` (new module): `IsActive()`, `Mark()`, cleared when the run resets.
  - `StudioDebugHook` exports a runner that takes a command and the player who sent it. Its
    commands then act on that player instead of "the first player". The Studio attribute path
    stays as it is.
  - The Studio helpers on other systems (`DayCycle.StudioEndDayNow`, `RaidDirector.StudioStartRaid`,
    `MeteorShowerSystem.StudioStartShower`, `SignalBeaconSystem.StudioStartBeacon`, ...) each have
    their own `IsStudio and StudioFastMode` check. Those **permission** checks move to one
    `DevAccess.CanUseDebugHelpers()`: Studio fast mode, or an active dev run. Fast mode's
    **timing** changes (30 s days, short raids, no intro) stay Studio-only, so a live dev run keeps
    real timings.
  - Small additions: the `DayCycle` hold, god-mode checks in Oxygen and HungerSystem, and the
    dev-run skips in settlement, Index, quests, tapes, First Contact reward and analytics.
- **Client:**
  - Shared panel code in `src/shared/UI/DevPanel/`: the view, free camera, camera moves and hide
    UI, used by both places.
  - A `DevPanelController` in each place's `Controllers/`. The game one adds the Run, Aliens and
    Player tabs, the time of day and the camera-token wiring.
  - It builds nothing unless `DevPanelAllowed` is true. Its `Init` stays trivial, because an `Init`
    error stops the whole client.

## Remote and validation

- A new ByteNet namespace in `src/shared/Modules/DevPanelNetwork.luau`, following
  [QuestNetwork](../../src/shared/Modules/QuestNetwork.luau).
  - `Command { requestId, action, number?, choice?, position? }`
  - `Result { requestId, code, detail }`
- The server checks, in order:
  - the sender is connected and on the allowlist (in Studio, anyone);
  - `requestId` is a positive integer and `action` is a known value;
  - 5 requests per second per player, plus a cooldown on spawns;
  - numbers are finite (`math.isfinite`), whole where they should be, and inside their configured
    range;
  - `choice` (enemy type, item, site, material) is looked up in a config table, at most 32
    characters, never used as free text;
  - `position` is finite and inside the map (`PLAYABLE_RADIUS_STUDS` plus a margin), then grounded
    with a raycast;
  - for game-changing actions, the crew rule;
  - one hook command at a time (otherwise `Busy`).
- Every accepted command is logged to the server output with the sender's UserId.
- The Camera tab sends nothing to the server.

## Config keys

- `src/server-shared/DevAccessConfig.luau` (server only): `ALLOWED_USER_IDS`.
- `src/shared/Config/DevPanelConfig.luau`: keys, the free camera's speeds, smoothing and FOV range,
  move durations, the number of marks, rate limits, the spawn cap and count, day range, the
  spawnable alien, item, upgrade, material and site lists, and panel tween timings.

## UI

- Code-built and plain: a dark panel on the right with tabs, buttons, toggles and sliders. It's a
  tool only one account sees, not a player screen, so it isn't the UI artist's art and doesn't
  restyle anything of theirs. Opening and closing use short tweens from config.
- Desktop first, because a trailer is recorded on a PC. On a phone the DEV button opens the panel
  and every button works, but flying the free camera needs a keyboard and mouse or a gamepad.

## Not included

- Slow motion: Roblox has no global time scale (verify).
- Recording: he uses his own recorder. Letterbox bars: crop them in editing.
- Controlling other players, saving camera marks between sessions, and a lobby Run tab.

## Build order

Each step is its own commit, with tests and a Studio playtest.
1. Access, `DevRun`, the settlement and reward skips, and the remote skeleton. Full review
   (remotes, saved data, economy).
2. Panel shell and the Camera tab in both places.
3. Run tab: the hook runner with a sender, and the gate split across the helper systems. Full
   review.
4. Aliens and Player tabs. Quick review.

## Acceptance checks

- **Access:** in Studio with the allowlist check forced to live rules, an unlisted player gets no
  panel, F8 does nothing, and a hand-sent `Command` packet is refused and logged. Live, your
  account sees nothing.
- **Crew rule:** with an unlisted player in the server, a Run command is refused ("not everyone
  here is on the dev list") and the run doesn't become a dev run.
- **Hide UI:** HUD, health bars, prompts, chat, top bar, touch controls and guidance highlights
  disappear. They stay hidden through a raid cutscene and come back exactly as before. In the
  lobby, best-day tags hide too.
- **Free camera:** flies smoothly, FOV and smoothing work, and Q, E and 1–5 don't drop or interact.
  A raid cutscene during the free camera plays normally and the free camera comes back.
- **Moves:** a 10 s move between two marks replays identically; an orbit circles the aim point.
- **Dev run:** Jump to 99, End day, the win and end screen show. In the profile, StarDust, wins,
  best day, kills and runs played are unchanged, and no settlement analytics event fired.
- **Aliens:** 10 frozen Brutes spawn at the aim point, unfreeze and fight, then clear. The 31st
  dev-spawned alien is refused.
- **God mode:** survives a raid; oxygen stays full outside the dome.
- **Live timings:** a dev run in a live-style Studio run (fast mode off) keeps normal day length;
  the rules tests prove the gate split didn't change fast-mode behaviour.
- **Touch:** on a Galaxy A06 emulation the DEV button opens the panel, every tab fits, and the
  buttons work.

## Risks

- This is an admin remote in the live game. The server's allowlist check is the whole defence, so
  it gets a full review, and no argument is ever used as free text.
- Exploiters can read the panel's client code, but they can't use it.
- The gate split touches about 13 systems. A mistake there could turn on Studio timings live or
  turn off a Studio helper; tests have to cover both.
- The hook was written for Studio and fast mode. Some commands may be slow or time out at real
  timings (Skip opening waits through real cinematics). Each Run button gets checked with fast mode
  off.

## Choices made in this draft (change any before approving)

1. **Crew rule:** game-changing commands only when everyone in the server is on the allowlist.
   The alternative is allowing them anywhere and accepting that strangers' runs save nothing.
2. **End screen** in a dev run shows, with rewards at 0, rather than being skipped.
3. **Free camera on phone:** not in this version.
4. **Keys:** F8 panel, F7 hide UI, F6 free camera.

## Implementation notes (2026-11-22)

Built as approved, with these differences found while building (see [DevPanel](../systems/DevPanel.md)):
- **Give upgrade** became part of **Give item**: upgrades (bracelets, pickaxes, oxygen tanks, the
  Repair Hammer) are ground tools, so they drop at the player's feet and are picked up and used the
  normal way, instead of the hook's `CraftAndUse`.
- **Hide UI** is its own module (`DevHideUI`) instead of a shared-holder change to
  `CinematicVisibilityLease`: it restores only what it hid and waits for a cutscene's lease to end
  before restoring, so the lease itself is untouched.
- **The crew rule** also counts roster members who are still loading or rejoining, not only players
  connected right now (full review finding).
- **`DevRun` is never cleared**: a game server hosts one run, so "cleared when the run resets" was
  dropped.
- **The panel stays usable during cutscenes**: its gui sits above the cutscene overlays and is kept by
  the cutscene UI lease, so Skip intro works from it.
- **The game place frees the first-person cursor** while the panel is open (a new
  `CameraModeController.SetDevPanelOpen` claim); without it the buttons couldn't be clicked.
- **Phones**: short screens get a taller panel and a one-line status.

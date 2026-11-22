# DevPanel

## Purpose

A dev panel for the trailer maker, in the published game and in Studio, from the approved
[dev-panel spec](../specs/dev-panel.md) (human, 2026-11-22: "Approve as written"). Only the
allowlisted account (skardev21, UserId 9868189322) gets it live; every player gets it in Studio.
The Camera tab changes only that player's screen. The Run, Aliens and Player tabs change the game
and make the run a **dev run**, which saves nothing for anyone.
Sources: [spec](../specs/dev-panel.md), [DevPanelSystem](../../src/server/Systems/DevPanelSystem.luau).

## Code

- **Access (both places' servers):**
  [DevAccess](../../src/server-shared/DevPanel/DevAccess.luau) reads the server-only allowlist in
  [DevAccessConfig](../../src/server-shared/DevPanel/DevAccessConfig.luau), sets the player attribute
  `DevPanelAllowed`, and answers `IsAllowed`, `IsCrewAllowed(roster)` and `CanUseDebugHelpers()`.
  The game place starts it from DevPanelSystem; the lobby from
  [DevPanelAccessSystem](../../src/lobby/server/Systems/DevPanelAccessSystem.luau).
- **Dev run:** [DevRun](../../src/server-shared/DevPanel/DevRun.luau): `IsActive`, `Mark`. Marked by
  DevPanelSystem before its first accepted command; never cleared (a game server hosts one run).
  The Workspace attribute `DevRun` only drives the panel's badge.
- **Game server:** [DevPanelSystem](../../src/server/Systems/DevPanelSystem.luau) (priority 125, after
  StudioDebugHook) handles the remote and runs the commands.
- **Shared rules:** [DevPanelRules](../../src/shared/Modules/DevPanelRules.luau) (actions, request
  validation, crew rule, rate limit, hook command strings) and
  [DevPanelMath](../../src/shared/Modules/DevPanelMath.luau) (camera smoothing, easing, orbit, the
  time-of-day darkness, sliders). Config:
  [DevPanelConfig](../../src/shared/Config/DevPanelConfig.luau).
- **Client, shared by both places** (`src/shared/UI/DevPanel/`):
  [DevPanelView](../../src/shared/UI/DevPanel/DevPanelView.luau) (the code-built panel),
  [DevCameraTab](../../src/shared/UI/DevPanel/DevCameraTab.luau),
  [DevFreecam](../../src/shared/UI/DevPanel/DevFreecam.luau),
  [DevHideUI](../../src/shared/UI/DevPanel/DevHideUI.luau).
- **Client controllers:** game [DevPanelController](../../src/client/Controllers/DevPanelController.luau)
  (all four tabs) and lobby
  [DevPanelController](../../src/lobby/client/Controllers/DevPanelController.luau) (Camera tab only).
- **Tests:** [DevPanelRulesTests](../../src/server/Tests/DevPanelRulesTests.luau) (access, crew rule,
  rate limit, hostile requests, hook strings, camera math, the dev-run analytics gate), the hook's
  live dev-run cases in [StudioDebugCommandRulesTests](../../src/server/Tests/StudioDebugCommandRulesTests.luau),
  and the god-mode case in the survival fixture
  ([survival-runtime-fixture](../../tools/onboarding/survival-runtime-fixture.luau)).

## Remotes and data

- ByteNet namespace `HundredDaysMoonDevPanel`
  ([DevPanelNetwork](../../src/shared/Modules/DevPanelNetwork.luau)), game place only:
  `DevCommand { requestId, action, number, choice, position, flag }` and
  `DevResult { requestId, code, detail }`. The lobby client never requires it.
- The server checks, in order:
  - the sender is connected and allowed; an unlisted sender gets no reply and one log line;
  - 5 requests per rolling second, plus a spawn cooldown;
  - the request shape: whole finite numbers in range, `choice` looked up in config lists (at most 32
    characters), `position` finite and inside the last reveal ring plus 40 studs, boolean flags;
  - the run is active;
  - the **crew rule**: everyone connected, plus the run's whole roster (members still loading or
    rejoining, `RunState.GetOriginalCrewUserIds`), is on the allowlist.
- Every accepted command is printed with the sender's UserId, then `DevRun.Mark` runs.
- **Nothing saved in a dev run** (the guards ask `DevRun.IsActive()`):
  - RunSettlementSystem builds the recap but applies and messages no receipt, shows StarDust 0 and
    "DEV RUN - NOT SAVED"; departures send no receipt
    ([RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau));
  - IndexSystem.Discover, QuestTrackingSystem's quest progress, TapeSystem's coins,
    TutorialProgressSystem's First Contact completion and step progress;
  - GameAnalytics, OnboardingAnalyticsSystem, the run funnel and rejoin analytics.
- No new saved data and no schema change.

## Commands

- **Run tab** goes through the Studio debug hook's commands, acting on the sender first
  (`StudioDebugHook.SubmitCommand`; see [StudioDebugHook](StudioDebugHook.md#dev-panel-2026-11-22)):
  SkipIntro, SkipOpening, EndDay, JumpToDay (2-99), StartRaid (2 to the last), MeteorShower, AddFuel
  (+20, +100), DrainShield (Break generator), RepairGenerator (600 s), StartBeacon, CompleteBeacon,
  WakeNest, OpenCache, and the Burrower ambush (OccupyNearestRock, then TriggerBurrower).
  Site teleports use GoToSite.
- **Direct commands:**
  - Hold day: `DayCycle.SetDevHold` pauses the day like a raid does
    ([DayCycle](DayCycle.md#dev-panel-day-hold-2026-11-22)). Refused while a hook command runs. End
    day and Jump to day release the hold only once the hook accepted them.
  - Aliens: `EnemySystem.Spawn` at the aim point on a 6-stud ring, grounded from just above the point
    (an alien over a hole is skipped), at most 10 per press and 30 panel aliens alive. Frozen uses
    `EnemySystem.SetExternalControl`; Burrowers are never frozen (BurrowerSystem steers them). Freeze
    skips aliens another system controls; Unfreeze releases only what the panel froze. Clear destroys
    every living non-inert alien (the Nest core stays), the way RaidDirector clears its own.
  - God mode: the server-set player attribute `DevGodMode`, honoured by `RunState.IsDevGodMode` only in
    a dev run: no damage (`CanPlayerTakeDamage`), a full tank (Oxygen still updates
    `IsInsideShield`/`IsInsideAirZone`, so the visor, light and sound change as usual), no hunger drain.
  - Heal, teleport to camp (`RunOpeningSystem.GetRecoveryCFrame`) or to a point (grounded from just
    above it, velocity zeroed), give an item (ground tools as loadout pickups, the rest as world items,
    at the player's feet), add a material to the shared pool.

## Client

- F8 opens the panel, F7 hides all UI, F6 toggles the free camera; touch screens get a DEV button
  (no button on desktop, so it never shows in a recording).
- The panel's ScreenGui has DisplayOrder 2,000,000 and the `RaidCutsceneOverlay` attribute, so it
  stays usable over cutscenes; its own `DevPanelGui` attribute keeps Hide UI off it.
- While open, the game place frees its first-person cursor through
  `CameraModeController.SetDevPanelOpen` ([CameraMode](CameraMode.md#dev-panel-camera-owners-2026-11-22)).
- **Free camera and third person** use CameraModeController's new yieldable owners: any other
  camera request (a cutscene, the fabricator) takes the camera back at once; the free camera comes
  back when the camera is free again, third person goes back to normal. The lobby host sets the
  camera to Scriptable itself and refuses while the class menu holds it.
- **Hide UI** ([DevHideUI](../../src/shared/UI/DevPanel/DevHideUI.luau)) hides PlayerGui guis
  (including later ones), CoreGui and the top bar, ProximityPrompts, world billboards, other players'
  name tags and guidance (`GuidanceEnabled` false). It restores only what it hid, and waits for the
  game's cutscene lease to end before restoring. It does not use CinematicVisibilityLease (the spec
  suggested extending the lease; a separate module avoided changing it).
- **Time of day** writes the client-only Lighting attribute `DevClockOverride`; DayNightController
  applies it with a darkness from `DevPanelMath.DarknessForClock` and relights at once on change
  ([DayNight](DayNight.md#dev-panel-time-override-2026-11-22)).
- **Depth of field** adds a local DepthOfFieldEffect and switches the world's off while it is on.

## Known issues

- Not verified in Studio: clicking panel buttons. Studio's simulated mouse reached no GUI in this
  session (the game's own Settings button didn't open either), so Camera-tab buttons (marks, glide,
  orbit, third person, depth of field) and every button press were only exercised through keys, the
  remote and code review. Click through them once in Studio (verify).
- Not verified: the lobby panel (its Studio was closed), a real phone, a live server with the real
  allowlist (only skardev21 can test that; Studio's player is that account too).
- Exploiters can read the panel's client code; the server's allowlist check is the whole defence.
- Roblox's own Freecam (Shift+P) also exists for accounts with edit access to the place.

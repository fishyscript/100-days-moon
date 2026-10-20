# StudioDebugHook

## Purpose

A Studio-only server System. It lets an agent driving Studio through the Studio
MCP get past the run opening, end a day, jump to a day or start a raid, through
the same server paths a player would trigger. It implements the
[approved opening-skip spec](../specs/studio-opening-skip.md). It adds no
remotes, datastore schema or client code. Every control needs both
`RunService:IsStudio()` and the server Workspace `StudioFastMode` attribute.
Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[spec](../specs/studio-opening-skip.md).

## Code

- Server: [StudioDebugHook.luau](../../src/server/Systems/StudioDebugHook.luau),
  priority 120, discovered by the [loader](../../src/server/init.server.luau)
  after DayCycle, RunOpeningSystem and RaidDirector. Outside Studio, `Init`
  returns before any attribute write or connection. In Studio the listeners
  stay installed with fast mode off, so disabled requests are rejected and fast
  mode can be turned on later.
- Shared: [StudioDebugCommandRules.luau](../../src/shared/Modules/StudioDebugCommandRules.luau),
  pure `Parse(raw, maxLength)` and `Validate(command, context)`.
- Studio helpers on other systems, each gated on Studio and fast mode:
  `DayCycle.StudioEndDayNow` and `StudioSetDayBeforeBoundary`
  ([DayCycle note](DayCycle.md#studio-debug-hook)), and
  `RaidDirector.StudioStartRaid` and `StudioSyncCadence`
  ([RaidDirector note](RaidDirector.md#studio-debug-hook)). The hook also uses
  two ungated read-only helpers that run on live servers too:
  `RaidDirector.IsRaidBusy` ([RaidDirector](../../src/server/Systems/RaidDirector.luau))
  and `ShieldGenerator.GetFuelIntakeCFrame`
  ([ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau)).
- Tests: [StudioDebugCommandRulesTests.luau](../../src/server/Tests/StudioDebugCommandRulesTests.luau)
  has parser and range cases, plus an offline runtime that runs the real hook
  and DayCycle source with a deterministic scheduler and server doubles, and
  the RaidDirector Studio helpers, with RaidDirector's own `isStudioFastMode`
  gate, against controlled queue state. Both run by
  default in [run-rules-tests.mjs](../../tools/expedition-integration/run-rules-tests.mjs).
- Related: [RunOpeningSystem note](RunOpeningSystem.md#studio-debug-hook); the
  agent how-to is the "Studio debug hook" section of [AGENTS.md](../../AGENTS.md).

### Commands and real paths

| Command | Allowed when | Behavior |
| --- | --- | --- |
| `SkipOpening` | run active, phase is not NormalRun | Waits through Blackout. Moves available ground pickaxes within pickup reach and calls `WorldItemSystem.TryPickupLoadoutItem`, which calls `LoadoutSystem.TryAcquireStarterPickaxe` and consumes the ground item. Damages only living `Raid/FirstContact/` enemies across all waves with `EnemySystem.Damage`, credited to a living participant, plus the accepted-hit tutorial and combat analytics calls melee makes. An `Aborted` raid-1 attempt does not end the command: it keeps clearing the opening's retry (detail `WaitingForFirstContactRetry`). It needs an observed `OnRaidFinished` Cleared outcome, waits through the real construction cinematic, then delivers one required corpse at a time until level 1 and NormalRun. |
| `SkipOpening:RestoreGenerator` | same | Same opening path, but stops on entering RestoreGenerator without touching fuel. |
| `EndDay` | NormalRun, no cinematic, no day banner | Calls `DayCycle.StudioEndDayNow`. The existing Start loop then runs `advanceNormalDay`, publishes `CurrentDay`, fires `OnDayAdvanced` and applies the rescue bonus and raid cadence. Allowed while a raid runs, waits or is queued, like a natural boundary. Done on the first published day above the starting day, with Detail `Day=<n>` for the day actually reached: a rescue delivered before the loop's next tick (up to `STATE_REPLICATION_INTERVAL_SECONDS`) adds its bonus to that one boundary. A winning boundary still ends the run, so the command reports Failed/RunEnded. |
| `JumpToDay:n` | same, and `CurrentDay < n < TOTAL_DAYS_TO_WIN` | With `k` delivered rescues, silently sets the module day to `n - 1 - k`, syncs cadence for that day and requests EndDay in the same resumption. Rejects if the pre-boundary day would move backwards. Only the final day is published. Done only on day `n` exactly; passing it fails `DayOvershoot:Expected=n:Actual=m`, with `RescueDuringBoundary:` after `DayOvershoot:` when the delivered count changed after the command was accepted. |
| `StartRaid` / `StartRaid:index` | same, and no raid running, waiting or queued (`RaidBusy`) | Calls `RaidDirector.StudioStartRaid`, which validates the index (2 through `#GameConfig.RAIDS.SCHEDULE`) and uses the real `startRaid` path. Uses a unique `StudioRaid_` counter id and a raid number above 1, without consuming the recurring-raid sequence. Done means its cinematic or a later raid state was published, not that the raid finished. |

Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
[EnemySystem](../../src/server/Systems/EnemySystem.luau),
[MeleeSystem](../../src/server/Systems/MeleeSystem.luau),
[RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau),
[DayCycle](../../src/server/Systems/DayCycle.luau),
[RaidDirector](../../src/server/Systems/RaidDirector.luau).

### Fuel delivery (correction to the spec)

Moving untouched fuel straight into the intake is not enough: required corpses
start at Revision 0. The hook picks a living participant who can act and is not
carrying, and a World-state, unowned required corpse. It can move the
participant to `RunOpeningSystem.GetRecoveryCFrame` near camp if they are out of
carry reach, or once after an obstructed delivery. It moves the corpse to that
participant with `SetItemCFrame`, then calls `TryBeginDrag` and `EndDrag` aimed
at `ShieldGenerator.GetFuelIntakeCFrame()` without yielding. That keeps the
revision, last interactor, PickUpFuel/DeliverFuel observations, class
multiplier, release callback and the generator's overlap scan. A pickup or
release exception fails the command and releases only the hook's own matching
drag. No AddFuel, level, phase or progression shortcut is used. Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
[ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau).

One 20-raw corpse covers the 20-raw onboarding requirement. The hook stops
feeding at level 1; the other corpses stay ordinary fuel for the opening system.
`GetFuelIntakeCFrame` reads the nullable intake upvalue, so it is safe before
generator Init. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau),
[RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau),
[ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau).

Unlike a direct loadout grant, the ground pickup path removes each claimed
pickaxe. Unclaimed opening pickaxes stay protected from idle cleanup until run
end or another opening; there is no NormalRun pickaxe cleanup. The hook waits
for CollectPickaxes and retries claims as participants become ready. There is no
enemy landing state: living opening enemies are eligible after the cinematic,
and polling covers late registration and deferred corpse creation. Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau),
[WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
[RaidArrival](../../src/server/Modules/RaidArrival.luau).

### Days and raid cadence

Day length is captured in reset and `CompleteOpening` and shared by the loop and
the hook. EndDay sets the clock to `os.clock() - normalDayLength`, which allows
exactly one boundary and a full next day. Publishing JumpToDay's intermediate
day would show an extra banner, so that setter changes module state only. The
hook checks the opening, cinematic and banner gates (Day 1 included) before the
set, sync and end calls, which never yield. Day commands are not gated on raid
state: a raid waiting to start re-reads the banner deadline, and the queue keeps
the higher-day raid. Only StartRaid uses `IsRaidBusy`, which also covers the
otherwise invisible wait before a raid cinematic and its result hold. Sources:
[DayCycle](../../src/server/Systems/DayCycle.luau),
[hook](../../src/server/Systems/StudioDebugHook.luau),
[RaidDirector](../../src/server/Systems/RaidDirector.luau),
[HUDBannerRules](../../src/shared/Modules/HUDBannerRules.luau).

With no rescued astronauts, JumpToDay:20 syncs at day 19 and crosses to cycle
19, so it does not schedule a raid. After the banner clears, one more EndDay
reaches day 21 and schedules the OuterPressure (day-20) tier. The sync uses the
pre-boundary day instead of rebuilding rescue history, and it does not reset
recurring ids or numbers. Sources:
[RaidDirector](../../src/server/Systems/RaidDirector.luau),
[RaidCadenceRules](../../src/server/Modules/RaidCadenceRules.luau).

## Remotes and data

No remotes. The agent writes `StudioDebugCommand` on the server Workspace; the
hook clears it once read and reports through `StudioDebugStatus` (Idle,
Running, Done, Rejected, Failed), `StudioDebugDetail` (current step, reached
day or raid id, or the rejection or failure cause) and `StudioDebugRevision`.
Commands are case sensitive, contain no whitespace and take at most one colon;
numeric arguments are decimal digits only. Init clears a saved command instead
of running it. Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[command rules](../../src/shared/Modules/StudioDebugCommandRules.luau).

Revision goes up for every non-empty request, rejections included, so each
response can be told apart. One command runs at a time; a second one is
Rejected/Busy. While a newer rejection is showing, the running job's Running
progress is not published. Its Done or Failed result always lands under a new
revision, with the detail prefixed `Job<revision>:` when a later rejection took
the job's own revision. So an agent polls until the revision rises and the
status is terminal, and reads the prefix to match a result to its command.
Source: [hook](../../src/server/Systems/StudioDebugHook.luau).

The hook polls only while a command runs, every `POLL_SECONDS`. Each opening
phase gets its own `PHASE_TIMEOUT_SECONDS`, and other commands have the same
bounded wait. A run state change, a fast-mode change (even off and back on), a
phase regression or an impossible revision jump stops the command as Failed.
Leaving FirstContact without an observed Cleared fails with
`FirstContact:ClearNotObserved`, so an opening that falls back to
AdvanceWithoutReward is never reported as a skip. Fuel details distinguish
NearbyAliens, WorldLevelNotReady, NoEligibleParticipant, pickup refusal, missing
intake or corpse, and an obstructed or outside-intake delivery. Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau).

Cancelling stops further hook inputs; it does not undo real-system actions
already taken. A started raid carries on, can queue a natural raid behind it,
and uses up an attack-direction seed. Turning fast mode off switches later raid
timing reads to normal timing. The hook never clears unrelated enemies to force
fuel acceptance. Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[RaidDirector](../../src/server/Systems/RaidDirector.luau).

Data saved: nothing new. The opening calls
`TutorialProgressSystem.CompleteFirstContactForUserId`, which handles profile
readiness and completion messaging. Real pickups, delivery and combat
observations update tutorial and analytics state, and credited kills count
toward departure receipts. Studio uses `ProfileStore.Mock`, not live profiles.
Sources: [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau),
[RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau),
[PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau).

## Config

Keys in [GameConfig.luau](../../src/shared/Config/GameConfig.luau) that the
hook reads:

- `STUDIO_TEST.ATTRIBUTE_NAME`, and `STUDIO_TEST.DEBUG_HOOK`
  (`COMMAND_ATTRIBUTE`, `STATUS_ATTRIBUTE`, `DETAIL_ATTRIBUTE`,
  `REVISION_ATTRIBUTE`, `MAX_COMMAND_LENGTH`, `POLL_SECONDS`,
  `PHASE_TIMEOUT_SECONDS`, `HOSTILE_KILL_DAMAGE`)
- `RUN.TOTAL_DAYS_TO_WIN`
- `RUN_OPENING.PHASES`, `RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT`,
  `RUN_OPENING.PICKAXES.ITEM_ATTRIBUTE_NAME` and
  `RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME`
- `RAIDS.SCHEDULE`, `RAIDS.GAME_MAP_NAME`, `RAIDS.ATTRIBUTES.ID` and `STATE`,
  `RAIDS.STATES` (`IDLE`, `ABORTED`) and
  `RAIDS.PRESENTATION.ENEMY_SOURCE_ATTRIBUTE_NAME`
- `ENEMIES.TAG_NAME`, `GENERATOR.FIRST_ACTIVE_LEVEL`,
  `MAP_GENERATION.ATTRIBUTES.LEVEL_READY_PREFIX` and
  `WORLD_ITEMS.MAX_DRAG_DISTANCE`

Source: [hook](../../src/server/Systems/StudioDebugHook.luau).

Read by the Studio helpers instead: `STUDIO_TEST.DEBUG_HOOK.RAID_ID_PREFIX`
by `RaidDirector.StudioStartRaid`. DayCycle captures
`STUDIO_TEST.DAY_LENGTH_SECONDS` as the day length when fast mode is on at
reset or `CompleteOpening`, and `StudioEndDayNow` rewinds by that captured
length. Sources:
[RaidDirector](../../src/server/Systems/RaidDirector.luau),
[DayCycle](../../src/server/Systems/DayCycle.luau).

## Known issues

- Set fast mode before Play so the opening's captured timers are short too.
  Send commands only once RunState is Active; requests during map generation or
  Waiting are Rejected/RunNotActive. The day-one timestamp is
  `OpeningDayOneStartedAt`. Sources:
  [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau),
  [DayCycle](../../src/server/Systems/DayCycle.luau).
- `SkipOpening:RestoreGenerator` leaves survival pressure on: the refueling
  oxygen and recovery budget keeps running while the agent looks at the carry
  step. Source: [GameConfig](../../src/shared/Config/GameConfig.luau).
- StartRaid does not kill recurring enemies. A player clears them, or the
  `RAIDS.FAILSAFE_SECONDS` failsafe aborts the raid. Fast days keep running
  during every command; read the day recorded in Detail. Sources:
  [RaidDirector](../../src/server/Systems/RaidDirector.luau),
  [DayCycle](../../src/server/Systems/DayCycle.luau).
- A raid already queued before JumpToDay keeps its own day's difficulty unless
  the jump's boundary queues a higher-day raid. With no rescues JumpToDay:20
  queues none, so check for a queued raid before reading the next raid's tier.
  Source: [RaidDirector](../../src/server/Systems/RaidDirector.luau).
- (verify) Authored generator geometry, real obstruction and clearance, server
  carry packets and UI flicker, character camera jumps, deferred engine death
  and physics, and phone/tablet/desktop banners and cinematics need an
  authorized dev-place Play session. The offline doubles can't establish them.
  Sources: [runtime tests](../../src/server/Tests/StudioDebugCommandRulesTests.luau),
  [WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau).
- (verify) A day boundary or JumpToDay while a raid is mid-wave, and a
  SkipOpening that clears the raid-1 retry, are covered offline only.
  Source: [runtime tests](../../src/server/Tests/StudioDebugCommandRulesTests.luau).
- (verify) Team Test `IsStudio()` behavior is unconfirmed. Don't save enabled
  Studio or debug attributes into a place. Outside Studio the hook does no Init
  work, but the loader still prints Initialized and Started for every System.
  Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
  [loader](../../src/server/init.server.luau).

## Studio check (Claude, 2026-10-20)

Game place 114300851838412, Play, `StudioFastMode` on (removed afterwards).
Source: night session log, 2026-10-20.

- **Rejections:** each was Rejected with no state change and the revision
  bumped. `JumpToDay:abc` and `JumpToDay:2.5` gave BadInteger; `JumpToDay:0`
  and `JumpToDay:999` gave DayOutOfRange; `StartRaid:1` gave
  RaidIndexOutOfRange; `EndDay` during the opening gave NotNormalRun; `Bogus`
  gave UnknownVerb; `SkipOpening:Foo` gave BadArgument.
- **SkipOpening**, sent right after spawn, reached NormalRun Day 1 in 7–8 s
  across four runs. The construction cinematic played,
  `OpeningDayOneStartedAt` was set, the generator reached level 1, and the
  console showed no new warnings. A second command sent during it was
  Rejected/Busy, and the job's result still landed as `Job9:NormalRun:Day=1`.
- **EndDay** twice gave Day=2 and then Day=3, with the HUD banner "Day 2 /
  A New Day Begins". The cadence raid (raid 2, `NightRaid1_SecondContact`)
  started its cinematic right after the day-3 boundary.
- **JumpToDay:20** landed on day 20 while that raid's cinematic began.
- **StartRaid** was Rejected/RaidBusy while raid 2 ran. In a fresh run it gave
  `RaidStarted:StudioRaid_1_SecondContact:Cinematic`, then Dropping, then
  Active. The client banner read "The Aliens Are Attacking! / Defend the
  Shield!".
- **Not checked:**
  - `SkipOpening:RestoreGenerator`
  - the day-20 difficulty of the next raid
  - which trigger (shot hook or Active fallback) fired the raid banner
  - screenshots, since screen captures timed out that night
- **Fast mode loses idle runs:** about a minute after power-up the level-1
  generator drains, the shield drops and an idle player suffocates. Send
  follow-up commands quickly, or turn fast mode off after `SkipOpening` if
  you don't need more commands.

# Studio opening skip (debug hook)

Status: **approved** by the human in chat on 2026-10-20, with the open questions taken as recommended. Built the same night.

## Goal

Let an agent driving Studio through the Studio MCP get past the run opening,
and optionally jump to a day or start a raid, so unattended playtests can reach:

- the bracelet and coal guidance steps that follow power-up
- a real day boundary (the day 1→2 check from `dce1705`, the New Day banner)
- a real recurring raid, with its cutscene and raid-intro banner

**Why.** The 2026-10-19 night run stalled at RestoreGenerator. Finishing that
phase means carrying an alien corpse to the generator. That takes a held click
while walking, and the Studio MCP runs input calls one after another, so it
can't do both (night code track wrap-up, [session-log.md](../session-log.md)).
Picking up the pickaxe (aim, then E) already works through the MCP. So does
clearing First Contact with a server script.

**Not a goal.** Cutting what players do in a live run, or replacing the human
playtest on a phone. Carrying coal to the grinder has the same held-click
problem; this hook only gets the run *to* that step (see Open questions).

## Constraints

- **Studio only.** The hook does nothing unless `RunService:IsStudio()` is true
  **and** the Workspace attribute `StudioFastMode`
  (`GameConfig.STUDIO_TEST.ATTRIBUTE_NAME`) is `true`. Both are checked when a
  command arrives *and* again before each step. This is the same check
  `isStudioFastMode()` makes in [DayCycle.luau](../../src/server/Systems/DayCycle.luau),
  [RunOpeningSystem.luau](../../src/server/Systems/RunOpeningSystem.luau) and
  [RaidDirector.luau](../../src/server/Systems/RaidDirector.luau).
- **Runs inside the real server systems.** `execute_luau` from the command bar
  gets its own copies of the modules, not the running ones. The assert in
  [ExpeditionStudioChecks.luau](../../src/server/Tests/ExpeditionStudioChecks.luau)
  says so: "Command Bar modules do not share the running server state". So the
  hook is a normal server System, loaded by
  [init.server.luau](../../src/server/init.server.luau) alongside the others.
  The agent talks to it by setting a Workspace attribute from the server
  context. The DataModel is shared, so the running hook sees that attribute.
- **Real code paths.** Every step goes through what a player would trigger:
  the same transitions, timers, cinematics, banners and analytics calls. The
  hook only stands in for the *inputs* the MCP can't produce. It never writes
  phase attributes, day attributes or generator level directly.
- **Server authoritative, no remotes.** No RemoteEvent or RemoteFunction is
  added. Attributes a client sets on Workspace don't replicate to the server,
  so a client can't trigger the hook.
- Tunables go in `GameConfig.STUDIO_TEST` (AGENTS.md hard rule 5).

## How the opening works today (what the hook drives)

From [RunOpeningSystem.luau](../../src/server/Systems/RunOpeningSystem.luau):

| Phase | Leaves when | What the hook does |
|---|---|---|
| Blackout | timer (`STUDIO_FAST_MODE.BLACKOUT_SECONDS` = 0.1 s) | waits |
| CollectPickaxes | `RunOpeningRules.ShouldBeginFirstContact`: at least one participant has claimed a pickaxe, and every claim is in or the timer ran out | gives every participant who can still claim one the starter pickaxe through `LoadoutSystem.TryAcquireStarterPickaxe` (the function a ground pickup calls) |
| FirstContact | raid 1 ends `Cleared` → `beginOpeningCompletion` → success hold → generator construction cinematic → `transitionTo(RestoreGenerator)` | kills each living raid enemy through `EnemySystem.Damage`, credited to a participant, after the enemies land; then waits through the real cinematic |
| RestoreGenerator | `ShieldGenerator` reaches `FIRST_ACTIVE_LEVEL` → `completePowerUp` → `DayCycle.CompleteOpening` | moves each required fuel corpse onto the generator's fuel intake, so the real `consumeOverlappingFuelItems` loop takes it in |
| NormalRun | — | done |

`SkipOpening` can start from any of these phases, so it also works after the
agent has done some steps by hand.

## Commands

The agent sets one string attribute. The hook clears it, runs the command and
reports back through status attributes. One command runs at a time.

| Command | Allowed when | What it does |
|---|---|---|
| `SkipOpening` | run active, phase is not NormalRun | drives the opening to NormalRun as in the table above |
| `SkipOpening:RestoreGenerator` | same | stops once RestoreGenerator starts, so the carry step itself can be tested |
| `EndDay` | NormalRun, no day banner showing | ends the current day now. DayCycle's own loop then crosses the boundary: `advanceNormalDay`, the banner attribute, `OnDayAdvanced`, raid cadence and the rescue day bonus all run as normal |
| `JumpToDay:<n>` | NormalRun, `CurrentDay < n < TOTAL_DAYS_TO_WIN` | silently sets the day to `n − 1` and syncs the raid cadence count, then runs `EndDay`, so the step into day `n` is a real boundary |
| `StartRaid` | NormalRun, no raid running or queued | starts a recurring raid at the current day's difficulty, through RaidDirector's own `startRaid` |
| `StartRaid:<index>` | same | same, using `GameConfig.RAIDS` schedule entry `<index>` (2 or higher; entry 1 is the opening raid) |

`JumpToDay` sets the day silently because a real crossing per day would replay
every banner and queue raids along the way. Only the last boundary needs to be
real.

### Attributes (all on Workspace, names in config)

| Attribute | Written by | Values |
|---|---|---|
| `StudioDebugCommand` | agent | a command string from the table; the hook resets it to `""` once read |
| `StudioDebugStatus` | hook | `Idle`, `Running`, `Done`, `Rejected`, `Failed` |
| `StudioDebugDetail` | hook | current step (`WaitingForHostiles`, `Cinematic`, …) or why it was rejected or failed |
| `StudioDebugRevision` | hook | goes up by one for each command accepted, so the agent can tell a new result from an old one |

How an agent uses it, through `execute_luau` in the server context:

```lua
workspace:SetAttribute("StudioFastMode", true) -- before Play, so the opening timers are short too
workspace:SetAttribute("StudioDebugCommand", "SkipOpening")
-- poll StudioDebugStatus / StudioDebugRevision until Done or Failed
```

### Validation

- The command must be a string of at most `MAX_COMMAND_LENGTH` characters,
  made of a known verb and, if the verb takes one, a single argument.
  - The argument for `JumpToDay` and `StartRaid` must be a finite integer in
    range. Anything else is `Rejected`, including NaN, a fraction, a negative,
    or extra `:` parts.
- A new command while one is `Running` is `Rejected` with the detail `Busy`.
- Each wait has a timeout from config. If a phase doesn't move within it,
  the command ends `Failed` with the phase it was stuck in. It does **not**
  fall back to `ShieldGenerator.AddFuel` or any other shortcut. A stall here
  means the real path broke, and the agent should report that.
- If the run ends, or `StudioFastMode` turns off, while a command runs, the
  command stops and ends `Failed`. The hook checks this the same way
  `RunOpeningSystem` checks its own `lifecycleToken`.

## Server / client split

Server only. Clients see the result through the attributes and remotes the
real systems already publish: the phase, the day, the raid snapshot and the
cinematic attributes. No client code changes.

## Files

New:

- `src/server/Systems/StudioDebugHook.luau`: the System. Priority above
  RunOpeningSystem (102), for example 120. `Init` returns at once, making no
  connections, unless `RunService:IsStudio()`. Otherwise it listens to
  `GetAttributeChangedSignal(COMMAND_ATTRIBUTE)` and runs each command in
  `task.spawn`.
- `src/shared/Modules/StudioDebugCommandRules.luau`: pure `Parse(raw: any)`,
  which returns `{ verb, argument }` or a reject reason, plus the range checks.
- `src/server/Tests/StudioDebugCommandRulesTests.luau`: parser tests (bad
  types, NaN, ranges, unknown verbs, extra parts). Added to the default list
  in `tools/expedition-integration/run-rules-tests.mjs`.

Small additions to existing systems. Each new function checks `IsStudio()`
and fast mode itself and returns `false` otherwise, so calling it from
anywhere else is harmless too:

- [DayCycle.luau](../../src/server/Systems/DayCycle.luau)
  - `StudioEndDayNow(): boolean`: sets `normalDayStartedAtClock` back by one day
    length. The day length moves from a local in `Start` to module level so
    both read the same value.
  - `StudioSetDayBeforeBoundary(day: number): boolean`: sets `CurrentDay` and
    publishes it, without firing `OnDayAdvanced`.
- [RaidDirector.luau](../../src/server/Systems/RaidDirector.luau)
  - `StudioStartRaid(scheduleIndex: number?): boolean`: builds the same
    definition shape as `recordDayAdvance`, but with
    `STUDIO_TEST.DEBUG_HOOK.RAID_ID_PREFIX` and a raid number of 2 or higher.
    It calls `startRaid` directly (no queue) and does not touch
    `recurringRaidsScheduled`.
  - `StudioSyncCadence(day: number): boolean`: sets `normalCyclesCompleted` to
    what `RaidCadenceRules.RecordDayAdvance` would have counted by `day`,
    ignoring rescue bonuses: `max(0, day − NORMAL_START_DAY)`.
- [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau):
  read-only `GetFuelIntakeCFrame(): CFrame?`. `getFuelIntake` is local today.

These need no changes:

- Living enemies are found with `CollectionService:GetTagged(ENEMIES.TAG_NAME)`
  and `EnemySystem.IsAlive`.
- Required fuel corpses are found by their `RUN_OPENING.CORPSE_FUEL`
  required attribute, inside `WorldItemSystem.GetWorldItemsContainer()`.

Docs on close-out: the RunOpeningSystem, DayCycle and RaidDirector notes in
`docs/systems/`, and a short "Studio debug hook" section in the Studio MCP
how-to that agents read (verify which doc that is).

## Config keys

Added to `GameConfig.STUDIO_TEST`:

```lua
DEBUG_HOOK = {
	COMMAND_ATTRIBUTE = "StudioDebugCommand",
	STATUS_ATTRIBUTE = "StudioDebugStatus",
	DETAIL_ATTRIBUTE = "StudioDebugDetail",
	REVISION_ATTRIBUTE = "StudioDebugRevision",
	MAX_COMMAND_LENGTH = 48,
	POLL_SECONDS = 0.25,
	PHASE_TIMEOUT_SECONDS = 60, -- per phase; the construction cinematic must fit
	HOSTILE_KILL_DAMAGE = 100000, -- finite, so EnemySystem.Damage accepts it
	RAID_ID_PREFIX = "StudioRaid_",
},
```

## Data saved

Nothing new. `SkipOpening` clears raid 1 for real, so
`TutorialProgressSystem.CompleteFirstContact` runs. In Studio,
`PlayerDataService` uses `ProfileStore.Mock`
([PlayerDataService.luau](../../src/server-shared/Data/PlayerDataService.luau),
line 68), so nothing reaches a live DataStore.

## Why it can't fire on a live server

1. Every entry point (`Init`, each command, each new `Studio*` function) checks
   `RunService:IsStudio()`. It is false on Roblox game servers, so even a
   developer-console server command that sets the attribute does nothing.
2. It also needs `StudioFastMode`, which nothing in `src/` sets. Only an agent
   or a human in Studio sets it.
3. No remotes. Client-set Workspace attributes don't replicate to the server.
4. On a non-Studio server, `Init` makes no connections, so the hook costs
   nothing there.
5. (verify) Whether `IsStudio()` is true on Team Test servers. If it is, the
   fast-mode attribute is still required, and it's still the dev place only
   (AGENTS.md hard rule 2).

## Acceptance checks (Studio Play, dev place)

1. With `StudioFastMode` on, `SkipOpening` right after spawning reaches
   NormalRun. Along the way:
   - the generator construction cinematic plays
   - `DayOneStartedAt` is set
   - coal and bracelet guidance shows on the HUD
   - the console has no new warnings
2. `SkipOpening:RestoreGenerator` stops in RestoreGenerator with the fuel
   corpses still on the ground.
3. `EndDay` on day 1 shows the New Day banner and moves to day 2. After a
   second `EndDay`, a recurring raid queues (`CYCLES_PER_RAID` = 2).
4. `JumpToDay:20` ends on day 20 with one banner (19→20), and the next raid
   uses the day-20 difficulty.
5. `StartRaid` plays the UFO cutscene and the raid-intro banner on the first
   shot, and the raid ends `Cleared` or `Aborted` as normal.
6. Each of these sets status `Rejected` and changes nothing: `StudioFastMode`
   off; `JumpToDay:abc`, `JumpToDay:0`, `JumpToDay:999`; `StartRaid:1`;
   a second command while one is running.
7. Running the same build in a non-Studio context, the hook prints no
   initialization work beyond `[Server] Initialized StudioDebugHook`.
8. Touch: not applicable. No player-facing input. The screens it unlocks are
   checked at phone size with the screenshots the night runs already take.

## Open questions

1. **Real raid timing.** `StudioFastMode` also shortens the raid warning, drop
   lead and cutscene shots (`RAIDS.STUDIO_FAST_MODE` and the cutscene's
   `STUDIO_FAST_MODE` in GameConfig). With the hook gated on fast mode, raids
   it starts use the short timings, so "the banner lands on the real first
   shot" still needs a human. **Recommended:** accept that for v1. Raids read
   fast mode on every call, so a later version could let the agent turn fast
   mode off once `StartRaid` is accepted, if the hook latches the gate when
   the command arrives.
2. **Coal carry.** Getting coal to the grinder has the same held-click problem.
   **Recommended:** leave it out of this spec. If needed, add a
   `DeliverCoal` verb later that moves required coal into the grinder's
   capture zone the same way fuel is moved here.
3. **Leftover ground pickaxes.** The hook gives pickaxes straight to the
   loadout, so the spawned ground pickaxes stay on the ground until the
   opening cleanup. **Recommended:** leave them; only Studio runs see them.

## Addendum: `DeliverCoal` (approved in chat, 2026-10-20)

The human approved adding open question 2 ("Yes, add a DeliverCoal command
to the debug hook ... and use it to test the coal counter", chat
2026-10-20). Why: the night check of the tutorial coal counter
(`d8a50ce`) stalled. The nearest coal node was about 100 studs from the
grinder, and carrying coal takes the same held click while walking.

| Command | Allowed when | What it does |
|---|---|---|
| `DeliverCoal` | NormalRun, run active, no cinematic, grinder powered and machines ready | delivers one coal piece into the grinder |
| `DeliverCoal:<n>` | same, `1 <= n <= MAX_COAL_PIECES` | delivers `n` pieces one at a time |

Per piece:

1. Find a loose coal world item (Coal fragment or chunk item type, `State`
   World, not dragged, not already claimed by the grinder). Prefer
   `OpeningRequiredCoal` drops.
2. If there is none, mine one out of the nearest coal ore node. Use the same
   server function an accepted `MiningRequest` hit runs, credited to the
   participant, so the node's stages and `OpeningCoalSystem.SpawnDrop` run
   as for a player. That needs a small gated `MiningSystem.StudioMineNode`
   helper if the hit path is local; it must skip only the client-input
   checks (aim and reach), never the node's own rules. If this can't be
   done without copying mining rules, the command fails with
   `NoLooseCoal` instead, and the agent mines by hand.
3. Carry it the way fuel is carried:
   - if the participant is farther than the drag distance from the grinder,
     move them once to a safe spot near camp
   - move the piece to the participant
   - `WorldItemSystem.TryBeginDrag`
   - `EndDrag` at the grinder's capture point (a new read-only
     `GrinderSystem.GetCapturePosition()` if needed)
4. Wait until the grinder claims that piece (`GrinderContributorUserId`
   set), then pause `COAL_PIECE_GAP_SECONDS`, so a watching agent can read
   the HUD counter after each piece.
5. Detail reports progress as `Delivered=<k>/<n>`; Done reads
   `Delivered=<n>`.
6. It fails (`Failed`, with the reason) if a piece is refused, or isn't
   claimed within the phase timeout. It never credits material directly
   (no `CraftingSystem.AddMaterial`).

New config, in `STUDIO_TEST.DEBUG_HOOK`: `MAX_COAL_PIECES`,
`COAL_PIECE_GAP_SECONDS`.

Acceptance: with a starting shared coal pool of zero, after `SkipOpening`,
`DeliverCoal` three times (or `DeliverCoal:3`) using fragments shows 0/3,
1/3, 2/3, then the fabricator cue "CRAFT A TIER 1 STORAGE BRACELET".
The HUD switches steps at three coal and does not show 3/3. Chunks yield two,
and a nonzero starting pool can skip intermediate counts; read `StartingCoal`
in the command's Running detail before judging the sequence. Sources:
[AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau),
[OpeningLessonRules](../../src/shared/Modules/OpeningLessonRules.luau),
[hook](../../src/server/Systems/StudioDebugHook.luau).

**Carry correction (review, 2026-10-20).** Step 3 as written stood the carrier
on the opening's ring around the generator, at an arbitrary bearing. The tray
only captures through its open front (local -Z), so a side or rear bearing, or
one out of drag reach, failed the job. The hook now stands the carrier in front
of that face (`COAL_CARRY_STANDOFF_STUDS`, read through
`GrinderSystem.GetCaptureCFrame()`, which replaces `GetCapturePosition`). It
falls back to ring points that also approach the face, and carries in two drag
legs: over the capture, then down to its center. No front approach is a Running
detail, retried until the timeout. Details:
[StudioDebugHook note](../systems/StudioDebugHook.md#coal-delivery).

**Node choice and processing wait (review, 2026-10-20).** Two more places
where the hook differs from the steps above:

1. Node choice (step 2). Among ready Coal ore nodes in a live
   Large/Medium/Small stage, the hook prefers `OpeningRequiredCoal` nodes, even
   farther ones, then the node nearest the grinder's capture point. It
   re-resolves the node's stable `NodeId` before each hit, since a stage break
   replaces the Model.
2. Processing wait (step 4). A claim (`GrinderContributorUserId` set, with the
   world-item lock) counts the piece as delivered. The hook then waits for that
   piece to leave Workspace with `OpeningCoalProcessed=true`, and only then
   starts the `COAL_PIECE_GAP_SECONDS` pause, after the last piece too. So a
   piece still processing can't block the next release.

Sources: [hook](../../src/server/Systems/StudioDebugHook.luau) (`findCoalNode`,
`deliverCoal`), [StudioDebugHook note](../systems/StudioDebugHook.md#coal-delivery).

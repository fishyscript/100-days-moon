# StudioDebugHook

## Purpose

A Studio-only server System. It lets an agent driving Studio through the Studio
MCP get past the run opening, deliver coal, end a day, jump to a day or start a
raid, through the same server paths a player would trigger. It implements the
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
  ([RaidDirector note](RaidDirector.md#studio-debug-hook)), plus
  `MiningSystem.StudioMineNode`, which shares mining's swing and accepted-hit helpers
  ([MiningSystem](../../src/server/Systems/MiningSystem.luau)). The hook uses
  ungated read-only helpers that run on live servers too:
  `RaidDirector.IsRaidBusy` ([RaidDirector](../../src/server/Systems/RaidDirector.luau))
  and `ShieldGenerator.GetFuelIntakeCFrame`
  ([ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau)), plus
  `GrinderSystem.GetCaptureCFrame`
  ([GrinderSystem](../../src/server/Systems/GrinderSystem.luau)). Coal also
  uses the pure `GrinderIntakeRules.IntersectFrontSegment`
  ([GrinderIntakeRules](../../src/shared/Modules/GrinderIntakeRules.luau)).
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
| `DeliverCoal` / `DeliverCoal:n` | completed opening in NormalRun, active run, no cinematic, powered grinder, machines readiness not false | Delivers one piece by default, or 1 through `MAX_COAL_PIECES`. Finds loose coal or mines through `MiningSystem.StudioMineNode`, carries from in front of the tray's open face through `TryBeginDrag`, `UpdateDrag` over the capture and `EndDrag` at its center (`GrinderSystem.GetCaptureCFrame`), waits for that piece's contributor/lock claim and successful processing, then a configured gap. Running detail includes `Delivered=k/n:StartingCoal=x`; Done is `Delivered=n`. Day banners and ordinary raid activity do not block it. |
| `EndDay` | NormalRun, no cinematic, no day banner | Calls `DayCycle.StudioEndDayNow`. The existing Start loop then runs `advanceNormalDay`, publishes `CurrentDay`, fires `OnDayAdvanced` and applies the rescue bonus and raid cadence. Allowed while a raid runs, waits or is queued, like a natural boundary. Done on the first published day above the starting day, with Detail `Day=<n>` for the day actually reached: a rescue delivered before the loop's next tick (up to `STATE_REPLICATION_INTERVAL_SECONDS`) adds its bonus to that one boundary. A winning boundary still ends the run, so the command reports Failed/RunEnded. |
| `JumpToDay:n` | same, and `CurrentDay < n < TOTAL_DAYS_TO_WIN` | With `k` delivered rescues, silently sets the module day to `n - 1 - k`, syncs cadence for that day and requests EndDay in the same resumption. Rejects if the pre-boundary day would move backwards. Only the final day is published. Done only on day `n` exactly; passing it fails `DayOvershoot:Expected=n:Actual=m`, with `RescueDuringBoundary:` after `DayOvershoot:` when the delivered count changed after the command was accepted. |
| `OpenCache` | NormalRun, no cinematic, no day banner | Opens the nearest sealed supply cache for the first living participant through `LootCacheSystem.StudioOpenNearest`, which runs the same checks as the prompt (distance, alive, cooldown) and the same reward path. Done is `Opened=<POIInstanceId>`; `CacheRefused:<reason>` otherwise. Added 2026-10-21 because simulated input cannot hold a ProximityPrompt in a headless Studio session. |
| `AddFuel:n` | NormalRun, no cinematic, no day banner | Adds `n` raw fuel units (1 through `MAX_FUEL_UNITS`) through `ShieldGenerator.AddFuel`, the same path a corpse uses, so phase gates and capacity still refuse it (`FuelRefused`). Nearby hostiles stopped refusing it on 2026-11-05 ([fuel block off](ShieldGenerator.md#mid-raid-fueling-and-fuel-buff-2026-11-05)). It stays raw: the 1.5x credit multiplier applies only to items at the intake. Done is `Level=<n>:Fuel=<percent>`. Added 2026-10-21 to reach generator level 2+ for POI cache playtests. |
| `DeliverFuel` | NormalRun, no cinematic, no day banner, no nearby aliens at the intake | Takes no argument. Carries the nearest loose fuel item (any WorldItem with `FuelValue` above 0), or one spawned `EmergencyFuelCell` when there is none, into the generator through `WorldItemSystem.TryBeginDrag` and `EndDrag` at the intake, like the opening's corpses. The intake's own accept path runs, so the `GeneratorFuelBurst` packet and tutorial credit fire. A player farther than `MAX_DRAG_DISTANCE` from the intake is moved to the camp recovery point first. It waits up to `FUEL_CONSUME_WAIT_SECONDS` for the item to be consumed. Done is `Level=<n>:Fuel=<percent>`. Added 2026-11-08 to drive the Day 1 fuel lesson headless ([FoundationUIController](FoundationUIController.md#tutorial-overhaul-part-2-2026-11-08)). |
| `DrainShield` | NormalRun, no cinematic, no day banner | Takes no argument; calls `ShieldGenerator.DamageShield(GENERATOR.PRESENTATION.SHIELD_COLLAPSE.DEBUG_DRAIN_DAMAGE)` through the same normal-run gate as `AddFuel`. Ordinary raid activity is allowed. Done is `Level=<n>:Fuel=<percent>`, rounded as for `AddFuel`. Sources: [hook](../../src/server/Systems/StudioDebugHook.luau), [command rules](../../src/shared/Modules/StudioDebugCommandRules.luau), [config](../../src/shared/Config/GameConfig.luau). |
| `IndexStatus` | any active run phase, including the opening | Takes no argument; read-only. Done is the first player's saved Items & Aliens Index from `IndexSystem.StudioDescribe`, e.g. `Rev=4:Saved=true:Coal=1*,Pickaxe=1*,SwordAlien=2*` (`*` = New; `Saved` is true once a completed save carried this revision). `NoPlayer` without a player. Added 2026-11-03 for the [index](IndexSystem.md). Sources: [hook](../../src/server/Systems/StudioDebugHook.luau), [system](../../src/server/Systems/IndexSystem.luau). |
| `SkipIntro` | the [run intro](RunIntro.md) is `Playing` (`IntroNotPlaying` otherwise) | Takes no argument; calls `RunIntroSystem.StudioSkip`, the same path as an all-crew skip. Done is `IntroSkipped`. Fast mode turns the intro off, so set `StudioPlayRunIntro` too before Play. Send it before `SkipOpening`, since one command runs at a time. Sources: [hook](../../src/server/Systems/StudioDebugHook.luau), [system](../../src/server/Systems/RunIntroSystem.luau). |
| `CraftAndUse:index` | NormalRun, no cinematic, no day banner | Crafts the recipe with that `index` (the hammer is 12, the T1 bracelet 0) for the first living participant and uses its upgrade output, through the real `CraftingSystem.TryCraft` and `WorldItemSystem.TryUseUpgradeItem`. Refuses unknown indexes, non-upgrade outputs and players who can't receive it before touching materials, then tops up the recipe's shared materials. Done is `Used=<recipeId>:HasRepairHammer=<bool>`. Added 2026-11-15 for the [Repair Hammer](../specs/repair-hammer.md); details below. |
| `StartRaid` / `StartRaid:index` | same, and no raid running, waiting or queued (`RaidBusy`) | Calls `RaidDirector.StudioStartRaid`, which validates the index (2 through `#GameConfig.RAIDS.SCHEDULE`) and uses the real `startRaid` path. Uses a unique `StudioRaid_` counter id and a raid number above 1, without consuming the recurring-raid sequence. Done means its cinematic or a later raid state was published, not that the raid finished. |

Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
[EnemySystem](../../src/server/Systems/EnemySystem.luau),
[MeleeSystem](../../src/server/Systems/MeleeSystem.luau),
[RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau),
[DayCycle](../../src/server/Systems/DayCycle.luau),
[RaidDirector](../../src/server/Systems/RaidDirector.luau),
[MiningSystem](../../src/server/Systems/MiningSystem.luau),
[GrinderSystem](../../src/server/Systems/GrinderSystem.luau).

### Coal delivery

The command rechecks its gates every poll. It chooses an alive participant who
can act and has nothing dragged. It reads that participant's replicated
`CraftingMaterial_Coal` shared pool before the first input and includes it in
Running details. Loose pieces must be in Workspace, World-state, unowned,
unlocked and without a grinder contributor. Required opening drops take
priority, then fragments within each group (fragments yield one, chunks two).
Required-drop recovery is re-resolved by `OpeningCoalDropId` before a retry.
Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[OpeningCoalSystem](../../src/server/Systems/OpeningCoalSystem.luau),
[GameConfig](../../src/shared/Config/GameConfig.luau).

When no loose coal exists, the hook selects a ready Coal OreNode in a live
Large/Medium/Small stage, preferring opening nodes, then distance to the
capture point. After a hit it re-resolves the stable `NodeId`, since stage
breaks replace the Model. It equips the pickaxe slot only when a pickaxe is
not already held; a failed equip fails the command. `StudioMineNode` shares
`reserveMiningSwing` and `applyAcceptedHit` with `handleMiningRequest`. It keeps
action eligibility, any held pickaxe tier, no dragging, shared swing cooldown,
node/radius eligibility, reward capacity, class damage, `TryDamage`,
`spawnDrops`, tutorial/analytics and accepted feedback (sequence zero).
Only the request-rate and client aim/LOS/reach/cone checks are skipped.
Cooldown retries on the next poll; other rejections fail. No eligible node
fails with `NoLooseCoal:NoEligibleCoalNode`. Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[MiningSystem](../../src/server/Systems/MiningSystem.luau),
[OreSpawner](../../src/server/Systems/OreSpawner.luau).

The tray captures only through its open local -Z face; the side and rear
walls and the Collision body block every other approach. So the carry needs a
**front approach**: the root is within `WORLD_ITEMS.MAX_DRAG_DISTANCE` of the
capture center, and the straight root-to-center line (the drag's obstruction
ray) crosses the open face above the lip and between the side walls
(`GrinderIntakeRules.IntersectFrontSegment`). Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[GrinderIntakeRules](../../src/shared/Modules/GrinderIntakeRules.luau),
[GrinderSystem](../../src/server/Systems/GrinderSystem.luau).

There is at most one character `PivotTo` per piece: when the root has no front
approach, or after the first unclaimed attempt. The stand point is
`COAL_CARRY_STANDOFF_STUDS` in front of the open face. A downward ray grounds it
(excluding world items, `Workspace.Runtime` and characters, with the opening's
ground depth and minimum normal). It must pass the opening spawn clearance box
and still be a front approach. Otherwise the hook tries up to
`PICKAXES.GROUND_ATTEMPTS` `RunOpeningSystem.GetRecoveryCFrame` ring points and
keeps the first front approach. The character faces the tray at its own
height. If no point qualifies, the poll reports
`CoalBlocked:NoFrontStandPoint` as a Running detail and retries on the next
poll; the phase timeout bounds this. Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau),
[GameConfig](../../src/shared/Config/GameConfig.luau).

The carry then calls `SetItemCFrame(item, root.CFrame)` and `TryBeginDrag`. It
makes two drag legs without yielding, both on the real drag path:
`UpdateDrag` (rate-limit bypass, as the release does) to just over the capture
top, then `EndDrag` at the capture center, so the clearance sweep descends
through the open top the way a player lifts coal over the lip. If the
grinder's drag callback claims the piece during the lift, the hook skips
`EndDrag`, which would only be stale. The normal clamp, root raycast and
clearance sweep still decide where the item lands. Exceptions release only
the matching hook-owned drag before `CoalDragError`. Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
[GrinderSystem](../../src/server/Systems/GrinderSystem.luau).

The grinder's `onItemReleased` / `onDragPositionChanged`, touch and overlap
scan paths call its private `tryClaimItem`; the hook never calls it directly.
A matching `GrinderContributorUserId` plus `IsWorldItemLocked` increments
Delivered once and resets the timeout. The hook then waits for that same
piece to leave Workspace with `OpeningCoalProcessed=true`, and for
`COAL_PIECE_GAP_SECONDS` before another carry (including completion of the
last piece). This keeps a processing piece from blocking the next release.
Claim loss fails with `ClaimLost`; unclaimed pieces time out with
`NotClaimed:ObstructedOrOutsideCapture` in the detail. Pickup/move refusal,
power loss and machine readiness have separate reasons. Each next piece
gets a fresh timeout. No hook call credits material directly; the grinder's
`finishProcess` owns the material transaction. Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[GrinderSystem](../../src/server/Systems/GrinderSystem.luau).

Acceptance with zero starting coal and three fragments: **0/3, 1/3, 2/3, then
"CRAFT A TIER 1 STORAGE BRACELET"**. The HUD switches to CraftBracelet at three;
there is no visible 3/3. Pending yield starts at claim, and the instant hook
drag does not present a prolonged GrindCoal cue. A chunk or pre-existing
shared coal changes that sequence. Sources:
[AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau),
[OpeningLessonRules](../../src/shared/Modules/OpeningLessonRules.luau).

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
NearbyAliens (only while `FUEL_INTAKE.BLOCK_NEAR_ENEMIES` is on; off since
2026-11-05), WorldLevelNotReady, NoEligibleParticipant, pickup refusal, missing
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
  `PHASE_TIMEOUT_SECONDS`, `HOSTILE_KILL_DAMAGE`,
  `MAX_COAL_PIECES = 10`, `COAL_PIECE_GAP_SECONDS = 1`,
  `COAL_CARRY_STANDOFF_STUDS = 6`)
- `RUN.TOTAL_DAYS_TO_WIN`
- `GENERATOR.PRESENTATION.SHIELD_COLLAPSE.DEBUG_DRAIN_DAMAGE` for `DrainShield`.
- `RUN_OPENING.PHASES`, `RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT`,
  `RUN_OPENING.PICKAXES.ITEM_ATTRIBUTE_NAME` and
  `RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME`
- `RAIDS.SCHEDULE`, `RAIDS.GAME_MAP_NAME`, `RAIDS.ATTRIBUTES.ID` and `STATE`,
  `RAIDS.STATES` (`IDLE`, `ABORTED`) and
  `RAIDS.PRESENTATION.ENEMY_SOURCE_ATTRIBUTE_NAME`
- `ENEMIES.TAG_NAME`, `GENERATOR.FIRST_ACTIVE_LEVEL`,
  `MAP_GENERATION.ATTRIBUTES.LEVEL_READY_PREFIX` and
  `WORLD_ITEMS.MAX_DRAG_DISTANCE`
- Coal delivery also reads `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`,
  `CRAFTING.MATERIAL_ATTRIBUTE_PREFIX`,
  `CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME` and `LOADOUT.PICKAXE_SLOT`,
  plus, for the stand point, `RUN_OPENING.INITIAL_SPAWN.GROUND_CLEARANCE_STUDS`
  and `CLEARANCE_SIZE`, and `RUN_OPENING.PICKAXES.GROUND_RAY_DEPTH_STUDS`,
  `MIN_GROUND_NORMAL_Y` and `GROUND_ATTEMPTS`.

Source: [hook](../../src/server/Systems/StudioDebugHook.luau).

Read by the Studio helpers instead: `STUDIO_TEST.DEBUG_HOOK.RAID_ID_PREFIX`
by `RaidDirector.StudioStartRaid`. DayCycle captures
`STUDIO_TEST.DAY_LENGTH_SECONDS` as the day length when fast mode is on at
reset or `CompleteOpening`, and `StudioEndDayNow` rewinds by that captured
length. Sources:
[RaidDirector](../../src/server/Systems/RaidDirector.luau),
[DayCycle](../../src/server/Systems/DayCycle.luau).

## Infinite mode (2026-11-05)

- Set the Workspace attribute `StudioRunMode = "Infinite"` before Play for an infinite
  run.
- `JumpToDay:<n>` then accepts days up to 65535 (the context's `totalDays` comes from
  `RunModeRules.GetMaxDay`). A jump over 100 fires the milestone.
- `StartRaid` scales the aliens for the current day.
- Spec: [infinite mode](../specs/infinite-mode.md).

## Known issues

- (verify) `DrainShield` is checked offline for parsing, argument refusal,
  the normal-run gates, repeated commands and the damage call; its real shield
  collapse timing, placement and cleanup still need a dev-place Play check.
  Sources: [tests](../../src/server/Tests/StudioDebugCommandRulesTests.luau),
  [ShieldPowerFxController](../../src/client/Controllers/ShieldPowerFxController.luau),
  [acceptance checks](../specs/shield-collapse-fx.md#playtest-acceptance).

- (verify) DeliverCoal is covered offline only; no Studio tools were used for
  this addition. Check real coal-node eligibility and a normal mining swing's
  accept, TooFar, OutsideCone, Cooldown, Busy and NotEquipped results after the
  shared-helper extraction. The first-raid action runner executes the shared
  helpers with controlled dependency doubles, not real raycasts. Sources:
  [runtime tests](../../src/server/Tests/StudioDebugCommandRulesTests.luau),
  [mining checks](../../tools/onboarding/run-first-raid-actions-tests.mjs).
- (verify) The front stand point and two-leg carry are checked offline only,
  against a yaw-only transform double and the real `GrinderIntakeRules`.
  Confirm in Studio:
  - the camp floor in front of the tray grounds the stand point and passes the
    clearance box
  - the standoff of 6 lets the root-to-center ray clear the tray lip at the real
    HRP height
  - nothing in the Collision body sits over the tray, where the lift leg goes
  - coal bounds clear the floor and walls
  - the grinder claims the piece on the first attempt

  The `isFrontApproach` ray test has no thickness, and the hook does not
  bypass collision. Also check server carry packets and HUD progression on
  phone/tablet/desktop. Sources:
  [hook](../../src/server/Systems/StudioDebugHook.luau),
  [WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
  [GrinderSystem](../../src/server/Systems/GrinderSystem.luau),
  [GameConfig](../../src/shared/Config/GameConfig.luau).
- (verify) Grinder front-segment assistance appears ineffective because
  `UpdateDrag` moves the item before notifying `onDragPositionChanged`,
  making its item-position-to-position segment zero length. DeliverCoal
  relies on actual capture overlap instead; this separate issue is unchanged.
  Sources: [WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
  [GrinderSystem](../../src/server/Systems/GrinderSystem.luau).
- DeliverCoal deliberately permits day banners, including right after
  SkipOpening. Human confirmation of that behavior is still needed (verify).
  Run it promptly after power-up: fast-mode generator drain can interrupt it
  with `GrinderUnpowered`. Sources:
  [hook](../../src/server/Systems/StudioDebugHook.luau),
  [prior Studio check below](#studio-check-claude-2026-10-20).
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

## DeliverCoal Studio check (Claude, 2026-10-20)

Game place 114300851838412, Play, `StudioFastMode` on (removed afterwards).
Source: session log, 2026-10-20.

- `SkipOpening` reached NormalRun Day 1 in 8.4 s with coal 0.
- `DeliverCoal` mined a piece through `MiningSystem.StudioMineNode` (Detail
  showed `Mining:Cooldown`, then `Mining:None`). It then carried the piece,
  the grinder claimed it (`WaitingForProcessing`), and it processed:
  Done `Delivered=1`, coal 0→1, "+1 Coal Refined (1 Total)".
- `DeliverCoal:2`: a chunk (yield 2) took coal 1→3, then a fragment took it
  to 4. Done `Delivered=2`, and the objective became "Craft a Tier 1
  Storage Bracelet!".
- **Finding, not caused by the hook:** with coal at 3, and the second
  piece claimed (`WaitingForProcessing`), the objective still read "Mine
  Coal for Your Storage Bracelet!" for about 2.7 s.
  [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) blocks
  AdaptiveGuidance while a personal notice shows
  (`blocked = adaptiveBlocked or personalNoticeVisible`), and the
  "+N Coal Refined" message is one of those notices. So the step can't
  update until the notice clears.
- **Not seen:** the "Coal n/3" text. It only shows in the CollectCoal and
  GrindCoal steps, and `DeliverCoal` mines exactly the pieces it carries,
  so no loose pieces stay on the ground.
- **Needed first:** Play was failing in `RaidDirector.Init`. Raw imported
  models were sitting at the Workspace root (Fabricator, Grinder,
  Shield_Generator_MK1–MK5, each hundreds of studs across), and the
  spawn-marker ground rays hit them. Claude moved them to
  `ServerStorage.ImportLeftovers_20261020` (one undo step) (verify).

## Generator health commands (2026-11-15)

From [generator-health-and-oxygen-bubble](../specs/generator-health-and-oxygen-bubble.md):
- **`DrainShield`** still calls `ShieldGenerator.DamageShield(DEBUG_DRAIN_DAMAGE)`. Alien damage
  now hits generator health, so it destroys the generator and starts Life Support Critical.
  It reports `Level=<n>:Health=<h>:Critical=<bool>`.
- **New `RepairGenerator:<seconds>`** (1 to `STUDIO_TEST.DEBUG_HOOK.MAX_REPAIR_SECONDS`, 600) runs that
  much hand repair by the first living participant, through the real `RepairGenerator`,
  because the prompt can't be held in a locked Studio. It reports
  `Added=<n>:Health=<h>:Critical=<bool>`.
- **Tests:** `StudioDebugCommandRulesTests` (parse and range) and the offline runtime (the
  drain detail).

## CraftAndUse (2026-11-15)

From [repair-hammer](../specs/repair-hammer.md):
- **`CraftAndUse:<recipe index>`** (the recipe's `index`, shown as `RM-0xx`; the hammer is 12, the
  T1 bracelet 0) crafts and uses an upgrade output for the first living participant through the
  real `CraftingSystem.TryCraft` and `WorldItemSystem.TryUseUpgradeItem`, because the fabricator
  menu and the Use key can't be driven in a locked Studio.
  - Before touching materials it checks the player can receive the output
    (`WorldItemSystem.CanReceiveLoadoutPickup`; `CannotReceive:<recipeId>` otherwise), then tops up
    the shared materials the recipe needs (`CraftingSystem.AddMaterial`). Bracelet-reserved Coal
    isn't counted, so a crew with unfunded bracelets can still be refused after the top-up.
  - It borrows `CraftingActive` only when the player isn't in a real fabricator session, and only
    around the non-yielding `TryCraft`, so clients never see it.
  - It waits for the output, stands the player beside it (the fabricator's player marker, or
    half of `WORLD_ITEMS.GRAB_DISTANCE` from the output) and retries Use each poll until
    `PHASE_TIMEOUT_SECONDS` after the reveal.
  - It refuses unknown indexes (`UnknownRecipe`) and outputs that are not upgrades
    (`NotAnUpgradeOutput`), and reports `Used=<recipeId>:HasRepairHammer=<bool>`.
- **Tests:** `StudioDebugCommandRulesTests` (parse and validation; 153 cases).

## OpenFabricator (2026-11-15)

Added while building [fabricator-menu-v3](../specs/fabricator-menu-v3.md), because a locked Studio
screen never shows a ProximityPrompt: Roblox evaluates prompts while the client renders, so
neither `InputHoldBegin` nor a simulated T press opens the fabricator there.
- **`OpenFabricator`** opens a real crafting session for the first living participant through
  `CraftingFlowSystem.StudioBeginSession`
  ([CraftingFlowSystem](../../src/server/Systems/CraftingFlowSystem.luau)):
  - it stands the character `CRAFTING.STUDIO_ENTRY_DISTANCE_STUDS` (4.5) in front of the
    fabricator prompt;
  - then it runs the normal `beginSession`, with every gate: one operator at a time, the
    re-entry cooldown, a living character, a powered generator, the machines ready, and the
    prompt range;
  - if a gate refuses, it puts the character back where it was.
- `StudioBeginSession` returns false outside Studio. Normal-run gates apply as for `OpenCache`.
- It reports `SessionOpen`, or fails with `SessionRefused` or `NoLivingParticipant`.
- **Limit:** on a locked screen the client presentation can still stall behind a camera that
  finishes in a RenderStep callback (the opening's generator construction camera), so the menu
  may not appear even though `CraftingActive` is true. The menu's tree and snapshot are still
  readable from the client.
- **Tests:** `StudioDebugCommandRulesTests` (parse and validation, 157 cases) and the offline hook
  runtime (573).

## MeteorShower (2026-11-18)

Added with [meteor showers](MeteorShowerSystem.md).
- **`MeteorShower`** starts a shower now through `MeteorShowerSystem.StudioStartShower`,
  skipping the schedule. Normal-run gates apply as for `StartRaid`, including `RaidBusy`, and
  are checked again when the job runs; the shower's own gates (one at a time, Critical) still
  apply.
- It reports `ShowerStarted:Meteors=<n>` at once, or fails with `ShowerRefused:<reason>`. In
  fast mode the impacts come over 20 s (`METEOR.STUDIO_FAST`), and none lands later than 3 s
  before the day change (run it early in the day); follow them on
  `Workspace.Runtime.MeteorShower`'s attributes (`Status`, `MeteorsLanded`, `NodesAlive`,
  `LastReason`).
- **Tests:** `StudioDebugCommandRulesTests` (parse and validation, 166 cases) and the offline hook
  runtime (582).

## StartBeacon and CompleteBeacon (2026-11-18)

Added with the [Signal Beacon](SignalBeaconSystem.md). Both take no argument. The normal-run gates
apply as for `OpenCache`: NormalRun, no cinematic, no day banner. Raids don't block them.
Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[command rules](../../src/shared/Modules/StudioDebugCommandRules.luau),
[system](../../src/server/Systems/SignalBeaconSystem.luau).

- **`StartBeacon`** goes through `SignalBeaconSystem.StudioStartBeacon` for the first living
  participant:
  - It picks the mast nearest them. If that site isn't shown yet (level 1), the mast is spawned
    now.
  - It switches the mast on without the reachability and range checks. It still needs the mast
    Dormant and no other beacon Active.
  - It stands the player 8 studs in front of the mast, inside the ring, so a locked screen can
    test the hold. The attackers come at 2 s and 12 s.
  - Done is `BeaconStarted:<siteId>`; `BeaconRefused:<reason>` otherwise (`State:<state>`,
    `AnotherActive:<id>`, `NoMastSite`, ...).
  - Follow the attempt on the mast's attributes (`BeaconState`, `BeaconProgress`,
    `BeaconHealth`) and `Workspace.Runtime.SignalBeacons` (`Status`, `ActiveSite`, `LastReason`).
- **`CompleteBeacon`** forces the active beacon's success through the real success path, via
  `SignalBeaconSystem.StudioCompleteBeacon`: Coins, site mark, a pod owed for the next day change.
  - Done is `BeaconCompleted:<siteId>:Marked=<id|None>:PendingPods=<n>`;
    `BeaconRefused:NoActiveBeacon` without one.
  - Follow with `EndDay` to land the pod.
- **Tests:** `StudioDebugCommandRulesTests` (parse and validation, 179 cases) and the offline hook
  runtime (596), with the gates for both verbs.

## Nest commands (2026-11-20)

Added with the [Alien Nest's fight](NestSystem.md) (spec step 4). Sources:
[hook](../../src/server/Systems/StudioDebugHook.luau),
[command rules](../../src/shared/Modules/StudioDebugCommandRules.luau),
[NestSystem](../../src/server/Systems/NestSystem.luau),
[POIEncounterSystem](../../src/server/Systems/POIEncounterSystem.luau).
- **`NestStatus`** is read-only and allowed in any active-run phase, like `IndexStatus` and
  `BurrowerStatus`. Done is `NestSystem.StudioDescribe()`. It gives the core's health or
  `Dead`/`NotSpawned`; the guards as `Buried`, `Woken` or `Quiet`; pending guard posts; the Rifle
  guard; living Nest aliens against the budget; landed/total reinforcements and those calling; the
  raid relief; the rocks' Nest gate; and the cache's `LootState`.
  - `active=false(<why>)` names the gate: `Level=<n>/4`, `BandNotReady`, `Day=<n>/2` or
    `NoPlayerInRange`.
  - `site=None` means no Nest: the sites flag is off.
- **`DestroyNestCore`** runs under the normal-run gates (as `OpenCache`). It calls
  `NestSystem.StudioDestroyCore(first living participant)`, which damages the core to 0 through
  `EnemySystem.Damage`, so the real `Died` path runs.
  - Done is `CoreKilled`. The death handler lands a moment later, so read `NestStatus` for the
    relief, the gate and the cache.
  - Refusals are `NestRefused:<reason>`.
- **`WakeNest`** runs under the normal-run gates, through `NestSystem.StudioWake()`. Done is
  `NestWoken:Spawned=<n>:Pending=<m>`; refusals are `NestRefused:<reason>`.
- **`HitNestCore`** (2026-11-20) runs under the normal-run gates. It calls
  `NestSystem.StudioHitCore(first living participant)`: one 1-point hit through `EnemySystem.Damage`,
  so the guards' wake and the chase after the shooter run. Done is `CoreHit:<health>/<max>`;
  refusals are `NestRefused:<reason>` (`CoreTooLow` when the hit would kill it). `NestStatus` shows
  the chase as `chase=<UserId>:<seconds left>s`.
- **`GoToSite:<POIId>`** runs under the normal-run gates. The argument is letters and digits, the
  POICatalog type, case sensitive.
  - It finds the site of that type with the lowest instance id (`POIEncounterSystem.FindFirstSite`).
    It stands the first living participant on the ground `GO_TO_SITE_STANDOFF_STUDS` (10) beyond the
    site's first socket in `GO_TO_SITE_SOCKET_FOLDER` (`Entrances`), away from the site's centre,
    facing it.
  - Done is `AtSite:<instanceId>:<horizontal studs from the centre>studs`. At the Nest that is about
    25: outside the 18-stud wake radius, inside the 100-stud activation radius.
  - Failures: `SiteNotFound:<POIId>`, `SiteHasNoEntrance:<name>`, `NoLivingParticipant`.
- **Tests:** `StudioDebugCommandRulesTests` (parse and validation, 212 cases) and the offline hook
  runtime (619): the four verbs' paths, a found and a missing site, and the gates. The offline
  fixture gained `NestSystem` and `POIEncounterSystem` doubles.
- The Burrower commands (`OccupyNearestRock`, `TriggerBurrower`, `BurrowerStatus`) are described in
  [BurrowerSystem](BurrowerSystem.md#debug-commands).

## LavaTubeStatus (2026-11-20)

- **`LavaTubeStatus`** (read-only, like `NestStatus`) returns `LavaTubeSystem.StudioDescribe()`: the
  site, whether it's open, each rock's ore and stage (`*` where a Burrower waits), the pinned socket,
  whether the Nest lives, the cache's loot state, and each player's air-pocket state and distance.
  `site=None` without a tube. See [LavaTubeSystem](LavaTubeSystem.md#debug).
- Parsed in `StudioDebugCommandRules`; tested in `StudioDebugCommandRulesTests`.

## Dev panel (2026-11-22)

From the [dev-panel spec](../specs/dev-panel.md); the panel itself is [DevPanel](DevPanel.md).
- **One entry for both callers.** `readCommand` now hands the attribute's text to `submit(raw,
  actor, onFinished)`. `StudioDebugHook.SubmitCommand(raw, actor, onFinished)` is the dev panel's
  entry: the same parse, validation, gates and job, with the outcome passed to `onFinished(ok,
  detail)`. `StudioDebugHook.IsBusy()` reports a running job.
- **Targeting.** While a panel job runs, `candidates()` puts its sender first, so
  `getParticipant` and `firstLivingParticipant` act on that player and fall back to the others
  (a dead sender's repair goes to a living player). OpenCache, RepairGenerator and OpenFabricator
  now use `firstLivingParticipant`. Attribute commands keep the first-player order.
- **Gate.** The permission check is `DevAccess.CanUseDebugHelpers()`: Studio fast mode as before,
  or an active dev run. The panel marks the dev run before submitting, so live servers run panel
  jobs at normal timings; fast mode's timing changes are untouched.
- **Live servers.** `Init` now tracks the run lifecycle and First Contact's outcome on every server
  (for job cancellation and SkipOpening's clear check) and returns false outside Studio, without
  writing attributes or reading the command attribute. `publish` writes the status attributes only
  in Studio; panel jobs report through their callback.
- **Helper gates moved to DevAccess:** `DayCycle.StudioEndDayNow`/`StudioSetDayBeforeBoundary`,
  `RaidDirector.StudioStartRaid`/`StudioSyncCadence`, `MeteorShowerSystem.StudioStartShower`,
  `SignalBeaconSystem.StudioStartBeacon`/`StudioCompleteBeacon`, `LootCacheSystem.StudioOpenNearest`
  and `RunIntroSystem.StudioSkip`. SignalBeaconSystem's now-unused `isStudioFastMode` is gone.
- **Tests:** the live Init case now expects the two lifecycle listeners; new cases cover a live
  panel command refused without a dev run, a dev-run command acting on its sender with the outcome
  delivered, the dead-sender fallback, the hook's own validation, and the raid gate in a dev run.
- **Checked in Studio** (game place, fast mode off): SkipIntro, SkipOpening (18 s at live timings),
  JumpToDay 12, DrainShield, RepairGenerator, GoToSite, the Burrower ambush and MeteorShower, all
  through the panel's remote.

## SetFuel (2026-11-22)

`SetFuel:<percent>` (0 to `GENERATOR.MAX_FUEL_PERCENT`) sets the current level's fuel bar through
`ShieldGenerator.StudioSetFuelPercent`, gated like the other normal-run commands (fast mode or a dev
run). 0 leaves the generator needing a restart, as running dry does. Added to run the level-5 tank
dry ([playtest spec](../specs/playtest-2026-11-22-features.md) part 4). `AddFuel` can't remove fuel.
Tests: `StudioDebugCommandRulesTests` (parse and range).

## Held tools (2026-11-22)

- `CraftAndUse:<index>` also takes a held-tool recipe (`HELD_TOOLS.ITEM_KINDS`): it checks
  `LoadoutSystem.CanAddItem` before topping up materials, then picks the output up with
  `WorldItemSystem.TryPickupLoadoutItem` (reports `PickedUp=<recipe>`). Upgrade outputs report
  `Used=<recipe>`.
- `UseHeldTool` (no argument): for the first living participant, equips the first held tool in the
  hotbar if none is out and runs one `HeldToolSystem.HandleRequest`, reporting
  `Used=<kind>:Health=<before>-><after>`. A locked Studio can't click.
  [HeldToolSystem](HeldToolSystem.md).

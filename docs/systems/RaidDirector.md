# RaidDirector

## Purpose

Coordinates the opening first-contact raid and recurring raids, including party scaling, cinematic handoff, wave deployment/clearance and Cleared/Aborted/Cancelled outcomes. [Server](../../src/server/Systems/RaidDirector.luau). Related: [EnemySystem](EnemySystem.md), [first-contact prelude](FirstContactPreludeSystem.md), [landing cinematic](RaidCutsceneSystem.md), [temporary asset contract](../RAID_TEMPORARY_ASSETS.md), [opening QA](../OnboardingCombatQA.md).

## Code

- [RaidDirector.luau](../../src/server/Systems/RaidDirector.luau) validates schedule/config, subscribes to day/run changes, exposes opening start/consume/approach APIs and `OnRaidFinished`, tracks deployed enemies and publishes raid snapshots. It closes crafting sessions/releases participant drags before setting the server cinematic flag.
- [RaidCadenceRules.luau](../../src/server/Modules/RaidCadenceRules.luau) counts completed normal day-advance events rather than displayed-day deltas, avoiding extra cadence credit from rescue day jumps. [RaidWaveScaling.luau](../../src/server/Modules/RaidWaveScaling.luau) rounds/apportions whole-wave counts while preserving each configured enemy type within the effective cap.
- [RaidArrival.luau](../../src/server/Modules/RaidArrival.luau) owns direction/spawn deployment and drop presentation; [RaidWaveFocusRules.luau](../../src/server/Modules/RaidWaveFocusRules.luau) assigns focus audiences. [RaidCutsceneSystem.luau](../../src/server/Modules/RaidCutsceneSystem.luau) supplies the single landing-shot timeline and pose.
- [RaidPresentationController.luau](../../src/client/Controllers/RaidPresentationController.luau) renders raid status and coordinates warning/theme/drop sounds, local drop effects, interference and lighting cleanup. [RaidGuidanceController.luau](../../src/client/Controllers/RaidGuidanceController.luau) caches a threat/direction target on a throttled loop and projects one point after camera updates; [RaidGuidanceRules.luau](../../src/shared/Modules/RaidGuidanceRules.luau) owns later-raid visibility hysteresis and disables guidance for every first-contact state.

## Remotes and data

- Workspace raid attributes carry state, ID/number, wave/count, remaining enemies, phase end time, presentation ID/revision and drop payload/revision. Snapshot payload writes precede its revision. These are run-local replicated state, not datastore entries. [Publisher](../../src/server/Systems/RaidDirector.luau), [drop publisher](../../src/server/Modules/RaidArrival.luau), [consumer](../../src/client/Controllers/RaidPresentationController.luau).
- `RaidWaveFocus {sourceId, focus, target}` is a server-to-client packet. Current deployment calls send `focus=false` so wave audio can play without taking the camera during combat; the opening cutscene owns arrival camera movement. [Call site](../../src/server/Systems/RaidDirector.luau), [schema](../../src/shared/Modules/Network.luau).
- Wave clearance counts tracked living enemies. Zero-spawn deployment retries are bounded; partial deployments continue with a warning, exhausted retries/failsafe produce Aborted, and cancellation destroys tracked enemies and clears presentation. `OnRaidFinished` emits the outcome for downstream opening/reward logic. [Execution/outcomes](../../src/server/Systems/RaidDirector.luau).
- Recurring raids wait for the day's presentation to finish. Raid number 1 uses the explicit opening entry point and retry bound, and reports first-contact cohort/outcome analytics. [Scheduling](../../src/server/Systems/RaidDirector.luau).

## Config

- [GameConfig.RAIDS](../../src/shared/Config/GameConfig.luau): `SCHEDULE`, `RECURRING_SCHEDULE`, `PARTY_MULTIPLIERS`, global living cap, warning/inter-wave/result timings, deployment retry/failsafe limits, state/attribute names, arrival geometry/group/drop timings and Studio-fast timings. Recurring raids come on fixed days (`RECURRING_SCHEDULE`, since 2026-11-21; see the last section). [Director](../../src/server/Systems/RaidDirector.luau), [arrival](../../src/server/Modules/RaidArrival.luau).
- Since 2026-10-21 `SCHEDULE` puts one `BruteAlien` in the third wave of the day-35, 50, 70 and 85 difficulties and in waves 2 and 3 of day 95, in place of one Sword each, so wave totals are unchanged ([EnemySystem](EnemySystem.md), [spec](../specs/alien-rigs.md)). [RaidWaveScaling](../../src/server/Modules/RaidWaveScaling.luau) keeps every configured type within the cap. Studio fast mode showed a Brute deploying in Escalation wave 3; balance on real runs is unverified (verify).
- Dependencies also read `RUN_OPENING.NORMAL_START_DAY`/retry/success timing, `RUN.TOTAL_DAYS_TO_WIN`, `LOBBY_QUEUE.MAX_PARTY_SIZE`, `GENERATOR.FIRST_ACTIVE_LEVEL`, `ENEMIES.GLOBAL_LIVING_CAP`, and `HUD.DAY_TRANSITION_RAID_GRACE_SECONDS`. [Director](../../src/server/Systems/RaidDirector.luau).
- Client settings are `RAIDS.PRESENTATION` including `GUIDANCE`, raid state/drop attributes, enemy source/tag names and crafting presentation/output-interaction locks. [Presentation](../../src/client/Controllers/RaidPresentationController.luau), [guidance](../../src/client/Controllers/RaidGuidanceController.luau).

## Raid landing presentation (2026-10-25)

- Every group drop in every wave, including first contact, deployment retries
  and shield-level re-publishes, is a landing. The director no longer passes
  a per-raid landing flag; deployment estimates include the landing lead for
  every group. Sources: [director](../../src/server/Systems/RaidDirector.luau),
  [arrival](../../src/server/Modules/RaidArrival.luau),
  [approved spec, sections 1-2](../specs/raid-landing-cinematic.md).
- [RaidArrival](../../src/server/Modules/RaidArrival.luau) writes
  `RaidDropKind = "Landing"` for every live drop. `RaidDropFacing` is the flat
  direction from the ground drop toward the shield centre. Payload attributes
  precede `RaidDropRevision`; Init and Clear reset kind to `"Group"` and facing
  to `Vector3.zero`. The cinematic first drop uses its planned impact deadline; enemies wait
  until gameplay resumes. Later publications wait 2 s normally or 1.5 s
  in Studio fast mode. The ordinary `RAIDS.DROP_LEAD_SECONDS` and fast-mode counterpart remain
  for the existing cinematic hostile boundary and opening timing; they no
  longer select deployment timing. Sources: [config](../../src/shared/Config/GameConfig.luau),
  [director](../../src/server/Systems/RaidDirector.luau),
  [opening](../../src/server/Systems/RunOpeningSystem.luau).
- [RaidLandingRules](../../src/shared/Modules/RaidLandingRules.luau) supplies
  pure start-delay, facing-validation and facing-construction rules. The
  first-publish selector and its tests are removed; timing tolerance,
  non-finite inputs, invalid facings and GetFacing cases remain in the
  [rules tests](../../src/server/Tests/RaidLandingRulesTests.luau), registered
  in the [offline runner](../../tools/expedition-integration/run-rules-tests.mjs).
- The [client](../../src/client/Controllers/RaidPresentationController.luau)
  starts the Archivable `Shared.Assets.VFX.RaidLanding` Model through
  [VFXEmit](VFXEmit.md) at `RaidDropAt - ImpactTime`, facing camp. Both successful
  landings and fallback drops play spatial DropImpact, the configured 0.6
  camera kick, interference and the existing lighting sweep at the drop time.
  Missing/invalid templates or ImpactTime, bad facing and play errors warn
  once; late starts fall back silently. Fallback has no landing or placeholder
  visual. The 0.05 s start tolerance is rechecked when the scheduled start runs;
  the existing 0.25 s impact-lateness cutoff remains. Scheduled starts and
  impacts retain epoch, raid ID, wave, state and RunState guards. Finished
  handles leave tracking; Idle, Cleared, Aborted and Won/Lost stop active
  handles and tracked sound anchors. Sources:
  [client](../../src/client/Controllers/RaidPresentationController.luau),
  [config](../../src/shared/Config/GameConfig.luau).
- The `RaidDropFX` placeholder, its Rojo mapping and client clone/emission path
  are removed. `DROP_SOUND_LIFETIME_SECONDS` replaces the effect-lifetime name
  and still bounds spatial sound cleanup to 4 s. The `RaidPresentationAssets`
  folder mapping retains `$ignoreUnknownInstances`; its unused runtime config
  name is removed in step 2. No remote, saved data or post-processing writer
  was added. The landing cinematic replaces all carrier code.
  Sources: [game project](../../default.project.json),
  [client](../../src/client/Controllers/RaidPresentationController.luau),
  [config](../../src/shared/Config/GameConfig.luau),
  [landing cutscene publisher](../../src/server/Modules/RaidCutsceneSystem.luau).
- The Studio template was renamed to `RaidLanding`, given `ImpactTime = 1.18`
  and floatier rocks on 2026-10-25 ([asset brief](../assets/test-raid-drop-landing.md));
  no `.rbxm` backup yet (skipped by the human, 2026-10-25). (verify) Check
  repeated landings, full-speed flash/sound/spawn alignment, six-front facing,
  uneven ground, late joins, cancellation, phone/tablet/desktop rendering,
  Performance Mode and CameraShake settings. Step 1 is source-only; native
  acceptance and the landing cinematic remain pending under the
  [approved spec](../specs/raid-landing-cinematic.md).

## Studio debug hook

`StudioStartRaid` uses the validated recurring difficulty/schedule, unique
`StudioRaid_` IDs and numbers above 1 through `startRaid`; it leaves recurring
sequence and cadence untouched. `StudioSyncCadence` accepts only the current
pre-boundary day, and works while a raid runs or waits, since the count only
feeds later `recordDayAdvance` calls. Both require Studio, fast mode and a
completed active opening. `IsRaidBusy` includes the queue and day-presentation
wait; the [hook](../../src/server/Systems/StudioDebugHook.luau) uses it only to
reject StartRaid. Day commands cross busy raids like natural boundaries:
`waitForDayPresentation` re-reads the banner deadline and `queueRaid` keeps the
higher-day raid. StartRaid reports Done once its cinematic/later raid state appears;
the player or normal failsafe finishes the raid. With no rescues, JumpToDay:20
needs another EndDay to schedule the day-21 OuterPressure raid. Sources:
[RaidDirector](../../src/server/Systems/RaidDirector.luau),
[command details](StudioDebugHook.md).
(verify) Native landing/raid-banner timing, repeated raid banners and phone sizes
remain pending.

## Infinite mode (2026-11-05)

- In infinite runs the recurring schedule gets `RunModeRules.GetRaidFinalDay` = no last
  day, so raids continue past 100: one every `RECURRING_SCHEDULE.REPEAT_EVERY_DAYS` (5) days since
  2026-11-21 (before that every few normal day changes), at the LastStand tier.
- Each queued raid carries `statMultiplier = RunModeRules.GetRaidStatMultiplier(mode,
  day)`, which is 1 + 0.1 for every 10 days past 100. `RaidArrival.Deploy` passes it to
  `EnemySystem.Spawn`, which scales MaxHealth (rounded) and the damage the alien deals to
  players. Shield damage is unchanged.
- `StudioStartRaid` uses the same multiplier for the current day, and its day guard uses
  the mode's max day.
- **Studio:** a recurring LastStand raid queued on day 119 spawned aliens with 83 max
  health (75 × 1.1).
- Spec: [infinite mode](../specs/infinite-mode.md).

## Known issues

- Settings step 9: [RaidPresentationController](../../src/client/Controllers/RaidPresentationController.luau)
  uses [VFXEmit](VFXEmit.md) to scale landing particles and gives GraphicsQuality ownership of
  Bloom's desired Enabled state; its intensity/size/threshold tweens continue
  normally. RaidAudio.theme uses MusicVolume, other raid Sounds use SFX, and
  drop impacts use the CameraShake gate. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Test zero/partial spawns, final enemy removal, failsafe, run cancellation, party scaling and queued raids without awarding a technical abort as a genuine clearance. Source branches are documented; no new live raid verification was performed. [Director](../../src/server/Systems/RaidDirector.luau).
- (verify) Check guidance behind the camera and in compact touch safe areas, including crafting suppression; first contact must have no marker in any state. [Guidance controller](../../src/client/Controllers/RaidGuidanceController.luau), [rules](../../src/shared/Modules/RaidGuidanceRules.luau).
- Asset replacement status is maintained separately in [RAID_TEMPORARY_ASSETS.md](../RAID_TEMPORARY_ASSETS.md); optional effects/audio need authored-instance validation against [RaidPresentationController](../../src/client/Controllers/RaidPresentationController.luau).

## Shorter wait between waves (2026-11-05)

Release list item 8, "Reduce time between waves". The human chose the waves inside a
raid, and said "Don't change how often raids are, change the wait between waves inside
the raids themselves" (chat, 2026-11-05).
- `RAIDS.INTER_WAVE_DELAY_SECONDS` went from 6 to 2. This is the intermission after a
  cleared wave, before the next one drops, and it applies to First Contact's two waves
  too.
- `RAIDS.GROUP_INTERVAL_SECONDS` went from 0.75 to 0.5, so a wave's drop groups arrive
  closer together. The member interval inside a group (0.9 s) and the 2 s drop lead are
  unchanged.
- Raid frequency (`RECURRING_CADENCE.CYCLES_PER_RAID = 2`, a raid every 2 days), wave
  sizes and the Studio fast-mode timings are unchanged.
- **Checks:**
  - No client presentation is timed to the intermission's length; the clients only key
    on the state.
  - All rules suites and the day-order runner pass.
  - In a Studio Play without fast mode, RaidDirector's config validation accepted the
    values and `EnemyCombatTests` passed (237 cases).
  - A live raid with the real timings wasn't watched, because the debug hook needs fast
    mode, which swaps in its own timings (verify in a normal playtest).

## Guidance marker restyle (2026-11-05)

The boxed `RAID AREA` card (dark panel, orange stroke, `MoonPresentation.Shell`) is
replaced by the tutorial's white chevron with the HUD's red "problem" dot. The human
asked for it ("replace it in the style of the tutorial arrow") and picked "Red dot +
label" (chat, 2026-11-05). [Spec](../specs/raid-and-spectator-arrows.md).
- **Off screen**, the chevron sits at the edge pointing at the raid and nudges toward
  it. A `RAID AREA` title over the distance sits on the screen-center side, aligned
  away from the chevron.
- **In view**, the chevron hovers `ONSCREEN_LIFT_PIXELS` above the raid, pointing down,
  with the label to its right (to its left near the right edge).
- **HUD avoidance.** Off screen, the whole marker (chevron and label) is first kept
  on screen. Then it steps out of the HUD's hints, crew list, clock, day counter and
  notifications. The names come from `HUDConfig`.
  - It moves toward the screen center along the shorter axis, and repeats until
    nothing overlaps (`RaidGuidanceRules.AvoidObstacles`).
  - Each piece counts as the bounds of its visible children, so an empty
    notifications holder isn't avoided.
  - The rects are refreshed on the 30 Hz target loop into reused tables, not per
    frame.
  - Before this, a raid behind the player put the label over the left key hints.
- **Size and motion.** Size follows `ResponsiveUIRules.GetNotificationScale`, like the
  tutorial chevron. The marker pops in from `POP_FROM_SCALE`, growing from the
  chevron's center. The pop and the nudge are skipped with `ReducedHudMotion`, and
  turning that on mid-raid stops the nudge at once.
- **Unchanged:** targeting, the 120/90-stud hysteresis, first contact never showing a
  marker, and hiding while crafting.
- **Code.** The chevron art is
  [GuidanceChevron](../../src/client/UI/GuidanceChevron.luau), a plain-instance build of
  AdaptiveGuidance's chevron from the same `EDGE_CHEVRON_STYLE`. `HighlightStyleTests`
  now guards `GUIDANCE.DOT_COLOR` instead of the old accent.
- **Tests:** `RaidGuidanceRulesTests` covers the rotation, label offset and alignment,
  and the avoidance.
- **Studio**, desktop 1365x768, raid 2:
  - with the raid behind, the chevron cleared the hints column and pointed at it, and
    the label read `RAID AREA 164m`;
  - facing the raid, the chevron hovered over the aliens pointing down, labelled
    `RAID AREA 133m`;
  - it hid on the results screen, and nothing logged.
- **(verify):** phone and tablet, and behind-camera on touch.

## Guidance presentation (2026-10-20)

First contact (`RaidNumber == 1`) is excluded by `IsGuidanceState` in every raid state. The controller no longer has a compact marker, first-contact title, prominence scale, enemy-to-position map, or threat-visibility raycast. Later raids retain their 120-stud show / 90-stud hide hysteresis and the existing marker art, clamping, and on-screen glyph (the art was replaced on 2026-11-05; see above). Sources: [rules](../../src/shared/Modules/RaidGuidanceRules.luau), [controller](../../src/client/Controllers/RaidGuidanceController.luau), [config](../../src/shared/Config/GameConfig.luau).

Offline rules: 25 cases pass, including all configured first-contact states and unchanged later-raid cases. [Tests](../../src/server/Tests/RaidGuidanceRulesTests.luau). Full test commands and known baseline harness failures are recorded in [Foundation UI presentation verification](FoundationUIController.md#tutorial-presentation-verification-2026-10-20). (verify) Native raid state transitions, phone/tablet/desktop rendering, and later-raid edge clamping; Studio was not edited or run for this change.

## Landing cinematic, step 2 (2026-10-25)

[The generic publisher](RaidCutsceneSystem.md) replaces the carrier system. Wave 1 is published as `Cinematic` throughout landing start and impact, then as `Dropping` at the first-spawn deadline after clearing the cinematic flag and cutscene state. Later waves retain normal deployment, partial/zero-spawn handling and retries. Cancellation, failsafe and execution errors clear the lock and owned state. Wave-focus targets use enemy position plus the configured height; guidance uses living enemies and the latest drop only, so there is no empty-front marker between waves. Sources: [director](../../src/server/Systems/RaidDirector.luau), [arrival](../../src/server/Modules/RaidArrival.luau), [guidance](../../src/client/Controllers/RaidGuidanceController.luau), [approved decisions](../specs/raid-landing-cinematic.md). Studio behavior and the full acceptance matrix are (verify).

## Gentler early raids (2026-11-08)

Asked in chat: "the raids are too difficult at the start even with just 2 players. The
second raid already has more than 6 aliens."

- **Cause:** `getRecurringDifficulty` uses `SCHEDULE[2]` for every day before the next
  tier. The day-10 tier (two waves of 3 Swords, maxAlive 4) therefore ran from the
  first recurring raid on Day 3. With 2 players that's 8 aliens at 75 HP, straight after
  first contact's 3 at 45 HP.
- **Fix:** two tiers now sit before it in `RAIDS.SCHEDULE`
  ([GameConfig](../../src/shared/Config/GameConfig.luau)). Day-10 and later tiers are
  unchanged.

| Tier (raid days) | Waves | maxAlive | 1 player | 2 players | 4 players |
|---|---|---|---|---|---|
| `Scouts` (Days 3, 5) | 2 Sword, 2 Sword | 2 | 4 | 4 | 6 |
| `Probes` (Days 7, 9) | 2 Sword, 3 Sword | 3 | 5 | 6 | 8 |
| `SecondContact` (Days 11–19) | 3 Sword, 3 Sword | 4 | 6 | 8 | 10 |

- **How the counts come out:** `RaidWaveScaling.Scale` with `PARTY_MULTIPLIERS` and the
  cap `maxAlive + players − 1`, worked out from the source.
- **Tests:** `EnemyCombatTests` expects the new days. `StudioDebugCommandRulesTests` now
  uses `#SCHEDULE + 1` as its out-of-range raid index, and it passes offline with
  `RaidCutsceneRuntimeTests`.
- **Studio playtest (2026-11-08, solo, fast mode):**
  - Day 3 `NightRaid1_Scouts` and Day 5 `NightRaid2_Scouts` each sent 4 Sword Aliens
    (2 + 2, at most 2 alive);
  - Day 7 `NightRaid3_Probes` sent 5 (2 + 3, at most 3 alive).
  - `EnemyCombatTests` passes in Studio: 10 tiers, 25 waves, 150 party-scaling cases. Its
    fixed coverage count went from 126 to 150.
  - **(verify)** A 2-player Day 3 raid (expected 4).

## Raid warning outlook (2026-11-14)

From the approved [astronaut-tutorial-and-raid-warning](../specs/astronaut-tutorial-and-raid-warning.md) ("make it more apparent when the raid is going to happen").

- `publishRaidOutlook` sets Workspace `RAIDS.WARNING.CYCLES_ATTRIBUTE_NAME`
  (`RaidCyclesUntilNext`) from
  [RaidCadenceRules](../../src/server/Modules/RaidCadenceRules.luau)`.ChangesUntilNextRaid` (was
  `CyclesUntilNextRaid` before the fixed days).
  - The value is the number of day changes left before the next recurring raid; 0 means the
    next day change starts one.
  - It is unset during the opening, when the run isn't active, or when that day change would
    land on or past the final day. Each change adds `1 + RescueSystem.GetDeliveredCount()`
    days.
  - It is republished on every day change (in the same frame as `CurrentDay`), when the
    opening hands over to Day 1 (`DayCycle.OnOpeningCompleted`, new), on run state changes
    and on each rescue. `StudioSyncCadence` doesn't publish it, because the boundary right
    after does.
- A day change that queues a raid sets `RAIDS.WARNING.RAID_DAY_ATTRIBUTE_NAME`
  (`RaidStartDay`) to that day. It is cleared when a run starts.
- **Client side:**
  - [HUDClock](../../src/client/UI/HUD/HUDClock.luau) reads "RAID IN m:ss" in red on the
    day before a raid;
  - [HUDBanner](../../src/client/UI/HUD/HUDBanner.luau) subtitles are "Raid When This Day
    Ends" and "Raid Incoming!";
  - [RaidWarningController](../../src/client/Controllers/RaidWarningController.luau) shows a
    callout and plays `raid_alarm` `CALLOUT_SECONDS` (30) before the raid day change;
  - the RaidWarning Day 1 lesson pays off on that day.
- **Tests:** `RaidCadenceRulesTests` (28; the warning matches `RecordDayAdvance` for 10
  cycles), `RaidWarningRulesTests` (14), clock (137), banner rules (29), notification
  sources, and the survival fixture (`OnOpeningCompleted` fires once).
- **Callout:** once per day (keyed on `CurrentDay`), and not in the last
  `CALLOUT_MIN_SECONDS`.
- **Studio (2026-11-14, `StudioFastMode`):**
  - Day 1 had 1 day change left, and Day 2 had 0.
  - Day 2 showed the clock as "RAID IN 0:22" in red and the banner "Day 2 / Raid When This
    Day Ends".
  - Day 3 had `RaidStartDay` 3.
  - Day 20 showed the callout; Day 21's banner was "Day 21 / Raid Incoming!".
  - The `raid_alarm` played, but its asset was stuck loading (the Studio HTTP stall).
- **Change from the spec:** the "RAID IN 2 DAYS" line under the clock on other days was not
  built, because it would add a label to the artist's clock frame. The day banner on the
  day before a raid says "Raid When This Day Ends" instead.

## Sappers in raids (2026-11-17)

From the [exploration-content](../specs/exploration-content.md) spec. The Sapper itself is
in [EnemySystem](EnemySystem.md).
- **Schedule:** a new tier, `SappersArrive` on day 25, copies `OuterPressure` (day 20) with
  one Sword Alien in the last wave swapped for a Sapper. Day 35 has one Sapper (wave 2).
  Days 50, 70, 85 and 95 have two (waves 1 and 2). Each takes one Sword Alien's place, so
  every wave total is unchanged. [Config](../../src/shared/Config/GameConfig.luau).
- **Why a new tier:** the spec asks for day 25 and no tier started there. The schedule's
  rules (strictly increasing days, unique ids, types no more than `maxAlive`) allow it.
- **Not scaled by party size:** `RAIDS.UNSCALED_ENEMY_TYPES` lists `SapperAlien`.
  [RaidWaveScaling](../../src/server/Modules/RaidWaveScaling.luau)`.Scale` keeps an unscaled
  type at its configured count and shares the rest of the scaled total among the other
  types. Without it, six players would get two Sappers in a wave configured for one.

| Sappers per raid | 1 player | 2 | 4 | 6 |
|---|---|---|---|---|
| Days 25-49 | 1 | 1 | 1 | 1 |
| Days 50-99 | 2 | 2 | 2 | 2 |

- **Validation:** `copyAndValidateSchedule` rejects a wave whose unscaled enemies plus one
  of each other type exceed the tier's `maxAlive`; `validateConfig` rejects an unknown type
  in `UNSCALED_ENEMY_TYPES`. [Director](../../src/server/Systems/RaidDirector.luau).
- **Schedule type:** `SCHEDULE` is now typed `{ RaidTierConfig }` in `GameConfig`, because
  waves in one tier no longer share a key set.
- **Studio hook:** `StartRaid:<index>` indexes `SCHEDULE`, so indexes from 6 up moved by
  one (6 is `SappersArrive`, 7 is `Escalation`).
- **Tests:** `SapperRulesTests` checks the Sapper count and that each wave total equals the
  same wave with the Sword Alien put back, for party sizes 1 to 6, and the raid totals in
  the [threat audit](../direction/research-notes/audit-threat-death-coop.md) for 1, 2, 4
  and 6 players.
- **(verify)** A played raid at days 25 and 50: the fuel lost while a Sapper is ignored.

## Scanner ping on the raid marker (2026-11-17)

[RaidGuidanceController](../../src/client/Controllers/RaidGuidanceController.luau) also points
its edge chevron at a Scanner ping (`ScannerPingPosition` on the player, see
[FieldItemSystem](FieldItemSystem.md)) whenever the raid marker is not showing. The raid always
comes first. The label reads what the Scanner found, and the ping ends when it expires or the
player arrives. (verify) on a phone.

## Day change listeners (2026-11-18)

`RaidDirector.OnDayChangeRecorded(callback(record))` is called at the end of every recorded day
change, after the raid it starts (if any) is queued, with `previousDay`, `currentDay`,
`changesCompleted` (the `RaidCadenceRules` count) and `raidStarted`. Listeners must not yield and
are guarded by `xpcall`. [MeteorShowerSystem](MeteorShowerSystem.md) schedules showers from it,
so showers count day changes exactly as raid cadence does and a Studio `JumpToDay` cadence sync
reaches both. `recordDayAdvance` no longer returns early on a raid-free change; the raid branch
is unchanged. Source: [RaidDirector](../../src/server/Systems/RaidDirector.luau).

## Raid night (2026-11-19)

For [day and night](DayNight.md) ([spec](../specs/day-night.md)), `setRaidNight` publishes
`RaidNightActive` and `RaidNightChangedAt` (server time of each change). Only clients' lighting
reads them; no rule does.

- **Set true** in `recordDayAdvance` when a day change queues a raid, beside `RaidStartDay`.
- **Set false** when a raid publishes `Cleared` or `Aborted` with no raid pending. A queued
  second raid keeps the night through the first one's Cleared hold.
- **Also set false** in `cancelRaids` (run end) and when a new run goes Active.
- **Never set** by the opening's First Contact or Studio `StartRaid`: neither has a day change,
  so those raids stay in daylight. To see a raid night in Studio, use `JumpToDay` to the day
  before a raid, then `EndDay`.

Reviewed 2026-11-19 (fresh subagent); every end path was traced. Source:
[RaidDirector](../../src/server/Systems/RaidDirector.luau).

## Nest raid relief (2026-11-20)

For the Alien Nest ([NestSystem](NestSystem.md), [spec](../specs/exploration-phase-2.md) step 4).
Source: [RaidDirector](../../src/server/Systems/RaidDirector.luau).
- **`RaidDirector.GrantRaidRelief()`** is called when the Nest's core dies, during an active run.
  It sets `raidReliefPending`.
- **Where it applies:** in `recordDayAdvance`, the next day change that schedules a recurring raid
  uses `NestRules.RelievedTierIndex`. That is `NEST.RAID_RELIEF_TIERS` (1) below the day's tier,
  never below `SCHEDULE[2]` (Scouts), and the flag is cleared: used once.
  - The whole queued raid comes from that tier: its id (`NightRaid<n>_<tier id>`), presentation,
    `maxAlive` and waves.
  - Granting twice before a raid still gives one tier.
- **What it never touches:**
  - a raid already queued or running, which keeps its tier;
  - the opening's First Contact;
  - Studio `StartRaid` (with or without an index), which neither reads nor consumes the flag, as it
    leaves the cadence and recurring sequence alone.

  To see relief in Studio, use `DestroyNestCore`, then `JumpToDay:10` and `EndDay`. The day-11 raid
  should read `..._Probes` where it would otherwise be `..._SecondContact` (verify).
- **Reset:** the flag clears when a run goes Active, Won or Lost. `IsRaidReliefPending()` is
  read-only (NestStatus).
- **`getRecurringDifficulty`** now also returns the tier's index. `GetRecurringTierWaves(day)`
  returns the day's natural tier waves (no relief) for the Nest's reinforcement types.
- **Landings:** the Nest's reinforcement landings use their own `NestArrival*` attributes, played by
  [RaidPresentationController](../../src/client/Controllers/RaidPresentationController.luau)
  `reconcileNestArrival` at any raid state. There's no camera kick, and the sweep plays only within 40
  studs. The raid drop path is unchanged.

## Raids every 3 days (2026-11-21)

- **Asked** (human, chat): raids still too often after the new content; agreed to "a raid every 3
  days, with corpse fuel raised 1.5x" ("Yes, both").
- `RAIDS.RECURRING_CADENCE.CYCLES_PER_RAID` 2 -> 3: a recurring raid every third normal day change,
  6 minutes of day clock instead of 4 (the clock still pauses during a raid). About 33 raids in a
  100-day run instead of 50. Difficulty still comes from the displayed day, so the tier curve is
  unchanged. Everything reading the cadence follows: the "raid next" countdown and callout
  (`RaidCyclesUntilNext`), the lesson payoff copy (now "Aliens Attack Every 3 Days"), and the
  meteor shower schedule (showers keep off raid days).
- Corpse fuel: [ShieldGenerator](ShieldGenerator.md#corpse-fuel-credit-2026-11-21).
- **Tests:** `RaidCadenceRulesTests` (a raid on the 3rd and 6th changes), `MeteorShowerRulesTests`
  (no shower on a raid day; the minimum and forced maximum spacing move one change past a raid
  change), the HUD copy test.
- **Checked in Studio:** after SkipOpening, `RaidCyclesUntilNext` went 2, 1, 0 over two day
  changes, and the third started `NightRaid1_Scouts` on day 4.

## Raids on fixed days (2026-11-21)

- **Asked** (human, chat, 2026-11-21): "a raid every 3 days is still way too often. There should be
  much less raids. Instead lets move over to a fixed day system where there's raids at fixed days."
  The human approved the days in the
  [plan](../specs/playtest-2026-11-21-plan.md#1-raids-on-fixed-days) ("Yes").
- **Schedule:** `RAIDS.RECURRING_SCHEDULE.FIXED_DAYS` = 4, 9, 15, 20, 27, 35, 43, 50, 60, 70, 78, 85,
  92, 98: 14 recurring raids a normal run, down from about 33. Infinite runs: past
  `REPEAT_AFTER_DAY` (100) one every `REPEAT_EVERY_DAYS` (5) days. Each raid still takes the
  `SCHEDULE` tier its day reaches (Scouts on day 4, the first Rifle Aliens on day 20, the first Brute on
  day 35), so the tier table is unchanged. `RECURRING_CADENCE.CYCLES_PER_RAID` is gone.
- **Rules:** [RaidScheduleRules](../../src/shared/Modules/RaidScheduleRules.luau) (shared, pure):
  `NextRaidDay`, `ShouldRaid`/`IsRaidChange` and `ChangesUntilNextRaid`, all from `raidedThroughDay`,
  the last raid day already held (RaidDirector keeps it; reset each run). A change raids when the
  next raid day after it has been reached or passed, before the final day, and holds just that one.
  [RaidCadenceRules](../../src/server/Modules/RaidCadenceRules.luau) keeps the opening rule and the
  change count that meteor showers use.
- **Rescues never skip a raid** (the plan's rule; the full review caught the first version starting one
  raid for two passed days). Astronauts can move the day on up to 8 at a time
  (`RESCUE.MAX_DELIVERED` 7); a change that passes two raid days raids for the first and the next
  change for the second. So with many astronauts a raid can come on most day changes, never more than
  14 in a normal run; raids still due when day 100 arrives are dropped with the win.
- **Studio `JumpToDay`:** `StudioSyncCadence` marks every raid day up to the day before the target as
  held, so a jump raids only when a raid day falls between it and the target, never catching up.
- **What players see:** `RaidCyclesUntilNext` keeps its meaning (0: the next day change starts a raid,
  overdue raids included) for the HUD clock, banner, raid callout and the Day 1 raid lesson. A new
  `RaidNextDay` attribute names the next raid's day (at least tomorrow for an overdue one); the lesson
  payoff reads "Aliens Attack on Day 4 — Defend the Generator!" (or "Aliens Attack Soon" with none
  published). With rescues the raid can land a day or two later than that number (low; review).
- **Meteor showers** never land on a raid change (`MeteorShowerRules.IsRaidChange` asks
  RaidScheduleRules with the record's `raidedThroughDay`). A rescue delivered after a shower was
  announced can make its change a raid change; the shower is then dropped (low; review).
- **Studio** (game place, fast mode, 2026-11-21): after the opening, day 1 published next 4 and two
  changes left; day 3 published 0; the change to day 4 set `RaidStartDay` 4 and started
  `NightRaid1_Scouts`, and the outlook moved to day 9.
- **Tests:** RaidCadenceRulesTests (72: the 14 days a day at a time, the most rescues, a skip and its
  catch-up, the final day, infinite repeats, the warning against every day, held state and advance 1
  to 4, malformed schedules), MeteorShowerRulesTests (raid changes from the fixed days), the survival
  fixture, StudioDebugCommandRulesTests, notification source tests (the payoff copy).
- Balance notes from the review: the "Survive 2 raids" quest now needs day 9, not day 7; corpse fuel
  1.5x (set for the 3-day cadence) is kept on purpose.
- **Not retuned:** raid tiers and sizes. With fewer raids and alien damage cut about 40% the same day,
  raids may feel easy; retune after a playtest.

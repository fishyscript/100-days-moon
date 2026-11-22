# MeteorShowerSystem

## Purpose

Meteor showers: the first thing in a run that is not on a fixed clock, and the first ore worth
racing for. From day 5 a shower is announced a day ahead; on its day 3 to 5 meteors land outside
the air over 60 s. Each impact hurts whoever is in its 10-stud circle, shown by a ground ring 2 s
ahead, and leaves a glowing node of the generator level's best ore for 150 s. Built 2026-11-18
from the [exploration-content spec](../specs/exploration-content.md) (phase 1, meteor showers
only). [MeteorShowerSystem.luau](../../src/server/Systems/MeteorShowerSystem.luau)

## Code

- Server: [MeteorShowerSystem.luau](../../src/server/Systems/MeteorShowerSystem.luau), priority
  102. Owns the schedule, timing, landing points, damage, nodes, notices and analytics.
- Rules: [MeteorShowerRules.luau](../../src/shared/Modules/MeteorShowerRules.luau), pure. The
  schedule, start gates, meteor count and impact times, landing point choice (with the raycast
  passed in), the damage circle, the node ledger (lifetime and cap), the ore per level and config
  validation.
- Config: [MeteorConfig.luau](../../src/shared/Config/MeteorConfig.luau), `GameConfig.METEOR`.
- Client: [MeteorShowerController.luau](../../src/client/Controllers/MeteorShowerController.luau),
  cosmetic only.
- Nodes: [OreSpawner](OreSpawner.md#transient-nodes-for-meteor-showers-2026-11-18)
  `SpawnTransientNode` / `RemoveTransientNode`; mined through [MiningSystem](MiningSystem.md).
- Day changes: [RaidDirector](RaidDirector.md#day-change-listeners-2026-11-18)
  `OnDayChangeRecorded`. Aliens: [EnemySystem](EnemySystem.md#meteor-damage-query-2026-11-18)
  `GetLivingNear`.

## How it works

- **Counting.** Every recorded day change comes from RaidDirector with its change count
  (`RaidCadenceRules`) and whether it started a raid. Showers count those changes, not displayed
  days, so an astronaut's day skip can't add showers. Raids are on fixed days since 2026-11-21
  (`RaidScheduleRules`), so a change that passes a raid day is a raid change; skipping days can move
  which changes raid and with them the showers.
- **Schedule** (`MeteorShowerRules.OnDayChange`):
  - A change can hold a shower when it doesn't start a raid, the day it reaches is at least
    `SCHEDULE.FIRST_DAY` (5), and the run doesn't end on it. With raids on every second change,
    showers fall on the odd changes: the day before a raid.
  - At least `MIN_CHANGES_BETWEEN` (4) changes separate two showers. Between 4 and
    `MAX_CHANGES_BETWEEN` (8), an allowed change gets one on a seeded roll (`SLOT_CHANCE` 0.5);
    from 8 on, the next allowed change always does.
  - Before the first shower, spacing counts from a virtual shower 4 changes before the first
    allowed change, so the first one comes on day 6, 8 or 10 in a run without rescues.
  - **Why seeded random, not the first slot:** the spec's point is a thing "not on a fixed
    clock". A fixed every-4 cadence would be one. The roll uses the map seed and the change
    number (`SeedUtil.NewRandom(seed, "MeteorShower:Slot:<change>")`), so a run is
    reproducible and tests can prove it. The forced maximum keeps a bad streak short.
  - Infinite runs keep going past day 100 on the same rule.
- **Announcement.** On the change before a shower, every crew member gets `TEXT.ANNOUNCE`
  ("Meteor Shower Tomorrow") on the existing notice pills, under its own key `meteor-shower`
  (`HUDNotificationSources.MeteorShower`, sent as the `MeteorNoticeText` / `MeteorNoticeRevision`
  player attributes), so a field-item or blueprint notice can't replace it. It waits until the day banner has
  finished and any raid that change started is over: the announcement change is always a raid
  change today, and the day clock pauses during the raid, so the rest of the day is still ahead.
  - **Not the day banner:** its one subtitle line is already taken on both days ("Raid
    Incoming!" on the announcement day, "Raid When This Day Ends" on the shower day), and a
    second line would change the artist's banner.
- **Start.** `START_DELAY_SECONDS` (20) into the shower's day, well after the banner, if nothing
  blocks it: a raid (`RaidDirector.IsRaidBusy`), a cinematic, the run opening, or Life Support
  Critical. A short notice, `TEXT.STARTED`, says it has begun.
  - **Cut-off (review fix, 2026-11-18).** A shower must be over before the next raid's callout
    (`RAIDS.WARNING.CALLOUT_SECONDS` before the day ends; read from config). A blocked start
    retries every 2 s and gives up (`Missed`) once a whole shower would run past that
    (`MeteorShowerRules.GetStartWindow` on `DayEndsAt`). While the day is paused it waits.
  - Each meteor is published only if its impact lands by the cut-off (`ImpactFits`); otherwise
    the shower ends (`Stopped:DayEnding`). This applies to the debug command too, which skips
    only the start window.
  - The start delay went from 30 to 20 s: 30 + 60 s exactly fills a 120 s day less the 30 s
    callout, so a start a moment late would always be missed. 20 leaves 10 s for retries.
  - Studio fast mode's 30 s day is entirely inside the callout window, so there only
    `CALLOUT_MIN_SECONDS` (3) before the day change is kept clear. An announced change that started a raid after
  all drops its shower.
- **Meteors.** A seeded count (3 to 5) and impact times spread over 60 s, at least 6 s apart, the
  first after 5 s. 2 s before each impact the landing point is chosen and published:
  - inside the reveal boundary less 14 studs (`ExplorationRadius` on the generator marker);
  - outside the 48-stud air bubble plus 16;
  - 40 studs from the generator, 12 beyond each site's footprint, 30 from the shower's other
    meteors and from live meteor nodes;
  - on terrain (the hit must be `Workspace.Terrain`, normal Y at least 0.5) from a server
    raycast with finite results;
  - where the node will fit (OreSpawner's own fit, ignoring characters) and outside every
    deposit keep-out, unless the node cap is reached;
  - the first 16 tries within 60 studs of a living crew member, spread evenly over that area
    (square-root sampling: about 3 % land within 10 studs of the player, not 17 %), then
    anywhere valid. After 40 tries the meteor is skipped (`LastReason` says why).
  - Before each meteor the gates are checked again; a raid, cinematic or Critical ends the
    shower early.
- **Impact.** Players in the circle (horizontal distance at most 10, height within 12) take 35
  when `RunState.CanPlayerTakeDamage` allows it (alive, no cinematic, not in the protected
  opening), with `LastDamageCause = "Meteor"` set just before, so deaths report `Meteor`
  (`AnalyticsBuckets.DeathCause`).
  - **Aliens in the circle take 35 too**, with no knockback and no kill credit, so a meteor can
    help in a pinch. Showers avoid raids, so this matters only when a raid starts mid-shower.
- **Nodes.** Each impact leaves one Small node (one stage: a Fragment and a Chunk) of
  `NODES.ORE_BY_LEVEL[generator level]`, tagged `MeteorOreNode` and stamped with
  `MeteorNodeExpiresAt`. At most 6 are alive. After 150 s it is removed, mined or not.
  - **No node on a player (review fix).** At impact the node is skipped (`NodeSkipped:NearPlayer`)
    when a living crew member is within its footprint plus `NODES.PLAYER_CLEARANCE_STUDS` (2),
    and OreSpawner counts characters as obstacles for the footprint when spawning. Characters
    are only left out of the ground ray.
  - **Deposit keep-outs (review fix).** No node within `NODE_MIN_SPACING` plus both footprints
    of any manifest deposit's anchor (`OreSpawner.GetDepositKeepouts`), so infinite-mode
    resupply can always re-place a used-up deposit. The other way round (deposits ignoring
    meteor nodes) would put two rocks inside each other.
  - It is mined through the normal path: hits, drops, grinder, bracelet, the `MineHit` quest and
    Index discovery all come from MiningSystem and its `OnHitAccepted` listeners.
  - A swing in flight when the node is removed finds no target and is refused: no drops, no error.
  - Run end or a new run removes every meteor node and meteor.
- **Ore by level:** Iron, Rosalite, Veridite, Lunacite, Crimsonite: the newest material a
  recipe uses at that level ([CRAFTING_BALANCE](../CRAFTING_BALANCE.md)).
  - **Level 2 is Rosalite, not Silver** (the brief's suggestion). The level-2 Flare costs
    Rosalite and its stock is unfunded (6 per player against about 9 guaranteed per map);
    Silver is first used by the level-4 Scanner. `MeteorShowerRulesTests` checks that each
    entry is used by a recipe at its level.
- **Effects** (client): see [Presentation](#presentation).

## Remotes and data

No new remote. A Workspace boolean, `MeteorShowerActive` (`STATE.ACTIVE_WORKSPACE_ATTRIBUTE`), is
true from a shower's start to its end, false at Init and on a run reset; the HUD clock's meteor
icon reads it ([HUDController](HUDController.md#clock-status-icons-2026-11-22), 2026-11-22).
`Workspace.Runtime.MeteorShower` (Folder, `MeteorShowerOwned`) holds one Folder
per meteor (`Meteor_<n>`), added 2 s before impact with `Position`, `Normal` (ground), `Facing`,
`ImpactAt` (server time) and `Radius`, and removed 3 s after impact. Its own attributes are for
Studio checks: `Status`, `MeteorsPlanned`, `MeteorsLanded`, `NodesAlive`, `ShowersStarted`,
`AnnouncedChange`, `LastReason`. Nothing is saved. Meteor nodes stay out of the seeded manifest,
the world-generation proofs, the ResourceAllocator's guaranteed yield and save data.

Analytics through `GameAnalytics.LogCustom`:
- `MeteorShower` once per shower, at its end, against one living crew member: value is the
  meteors landed; fields are the day band and party size.
- `MeteorNodeMined` when a meteor node is mined out (`MiningSystem.OnNodeDepleted`), against the
  miner: value 1; fields are the ore and day band.

## Config

`GameConfig.METEOR` ([MeteorConfig](../../src/shared/Config/MeteorConfig.luau)): `SCHEDULE`,
`START_DELAY_SECONDS`, `START_RETRY_SECONDS`, `ANNOUNCE_RETRY_SECONDS`, `SHOWER`, `STUDIO_FAST`
(fast mode's 30 s days: start 5 s in, impacts over 20 s), `LANDING`, `HAZARD`, `NODES`, `TEXT`,
`STATE`, `NOTICE`, `PRESENTATION`. `MeteorShowerRules.ValidateConfig` runs at `Init` and refuses to load a
bad config (also checked offline), including a start delay plus duration that would run into
the raid callout in either mode. It also reads `RAIDS.RECURRING_SCHEDULE`, `RAIDS.WARNING`,
`MAP_GENERATION.TERRAIN`, `MINING.RESOURCES`, `RUN.DAY_LENGTH_SECONDS` and
`STUDIO_TEST.DAY_LENGTH_SECONDS`.

## Presentation

[MeteorShowerController](../../src/client/Controllers/MeteorShowerController.luau):
- **Ring:** a translucent red Neon disc of the damage radius on the ground plane, and a brighter
  fill that grows from 10 % to full over the warning (Linear tween), so its edge reads as a
  countdown. Client-only parts under `Workspace.MeteorRings`; removed at the impact.
- **Streak and impact:** the meteor's own template, `Shared.Assets.VFX.MeteorImpact` (since
  2026-11-18: the raid landing at 0.42 scale, no sky gather, a 0.45 s streak, colours baked in;
  [brief](../assets/meteor-shower-vfx.md)), played through [VFXEmit](VFXEmit.md) at
  `ImpactAt - ImpactTime`, facing the shower's direction. `TINT_BLEND` (now 0) can still recolour a
  template at load. VFXEmit scales its bursts for Performance Mode. A meteor seen too late for the
  streak lands without it.
- **Ring texture:** with `RING_TEXTURE` and `FILL_TEXTURE` set (uploaded 2026-11-18), the ring and
  fill are Decals on hidden parts lying on the ground plane instead of Neon discs; empty IDs fall
  back to the discs.
- **Sound:** the reused `raid_drop_impact` cue at pitch 1.15 at the impact. A warning whistle was
  tried and dropped by the human (chat, 2026-11-18: "so loud and long").
- **Camera:** a kick up to 0.45, fading to 0 at 80 studs.
- **Node glow:** an orange PointLight (brightness 2, range 14) on each `MeteorOreNode`, off in
  Performance Mode like the crimson vein lights.

## Studio debug hook

`MeteorShower` (Studio and `StudioFastMode`, normal-run gates as for `StartRaid`, refused while a
raid is busy): starts a shower now, skipping the schedule but not its own gates. Reports
`ShowerStarted:Meteors=<n>`, or `ShowerRefused:<reason>` (`AlreadyRunning`, `Critical`, ...).
Progress is on `Workspace.Runtime.MeteorShower`'s attributes. See
[StudioDebugHook](StudioDebugHook.md#meteorshower-2026-11-18).

## Tests

- `MeteorShowerRulesTests` (11266 checks, after the review fixes): the schedule against the real `RaidCadenceRules` over
  whole runs (from day 5, spacing 4 to 9, never on a raid change, announced the day before),
  astronaut skips (8 extra days a change gives the same shower changes as none), rescues piling
  up, infinite runs past 100, seeded determinism, chance 0 and 1, hand-built edge steps; the
  start gates; meteor count and impact times for both timings; landing rules at every edge,
  near-player preference and fallback, spacing, NaN / missing / failing / non-terrain / steep
  raycasts and the bounded give-up; the damage circle, protected states and the cause tag
  order; the node ledger (cap, lifetime, removal); ore per level; config validation; the
  start window and per-meteor cut-off; area-uniform near-player sampling; node spots near
  players and deposit keep-outs; the guarded shower body.
- `notification-source-tests`: the `meteor-shower` notice and its key.
- `StudioDebugCommandRulesTests`: parse and validation, and the offline hook runtime (gates,
  start, refusal).
- `AnalyticsFunnelTests`: the `Meteor` death cause.

- **An error inside a shower** is caught (`MeteorShowerRules.RunGuarded`), warned with its
  traceback, and the shower still finishes (`Status = Error`), so later showers aren't refused.

## Known issues

- **(verify) Not run in Studio.** Nothing here has been seen in Play: ring size and readability
  on a phone, the recoloured landing, node placement on real terrain, the glow, frame rate on the
  test phone (acceptance check 8).
- `MeteorImpact` was judged only in edit-mode Studio captures (2026-11-18); its size and
  brightness in game lighting and on a phone are (verify).

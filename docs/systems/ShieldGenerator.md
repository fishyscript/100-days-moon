# ShieldGenerator

## Purpose

Owns generator fuel, startup/restart and level progression, shield bounds/damage, generator visuals, and authoritative physical fuel intake. [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau)

## Code

- Server: [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau).
- Client: [GeneratorFuelVfxController.luau](../../src/client/Controllers/GeneratorFuelVfxController.luau), [GeneratorAmbienceController.luau](../../src/client/Controllers/GeneratorAmbienceController.luau), and generator panels in [SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau).
- Shared/server rules: [ShieldFuelRules.luau](../../src/shared/Modules/ShieldFuelRules.luau), [GrinderIntakeRules.luau](../../src/shared/Modules/GrinderIntakeRules.luau), [RunOpeningRules.luau](../../src/shared/Modules/RunOpeningRules.luau), [RegionCatalog.luau](../../src/shared/Config/RegionCatalog.luau), [WorldGeometry.luau](../../src/shared/Modules/WorldGeometry.luau), and [EnemyGeneratorFocusRules.luau](../../src/server/Modules/EnemyGeneratorFocusRules.luau).
- Related: [shield design](../DESIGN.md#shield-generator-the-campfire-reinvented), [CampConstructionSystem](CampConstructionSystem.md), [MapRevealSystem](MapRevealSystem.md).

- Enemy shield hits: `DamageShield` scales each hit's raw damage by the current level's `GENERATOR.LEVELS[n].enemyShieldDamageMultiplier` through [ShieldFuelRules.ResolveEnemyShieldDamage](../../src/shared/Modules/ShieldFuelRules.luau). Level 1 is 0.35 (a SwordAlien hit costs 1.05 % instead of 3 %); levels 2–5 are 1. Callers are EnemySystem sword strikes and EnemyProjectileSystem rifle hits ([spec](../specs/first-raid-shield-pressure.md), QA I19).

## Remotes and data

Fuel is accepted through server overlap/drag integration and bracelet drops aimed at the intake (`ResolveHandFeedPosition` / `ConsumeHandFedItem`, see [below](#bracelet-drops-at-the-generator-2026-11-07)), not a client AddFuel packet. Validation checks opening/run state, positive finite fuel, registered item, intake overlap, grinder capture priority, nearby enemy blocking (off; see below), and acceptance capacity/readiness; required opening corpses need a prior pickup revision. Last-interactor class modifiers and `GENERATOR.FUEL_CREDIT_MULTIPLIER` affect credit. [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau)

Sends `GeneratorFuelBurst { position }` to clients and `GeneratorFuelRejected { reason }` to the last interactor for blocked attempts. Marker attributes include `Level`, `FuelPercent`, `RechargePercent`, `ShieldCenter`, `ShieldRadius`, and `IsActive`. Server callbacks expose level/power/fuel changes; state is run-local. Intermediate levels drain; the maximum level regenerates after the damage delay only while fuel remains above zero. [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau), [Network.luau](../../src/shared/Modules/Network.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `GENERATOR.LEVELS`, starting/first-active levels, startup/restart fuel requirements and percentages, maximum fuel, max-level shield capacity/regeneration, intake interval, `VISUALS`, `FUEL_INTAKE`, `COLLISION`, and `PRESENTATION`; `RUN.STATE_REPLICATION_INTERVAL_SECONDS`, `RUN_OPENING` construction/corpse-fuel/phase/oxygen-reserve attributes, `MAP_GENERATION` readiness/reveal attributes, `CRAFTING.GRINDER`, and enemy tag/path-label settings. Audio clients also read `AUDIO.GENERAL` and `AUDIO.GENERATOR_AMBIENCE`. [Server](../../src/server/Systems/ShieldGenerator.luau), [VFX](../../src/client/Controllers/GeneratorFuelVfxController.luau), [ambience](../../src/client/Controllers/GeneratorAmbienceController.luau)

## Generator ambience survives a slow map (2026-11-07)

Seen in a Studio Play on 2026-11-07 (session log): the client printed `Missing
GameMap.GeneratorVisualAnchor BasePart; generator ambience disabled` and the hum
stayed off all session.
- **Cause.** [GeneratorAmbienceController](../../src/client/Controllers/GeneratorAmbienceController.luau)
  waited for the anchor with `WaitForChild(..., INSTANCE_WAIT_TIMEOUT_SECONDS)` (10 s) and
  gave up for good. The server makes the anchor in `ShieldGenerator.Init`
  (`configureGeneratorAnchors`), which runs only after `MapGenerationSystem.Init` builds
  the playable map ([init.server.luau](../../src/server/init.server.luau) runs Inits in
  priority order). That run's map took 16.7 s; an earlier 14.9 s run didn't show it.
- **Fix.** The controller binds `GameMap`, `GeneratorMarker` and `GeneratorVisualAnchor`
  through `ChildAdded` / `ChildRemoved`, like
  [ShieldPowerFxController](../../src/client/Controllers/ShieldPowerFxController.luau).
  The hum is cloned whenever an anchor appears and snaps to the marker's current power
  and fuel. An anchor that leaves (streaming is on in the game place) drops its hum, and
  the next one gets a fresh clone. Once bound, fades, pitch and the low-fuel notice are
  unchanged. The low-fuel notice follows the marker even before the anchor exists.
- **Warnings.** Nothing gives up any more. The marker fallback (hum always on, with a
  warning) still fires after `INSTANCE_WAIT_TIMEOUT_SECONDS`, but only if no marker has
  ever bound. A marker that shows up later takes over and turns the fallback off. If no
  anchor has ever bound after `AUDIO.GENERATOR_AMBIENCE.ANCHOR_WARNING_SECONDS` (60 s),
  one warning says ambience will start when the anchor appears. A part that is only
  streamed out at that moment doesn't count as missing.
  [GameConfig](../../src/shared/Config/GameConfig.luau)
- **Known gap.** If the anchor streams back in before the marker does, the hum stays
  silent until the marker returns. Both sit at the generator, so they should stream
  together (verify on a phone).
- **Other controllers.** `GeneratorFuelVfxController` doesn't wait on map parts: it
  builds its own Workspace folder and places bursts at server-sent positions. No other
  client controller has a timed `WaitForChild` on `GameMap`. RaidCutsceneController's
  10 s wait is on a root that `RaidCutscenePresentationSystem` (priority 2) creates before
  map generation (code read, 2026-11-07).
- **Checks.** [tools/ambience/run-ambience-tests.mjs](../../tools/ambience/run-ambience-tests.mjs)
  runs the real `startAmbience` against instance doubles that fire child and attribute
  signals. It covers an anchor at 16.7 s, power and RunState signals after a late bind,
  an anchor streaming out mid-fade and back, a marker leaving and being replaced, map
  loss, a wrong-class anchor, the marker fallback and its hand-over, a missing map or
  sound source, and both warnings. Studio
  (2026-11-07, temporary 15 s delay before map generation, not committed): the client
  controllers were running before map generation started, and the map then took
  14.35 s. The anchor got one owned hum with no warning. After `SkipOpening` it played
  at the authored 0.5 volume, at pitch 0.94 with 48 % fuel.

## Bracelet drops at the generator (2026-11-07)

The human reported (chat, 2026-11-07): "When I try to drop a fuel into the generator it
says can't do that now. I have to drop it elsewhere, then drag it in".
- **Cause.** A bracelet drop sweeps a box the size of the item forward from the player's
  chest and refuses the drop when that box already overlaps something
  ([WorldItemSystem.ResolveDropPosition](../../src/server/Systems/WorldItemSystem.luau)).
  A corpse drops as its whole model, about 8 × 7 × 4 studs, so a few studs from the
  generator the box met `GeneratorCollision` and the server answered
  `SackReason.Invalid` ("Can't Do That Right Now"). Studio probe (2026-11-07, level 0):
  an 8.2 × 7 × 4 box was refused 0.6–3 studs from the collision face; a Coal Chunk
  (2.0 × 0.5 × 1.0) always found a spot.
- **Fix.** `SackSystem.DropLast` first asks
  `ShieldGenerator.ResolveHandFeedPosition(player, itemType, fuelValue)`. It returns where
  the drop's 8-stud reach (`WORLD_ITEMS.DROP_DISTANCE`, from `DROP_ORIGIN_UP_STUDS` above
  the root) enters `FuelIntake` when all of these hold:
  - the player faces the generator: the line ahead meets `GeneratorCollision`;
  - nothing solid lies between the hand and the intake;
  - the spot isn't inside the grinder's capture box;
  - the generator would take that item's credit now.
  SackSystem restores the item there (restore context `Feed`) and `ConsumeHandFedItem`
  takes it in the same server step, before physics runs. Any other drop works as before.
  Sources: [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau),
  [SackSystem.luau](../../src/server/Systems/SackSystem.luau).
- **Hand-fed counts as a crew delivery.** `tryConsumeFuelItem(item, overlapConfirmed,
  handFed)` skips the opening-corpse pickup check for hand-fed items (a restored corpse
  starts at revision 0). Today that's only a safeguard: corpses flagged for the opening
  can't be stored in a bracelet. `ConsumeHandFedItem` still checks the item overlaps the
  intake, and every other rule applies through the same function. Both paths share
  `getFuelCredit`, so credits are unchanged.
- **Turned down after restore.** Not expected, since the same checks ran just before. If
  it happens, `feedGenerator` stores the item again (`TakeNearbyForStorage`), `DropLast`
  swaps that entry in, starts the drop cooldown and drops it normally. If storing it
  again fails, the item stays where it was fed and SackSystem warns.
- **Errors.** `ConsumeHandFedItem` runs in `xpcall`; on an error the bracelet entry is
  removed anyway, since the fuel may already be credited, so nothing can be fed twice.
- **Checks.**
  - [run-fuel-tests.mjs](../../tools/bug-reports/run-fuel-tests.mjs): a hand-fed opening
    corpse goes in where an untouched one stays out; full generator and pre-victory phase
    still refuse.
  - [grinder-tests.luau](../../tools/bug-reports/grinder-tests.luau): `feedGenerator`
    feeds coal and corpses, never astronauts or food, and keeps the item when the
    generator declines or the restore fails; `DropLast` skips the drop spot for a fed
    item; the corpse restorer's `Feed` context keeps the exact spot and the feeder.
  - [GrinderIntakeRulesTests.luau](../../src/server/Tests/GrinderIntakeRulesTests.luau):
    `WorldItemPlacementRules.ResolveSegmentEntry`.
  - Studio (2026-11-07, level 0): the feed geometry, run on the live map from 0.6, 3, 6
    and 9.5 studs out on every side, fed when facing the generator within reach, never
    when facing away or sideways, and fell back to a normal drop beyond reach. The server
    started with no new errors. A real bracelet drop wasn't played: the command bar
    can't hand out a bracelet.

## Ore fuel buff (2026-11-06)

The human asked (chat, 2026-11-06): "Coal should be giving more fuel than corpses,
progression right now feels too slow, the coal doesn't do much."
- **Change.** `GENERATOR.ORE_FUEL_CREDIT_MULTIPLIER = 2.5` multiplies the credit of
  every mined pickup at the intake, on top of `FUEL_CREDIT_MULTIPLIER` (1.5) and the
  Engineer's bonus. `tryConsumeFuelItem` knows ore by item type, from
  `MINING.RESOURCES[*].pickupItemTypes`; crystals carry no fuel, so only metals gain.
  Source: [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau).
- **Values.** Coal Chunk 22.5 → 56.25, Coal Fragment 4.5 → 11.25; a Small coal deposit
  (one of each) now credits 67.5 and a Rich one (three of each) 202.5. Corpses stay at
  30 (Sword, Rifle) and 52.5 (Brute), so one Coal Chunk beats any corpse. Other metals
  keep their `fuelMultiplier` ratios to coal.
- **Pace.** A level 3 or 4 shield drains 0.75 fuel a second (`drainPercentPerSecond` ×
  `fuelRequirement`). Levels 3→4 and 4→5 need 375 and 750 credited fuel from the 50 %
  reset, about 7 and 13 Coal Chunks instead of 17 and 33.
- **Side effect.** The 50-credit restart after a collapse now takes one Coal Chunk
  (was three) or two corpses.
- **Unchanged.** The map's ore supply: `ResourceAllocator` plans it from the raw
  `MINING.FUEL_BASE_VALUES`, which stay put, so worlds and their digests don't change.
  The debug hook's `AddFuel:<n>` stays raw.
- **Checks.** [run-fuel-tests.mjs](../../tools/bug-reports/run-fuel-tests.mjs) runs the
  production `tryConsumeFuelItem` with the shipped multipliers (Coal Chunk 56.25,
  Fragment 11.25, a 20-fuel corpse 30). Studio (2026-11-06): a Coal Fragment carried
  into `GameMap.FuelIntake` on level 1 raised `FuelPercent` by exactly 11.25.

## Mid-raid fueling and fuel buff (2026-11-05)

Release list item 5, "Allow fueling mid raid and buff fuels". The human picked
"+50% fuel" (chat, 2026-11-05).
- **Mid-raid.** `FUEL_INTAKE.BLOCK_NEAR_ENEMIES = false` turns off the rule that
  refused fuel while a living alien was inside the shield or within
  `ENEMY_BLOCK_RADIUS_STUDS` (16) of it.
  - With the rule off, `IsFuelIntakeBlocked()` is always false, the
    nearby-aliens notice is never sent, and the StudioDebugHook never sees a
    blocked intake.
  - The rule and its notice are kept behind the flag, so turning it back on needs
    no code.
- **Buff.** `GENERATOR.FUEL_CREDIT_MULTIPLIER = 1.5` multiplies every credited
  fuel item at the intake (`tryConsumeFuelItem`), together with the Engineer's
  class bonus.
  - A Coal Chunk credits 22.5 (was 15), an alien corpse 30 (was 20) and a Brute 52.5.
  - A level 3 or 4 shield now needs about 4 Coal Chunks per day instead of 6.
  - The startup (20) and restart (50) charges count credited fuel, so they take
    a third less raw fuel.
  - The debug hook's `AddFuel:<n>` stays raw, and the opening's required-corpse
    count still uses raw corpse fuel.
- **Why at the intake.** `ResourceAllocator` plans the map's guaranteed fuel ore
  from the raw `MINING.FUEL_BASE_VALUES` against generator demand. Raising the raw
  values would have reserved fewer ore nodes and cancelled part of the buff. Item
  cards don't show fuel numbers, so nothing on screen changes; only the fuel bar
  fills faster.
- **Tests:** `tools/bug-reports/run-fuel-tests.mjs`. The intake logic still runs
  with the block on. The shipped settings add 7 checks: living aliens at the
  intake don't block, a 20-fuel item credits 30, and the class bonus stacks.
- **Studio:** in a raid 2 Play, a living SwordAlien was held 6.3 studs from the
  generator. A SwordAlien corpse moved into the intake was consumed, and level-1
  fuel rose 28.95% (30 minus drain and shield hits). Nothing logged.
- **(verify):** how the buff feels across a full run.

## Models (remade, 2026-10-20)

New Blender models for all five levels are installed as the templates in
`ServerStorage.Assets.HighFidelityPipeline` (old ones backed up in
`ServerStorage.ModelBackups.ShieldGenerators_Pre2026_10_20`). Playtested to
level 1; levels 2–5 checked as templates only (verify a real fuel-up). The template contract is unchanged (direct
`GeneratorRoot` PrimaryPart at the base centre, front −Z, exact five names from
`GENERATOR.VISUALS`; [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau)).
The install tool keeps that contract, marks Neon parts `GeneratorPowerReactive`,
adds one core PointLight per level (the old templates only had lights), and
swaps only `Workspace.GameMap.Generator.Visual`; the legacy `Root` still drives
`GeneratorVisualAnchor` and `ShieldOrigin`. Brief: [shield-generator](../assets/shield-generator.md);
tool: `tools/model-install/README.md`.

## Shield collapse presentation

[ShieldPowerFxController](../../src/client/Controllers/ShieldPowerFxController.luau)
starts at priority 75, after the HUD controllers, and watches
`Workspace.GameMap.GeneratorMarker.IsActive`. Only a boolean `true` to `false`
edge with boolean `StartupPowerRestored=true` plays `ShieldCollapse`. Initial
binding, late joins and streaming returns establish a baseline; restoring power
plays nothing. Marker and GameMap replacement disconnect old listeners but
leave a playing effect alone, since it does not need the marker and removes
itself. The map is found by `RAIDS.GAME_MAP_NAME` and any class is accepted.
There is no player-life filter, remote, Workspace state
mirror or per-frame controller loop. Sources:
[controller](../../src/client/Controllers/ShieldPowerFxController.luau),
[rules](../../src/shared/Modules/ShieldCollapseRules.luau),
[loader](../../src/client/init.client.luau).

The controller validates finite positive radius/reference radius and finite
Vector3 centre components, falling back to the marker position for a bad centre.
It scales a prepared clone by `ShieldRadius / ReferenceRadius`, clamped to
0.5-3, relative to its authored scale, and pivots it to the shield centre.
When the live generator is present, `Core` follows `GEN_Anim_Core_Neon` with
its +X facing flat outward (pivot front within 0.25 studs, then +X for a
degenerate front); `Vent` moves to the bounding-box top centre. Missing streamed
generator geometry leaves the corresponding scaled template defaults.
`ResolveOutward` takes core position, pivot position and pivot look vector as
Vector3s because the shared runner's general CFrame stub lacks these properties.
Sources: [controller](../../src/client/Controllers/ShieldPowerFxController.luau),
[rules](../../src/shared/Modules/ShieldCollapseRules.luau),
[config](../../src/shared/Config/GameConfig.luau),
[runner](../../tools/expedition-integration/run-rules-tests.mjs).

The prepared clone is passed to `VFXEmit.play` and destroyed; a new collapse
stops the previous handle, and completion releases it. Missing templates warn
once. Performance Mode uses VFXEmit's existing burst scaling; this controller
adds no camera kick, low-fuel warning or restore effect. Sources:
[controller](../../src/client/Controllers/ShieldPowerFxController.luau),
[VFXEmit](../../src/shared/Modules/VFXEmit.luau),
[spec](../specs/shield-collapse-fx.md).

Since 2026-10-26 a played collapse also plays the glass-shatter sound
(`SHIELD_COLLAPSE.SOUND`, asset 71127478385954). `Start` builds one `Sound`
and preloads it; each collapse clones it onto a fresh `Attachment` under
`Workspace.Terrain` at the shield centre, which puts it in AudioMixer's SFX
group. It starts `START_DELAY_SECONDS` (0.07) after the effect so the clip's
0.91 s shatter lands on the 0.98 s flash. `RollOffMinDistance` is 48 studs
times the effect scale, so the whole dome hears it at full volume, fading by
600 studs. A new collapse destroys the previous anchor; each is destroyed after
`CLEANUP_SECONDS` (6). An empty `ASSET_ID` turns the sound off. Sources:
[controller](../../src/client/Controllers/ShieldPowerFxController.luau),
[config](../../src/shared/Config/GameConfig.luau),
[sound brief](../assets/sound-effects.md),
[spec playtest](../specs/shield-collapse-fx.md#sound-playtest-2026-10-26).

Offline coverage includes trigger validation, scale bounds and outward vectors
in [ShieldCollapseRulesTests](../../src/server/Tests/ShieldCollapseRulesTests.luau).
For the native check, use `StudioFastMode`, `SkipOpening`, wait for the day
banner to clear, then `DrainShield` through
[StudioDebugHook](../../src/server/Systems/StudioDebugHook.luau).
Playtested 2026-10-25: the effect starts in the same frame the dome vanishes,
fits the dome at levels 1, 3 and 5 with `Core` and `Vent` on the MK1, MK3 and
MK5 models, plays nothing on restart and again on the next drain, plays for
players 200 and 400 studs out, and removes itself after about 6.5 s with no
warnings. (verify) A real raid emptying the shield, late joins with a second
client, and phone performance. Sources:
[playtest results](../specs/shield-collapse-fx.md#playtest-results-2026-10-25),
[asset brief](../assets/shield-collapse.md).

## Known issues

- Settings step 9: [GeneratorFuelVfxController](../../src/client/Controllers/GeneratorFuelVfxController.luau)
  scales each fuel burst at emission using the current local Performance Mode.
  Audio stays in the SFX mix; fuel acceptance and server visuals are unchanged.
  Sources: [GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau),
  [AudioMixer](../../src/shared/Modules/AudioMixer.luau), [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Confirm authored generator templates, intake geometry, fuel particles, and sound sources. Client effects warn/disable when required assets are missing or invalid; successful server fuel consumption does not imply presentation succeeded. [GeneratorFuelVfxController.luau](../../src/client/Controllers/GeneratorFuelVfxController.luau), [GeneratorAmbienceController.luau](../../src/client/Controllers/GeneratorAmbienceController.luau)

## Status panel restyle (2026-10-19)

- The client builds its world SurfaceGui content in code with
  [GeneratorStatusPanel](../../src/client/UI/GeneratorStatusPanel.luau): white HUD
  type, black brush-pill backing, brush-line fuel track/fill, and a green/red
  notification dot. The 900 x 312.5 canvas remains 9 x 3.125 studs at 100 pixels
  per stud. Every style asset, color, layout, text size and animation setting is in
  `HUD.GENERATOR_BILLBOARD.STYLE` in [GameConfig](../../src/shared/Config/GameConfig.luau).
- [SurvivalHUDController](../../src/client/Controllers/SurvivalHUDController.luau)
  retains the orbit, bounds/anchor placement, shield-footprint visibility and
  HologramReveal. The optional Studio `GameHUD.GeneratorPanel` stays hidden and is
  no longer a template; `GENERATOR_BILLBOARD.ENABLED=false` hides the panel entirely.
  The unused LunarHUDPresentation module and its generator-only art references
  were removed. Generator server logic and tuning are unchanged.
- [GeneratorPanelRules](../../src/shared/Modules/GeneratorPanelRules.luau) reads
  `Level`, `RestartRequired`, `FuelPercent`, `RechargePercent` and `IsActive` via
  the controller. Recharge takes precedence over startup, then online/offline.
  Startup/recharge percentages floor and cap at 99; ordinary fuel rounds to the
  nearest integer. The bar uses the unrounded ratio. Only the copy changes to
  Title Case, including `Lv 03`.
- Fill width uses a 0.25 s Quad Out tween over a clip containing full-width brush
  art in logical canvas pixels. A bar-only CanvasGroup preserves the clip during
  hologram rotation; a level change pops its UIScale 1 -> 1.15 -> 1 over 0.25 s. Initial rendering
  settles immediately. `ReducedHudMotion=true` skips and settles value animations;
  destruction cancels tweens and disconnects listeners. Source:
  [GeneratorStatusPanel](../../src/client/UI/GeneratorStatusPanel.luau).
- Offline validation: [run-generator-panel-tests.mjs](../../tools/hud/run-generator-panel-tests.mjs)
  exercises production rules and panel code with engine doubles, including rounding,
  mode colors, clipping, motion cancellation, reduced motion, cleanup, missing
  templates and the disabled fallback. (verify) Native phone/tablet/desktop visual
  acceptance, asset permissions, orbit and reveal in a fresh dev-place Play session
  remain pending; offline checks do not establish those results.

## Generator health, the fixed air bubble and Life Support Critical (2026-11-15)

From the approved [generator-health-and-oxygen-bubble](../specs/generator-health-and-oxygen-bubble.md) (TromsDev's Discord feedback, approved in chat 2026-11-14).

- **Health, separate from fuel.**
  - `generatorHealth` runs up to `GENERATOR.HEALTH.MAX_BY_LEVEL[level]` (250 / 450 / 700 /
    1000 / 1400).
  - `DamageShield(amount)` keeps its name and callers but removes health, scaled by the
    level's `enemyShieldDamageMultiplier`. It never touches fuel.
  - A level-up, including the first activation, heals to the new maximum. Level 5
    regenerates health (`REGEN_PER_SECOND` after `REGEN_DELAY_SECONDS`) instead of fuel.
  - The maths is in [GeneratorHealthRules](../../src/shared/Modules/GeneratorHealthRules.luau).
- **One fixed air bubble.**
  - `GetShieldRadius()` and the `ShieldRadius` attribute are
    `GENERATOR.OXYGEN_BUBBLE.RADIUS_STUDS` (48) at every level, and the dome visual is sized
    to it.
  - `IsActive()` now means powered: an active level, fuel above 0, and not critical.
  - Oxygen, low gravity, astronaut restore, crafting and the grinder follow it unchanged.
  - Raid landing geometry still uses `WorldGeometry`'s level radii.
- **Life Support Critical.** At 0 health:
  - `criticalEndsAtClock` is set, the bubble and power go off, `OnCriticalChanged(true)`
    fires, and Workspace `GeneratorCritical` / `GeneratorCriticalEndsAt` publish.
  - `RepairGenerator(player, seconds)` repairs `REPAIR_PERCENT_PER_SECOND_HANDS` (1.5 %) of
    the maximum per second, or `..._HAMMER` (4.5 %) when the player has `HasRepairHammer`.
    Reaching `CRITICAL_RECOVER_PERCENT` (30 %) ends critical: 20 s solo by hand, at any
    level.
  - A level-up during critical heals fully and ends it.
  - The countdown waits while a cinematic blocks repairs.
  - At the deadline, a generator back at or above the recover share recovers instead.
  - If the deadline passes first, the drain loop sets Workspace `RunEndReason =
    "GeneratorDestroyed"` and calls `RunState.EndRun("Lost")`.
- **Restart fix.** The 50-fuel restart credits the fuel paid as a share of the level's
  capacity (`GeneratorHealthRules.ResolveRestartFuelPercent`), not `RESTART_FUEL_PERCENT`.
  That key, and the old level-5 fuel regeneration keys, are still validated but unused.
- **No barrier.** `IsBarrierActive()` always returns false. The alien code uses it where it
  used to treat the dome as a wall ([EnemySystem](EnemySystem.md)).
- **Published on Workspace:** `GeneratorHealth`, `GeneratorMaxHealth`,
  `GeneratorCritical`, `GeneratorCriticalEndsAt`; `RunEndReason` is cleared at Init.
- **Repair** is [GeneratorRepairSystem](../../src/server/Systems/GeneratorRepairSystem.luau)
  (priority 41), a server ProximityPrompt on `GameMap.GeneratorMarker`:
  - "Repair", a 30 s hold, `REPAIR_RANGE_STUDS`; it shows only while damaged and reads
    "Repair Now!" during critical;
  - while held, every `REPAIR_TICK_SECONDS` it re-validates the player (participant,
    `CanPlayerAct`, in range) and calls `RepairGenerator`.
- **Tests:**
  - `node tools/bug-reports/run-fuel-tests.mjs`: the restart credits the fuel paid,
    level-up heals, and health damage, critical, repair and recovery run through the real
    `DamageShield` / `RepairGenerator`;
  - `GeneratorHealthRulesTests` (32) in `run-rules-tests.mjs`.
- **(verify)** In Studio: aliens strike the generator; critical; repair; a lost run.

## Repair Hammer (2026-11-15)

From [repair-hammer](../specs/repair-hammer.md):
- **Ownership lives in [GeneratorRepairSystem](../../src/server/Systems/GeneratorRepairSystem.luau):**
  `HasHammer`, `CanReceiveHammer` (alive in the run, a participant, not already owning one) and
  `TryGrantHammer`, which sets the player attribute `HasRepairHammer`. `RepairGenerator` already
  reads it (4.5 % of the maximum per second instead of 1.5 %).
- **Granted by using the crafted output:** [UpgradeSystem](UpgradeSystem.md) routes the new
  `Repair` upgrade family to `TryGrantHammer`, and the fabricator asks `CanReceiveHammer` before it
  builds one. No hotbar slot.
- **Cleared** when the player's `IsAlive` turns false (every death path in PlayerLifeSystem) and on
  leaving; set false on join. A level-up doesn't touch it.
- **Tests:** `node tools/bug-reports/run-generator-repair-tests.mjs` (28 checks: grant, one per
  player, refusals for the dead, non-participants and departed players, clearing on death and on
  leaving, players bound at Init).

## Fuel drain from latched aliens (2026-11-17)

For the Sapper ([EnemySystem](EnemySystem.md)).
- `ShieldGenerator.SetEnemyFuelDrain(rawUnitsPerSecond)` stores the total drain of latched
  aliens. `Start` applies it in the same step as the passive drain, through
  `ShieldFuelRules.ResolveRawDrain`: raw fuel divided by the level's `fuelRequirement`.
  One Sapper (3 per second) costs 3%, 1%, 0.4% and 0.2% of the bar per second at levels 1
  to 4. [Server](../../src/server/Systems/ShieldGenerator.luau),
  [rules](../../src/shared/Modules/ShieldFuelRules.luau).
- **Same limits as the passive drain:** nothing before the first active level, outside a
  normal run, at level 5 (which has no fuel requirement and takes no fuel), or below zero.
  At zero the generator needs a restart as usual; the restart charge is not drained.
- It never changes generator health.
- **Tests:** `SapperRulesTests`.

## Corpse fuel credit (2026-11-21)

- With raids every 3 day changes instead of 2 ([RaidDirector](RaidDirector.md#raids-every-3-days-2026-11-21)),
  corpses credit `GENERATOR.CORPSE_FUEL_CREDIT_MULTIPLIER` (1.5) more at the intake, so the fuel
  they bring per minute holds: a Sword, Rifle or Sapper Alien 30 -> 45.
- `CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE` overrides it per enemy type. The Brute keeps 1 (52.5), so
  a Coal Chunk (56.25) still credits more than any corpse (chat, 2026-11-06). The human approved
  1.5x for every corpse; the Brute exception keeps that earlier rule and is theirs to flip.
- `getFuelCredit` treats any `ENEMIES` entry with a `corpseFuelValue` as a corpse type (a corpse's
  ItemType is its enemy type). `SackSystem.feedGenerator` now passes the enemy type for a bracelet
  feed too, so its room check uses the same credit.
- Raw corpse values are unchanged, so the opening's one-corpse restart
  (`ONBOARDING_FUEL_REQUIREMENT == SwordAlien.corpseFuelValue`) and `RunOpeningSystem`'s check stay
  as they were.
- `validateConfig` refuses a per-type entry that isn't a corpse type or isn't a positive number.
- **Not only raid corpses:** aliens outside raids (Burrowers, Nest guards and reinforcements) don't
  follow the cadence, so their fuel simply goes up 1.5x (a Burrower 30 -> 45). Raid Brutes keep 1x
  but come less often, so they bring about a third less fuel per minute. (From the review.)
- **Tests:** `tools/bug-reports/run-fuel-tests.mjs` (a Sword corpse 45, a Brute 52.5, a Coal Chunk
  above the Brute, a fuel cell only 30, the class bonus stacking). The grinder runner's bracelet
  feed check now expects the enemy type (`grinder-tests.luau`); that runner still stops earlier at
  its `CorpseRestore` slice (a separate fix in another session), so the changed line is unrun.

## Nobody can stand on the generator (2026-11-21)

- **Asked** (Human, chat, 2026-11-21 (playtested on mobile)): "you can just jump onto the shield generator and the aliens can't hit you
  anymore". The collision box is 10 × 12 × 10 and a moon jump rises about 21–24 studs; melee aliens
  check 3D range (about 5 studs), so a player on the roof was out of reach.
- `configureGeneratorCollision` adds `GameMap.GeneratorRoofBlocker`: an invisible, anchored
  10 × 48 × 10 column on the collision's top (`GENERATOR.COLLISION.ROOF_BLOCKER_NAME`,
  `ROOF_BLOCKER_HEIGHT_STUDS`). CanCollide only: CanQuery and CanTouch are off, so the camera,
  projectiles, line of sight and fuel and repair checks see through it.
- [CampConstructionSystem](../../src/server/Systems/CampConstructionSystem.luau) keeps the blocker
  non-collidable with the rest of the generator until it's built (a review fix: during the opening
  players walk through the generator's footprint).
- Studio (2026-11-21): during CollectPickaxes the blocker exists with CanCollide off; in the normal run
  it sits on the collision's top (bottom at the roof, 10 × 48 × 10, CanQuery off). Two jumps at the
  generator from beside it ended on the ground. A normal jump inside the shield doesn't clear the
  12-stud roof here, so how the human got up is unknown (verify); the column covers the roof either
  way.

## Level 5 burns fuel (2026-11-22)

Asked (human, playtest 2026-11-22): "make it so that the gen at lvl 5 loses fuel and u have to fuel
it". Spec: [playtest-2026-11-22-features](../specs/playtest-2026-11-22-features.md) part 4,
approved as written (dry = the same as levels 1–4).

- **Tank and drain.** `getFuelRequirement(MAX_LEVEL)` is `MAX_LEVEL_SHIELD_RAW_CAPACITY` (1500), the
  size additions and Sapper drain divide by; `LEVELS[5].fuelRequirement` stays 0 (nothing to level
  up to). `LEVELS[5].drainPercentPerSecond` is 0.05: 0.75 fuel a second, levels 3 and 4's rate.
  From the level-up's 50 % it empties in 1000 s (about 8 days); a full bar lasts about 17 days.
- **Fuel in.** `ShieldFuelRules.CanAcceptFuel` takes fuel at the max level while the bar is below
  `MAX_FUEL_PERCENT` (a new argument for every caller, `AdaptiveGuidance` included);
  `ResolveAddition` (new `maxLevel` argument) caps there and never levels up. A piece goes in only
  if it fits whole (`ShieldFuelRules.FitsWhole`, in `canAcceptFuelAmount`): otherwise a piece
  refused at a full bar would be eaten by the intake scan after the next drain tick for about
  0.75 fuel (full review, 2026-11-22). It waits in the intake and goes in once there's room.
- **Dry.** As at levels 1–4: unpowered (no air, grinder and fabricator stop), `RestartRequired`,
  level kept; the 50-fuel restart credits 50 / 1500 = 3.3 %.
- **Sappers** drain level 5 too (`ResolveRawDrain` now runs at the max level): one costs 0.2 % a
  second. Closes the exploration-content open item.
- **Health regeneration** at level 5 runs only while powered (`isPowered`).
- **Code shape.** The drain loop body is `runDrainTick` (called from `Start` every
  `DRAIN_INTERVAL_SECONDS`) so the fuel runner can run it. New Studio-only
  `StudioSetFuelPercent` for the debug hook's `SetFuel`.
- **Supply (Studio, 2026-11-22, solo, seed 584245905):** the map held 7,925 raw ore fuel in 202
  deposits (about 29,700 at the intake), against about 7,400 the drain needs to day 100 even before
  corpses. `ResourceAllocator` doesn't plan level-5 upkeep (it skips levels without a requirement);
  the recipe guarantees already put far more ore on the map than its fuel floor.
- **Checks:** `run-fuel-tests.mjs` (new level-5 suite, 22: drain, Sapper, opening phases, fill,
  fits-whole, refusal, dry, restart, regeneration only while powered, level 4 unchanged);
  `ShieldRestartRulesTests` 84, `SapperRulesTests`, `FoundationRunRulesTests` (a stale 50 vs 20
  expectation fixed so it runs), `StudioDebugCommandRulesTests`, guidance target arrows (a level-5
  test now uses a full bar). Studio: the bar fell 0.0500 % a second at level 5; a full bar refused
  `AddFuel`; `SetFuel:0` turned power and air off with `RestartRequired`; 49 fuel left it at 98 %
  charge, the 50th restored 3.3 % at level 5.
- **Review:** full (default model). Fixed: the fits-whole rule, `SetFuel`'s range from config,
  these docs. The fixes had no second review (small, test-backed).
- **(verify):** a bracelet drop at the generator at level 5 on a phone; the HUD bar and low-fuel
  hum at level 5 by eye.

## Repair by the swing (2026-11-22)

- `RepairGenerator(player, seconds)` is bare hands only (`REPAIR_PERCENT_PER_SECOND_HANDS`); the
  `HasRepairHammer` attribute and `REPAIR_PERCENT_PER_SECOND_HAMMER` are gone.
- `RepairGeneratorByPercent(percentOfMax)` adds one Repair Hammer swing
  (`HELD_TOOLS.HAMMER.REPAIR_PERCENT_PER_SWING`); both share `applyRepairAmount`, which ends Life
  Support Critical once at the recover share. [HeldToolSystem](HeldToolSystem.md).

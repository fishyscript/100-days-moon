# Phase 1 Implementation Plan

This document turns the Phase 1 scope in [DESIGN.md](DESIGN.md) into an
implementation order. `DESIGN.md` remains the game-design source of truth;
this file records confirmed interaction decisions, MVP boundaries, system
ownership, and unresolved questions.

No item in this plan authorizes implementation by itself. Each system still
gets a short file-level plan and project-lead approval before code is written.

## Phase 1 goal

Deliver a gray-box multiplayer run in which a party can:

1. Enter the game place together.
2. Equip a pickaxe and mine ore nodes.
3. Move physical ore drops by mouse or touch and store them in a sack.
4. Deliver fuel-compatible world items to the generator intake.
5. Keep the shield active to restore oxygen.
6. Manage hunger, sprint for faster traversal, and consume physical food.
7. Lose health when starving, then spectate surviving teammates after death.
8. Rescue and transport five stranded astronauts back to the active shield.
9. Survive the scheduled SwordAlien raids.
10. Win by reaching day 100 or lose when no party members remain alive.

Placeholder parts and UI are expected. Final raid art, cinematic arrivals,
additional enemy types, crafting, astronaut classes, shops, and monetization
remain out of scope.

## Current implementation status

The game-place vertical slice is implemented in the repo. It includes the
network layer, deterministic lifecycle bootstraps, ore spawning/mining, physical
world items, hotbar/loadout, sack storage, generator progression, map reveal,
oxygen, hunger, health, sprint, physical food, death/ragdoll, spectating,
astronaut rescue/transport/patrol, day-100 victory, all-dead loss, and the
mobile-first HUD. The authored gray-box contracts live in the Game place under
`Workspace.GameMap` and `StarterGui.GameHUD`.

The lobby party/queue is complete. SwordAlien Raid Director v1 is implemented
and has been pulled into Phase 1. Corpse carrying and revival remain stretch
work and are intentionally not stubbed in the current slice.

## Confirmed decisions

### Mining

- A player must equip a pickaxe from their hotbar before mining.
- Mouse click or a tap anywhere on the play area starts a visible pickaxe
  swing. A nearby valid ore target is selected if one is in reach.
- Mining damage, reach, target validity, and swing cooldown are validated by
  the server.
- Tagged spawn regions select from the configured Surface, Cave, Crater, or Deep
  Crater resource pool; positions are chosen inside the existing region parts.
- A node starts Large, Medium, or Small. Each size has 75 health and degrades to
  the next authored size at the same ground anchor.
- Large and Medium stage breaks drop one Fragment. The final Small break drops
  one Fragment plus one Chunk per lifecycle stage: one for Small, two for
  Standard, or three for Rich. Total physical payouts are 2, 4, and 6 items.
- Final Small breaks permanently exhaust their region slot for the current
  run. Ore deposits do not respawn.
- Every Fragment and Chunk is a separate physical world item, allowing partial
  sack storage when a node yields more pickups than the sack can hold.
- Material rarity comes from region weights. Node size controls lifecycle and
  total yield, not material-specific mining time.
- The published swing animation is `rbxassetid://126022285109645`. Its event is
  named `Hit`, has a blank parameter, and occurs about 0.50 seconds into the
  animation.

### Physical items and sacks

- Ore does not go directly into a conventional inventory when mined.
- Dropped items exist in the world and can be dragged using a mouse or finger.
- Players can place eligible world items, including food, into a sack for
  transport.
- The sack is an equipped gameplay item, not an unlimited abstract inventory.
- On PC, a strict camera-to-cursor ray selects a world item, while pickup
  eligibility is measured from the character to the item rather than from the
  camera. An eligible hovered item has a blue occluded highlight. While held,
  the clicked point follows a smooth fixed-depth cursor plane clamped to the
  player, and the highlight changes to white. Releasing the mouse ends the
  local hold presentation immediately while the server finalizes the release.
- On mobile, the centered crosshair applies the same hover highlight. Tapping
  the item itself or using the contextual `GRAB` action toggles a smooth hold
  with the item's center on the crosshair ray; tapping again releases it.
- Mobile mining, grabbing, melee, and ranged use one contextual action button
  (`MINE`, `GRAB`, `SWING`, `FIRE`, or the held item's action) so mutually
  exclusive controls do not clutter the play area.
- Sack capacity is a fixed object count that can change during a run when the
  sack is upgraded.
- The sack cannot be dropped and permanently occupies a hotbar slot.
- On PC, equipping the sack shows a center-left `F` prompt while hovering or
  dragging an eligible item. Pressing `F` stores that item without requiring a
  drag first. On mobile, equipping the sack while dragging shows a store button.
- The starter sack holds five objects. Stored objects are a LIFO stack: right
  click on PC or the mobile drop button releases the most recently stored item.
- Sack contents spill into separate physical chunks when the carrier dies or
  disconnects.
- Server authority applies to drag ownership, distance, item state, sack
  capacity, deposits, and all item destruction.

### Astronaut rescues

- Five authored R15 placeholders spawn from tagged
  `Workspace.GameMap.AstronautSpawns` markers.
- Rescue is a one-second server-validated ProximityPrompt. It is allowed even
  when the rescuer's sack is full; capacity is checked only when someone stores
  the ragdolled astronaut.
- Astronauts use the normal mouse/touch drag and sack controls, occupy one slot,
  preserve their unique identity, and participate in mixed LIFO drops and
  death/disconnect spills.
- An astronaut released inside an active shield confirms for 0.5 seconds,
  recovers for 1.5 seconds, then becomes an invulnerable delivered NPC.
- Delivered astronauts patrol inside the current shield using pathfinding at
  walk speed 8. A fair scheduler permits at most three simultaneous walkers and
  leaves failed paths idle rather than teleporting.
- Idle delivered astronauts look toward nearby living players with a
  client-only, angle-limited neck layer.
- Every delivery awards each connected run participant 50 pending StarDust.
  Every completed real day advances by `1 + deliveredAstronautCount`, clamped
  to day 100.

### Shield generator

- While a player drags a compatible fuel item near the generator, that player
  sees a slightly transparent red intake hitbox.
- Any compatible live world item touching or overlapping the intake is consumed
  immediately and adds its configured fuel value to the generator. This
  includes dragged items, released items, and items dropped from a sack.
- The red hitbox is client presentation only. The server independently checks
  item registration, compatibility, and live intake contact before consuming
  anything.
- Filling the current fuel requirement levels up the generator.
- Generator levels increase shield radius, reveal more of the map, increase the
  next fuel requirement, and reduce fuel drain.
- At maximum level, the generator stays at maximum fuel and no longer drains.
- The generator has five levels. Reaching a new level starts that
  level at 50 percent fuel and does not carry excess from the triggering item.
- `ServerStorage.Assets.HighFidelityPipeline` supplies one script-free model
  for each generator level. The server clones only the authoritative
  current-level model into `GameMap.Generator`.
- `GameMap.GeneratorMarker` remains the replicated-state contract. A direct
  `GeneratorVisualAnchor` and the marker's `ShieldOrigin` attachment preserve
  the old generator root and dome center independently of the replacement art.
  During migration the server derives both from the retired generator before
  destroying it; explicitly authored replacements take precedence.
- `GameMap.FuelIntake` is a separate invisible gameplay volume repositioned in
  front of the active model, so visual swaps do not replace or reconnect fuel
  authority. A fixed invisible core collision proxy is present from level one;
  high-fidelity model parts remain noncolliding so a larger upgrade cannot
  engulf nearby players.
- The retired floating power crystals, powered rotor, and six-bar placeholder
  presentation have been removed. The new models retain their authored energy
  geometry, lights, collision proxies, and level progression.
- Map reveal generates four tall grey Part rings directly on the server,
  progressing from 0.8 to 0.2 transparency, plus a separate invisible
  player-only collision ring at the newly unlocked level. A living participant
  touching a segment triggers its configured tween to 1 transparency (fully
  invisible in Roblox) before the server removes that segment.
  No visible rock-wall geometry is generated; irregular Terrain supplies the
  natural boundary silhouette.
  A server correction guard keeps players inside the readiness-gated radius while
  enemies, items, projectiles, and pathfinding continue through the boundary.

### Oxygen, death, and run outcome

- The live base tank and character-start amount are both 45 units. The tutorial
  applies the configured 0.8 drain multiplier. Required-content placement uses
  the explicit 150-unit planned crafted-tank cap, while the tank-upgrade runtime
  remains future work.
- Oxygen reaching zero rapidly drains health until the player returns to an
  oxygenated area or dies.
- Dead players do not immediately respawn into the run.
- A dead player spectates living teammates.
- Dead players are limited to living teammate camera subjects in the MVP; there
  is no free camera.
- The run is lost when no eligible party members remain alive.
- A dead player's body should eventually be a physical item that another player
  can carry in a sack.
- A revive prompt should eventually appear on the body when a living player has
  an eligible healing item equipped.
- Revival is allowed only in an oxygenated area. An invalid attempt tells the
  player that the body must be brought somewhere with oxygen. The shield is the
  Phase 1 oxygenated revive location; future POIs may also qualify.

### Hunger, health, sprint, and food

- Hunger starts full on each character and drains over a configurable
  10-minute baseline while the player is alive in an active run.
- PC sprint is held with Left Shift. Mobile sprint uses an authored toggle
  button. Sprint has no stamina timer; moving while sprinting multiplies hunger
  drain, while stationary sprint intent uses the baseline drain.
- At zero hunger, the server cancels sprint and applies configured periodic
  damage until the player eats or dies.
- Food is a registered physical world item spawned at authored consumable
  markers. It is sack-eligible, cannot fuel the generator, and never enters the
  hotbar.
- On PC, a current cursor ray over nearby food plus `E` requests consumption.
  With a sack equipped, the `F` store and `E` eat prompts appear as a vertical
  pair so either action stays available. On mobile, the contextual action
  changes to `EAT` while food is held; `STORE` appears only as the eligible
  secondary sack action. The server remains authoritative about capacity and
  returns the red full-sack warning.
- The server validates run/life state, cooldown, item registration, state,
  ownership, character distance, and configured restore value before atomically
  consuming food.
- Health and hunger bars stack above oxygen. Any health decrease flashes a
  separate noninteractive red edge overlay that extends through the Core UI
  inset, and low hunger displays a centered warning.

### Raid Director v1

- A real day lasts 120 seconds after the shared opening. Day 1 instead runs the
  authoritative Blackout -> Restore Generator -> fixed Preparation -> First
  Contact sequence. Player progression cannot delay combat; living players who
  still lack a weapon receive temporary fallback gear with ten seconds left in
  Preparation. Clearing First Contact advances directly to day 2. Afterward,
  one server-authored raid is due after every second completed normal day
  cycle. Astronaut day-counter bonuses do not alter this cycle cadence.
- A raid starts with an 8.25-second warning and a two-second arrival lead. Each
  scaled wave is divided into balanced groups of at most three. Group members
  deploy one at a time 0.9 seconds apart at randomized, separated ground
  positions around their selected front. Groups are separated by 0.75 seconds
  before the next arrival cue, and completed waves remain six seconds apart.
- The difficulty schedule grows from the two-wave baseline to three waves of
  six, seven, and eight at the day-95 tier. Per-raid alive caps grow from four
  to eight, while First Contact retains its cap of three and the global
  living-enemy cap remains twelve.
- Party-size multipliers are configured for one through six participants. The
  server owns the final scaled wave counts, alive caps, deployment retries,
  completion, and cancellation; clients cannot request or advance a raid.
- Party size is snapshotted when Warning begins. Later player deaths or
  disconnects do not rescale that raid, and normal day progression continues
  throughout combat.
- Only one raid may be active and at most one may be pending. Each completed
  normal cycle advances cadence exactly once even when astronaut bonuses add
  several displayed days. If another raid becomes due during combat, the later
  due raid replaces the older pending raid.
- Winning or losing immediately revision-cancels the current raid. No raid may
  begin after the day-100 victory transition.
- Every raid uses the six markers directly under
  `Workspace.GameMap.RaidSpawns.Perimeter` as candidate fronts. The raid
  snapshots one primary direction and an opposite secondary direction; a
  one-group wave uses only the primary, while multi-group waves alternate both.
  Every wave and retry preserves that selection. Marker distance is ignored:
  their direction is projected to a spawn-area center 70, 95, 125, 160, or 200
  studs from the shield center for shield levels one through five. The level is
  snapshotted per wave as the minimum for every retry, while subsequent groups
  promote outward if the shield upgrades during deployment. Each alien receives
  a ground-projected random offset around that dynamic center and must be at
  least eight studs from other deployments in that wave attempt.
- The lifecycle is replicated through a revisioned Workspace attribute snapshot:
  `Idle`, `Warning`, `Dropping`, `Active`, `Intermission`, `Cleared`, or
  `Aborted`. A separate revisioned drop snapshot carries each arrival position,
  timestamp, and intensity.
- Raid presentation remains replaceable. The authored `RaidAlert` is retained
  hidden for compatibility, but its oversized warning/clear surface is retired.
  The Foundation strip owns `DEFEND THE SHIELD // N ENEMIES LEFT` through wave
  deployment/combat and compact `RAID SURVIVED` copy for non-opening clears;
  the opening clear uses `TRAINING PROTOCOL COMPLETE` instead. V1 still uses
  `RaidDropFX`, `RaidAudio`, `RaidGrade`, and `RaidBloom`; the server never
  depends on those client-only assets to advance gameplay. Temporary
  implementations and their replacement requirements are tracked in
  [RAID_TEMPORARY_ASSETS.md](RAID_TEMPORARY_ASSETS.md).
- `RaidAudio.theme` loops across the replicated in-progress states. Cleared,
  aborted, and directly cancelled raids fade it to zero over two seconds before
  the controller stops it and restores the authored baseline volume.
- A deployment permits two total attempts, with one retry after a one-second
  delay when the first attempt spawns no enemies. A five-minute failsafe also
  prevents a raid from blocking future cadence indefinitely.
- Aborted and timed-out raids destroy only their remaining living raid-owned
  enemies and grant no clear presentation or additional reward.
- Studio fast mode shortens warnings, arrival leads, group/member intervals,
  intermissions, and terminal messages while preserving the same state flow.
- SwordAlien shield strikes remove three raw shield units. The old automatic
  test-enemy spawn is disabled now that the raid director owns encounter starts.
- An active-to-inactive shield transition starts a run-level breach phase and
  commits every shield-capable alien to the generator. New shield-capable spawns
  also commit while the dome remains down. Restoring the shield closes the phase,
  but already committed aliens stay latched; the initial offline onboarding state
  cannot trigger it. A newly committed alien must first reach and hold within ten
  horizontal studs before players can lure it. Later lures end immediately when
  normal target limits fail. A restored dome makes committed aliens still outside
  use the existing shield-pressure path; direct generator focus resumes inside
  the dome or after another collapse. POI enemies stay local.

### Queue and persistence boundaries

- A basic lobby party and queue flow remains in Phase 1 so runs with different
  party sizes can be tested end to end.
- The lobby has four physical queue zones. The first entrant is contained while
  choosing a target party size from one to six.
- After the leader creates the party, the zone admits other players until the
  selected size is reached. The authored lobby player list shows the leader
  first and other members in join order, using usernames with `N/A` as the
  temporary class value. The controller preserves the authored panel and slot
  geometry and only makes occupied player slots visible.
- The leader can kick any other member. Nonleaders can leave through their own
  row, while their controls for other members remain disabled. The leader must
  confirm a self-removal action a second time to disband and release the party.
- A formed party starts a 20-second countdown. It runs at the normal rate while
  underfilled, at twice the normal rate while full, and returns to the normal
  rate immediately if the party becomes underfilled again.
- The authored party-count and countdown billboards provide queue feedback.
  `Countdown.PartyText` remains red for the entire visible countdown, which is
  hidden whenever no party is formed.
- When the countdown reaches zero, the party launches with its current members,
  even if underfilled, into the same reserved game server. The roster remains
  visible but locks all kick, leave, and disband controls during teleporting.
- Queue state and countdown presentation reset after the party departs. Bounded
  teleport failures release any remaining players and reset the zone rather
  than leaving it locked.
- Studio multi-client testing can be used before the queue is complete.
- Run inventory does not persist between runs in Phase 1.
- Void Crystals are account-persistent across runs when economy work begins.
- StarDust is run-scoped and does not persist across runs.
- Currency implementation remains out of Phase 1.
- If the queue leader leaves, the party disbands. Queue parties are local to
  the current lobby server in Phase 1.

## MVP boundary

### Required for the first playable MVP

- Pickaxe in a server-owned loadout and mobile-first hotbar.
- Click/tap swing input with placeholder swing feedback.
- Server-validated ore damage and shell-to-core reveal.
- Physical ore drops with mouse and touch dragging.
- Basic sack storage and item release.
- Generator intake contact and authoritative fuel conversion.
- Shield fuel drain and active/inactive state.
- Oxygen drain, regeneration, and zero-oxygen health damage.
- Server-authoritative hunger, sprint, starvation damage, and physical food.
- Health and hunger HUD bars, low-hunger warning, and full-screen damage flash.
- Basic server-visible ragdoll, teammate spectating, and all-dead loss.
- Day counter and day-100 victory.
- Basic party queue for one to six players.
- Server-authoritative recurring raids with party scaling and bounded cleanup.

### Phase 1 stretch work after the loop is stable

- Ragdoll collision and presentation polish beyond the stable gray-box version.
- Treating a corpse as a sack-compatible world item.
- Healing-item detection on corpses.
- Revive prompt, healing-item consumption, and character restoration.

The stretch features reuse the world-item, sack, and player-life systems, but
they are not required to validate the mining, fuel, shield, and oxygen loop.
They should be attempted before stranger playtests only if the required MVP is
stable and there is enough Phase 1 time remaining.

## System boundaries

### `Network`

Owns the shared ByteNet namespace, packet schemas, and small action/reason
enums used by gameplay code. Systems and controllers import this module rather
than creating, parenting, or searching for raw remote instances. ByteNet owns
its internal transport instances.

Expected files:

- `src/shared/Modules/Network.luau`
- `wally.toml`
- `wally.lock`

### `OreSpawner`

Owns ore definitions in the world: placement, weighted ore selection, node
models, tags, shell/core health, reveal state, and finite depletion. It
exposes a server-only damage API for `MiningSystem`. It does not handle player
input, hotbar state, dragging, sacks, or generator fuel.

Expected files:

- `src/server/Systems/OreSpawner.luau`
- `src/shared/Config/GameConfig.luau`

### `WorldItemSystem`

Owns every draggable physical item after it enters the world. It creates items
from validated item definitions, grants one player temporary drag ownership,
validates pickup and direct sack-storage range from the character, limits drag
range and update rate, resolves release positions, and provides the atomic
server-side consumption path used by sacks, generator intakes, and food.

Expected files:

- `src/server/Systems/WorldItemSystem.luau`
- `src/client/Controllers/InteractionController.luau`
- `src/shared/Config/GameConfig.luau`

### `LoadoutSystem`

Owns a player's run-only hotbar, equipped slot, and starting tools. The server
is authoritative about which item is equipped. The client renders the hotbar
and sends only equip intent.

Expected files:

- `src/server/Systems/LoadoutSystem.luau`
- `src/client/Controllers/HotbarController.luau`
- `src/shared/Config/GameConfig.luau`

### `MiningSystem`

Owns swing requests and mining validation. The client supplies aim intent; the
server checks equipped pickaxe, cooldown, player state, reach, target, and line
of sight before applying damage through `OreSpawner`. On core destruction it
asks `WorldItemSystem` to create the configured drops. Adaptive guidance may use
the server-owned stable node ID and ordered stage result as observational
progress, but mining never gates the shared opening or completes a persistent
checklist item.

Expected files:

- `src/server/Systems/MiningSystem.luau`
- `src/client/Controllers/InteractionController.luau`
- `src/shared/Config/GameConfig.luau`

### `SackSystem`

Owns sack capacity and stored item records. A world item enters a sack only
after the player has the sack equipped and requests storage for either their
actively dragged item or an available item targeted by the desktop cursor. The
server independently validates character range, item state, ownership,
eligibility, capacity, and cooldown before atomically consuming it. Releasing
an item asks `WorldItemSystem` to recreate it near the player. Bodies can
implement the same storage contract later with a larger capacity cost.

Expected files:

- `src/server/Systems/SackSystem.luau`
- `src/client/Controllers/InteractionController.luau`
- `src/shared/Config/GameConfig.luau`

### `ShieldGenerator`

Owns generator level, fuel progress, drain, active state, bubble bounds, intake
validation, and the active high-fidelity generator model. It consumes any
registered, compatible live world item touching or overlapping the stable
intake, including sack drops, through an atomic server-owned path. Level data in
`GameConfig` defines each fuel requirement, shield radius, drain rate, and exact
visual template. The maximum level remains full and does not drain.

Expected files:

- `src/server/Systems/ShieldGenerator.luau`
- `src/client/Controllers/InteractionController.luau`
- `src/shared/Config/GameConfig.luau`

### `MapRevealSystem`

Owns the revealed state and presentation of map regions. It observes
authoritative generator level changes and moves four touch-cleared visual fog
layers to the configured reveal radius. A valid
participant touch tweens the contacted segment to 1 transparency before
removal. Visual fog
remains noncolliding, while an invisible player-only ring and periodic server
correction prevent living participants from crossing the active boundary.
Enemies, world items, projectiles, and pathfinding remain unaffected. Ore, POI,
and content availability still follows generator progression, and ore regions
retain their own allowed-ore tables.
During Blackout and Restore Generator, the same player-only collision/correction
path owns a temporary 48-stud startup ring at the inactive level-1 shield edge.
It is removed when Preparation begins, while facilities independently require
authoritative shield power.
Natural boundary silhouettes come from generated Terrain;
`MapRevealSystem` creates no visible rock-wall geometry.

Expected files:

- `src/server/Systems/MapRevealSystem.luau`
- `src/client/Controllers/MapRevealController.luau` if reveal presentation is
  client-specific
- `src/shared/Config/GameConfig.luau`

### `Oxygen`

Owns each player's oxygen value and server-side inside-shield checks. It drains
or regenerates oxygen at a fixed configured interval and asks
`PlayerLifeSystem` to apply 15 configured damage per second while oxygen is
empty. At or below 25%, `VitalsHUDController` shows the compact red top-screen
warning and loops `SoundService.General.oxygenWarnLoop`; both clear above the
threshold, on death, or when the player leaves the active run.

Expected files:

- `src/server/Systems/Oxygen.luau`
- `src/shared/Config/GameConfig.luau`

### `HungerSystem`, `SprintSystem`, and `ConsumableSpawner`

`HungerSystem` owns authoritative hunger drain, food restoration, and
starvation damage. `SprintSystem` validates sprint intent and owns Humanoid walk
speed plus replicated sprint state. `ConsumableSpawner` maintains one
registered food item per authored marker and delegates atomic item ownership to
`WorldItemSystem`.

Expected files:

- `src/server/Systems/HungerSystem.luau`
- `src/server/Systems/SprintSystem.luau`
- `src/server/Systems/ConsumableSpawner.luau`
- `src/shared/Config/GameConfig.luau`

### `PlayerLifeSystem`

Owns alive/dead run state, the gray-box ragdoll, respawn suppression, and the
server rules for future revives. It reports party elimination to `RunState`.
The client controller handles spectating and later revive presentation. A
carryable corpse representation is not part of the current MVP.

Expected files:

- `src/server/Systems/PlayerLifeSystem.luau`
- `src/client/Controllers/SpectateController.luau`
- `src/shared/Config/GameConfig.luau`

### `RunState`

Owns the one-way run lifecycle: `Waiting`, `Active`, `Won`, or `Lost`. It accepts
authoritative outcome reports, prevents duplicate completion, and stops systems
from continuing after the run ends. The run has no fixed join delay: it becomes
active as soon as the connected players have authoritative live characters,
with the configured readiness timeout retained only as a failure safeguard.
After a win or loss, `RunReturnSystem` keeps the authored result presentation
visible for the configured delay, then returns every connected player to the
lobby with a protected server-side group teleport. Retriable late failures use
the destination-preserving `TeleportOptions` supplied by Roblox. A full public
lobby instead triggers fresh matchmaking, and players who arrive unusually late
to the completed reserved server are also returned. Studio playtests skip the
unsupported teleport call after exercising the same result delay.

Expected files:

- `src/server/Systems/RunState.luau`
- `src/server/Systems/RunReturnSystem.luau`
- `src/shared/Config/GameConfig.luau`

### `DayCycle`

Owns drift-resistant day timing, replicates current day/time attributes, and
reports victory to `RunState` at day 100.

Expected files:

- `src/server/Systems/DayCycle.luau`
- `src/shared/Config/GameConfig.luau`

### `SurvivalHUDController`

Renders the authored `GameHUD.DayPanel` and generator-status presentation from
replicated server state, including the zero-padded day and generator level plus
the generator upgrade percentage/fill. The authored `GeneratorPanel` remains a
hidden source contract and is cloned into a client-only BillboardGui on the
stable generator anchor. Day 1 and Status become visible for every player when
power is restored and Preparation begins; clearing First Contact then plays the
Day 2 reveal through `MoonHUD.Root.DayTransition`. Later day advances use the
same transition. The controller does not decide gameplay outcomes.

Expected files:

- `src/client/Controllers/SurvivalHUDController.luau`

### `RaidDirector` and `RaidPresentationController`

`RaidDirector` observes authoritative day-cycle and run state, counts completed
normal cycles independently of displayed-day bonuses, and schedules a raid on
every second cycle after First Contact. It retains at most the latest due raid
while another raid is active, snapshots party size when Warning begins, scales
that raid's waves, and deploys enemies through `EnemySystem` without exceeding
raid or global alive caps. Normal days continue during combat.
It publishes ordered revisioned snapshots on Workspace, retries bounded
deployment failures, revision-cancels immediately on run completion, and owns
terminal cleanup without granting an aborted raid a clear presentation or
additional reward.

`RaidPresentationController` renders those snapshots through the authored alert,
audio, Lighting effects, reusable drop FX, and camera-impact hooks. The retired
helmet surface post-processing compositor remains disabled until a replacement
is selected. Missing presentation assets degrade visually without changing
server state or enemy deployment.

Expected files:

- `src/server/Systems/RaidDirector.luau`
- `src/client/Controllers/RaidPresentationController.luau`
- `src/client/Controllers/HelmetPostProcessingController.luau`
- `src/shared/Config/GameConfig.luau`
- `default.project.json`

### `VitalsHUDController` and `SprintController`

`VitalsHUDController` renders the low-hunger warning and damage flash from
authoritative attributes and the local Humanoid. `SprintController` sends only
sprint intent and renders the authored mobile toggle from replicated server state.
`InteractionController` owns food hover and dragged-item eat presentation
because it already owns those targets.

Expected files:

- `src/client/Controllers/VitalsHUDController.luau`
- `src/client/Controllers/SprintController.luau`
- `src/client/Controllers/InteractionController.luau`

### Lobby party and queue

The lobby server owns party membership, leader permissions, queue state,
reserved-server creation, and party teleporting. The client owns only the
touch-first party and queue presentation.

Expected files:

- `src/lobby/server/Systems/PartyQueueSystem.luau`
- `src/lobby/client/Controllers/PartyQueueController.luau`
- lobby bootstrap updates if required by the current placeholder structure
- `src/shared/Config/GameConfig.luau`

## Recommended implementation order

Each numbered item is a separate review point. A system may include its paired
client controller when both halves are necessary to test that one capability.

1. **OreSpawner:** create tagged nodes and the shell/core lifecycle with a
   server-only damage API. No player mining input yet.
2. **World items:** create, drag, release, and destroy placeholder item drops
   with server validation and touch support.
3. **Loadout and hotbar:** give players a pickaxe and sack, equip slots, and
   expose authoritative equipped-item state.
4. **Mining:** connect click/tap swings to validated ore damage and physical
   drops.
5. **Sack:** store and release world items with a small configured capacity.
6. **Shield generator:** consume compatible world items at the intake, progress
   through configured levels, drain fuel, and control the expanding bubble.
7. **Map reveal:** unlock tagged map regions from authoritative generator level.
8. **Oxygen:** drain outside an active bubble, regenerate inside, and rapidly
   damage health while empty.
9. **Hunger, sprint, food, and vitals:** own authoritative hunger and movement,
   spawn physical food, and render the health/hunger/sprint presentation.
10. **Player life and spectating:** suppress normal respawn, represent death,
   spectate teammates, and detect party elimination.
11. **RunState:** centralize active, won, and lost state and stop completed runs.
12. **DayCycle:** publish day progress and report the day-100 win.
13. **Survival HUD:** drive day transitions, shield fuel, and run result.
14. **Lobby party and queue:** support one-to-six-player reserved-server runs.
15. **Raid Director v1:** schedule, scale, deploy, present, and clean up the
    milestone SwordAlien raids.
16. **Corpse carrying and revival stretch:** add only after the complete loop is
    stable and multiplayer-tested.

## Server validation requirements

The server must independently validate at least the following:

- The player is alive and has the claimed tool equipped.
- Swing rate, mining reach, target state, and line of sight are valid.
- A world item exists, is available, and is close enough to the character to
  begin dragging or be stored directly from the desktop hover target.
- A player cannot drag multiple items unless a future item explicitly allows it.
- Drag updates stay within configured player range and world bounds.
- Sack ownership, capacity, item eligibility, and release position are valid.
- Generator fuel compatibility and final intake overlap are valid.
- A consumed world item can be processed only once.
- Sprint intent is allowed only for a living participant with hunger remaining;
  the server owns the final walk speed.
- Food is registered and consumable, is in an allowed world/drag state, belongs
  to the requesting drag owner when dragged, is near the character, and is not
  consumed at full hunger.
- Raid selection, party scaling, spawn-marker choice, enemy type, alive caps,
  wave completion, and terminal cleanup are owned exclusively by the server.
- Invalid raid configuration or repeated deployment failure aborts safely rather
  than bypassing caps or leaving the run locked.
- Revive item ownership, equipped state, range, target death state, and
  consumption are valid when revival is implemented.
- Party membership, leadership, size, queue state, and teleport destination are
  valid in the lobby.

## Replication approach

- Frequently displayed scalar state such as day, run state, shield fuel,
  oxygen, hunger, sprint state, and raid phase should replicate through
  attributes or another simple read-only model.
- Raid presentation and drop snapshots write their data fields first and their
  revision attribute last so clients never render a partially updated snapshot.
- Raid state uses only those server-owned Workspace attributes. It adds no
  ByteNet packet and never waits for client acknowledgement or cinematic
  completion.
- Remotes carry player intent, not trusted outcomes: swing, equip, drag start,
  drag update/release, sack action, sprint intent, food consumption, and queue
  action.
- Physical item and node instances carry stable IDs and presentation attributes;
  the server keeps the authoritative records.
- Remote update rates and payload sizes are configured and bounded for mobile
  network conditions.
- Gameplay networking uses the shared `Network` module backed by ByteNet.
  Systems and controllers do not create or look up raw remote instances.

## Verification for every change

- Run StyLua on all changed Luau files.
- Build the affected Rojo project to catch mapping and syntax problems.
- Test the capability with one player in Studio.
- Test hostile or invalid requests where a remote is introduced.
- Test with at least two Studio clients when ownership, death, spectating,
  parties, or shared world items are involved.
- Inspect server and client output for errors and warnings.

## Remaining design questions

The implemented game-place slice has no unresolved gameplay blockers. Confirm
these only when their later systems enter implementation:

1. Which healing item performs revival, where it comes from before crafting,
   whether it is consumed, and the prompt hold duration.
2. Revived-player health and oxygen values, plus the exact sack-slot behavior
   for bodies.

## Asset and authored-instance checklist

### Provided by the project lead

- Published R15 pickaxe swing animation `rbxassetid://126022285109645`, with a
  `Hit` marker and blank marker parameter.
- Confirmation that the animation and future uploaded assets are owned by the
  experience owner or group so they play in published servers.
- The gray-box game-place layout, base, traversable ground, and the five
  high-fidelity generator models in `HighFidelityPipeline`.
- Four authored lobby queue-zone parts used by the completed queue flow.

### Can remain generated placeholders

- Pickaxe Tool model and handle.
- Undroppable sack Tool model.
- Ore shell, core, and individual ore-chunk models.
- Shield dome, fuel intake, and red intake visualization.
- Map-lock boundaries and reveal effects.
- Raid perimeter markers plus the Rojo-owned temporary alert UI, drop FX,
  Lighting effects, and raid sounds tracked in
  [RAID_TEMPORARY_ASSETS.md](RAID_TEMPORARY_ASSETS.md).
- Hotbar, sack contents, survival HUD, spectate UI, queue-size UI, leave button,
  and queue billboard.
- Temporary sounds and icons; no external audio or image assets are required for
  the first mechanical pass.

### Authored instance contracts

These are place structure rather than uploaded art assets. They may be created
as gray-box Parts and tagged through Studio without editing script source there.

- Ore spawn-region volumes with `RegionId`, `OreRegionType`, and
  `RequiredGeneratorLevel` attributes are present in the Game place.
- `ServerStorage.Assets.HighFidelityPipeline` contains exactly the five
  configured, script-free generator models. Each uses `GeneratorRoot` as its
  PrimaryPart.
- `Workspace.GameMap` contains `GeneratorMarker` and `ShieldVisual`; the server
  creates or normalizes direct `GeneratorVisualAnchor`, `GeneratorCollision`,
  and `FuelIntake` instances plus `GeneratorMarker.ShieldOrigin`, removes the
  retired `GameMap.Generator`, and installs only the current-level visual as
  `GameMap.Generator`.
- Shield dome, reveal guides, and five noncolliding visual boundary models are
  present in the Game place. Runtime player-only boundary colliders are created
  separately by `MapRevealSystem`.
- Four lobby queue-zone volumes and both places' spawn locations are present.
- Future oxygenated POI volumes when revival outside the shield enters scope.
- `Workspace.GameMap.ConsumableSpawns` contains authored marker parts with a
  `ConsumableType` attribute.
- `Workspace.GameMap.RaidSpawns.Perimeter` contains exactly six invisible,
  anchored, noncolliding spawn-marker `Part`s. A missing group or invalid marker
  set fails raid initialization instead of generating fallback gameplay spawns.
  They are approximately evenly spaced direction guides; angular ordering pairs
  each marker with the marker three positions away, and the entire raid uses
  only that one or two-front selection. Their radial distance is ignored. Keep
  open, reasonably flat navigable ground within an 18-stud radius of the six
  projected fronts at 70, 95, 125, 160, and 200 studs from the shield center.
- `ReplicatedStorage.RaidPresentationAssets.RaidDropFX` is a script-free,
  reusable client presentation template containing lunar dust, capped sparks,
  and a short-lived `PointLight`, and is preserved by the Rojo mapping.
- `StarterGui.GameHUD.RaidAlert` is a retired, hidden compatibility
  `CanvasGroup`; its direct `Title`, `Status`, and `Timer` children remain only
  so older published clients can fail closed while the Foundation strip owns
  current raid text.
- `SoundService.RaidAudio` contains `WarningTone`, `Flyover`, `DropImpact`, and
  `SectorClear`. Lighting contains neutral, disabled `RaidGrade` and
  `RaidBloom` effects; the client applies their configured restrained cold
  targets only during raid presentation.
- `StarterGui.GameHUD` directly authors `HungerWarning`, `SprintButton`,
  `EatPrompt`, and `DragControls.EatButton`, in addition to the existing
  `SackStorePrompt` contract.
- `StarterGui.DamageOverlayGui.DamageFlash` is a noninteractive full-screen
  CanvasGroup whose edge frames may extend behind the Core UI inset.
- `StarterGui.GameHUD.Status` contains the authored scale-only radial vitals;
  `StarterGui.MoonHUD.Root` contains the dramatic day-transition presentation
  with its `TransitionScale`.
- `StarterGui.GameHUD.DayPanel` contains the persistent day readout.
  `GeneratorPanel` remains the Studio-authored source for the world-space
  generator level and upgrade-progress BillboardGui.
- Visual HUD roots ignore Roblox's Core UI inset and device clipping so
  noninteractive presentation can reach every edge. Interactive controls retain
  explicit internal margins for mobile cutouts and the home indicator.

### Stretch-feature assets

- Healing-item Tool model, hotbar icon, and any use animation.
- Ragdoll/corpse presentation assets beyond the player character itself.
- Final ore, pickaxe, sack, dome, map-reveal, UI, VFX, and audio art;
  these remain Phase 3 replacements rather than Phase 1 dependencies.

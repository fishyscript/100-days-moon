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
8. Win by reaching day 100 or lose when no party members remain alive.

Placeholder parts and UI are expected. Art, crafting, raids, astronauts,
classes, shops, and monetization remain out of scope.

## Current implementation status

The game-place vertical slice is implemented in the repo. It includes the
network layer, deterministic lifecycle bootstraps, ore spawning/mining, physical
world items, hotbar/loadout, sack storage, generator progression, map reveal,
oxygen, hunger, health, sprint, physical food, death/ragdoll, spectating,
day-100 victory, all-dead loss, and the mobile-first HUD. The authored gray-box
contracts live in the Game place under `Workspace.GameMap` and
`StarterGui.GameHUD`.

The lobby party/queue is the next Phase 1 system. Corpse carrying and revival
remain stretch work and are intentionally not stubbed in the current slice.

## Confirmed decisions

### Mining

- A player must equip a pickaxe from their hotbar before mining.
- Mouse click or a tap anywhere on the play area starts a visible pickaxe
  swing. A nearby valid ore target is selected if one is in reach.
- Mining damage, reach, target validity, and swing cooldown are validated by
  the server.
- Ore nodes have separately configured shell and core health. The rock shell
  must break before the ore core is exposed.
- Tagged spawn regions determine which ore types are allowed in each area;
  positions are chosen procedurally inside those regions.
- Breaking the shell does not create item drops in the MVP.
- Breaking the core produces physical world-item drops from an ore-specific
  drop table.
- Each awarded unit is a separate draggable world chunk. Three units therefore
  produce three chunks rather than one stack, allowing partial sack storage.
- Rare ores receive subtle placeholder highlight VFX.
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
- On mobile, a dragged item stays at a configured height and radius around the
  player. Its point on that circle follows the horizontal direction of the
  player's camera and moves with the character.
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
- The gray box has five generator levels. Reaching a new level starts that
  level at 50 percent fuel and does not carry excess from the triggering item.
- Map reveal moves an opaque, collidable boundary outward to the newly unlocked
  level. Ore-region eligibility follows the same generator level.

### Oxygen, death, and run outcome

- Oxygen reaching zero kills the player.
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
  On mobile, dragging food shows `STORE` when an equipped sack has room;
  otherwise the authored `EAT` button remains available.
- The server validates run/life state, cooldown, item registration, state,
  ownership, character distance, and configured restore value before atomically
  consuming food.
- Health and hunger bars stack above oxygen. Any health decrease flashes a
  separate noninteractive red edge overlay that extends through the Core UI
  inset, and low hunger displays a centered warning.

### Queue and persistence boundaries

- A basic lobby party and queue flow remains in Phase 1 so runs with different
  party sizes can be tested end to end.
- The lobby has four physical queue zones. The first entrant is contained while
  choosing a target party size from one to five.
- After the leader creates the party, the zone admits other players until the
  selected size is reached. Party members remain contained and receive a leave
  button.
- The queue starts with a 20-second countdown. The countdown runs at twice the
  normal rate while the party is full.
- A placeholder billboard showing party count and countdown is part of the MVP
  because players need visible queue feedback; visual polish can wait.
- Studio multi-client testing can be used before the queue is complete.
- Run inventory does not persist between runs in Phase 1.
- Void Crystals are account-persistent across runs when economy work begins.
- StarDust is run-scoped and does not persist across runs.
- Currency implementation remains out of Phase 1.
- A full party doubles countdown speed immediately, making 20 displayed seconds
  take 10 real seconds; the countdown display turns red while doubled.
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
- Oxygen drain, regeneration, and zero-oxygen death.
- Server-authoritative hunger, sprint, starvation damage, and physical food.
- Health and hunger HUD bars, low-hunger warning, and full-screen damage flash.
- Basic server-visible ragdoll, teammate spectating, and all-dead loss.
- Day counter and day-100 victory.
- Basic party queue for one to five players.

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
models, tags, shell/core health, reveal state, depletion, and respawning. It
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
asks `WorldItemSystem` to create the configured drops.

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
validation, and the placeholder generator/dome. It consumes any registered,
compatible live world item touching or overlapping the intake, including sack
drops, through an atomic server-owned path. Level data in `GameConfig` defines
each fuel requirement, shield radius, and drain rate. The maximum level remains
full and does not drain.

Expected files:

- `src/server/Systems/ShieldGenerator.luau`
- `src/client/Controllers/InteractionController.luau`
- `src/shared/Config/GameConfig.luau`

### `MapRevealSystem`

Owns the locked or revealed state of tagged map regions. It observes
authoritative generator level changes and reveals the configured region set for
that level. Ore regions retain their own allowed-ore tables, so progression can
unlock both more land and different deposits without coupling ore selection to
the generator implementation.

Expected files:

- `src/server/Systems/MapRevealSystem.luau`
- `src/client/Controllers/MapRevealController.luau` if reveal presentation is
  client-specific
- `src/shared/Config/GameConfig.luau`

### `Oxygen`

Owns each player's oxygen value and server-side inside-shield checks. It drains
or regenerates oxygen at a fixed configured interval and reports oxygen death
to `PlayerLifeSystem`.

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

Expected files:

- `src/server/Systems/RunState.luau`
- `src/shared/Config/GameConfig.luau`

### `DayCycle`

Owns drift-resistant day timing, replicates current day/time attributes, and
reports victory to `RunState` at day 100.

Expected files:

- `src/server/Systems/DayCycle.luau`
- `src/shared/Config/GameConfig.luau`

### `SurvivalHUDController`

Renders shield fuel and terminal run status from replicated server state. When
the day advances, the authored `MoonHUD.Root.DayTransition` presentation fades
in at the previous day, ticks through every intermediate number to the newest
replicated day, then fades out. It does not decide gameplay outcomes.

Expected files:

- `src/client/Controllers/SurvivalHUDController.luau`

### `MoonHUDV2Controller`

Renders authoritative health, oxygen, hunger, and day values in the authored
`StarterGui.MoonHUD` shell while updating shield status in the existing
`StarterGui.GameHUD.ShieldPanel`. It reads the Humanoid and replicated attributes
directly; it does not depend on hidden legacy bars or decide gameplay state.
The LocalScript source is Rojo-owned through a narrow mapping that preserves all
unknown `StarterGui` and `MoonHUD` descendants.

Expected files:

- `src/studio-ui/MoonHUDV2Controller.client.luau`
- `default.project.json`

### `VitalsHUDController` and `SprintController`

`VitalsHUDController` renders the low-hunger warning and damage flash from
authoritative attributes and the local Humanoid. `MoonHUDV2Controller` renders
health, oxygen, and hunger. `SprintController` sends only sprint intent and
renders the authored mobile toggle from replicated server state.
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
8. **Oxygen:** drain outside an active bubble, regenerate inside, and trigger
   death at zero.
9. **Hunger, sprint, food, and vitals:** own authoritative hunger and movement,
   spawn physical food, and render the health/hunger/sprint presentation.
10. **Player life and spectating:** suppress normal respawn, represent death,
   spectate teammates, and detect party elimination.
11. **RunState:** centralize active, won, and lost state and stop completed runs.
12. **DayCycle:** publish day progress and report the day-100 win.
13. **Survival HUD:** drive day transitions, shield fuel, and run result.
14. **Lobby party and queue:** support one-to-five-player reserved-server runs.
15. **Corpse carrying and revival stretch:** add only after the complete loop is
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
- Revive item ownership, equipped state, range, target death state, and
  consumption are valid when revival is implemented.
- Party membership, leadership, size, queue state, and teleport destination are
  valid in the lobby.

## Replication approach

- Frequently displayed scalar state such as day, run state, shield fuel,
  oxygen, hunger, and sprint state should replicate through attributes or
  another simple read-only model.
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
3. Whether an underfilled lobby party launches when its queue timer expires.
4. Whether a completed run automatically returns everyone to the lobby or shows
   a player-controlled return action first.

## Asset and authored-instance checklist

### Provided by the project lead

- Published R15 pickaxe swing animation `rbxassetid://126022285109645`, with a
  `Hit` marker and blank marker parameter.
- Confirmation that the animation and future uploaded assets are owned by the
  experience owner or group so they play in published servers.
- The gray-box game-place layout, base, traversable ground, and five generator
  level guides.
- Four gray-box lobby queue-zone parts for the upcoming queue implementation.

### Can remain generated placeholders

- Pickaxe Tool model and handle.
- Undroppable sack Tool model.
- Ore shell, core, and individual ore-chunk models.
- Shield generator, dome, fuel intake, and red intake visualization.
- Map-lock boundaries and reveal effects.
- Hotbar, sack contents, survival HUD, spectate UI, queue-size UI, leave button,
  and queue billboard.
- Temporary sounds and icons; no external audio or image assets are required for
  the first mechanical pass.

### Authored instance contracts

These are place structure rather than uploaded art assets. They may be created
as gray-box Parts and tagged through Studio without editing script source there.

- Ore spawn-region volumes with `RegionId`, `OreRegionType`, and
  `RequiredGeneratorLevel` attributes are present in the Game place.
- Generator marker, shield origin, intake, dome, reveal guides, and five
  boundary models are present in the Game place.
- Four lobby queue-zone volumes and both places' spawn locations are present.
- Future oxygenated POI volumes when revival outside the shield enters scope.
- `Workspace.GameMap.ConsumableSpawns` contains authored marker parts with a
  `ConsumableType` attribute.
- `StarterGui.GameHUD` directly authors `HungerWarning`, `SprintButton`,
  `EatPrompt`, and `DragControls.EatButton`, in addition to the existing
  `SackStorePrompt` contract.
- `StarterGui.DamageOverlayGui.DamageFlash` is a noninteractive full-screen
  CanvasGroup whose edge frames may extend behind the Core UI inset.
- `StarterGui.MoonHUD.Root` contains the authored vitals, day counter, and
  day-transition presentation with its `TransitionScale`. Shield status remains in
  `StarterGui.GameHUD.ShieldPanel`. `MoonHUDV2Controller` is mapped from Rojo
  while the visual descendants and their scale-based geometry remain
  Studio-authored.

### Stretch-feature assets

- Healing-item Tool model, hotbar icon, and any use animation.
- Ragdoll/corpse presentation assets beyond the player character itself.
- Final ore, pickaxe, sack, generator, dome, map-reveal, UI, VFX, and audio art;
  these remain Phase 3 replacements rather than Phase 1 dependencies.

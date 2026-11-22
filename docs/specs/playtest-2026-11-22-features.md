# Playtest requests, 2026-11-22: grinder zone, held hammer, held scanner, level-5 fuel

Status: **approved as written** (human, chat, 2026-11-22: "Approve as written"). That takes every
recommendation in "Decisions for the human" below. Written 2026-11-22 by Claude (side session,
started from the main session).

Asked (human, playtest notes relayed by the main session, 2026-11-22):

1. "make it so that all ores that are near the grinder go into it automatically, since the stuff is
   coming out of the bracelet and landing on top of the grinder and not getting detected."
2. "can you make the building hammer an item you hold out and use?"
3. "make the scanner an item in your hotbar"
4. "make it so that the gen at lvl 5 loses fuel and u have to fuel it"

Each part is built, tested, reviewed and committed on its own. Parts 2 and 3 share the loadout and
hotbar code, so they are built one after the other. Order: 1, 4, 2, 3.

## Decisions for the human

Recommendations first; approving the spec as written takes all of them.

1. **Level 5 running dry** (part 4): the same as levels 1–4 today, power and air off until a
   50-fuel restart, level kept. Alternatives: drop to level 4, or start Life Support Critical.
2. **Hotbar space** (parts 2 and 3): the hotbar has 5 slots and two are fixed (pickaxe 1,
   bracelet 2), so the knife, rifle, hammer and scanner share slots 3–5. Recommended: the hammer
   and scanner can be dropped (Q, or the touch Drop Item button) to make room, like the knife and
   rifle; a full hotbar refuses the pickup as it does now. Alternative: a sixth slot, which needs the
   UI artist to add `Slot6` to the HUD and check it on a phone.
3. **The Repair prompt stays** for bare hands (1.5 % a second, anyone). The hammer is a held tool
   you swing at the generator, three times as fast (4.5 % a second, as now). They don't stack.
4. "Building hammer" is read as the **Repair Hammer**: it is the only hammer in the code (searched
   `src/` for "hammer", 2026-11-22). Say so if a different one was meant.
5. **Level-5 drain 0.05 % a second**, pending the supply measurement in part 4.

---

## Part 1: ore near the grinder goes in

### Why it misses today (code read 2026-11-22)

- The grinder claims an ore piece only when the piece overlaps its **tray capture box**: the
  `VisualHitbox`, resized at Init to sit over the tray floor (about 4.0 × 2.2 × 1.85 studs), or when
  a carried piece is pushed through the tray's open front face
  ([GrinderSystem](../../src/server/Systems/GrinderSystem.luau) `tryClaimItem`,
  `overlapsVisualCapture`, `onDragPositionChanged`; [GrinderIntakeRules](../../src/shared/Modules/GrinderIntakeRules.luau)).
- A bracelet drop goes up to 8 studs ahead of the player (`WORLD_ITEMS.DROP_DISTANCE`), from
  2.5 studs above the root. `WorldItemSystem.ResolveDropPosition` aims it into the tray only when
  that line crosses the tray's front face. From the side, the back, or at an angle, the piece is
  set on the first surface ahead, which is usually the roller housing's roof (about 7.6 studs up,
  [WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau)).
- Touching the machine's body fires `onGrinderTouched`, but the claim still requires overlap with
  the tray box, so a piece on the roof or against the side is never taken.

### What changes

- **A capture zone around the whole grinder.** It is the grinder model's bounding box at rest
  (measured in the Edit place: 9 × 5.1 × 5.6 studs, turned with the model), grown by
  `CAPTURE_ZONE.MARGIN_STUDS` on every horizontal side, raised `HEIGHT_ABOVE_STUDS` above the roof
  and `DEPTH_BELOW_STUDS` below the base. It is computed once at Init and never moves (the
  processing shake moves the model, not the zone).
- **Any loose ore piece inside the zone is claimed** by the same `tryClaimItem` as the tray:
  - the 0.1 s scan queries the zone box instead of only the tray box;
  - a touch on the machine's body counts, since the body is inside the zone;
  - letting go of a carried piece inside the zone claims it.
- **A claimed piece snaps into the tray** and grinds for 2 s, queued behind any others, exactly as
  a tray claim does now. The snap is the feedback that it went in.
- **Pieces in someone's hands are never pulled out of them.** The world-item lock already refuses
  anything not lying loose (`TryLockWorldItem` needs state `World`). The tray's front-face assist
  for a carried piece stays as it is.

### What stays the same (so nothing pays twice)

- Only grindable items: the ore Fragments and Chunks in `CRAFTING.GRINDER.ITEMS` (validated at Init
  to be exactly the mining pickups). Food, batteries, field items, corpses and astronauts are never
  taken.
- A claim still needs: the generator powered, the camp machines built, a **contributor** (the last
  player to carry or drop the piece, alive in the run), and the **exclusive world-item lock**. The
  piece gets `GrinderContributorUserId`; the queue, the power-loss release and the single credit in
  `finishProcess` are unchanged.
- A piece with no contributor (a dead player's spilled bracelet, which has no dropper) stays where it
  is, as today. Anyone who picks it up and lets go of it in the zone becomes its contributor.
- While the generator is unpowered, pieces wait in the zone; the scan takes them when power returns.

### Numbers

| Key | Value | Why |
|---|---|---|
| `CRAFTING.GRINDER.CAPTURE_ZONE.MARGIN_STUDS` | **3** | Covers the roof, a piece bouncing off a side, and one set down against the machine. A Coal Chunk is 2 studs long, so 3 studs is about one piece's width of floor around the grinder. Larger starts taking ore a player set down near the camp on purpose |
| `HEIGHT_ABOVE_STUDS` | **4** | A piece resting on the roof sits within 1 stud of it; 4 also catches one still settling after the drop |
| `DEPTH_BELOW_STUDS` | **1** | The ground around the base, which is a little uneven |

- **The generator's fuel intake is far away.** In the Edit place the grinder's box and the fuel
  intake (`FuelIntake`, 14.5 × 15 × 18) are about 16 studs apart, so a 3-stud zone can't reach it.
  The generator already gives grindable pieces inside the tray box to the grinder
  (`isInsideGrinderCapture`); that stays tied to the tray box. (verify in a Play: the runtime map
  could place them differently; a code comment says the authored volumes overlap.)
- **Cost:** one more box query every 0.1 s, filtered to the world-items folder. Negligible.
- **Opening coal** is mined at the opening's rocks, outside the zone, and must still be carried to
  the grinder as the lesson asks (verify in a Play).

### Server / client split

- Server only: `GrinderSystem` builds the zone at Init and uses it in the scan, the touch and the
  release paths. New pure helper `GrinderIntakeRules.ResolveCaptureZone(boundsCFrame, boundsSize,
  margin, above, below) -> (CFrame, Vector3)`, validated (finite, non-negative).
- `GrinderSystem.GetCaptureZone()` read-only getter for the debug hook and tests, like
  `GetCaptureCFrame`.
- Client: nothing. The client's "CARRY TO GRINDER" label and guidance are unchanged.

### Remotes, data, config

- No remote: nothing new comes from a client. No saved data.
- Config: `CRAFTING.GRINDER.CAPTURE_ZONE = { MARGIN_STUDS = 3, HEIGHT_ABOVE_STUDS = 4, DEPTH_BELOW_STUDS = 1 }`,
  checked in `validateConfig`.

### Acceptance checks

1. Offline: `ResolveCaptureZone` cases in `GrinderIntakeRulesTests`; `run-grinder-tests.mjs` gains
   cases for a roof drop, a side drop, a carried piece passing through the zone (not taken), a piece
   with no contributor (not taken), and a piece already claimed (one credit).
2. Studio, game place, powered generator, bracelet with ore (dev panel): drop ore while facing the
   grinder from each side and from behind; every piece snaps into the tray, grinds, and credits once.
3. A piece set down 4+ studs away stays on the ground.
4. Carry a piece past the grinder without letting go: it stays in hand.
5. Generator off (`DrainShield`): pieces dropped on the roof wait, then go in after
   `RepairGenerator`.
6. Touch (Galaxy A06 emulation): the bracelet Drop button next to the grinder sends ore in.

---

## Parts 2 and 3: held tools (shared design)

### How hotbar tools work today (code read 2026-11-22)

- 5 slots (`LOADOUT.HOTBAR_SIZE`). Slot 1 is the pickaxe and slot 2 the bracelet (fixed, by
  upgrade family); the knife and rifle take the first free slot, one of each type
  ([LoadoutSystem](../../src/server/Systems/LoadoutSystem.luau) `findAvailablePickupSlot`,
  `TryAddItem`).
- A crafted knife or rifle appears on the build plate as a **loadout pickup**; picking it up puts
  it in the hotbar (`WorldItemSystem.TryPickupLoadoutItem`). A full hotbar refuses with
  `DragReason.Busy`.
- Each tool family has its own input and packet (mining, melee, ranged). There is no generic "use
  the held tool" request. On touch, the one primary button (`_activatePrimaryInteract`) falls
  through to `primaryToolTap`, which the melee and ranged controllers listen to; labels come from
  `SetPrimaryToolAction`.
- Q / ButtonX, or the touch Drop Item button, drops a tool marked `droppable` (knife, rifle).
- Death keeps the hotbar (tools are rebuilt on respawn); run end clears it.
- Hotbar icons for `RepairHammer` and `Scanner` already exist (`HUDConfig.HOTBAR.ITEM_ICONS`).

### The plan

- Both become **plain hotbar tools**, `GROUND_TOOLS` entries with `droppable = true`, not weapons.
  They are crafted at the fabricator as now, appear on the build plate as a pickup, and go to the
  first free slot of 3–5 when picked up ("PICK UP", as for the knife).
- **One new packet, `HeldToolRequest { sequence: uint16 }`**, for "use the tool I'm holding". It
  carries no item, target or position: the server reads its own record of the equipped item and
  does the hammer's or the scanner's action. One new server module, `HeldToolSystem`, takes it.
- **One new client controller, `HeldToolController`**, sends it: left mouse button and ButtonR2
  while the hammer or scanner is equipped, and the touch primary button through `primaryToolTap`
  (the hammer also repeats while the button is held, through `AddPrimaryToolHoldHandler`).
- **Already owned:** the fabricator refuses a second hammer or scanner while one is in your hotbar
  (the existing `UpgradePrerequisite` refusal and "Already Owned" row), and the loadout already
  refuses a second of the same type. Stock stays one per crew member. A dropped one can be picked
  up by a teammate.

### `HeldToolRequest` validation (server)

Every request, before anything happens:

- Sender is a run participant, alive, and `RunState.CanPlayerAct` (cinematics and the opening
  block it, as for the other tools).
- Rate limit: at most `HELD_TOOLS.MAX_REQUESTS_PER_SECOND` (10) per player, dropped silently beyond.
- The **server's** equipped item type is `RepairHammer` or `Scanner`; anything else is ignored.
- Not carrying a world item (`WorldItemSystem.GetDraggedItem`), as for mining and the rifle.
- The `sequence` is only echoed back for client feedback; it authorizes nothing.
- Then the tool's own checks (below). A refused use changes nothing.

---

## Part 2: the Repair Hammer is held and swung

### Today

Crafted at the fabricator (2 Coal, level 1, one per crew member), then **Used** on the build plate:
that sets `HasRepairHammer` for the run, and the hold-to-repair prompt at the generator then works
at 4.5 % of the maximum a second instead of 1.5 %. It never appears in a hand or the hotbar
([repair-hammer spec](repair-hammer.md), [GeneratorRepairSystem](../../src/server/Systems/GeneratorRepairSystem.luau)).

### What changes

- **Hold it out:** pick it up into the hotbar, select its slot, and it shows in the right hand.
- **Swing it at the generator:** each swing within `REPAIR_RANGE_STUDS` (18) of a damaged
  generator repairs `HAMMER.REPAIR_PERCENT_PER_SWING` of the maximum. One swing per
  `HAMMER.SWING_SECONDS`; holding the button (or the mouse) keeps swinging.
- **Numbers:** 0.6 s a swing and 2.7 % a swing make 4.5 % a second, the hammer's current rate, so
  recovering from Life Support Critical (to 30 %) still takes about 6.7 s alone with it, and a full
  bar 22 s.
- **The Repair prompt stays** at the bare-hands rate for anyone. It hides for a player holding the
  hammer (one repair action at a time, and no second button on a phone), and the server ignores
  prompt holds from a player with the hammer equipped, so the two never stack.
- **A swing away from a damaged generator** still plays (no repair). The touch button reads
  `REPAIR` near a damaged generator and `SWING` elsewhere.
- **Feedback:** the pickaxe's swing animation; at the generator, the existing mining hit spark and
  hit sound at the marker on each repairing swing. No new art or sound now (a dedicated clang can
  come later through the sound-effects skill).
- **Lost on death? No longer:** it follows the hotbar like the knife (kept through death handling,
  cleared at run end). It used to clear on death only because it had no slot. Dropping it (Q) is
  how you hand it over.

### Server / client split

- Server:
  - `GameConfig`: `GROUND_TOOLS.RepairHammer.droppable = true`; `UPGRADES.DEFINITIONS.RepairHammer`
    and the `Repair` upgrade family are removed (`UpgradeCatalog`, `UpgradeSystem`), so the output is
    a loadout pickup. The recipe text loses "No hotbar slot".
  - `GeneratorRepairSystem`: `TrySwing(player) -> boolean` (range, damaged, level ≥ 1, cooldown),
    called by `HeldToolSystem`; the prompt tick skips hammer holders; `HasHammer` reads the loadout
    instead of the `HasRepairHammer` attribute, which is retired.
  - `ShieldGenerator`: `RepairGeneratorByPercent(percentOfMax) -> number`, sharing the critical
    recovery path with `RepairGenerator`; `RepairGenerator` becomes hands-only.
  - `CraftingSystem`: refuses the hammer and scanner recipes while the crafter's hotbar holds one.
  - `StudioDebugHook` / dev panel: `CraftAndUse:12` picks the hammer up instead of Using it; a new
    `UseHeldTool` runs one `HeldToolRequest` for the first player (Studio's locked screen can't
    click); the dev panel's item list gives it as a hotbar pickup.
- Client: `HeldToolController` (input, swing animation, button label); the Repair prompt hidden
  locally while the hammer is equipped; `CraftingUIController` / `FabricatorMenuRules` read the
  hotbar attributes instead of `HasRepairHammer` for "Already Owned".
- Model: the existing Tool template `ServerStorage.Assets.ItemModels.Tools.RepairHammer` gets a
  `Grip` so it sits in the hand (a place edit, saved by the human). (verify the look on screen)

### Acceptance checks

1. Offline: rules for the swing (range, damage, cooldown, rate) and the request validation (wrong
   tool, dead, dragging, cinematic, flood); `run-generator-repair-tests.mjs` updated (no attribute,
   prompt skips hammer holders, swings recover critical); fabricator menu and catalog tests.
2. Studio: craft the hammer (`CraftAndUse:12`), it lands in slot 3 and shows in the hand;
   `DrainShield`, then `UseHeldTool` swings in range repair 2.7 % each and recover critical;
   out of range, nothing; holding the prompt with the hammer out adds nothing.
3. A full hotbar refuses the pickup; Q drops it; a second player picks it up.
4. Touch (Galaxy A06 emulation): the primary button reads `REPAIR` by the damaged generator,
   holding it keeps swinging, and the Repair prompt doesn't show while it is equipped.

---

## Part 3: the Scanner is a hotbar tool

### Today

A physical world item (`WORLD_ITEMS.DEFINITIONS.Scanner`), crafted at level 4 from a blueprint
(2 Silver, one per crew member). You carry it in your hands or the bracelet and press Use: the
server finds the nearest sealed supply cache or stranded astronaut, sends "SCANNER: ASTRONAUT 212M
AWAY", and sets a 25 s marker. It is reusable with a 30 s recharge per player
([FieldItemSystem](../systems/FieldItemSystem.md)).

### What changes

- **It lives in the hotbar** (slots 3–5), not the hands or the bracelet. Select it and it shows in
  the hand; press the primary action (click, R2, or the touch button labelled `SCAN`) to scan.
- **The scan is unchanged:** same targets, notice, marker, ping sound and per-player 30 s
  recharge; nothing found costs no recharge. While recharging, the touch button reads
  `SCAN 12S`.
- It can be dropped (Q) and picked up by a teammate, who gets their own recharge (as now).

### Server / client split

- Server:
  - `GameConfig`: `WORLD_ITEMS.DEFINITIONS.Scanner` moves to `GROUND_TOOLS.Scanner`
    (`droppable = true`); the recipe's `displayType` stays "FIELD TOOL".
  - `FieldItemSystem`: `TryScan(player)` holds today's scan logic minus the world-item checks,
    called by `HeldToolSystem`. The world-item Use path for the Scanner goes; Flare and Med Gel are
    unchanged. `FieldItemRules.GetKind("Scanner")` returns nil.
  - Dev panel item list: given as a hotbar pickup.
- Client: `HeldToolController` (input, label, recharge readout from a new player attribute
  `ScannerReadyAt`, server time); `InteractionController` loses the Scanner's world-item Use;
  the ping sound and marker are unchanged.
- Model: a Tool template `ServerStorage.Assets.ItemModels.Tools.Scanner` made from the installed
  `WorldItems.Scanner` model, with a `Handle` and `Grip` (a place edit, saved by the human).
  - *As built (2026-11-22):* made in the Edit place with the default grip; not saved yet.

### Acceptance checks

1. Offline: `FieldItemRulesTests` updated (the Scanner is no longer a field item; cooldown and
   target rules unchanged), request validation cases shared with part 2.
2. Studio: `GoToSite`/dev panel, give a Scanner, pick it up into the hotbar, `UseHeldTool`: the
   notice, marker and `ScannerReadyAt` appear; a second use inside 30 s says recharging.
3. It can't be stored in the bracelet; Q drops it and a teammate can pick it up.
4. Touch: the primary button reads `SCAN`, then `SCAN 30S` counting down.

### Data, remotes, config (parts 2 and 3)

- Remotes: `HeldToolRequest` (new, above). No other remote changes.
- Saved data: none. Both tools are run-local, like the rest of the hotbar.
- Config: `HELD_TOOLS = { MAX_REQUESTS_PER_SECOND = 10, HAMMER = { SWING_SECONDS = 0.6,
  REPAIR_PERCENT_PER_SWING = 2.7 }, TOUCH_LABELS = { ... } }`; `GROUND_TOOLS.RepairHammer`,
  `GROUND_TOOLS.Scanner`. `HEALTH.REPAIR_PERCENT_PER_SECOND_HAMMER` is replaced by the swing
  numbers.
- The [repair-hammer spec](repair-hammer.md) decisions 1, 3, 4 and 5 (upgrade output, attribute,
  no hotbar slot, lost on death) are superseded by this part; it gets a note saying so.

---

## Part 4: the level-5 generator burns fuel

### Today (code read 2026-11-22)

- Level 5 has `fuelRequirement = 0` and `drainPercentPerSecond = 0`
  ([GameConfig](../../src/shared/Config/GameConfig.luau) `GENERATOR.LEVELS[5]`). The drain loop
  skips it (`currentLevel < MAX_LEVEL`), and `ShieldFuelRules.CanAcceptFuel` refuses fuel at the max
  level unless it needs a restart ([ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau),
  [ShieldFuelRules](../../src/shared/Modules/ShieldFuelRules.luau)).
- So the bar sits at the 50 % the level-up left for the rest of the run, and fuel stops mattering.
  Level 5 can come within 10–45 minutes of a run that lasts about 3 h 18 min to day 100
  ([playtest-2026-11-21-plan](playtest-2026-11-21-plan.md)).
- A latched Sapper drains nothing at level 5 either, an open item from
  [exploration-content](exploration-content.md).
- Level 5 regenerates generator **health** after 10 s without a hit (unrelated to fuel; it stays).

### What changes

- **Level 5 has a tank and drains it.** Its size is `MAX_LEVEL_SHIELD_RAW_CAPACITY` (1500), which
  is already level 5's restart capacity and level 4's requirement. It drains
  `LEVELS[5].drainPercentPerSecond` like every other level, paused during the opening phases as now.
- **Fuel fills the bar and never levels up.** At level 5 the generator takes fuel while the bar is
  below 100 % and caps it at 100 % (overflow is lost, as a level-up's overflow is today). With a full
  bar it refuses the piece, which stays where it was dropped, so nothing is wasted.
  - *As built (full review, 2026-11-22):* a piece goes in only if it fits whole, so there is no
    overflow at all. Without that, a piece refused at a full bar was eaten for 0.75 fuel after the
    next drain tick. It waits in the intake until there's room.
- **Sappers drain level 5 too**, through the same raw-to-percent rule (one Sapper, 3 fuel/s, costs
  0.2 % of the bar per second, as at level 4). That closes the exploration-content open item.
- **Level-5 health regeneration only while powered.** A dead generator shouldn't heal itself.
- **Nothing else changes.** The HUD bar, the low-fuel hum and notice, the fuel-burst effect and the
  guidance already read `FuelPercent` and the shared acceptance rule, so they follow.

### When it runs dry (decision needed)

Recommended: **the same as levels 1–4 today.**

- Power goes off: no air in the bubble, the grinder and fabricator stop, and the bar shows the
  restart charge.
- The level stays 5. A 50-fuel restart brings power back with the fuel paid
  (50 / 1500 = 3.3 % of the bar), so running dry is never a shortcut.
- The run is lost only the usual ways (everyone dead, or Life Support Critical from alien damage).

Alternatives the human may prefer:

- **Drop to level 4 at 50 %.** Softer, but level-down code doesn't exist: the generator model,
  health maximum, region reveal, recipes and astronaut unlocks all assume levels only go up. More
  work and more risk.
- **Start Life Support Critical** (60 s to refuel or lose the run). Harsher than any other level.

### Numbers

| Key | Value | Why |
|---|---|---|
| `GENERATOR.LEVELS[5].drainPercentPerSecond` | **0.05** | Of 1500, that is 0.75 fuel/s, the same fuel per second as levels 3 and 4, so the level-up changes nothing about upkeep |
| Tank | `MAX_LEVEL_SHIELD_RAW_CAPACITY` 1500 (unchanged) | Already level 5's restart capacity |

- **Time:** from the level-up's 50 %, empty in 1000 s (about 8 days at 120 s a day); a full bar
  lasts 2000 s (about 17 days).
- **Upkeep:** 90 fuel a day: about 1.6 Coal Chunks (56.25 each) or 2 Sword Alien corpses (45 each).
- **Supply (needs one measurement before it ships).** Ore doesn't respawn before day 100
  (`NODE_RESPAWN_ENABLED` false). The allocator plans at least 2,375 raw ore fuel per world, about
  8,900 at the intake, and reaching level 5 takes about 1,350, leaving at least 7,500
  ([audit-core-loop](../direction/research-notes/audit-core-loop.md)). Up to about 10,000 s at level
  5 burns about 7,500 at 0.75/s, less the 750 the level-up leaves: about 6,750. Raid corpses (raids
  on days 50 to 98), Burrowers, Nest guards and caches add more. That is enough, but not by a wide
  margin for a crew that reaches level 5 very early. **Plan:** during the build, measure the ore fuel
  left on the map at level 5 in a Studio run; if remaining ore plus expected corpses is under about
  1.5 times the drain to day 100, lower the rate to 0.03 (0.45 fuel/s) and say so before
  committing. Infinite mode past day 100 already turns ore respawn on.
- **Metal ores get a use again.** Silver, Bismuth and Gold were fuel only, and fuel ended at level 5.

### Server / client split

- `ShieldFuelRules` (shared, pure):
  - `CanAcceptFuel`: at the max level, accept while the bar is below `maxFuelPercent` (or a restart
    is needed). It gains a `maxFuelPercent` argument; every caller passes `GENERATOR.MAX_FUEL_PERCENT`.
  - `ResolveAddition`: a new `maxLevel` argument; at the max level it caps at 100 % and never levels up.
  - `ResolveRawDrain`: drains at the max level too, given the max level's capacity.
- `ShieldGenerator`: the drain loop includes the max level and uses `getShieldRawCapacity`;
  `getFuelRequirement(MAX_LEVEL)` returns the capacity for additions; `validateConfig` requires a
  positive capacity when level 5 drains; health regeneration checks `IsActive()`.
- Client: no code change. `AdaptiveGuidance` calls `CanAcceptFuel` with the new argument.

### Remotes, data, config

- No remote, no saved data (fuel is run-local).
- Config: `GENERATOR.LEVELS[5].drainPercentPerSecond = 0.05`. `MAX_LEVEL_REGEN_DELAY_SECONDS` and
  `MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND` stay unused (already noted in the generator note).
- `docs/DESIGN.md`'s generator section is updated to say level 5 drains.

### Acceptance checks

1. Offline: `ShieldRestartRulesTests` (level 5 takes fuel below 100 %, refuses at 100 %, restart at
   0), `SapperRulesTests` (level-5 drain), `run-fuel-tests.mjs` (drain at level 5, fill to cap, no
   level 6, refusal when full, restart at level 5, health regeneration only while powered), and the
   foundation and guidance runners that call `CanAcceptFuel`.
2. Studio, game place: `SkipOpening`, `AddFuel` to level 5; the bar falls by about 0.05 % a second
   (fast mode off) and stays at level 5 when filled; a Coal Chunk raises it.
3. Run it dry with a new Studio-only debug command, `SetFuel:<percent>` (fast mode or a dev run,
   like the others): power and air go off; a 50-fuel restart brings it back at level 5 with
   about 3 %.
4. Touch: a bracelet drop at the generator feeds it at level 5 on a phone layout.

---

## Review, docs and commits

- **Reviews:** full for each part (part 1 credits crafting materials, part 4 is fuel, parts 2–3 add
  a remote), started as soon as each diff is ready, with Studio checks running alongside.
- **Docs per part:** the `docs/systems/` notes for GrinderSystem, ShieldGenerator, LoadoutSystem,
  FieldItemSystem and StudioDebugHook (new commands, also listed in `AGENTS.md`), a new
  `HeldToolSystem` note, `docs/DESIGN.md` (level 5 drains; held tools), and a session-log entry.
- **Commits:** one per part, after its tests and review.

## Not in this spec

- A sixth hotbar slot (decision 2's alternative; the UI artist's work if chosen).
- New hammer or scanner art, animations or sounds beyond reusing the pickaxe swing, the mining
  spark and the existing scanner ping.
- Flare and Med Gel stay world items you carry.

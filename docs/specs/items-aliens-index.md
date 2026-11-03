# Items & Aliens Index

Status: approved 2026-11-03 (chat, "Approved"). The human picked the
recommended answer to all 19 design questions on 2026-11-02 (chat, "Go ahead
with the recommendations"). A fresh reviewer checked the draft against the
code, and its fixes are folded in (see [Review](#review-2026-11-02)). The
open question under [Ores](#ores-9) was approved as written: Rosalite and
Veridite cards show only the hint and the range.

## Goal

Give players a lasting collection goal across runs, so a lost run still
counts for something. This comes from a player suggestion on the Discord
"suggestions" channel, "Items & Aliens Index" (posted 2026-10-24, three ✅
reactions; screenshot shared in chat, 2026-11-02). The post asks for:

- an index in the lobby that starts as "???" for everything;
- entries that unlock when a player discovers an ore, alien or item (like
  food) in a run, and show up in the lobby after the run;
- short text per entry: what an item does and at what "Oxygen Machine" level
  it comes into range; for aliens, which days or raids they appear in, their
  specialty (for example the energy rifle) and how to counter them.

The game calls the "Oxygen Machine" the shield generator, and players see
"Shield Level" ("RECIPE LOCKED AT THIS SHIELD LEVEL",
[GameConfig:2908](../../src/shared/Config/GameConfig.luau)). The index uses
"Shield Level" (decision 14).

## Decisions (approved 2026-11-02)

| # | Question | Answer |
|---|----------|--------|
| 1 | Categories | Ores, items and aliens: 32 entries. No POIs, regions or caches. (The question said 33; the Emergency Fuel Cell is left out because nothing spawns it, see [Items](#items-20).) |
| 2 | Ore pieces | One entry per ore, not per fragment and chunk. |
| 3 | Tiered gear | Each tier is its own entry. |
| 4 | Ores and items unlock | The first time it is in your hands, sack or inventory: mined, picked up, crafted or eaten. |
| 5 | Aliens unlock | Two stages. **Encountered** (it came within health-bar range) unlocks the name, picture, specialty and where it appears. **Defeated** unlocks the counter tip. |
| 6 | Party | Personal. You touch the item, or are near the alien, yourself. |
| 7 | Dying or leaving | Saved the moment it is discovered, so it counts on any run. |
| 8 | During the run | A small "New index entry: Iron" popup. |
| 9 | In the lobby | A "NEW" tag on each entry until you open it, plus "3 new index entries" on the run recap card. |
| 10 | Opening it | A button on the lobby screen. |
| 11 | During a run | Lobby only for now. |
| 12 | Layout | This spec has a rough sketch; the UI artist builds the screen in Studio; code binds to it. |
| 13 | Pictures | A 3D model on each card, a black silhouette while locked. |
| 14 | Range wording | "Comes into range at Shield Level 3", worked out from config. |
| 15 | Alien names | The in-game names: Sword Alien, Rifle Alien, Brute Alien. |
| 16 | Text | Drafted here for approval (see [Entries](#entries)). |
| 17 | Personal stats | None for now. |
| 18 | Rewards | None for now. Progress like "12/20" per tab. |
| 19 | Existing players | Everyone starts empty. |

## What exists today

- **Content.** 9 ores in `ResourceCatalog.ORDER`
  ([ResourceCatalog:18-28](../../src/shared/Config/ResourceCatalog.luau)),
  7 foods in `GameConfig.CONSUMABLES` ([GameConfig:3503-3553](../../src/shared/Config/GameConfig.luau)),
  12 tools, weapons and upgrades (`GROUND_TOOLS`, `UPGRADES`, crafted through
  `CRAFTING.RECIPES`, [GameConfig:891-1064, 2978-3141](../../src/shared/Config/GameConfig.luau)),
  2 other world items (`WORLD_ITEMS.DEFINITIONS`: Battery and
  EmergencyFuelCell, [GameConfig:1983-1999](../../src/shared/Config/GameConfig.luau)),
  and 3 aliens listed in `ENEMIES.TYPES` (L1219) and defined as
  `ENEMIES.<Type>` ([GameConfig:1350-1475](../../src/shared/Config/GameConfig.luau)).
- **The Emergency Fuel Cell is never spawned.** `WORLD_ITEMS.STARTING_SPAWNS`
  is empty (L2000), nothing under `src/server` reads
  `RUN_OPENING.EMERGENCY_FUEL` (L374), and the opening now uses alien corpses
  ([EnemySystem:2563](../../src/server/Systems/EnemySystem.luau)).
- **Text that already exists.** Every item except the starting Pickaxe has a
  description in `WORLD_ITEMS.INFO.DESCRIPTIONS`
  ([GameConfig:1950-1971](../../src/shared/Config/GameConfig.luau)), and
  [WorldItemInfoRules](../../src/shared/Modules/WorldItemInfoRules.luau)
  already adds the hunger line to food and the oxygen line to upgrades. Each
  ore has a `discoveryHint` ("Look for dark meteorite fields…"). Aliens have
  only a display name.
- **Range data.** Each ore has `firstReliableLevel`, each recipe has
  `requiredShieldLevel`, each POI has `minimumRevealLevel` and lists its
  aliens and cache types ([POICatalog](../../src/shared/Config/POICatalog.luau)),
  each cache lists its loot ([CacheCatalog:50-107](../../src/shared/Config/CacheCatalog.luau)),
  and Buried Supplies list their food and per-level materials
  ([OutcropConfig:27-41](../../src/shared/Config/OutcropConfig.luau)).
  `RAIDS.SCHEDULE` lists the aliens in each raid tier by day
  ([GameConfig:1758-1844](../../src/shared/Config/GameConfig.luau)).
- **The "???" pattern.** The fabricator already hides undiscovered materials
  as "???" (`CRAFTING.UNDISCOVERED_MATERIAL_NAME`), but through a client
  attribute that lasts one session
  ([materials-and-oxygen-discovery spec](materials-and-oxygen-discovery.md)).
  Nothing saves discoveries today.
- **No index, codex, bestiary, badge or achievement code exists**, and no
  earlier spec or log entry mentions one (search, 2026-11-02).
- **Art.** Only 9 of the 32 entries have 2D icons (`HUDConfig.itemIcons`).
  The 3D models live in the game place's `ServerStorage.Assets`
  ([ITEM_MODELS](../ITEM_MODELS.md)); the lobby has none of them.

## Entries

32 entries in three tabs. Wherever the game already has a name, a
description or a number, the index reads it from config instead of copying
it, so retuning the game keeps the index right. The only new text is the alien
specialty and counter lines and the Pickaxe description, and it lives in the
new `IndexConfig` (see [Config](#config)).

Names use the game's existing names. Recipes and world items have a
`displayName`. Food and the Pickaxe have none; the game shows them through
`InteractionController._humanizeIdentifier` ("RATION BAR", "LUNAR MRE",
[InteractionController:381-387](../../src/client/Controllers/InteractionController.luau)).
That helper moves to a shared module so the index uses the same rule. Cards
show names in the game's upper case ("SWORD ALIEN", "RATION BAR"); the in-run
notice uses title case ("Sword Alien") to match "Coal Discovered!", with an
optional `noticeName` where title case would lose an acronym ("Lunar MRE").

### Range line

Every ore and item shows "Comes into range at Shield Level N", where N is the
lowest level among its sources (`IndexRules.GetRangeLevel`):

| Source | Level | Read from |
|--------|-------|-----------|
| Ore deposit | `firstReliableLevel` | `ResourceCatalog.DEFINITIONS` |
| Fabricator recipe | `requiredShieldLevel` | `CRAFTING.RECIPES` |
| Buried Supplies food | 1 (they exist at every level) | `OutcropConfig.FOOD_ITEMS`, `COUNT_BY_LEVEL` |
| Buried Supplies material | its level in `MATERIAL_ITEMS_BY_LEVEL` | `OutcropConfig` |
| Cache loot | lowest `minimumRevealLevel` of a POI that holds that cache: POI `contentProfileId` → `CONTENT_PROFILES[…].lootProfileIds` → `LOOT_PROFILES[…].cacheId` | `CacheCatalog`, `POICatalog` (L137-241) |
| POI ground items | that POI's `minimumRevealLevel` (`CONTENT_PROFILES[…].consumables`) | `POICatalog` |
| Starting gear | 1, declared as a `fixedSources` entry | `IndexConfig` |
| Class kits | 1; "Packed in every class kit" only when every class starts with it | `ClassConfig.DEFINITIONS[…].startingItems` |

A second line names the sources, for example "Crafted at the fabricator" or
"Found in Buried Supplies and Field Caches" (from the cache `displayName`s
and `OutcropConfig.DISPLAY_NAME`).

The fallback ore placement (`MiningConfig.REGION_POOLS`) disagrees with the
catalog for Gold and Rosalite. The index uses `ResourceCatalog`, which the
primary allocator follows.

### Ores (9)

Card text: the range line, the ore's `discoveryHint`, "Fuels the shield
generator." when its pickups have a fuel value above 0
(`MiningConfig.RESOURCES[ore].fuelValues`), and "Used to craft: …" from every
recipe whose `costs` include it.

| Ore | Shield Level | Fuel | Used to craft |
|-----|-------------:|:----:|---------------|
| Coal | 1 | yes | Bracelet T1–T2, Battery, Energy Rifle, Pickaxe T2–T3, Oxygen T1–T2 |
| Iron | 1 | yes | Battery, Space Knife, Energy Rifle, Pickaxe T2–T3, Bracelet T2, Oxygen T1–T2 |
| Silver | 2 | yes | — |
| Rosalite | 2 | no | — |
| Bismuth | 3 | yes | — |
| Veridite | 3 | no | — |
| Gold | 4 | yes | — |
| Lunacite | 4 | no | Bracelet T3, Pickaxe T4, Oxygen T3 |
| Crimsonite | 5 | no | Pickaxe T4 |

**Open question for the human:** Rosalite and Veridite don't fuel the
generator, and no recipe uses them
(`CRAFTING.FABRICATOR_MATERIAL_ORDER` is Coal, Iron, Lunacite and Crimsonite,
[GameConfig:2973](../../src/shared/Config/GameConfig.luau)). The grinder
still turns them into crafting stock (L47-64), but nothing spends that stock.
Their cards show only the hint and the range. That's accurate, but it may
read as "useless".

### Items (20)

Card text: the range line, the source line, and the body. For food, the body
comes from `WorldItemInfoRules.ResolveDescription`, which appends "RESTORES
25% HUNGER". For everything else it's `WORLD_ITEMS.INFO.DESCRIPTIONS[id]`,
because `ResolveDescription` replaces an oxygen upgrade's description with
only "RAISES OXYGEN TANK TO …" (L45-51, L92). The oxygen descriptions already
name the new maximum.

The **Emergency Fuel Cell** is left out: nothing spawns it (see [What exists
today](#what-exists-today)), so it would hold Items at 20/21 forever. If the
opening brings it back, it's one line in `IndexConfig.ENTRIES`.

| Group | Entries | Shield Level |
|-------|---------|-------------:|
| Food | Ration Bar, Dried Fruit Pouch, Protein Tin, Nutrient Paste Tube, Cracker Pack, Expedition Meal Tray | 1 |
| Food | Lunar MRE (Expedition and Crimson Caches only) | 4 |
| Tools | Pickaxe (starting gear) | 1 |
| Tools | Lunar Tech Pickaxe T2, T3, T4 | 2, 3, 5 |
| Storage | Lunar Bracelet T1, T2, T3 | 1, 2, 4 |
| Weapons | Space Knife, Energy Rifle | 1, 2 |
| Oxygen | Oxygen Capacity T1, T2, T3 | 1, 3, 4 |
| Other | Rifle Battery (crafted, or found in caches) | 2 |

New text, for the Pickaxe only: "The standard-issue mining pickaxe every crew
member lands with."

### Aliens (3)

Card text shown at **Encountered**: the name, a stat line from config
("Health 75 · Melee"), the specialty, and where it appears. Where it appears
is worked out from config: the first `RAIDS.SCHEDULE` tier with that type in
any wave, and the lowest `minimumRevealLevel` of a POI whose content profile
lists it. The counter tip shows only at **Defeated**; before that the card
says "Defeat one to learn how to counter it." The name is the type's
`displayName` ("SWORD ALIEN").

| Alien | Where (computed) | Specialty (new) | Counter (new) |
|-------|------------------|-----------------|---------------|
| Sword Alien | Raids from day 2 · sites from Shield Level 2 | A fast blade fighter that arrives in numbers and goes for players and the shield alike. | Its swing has a short wind-up. Step back when it raises the blade, then strike before it recovers. |
| Rifle Alien | Raids from day 20 · sites from Shield Level 4 | Carries an energy rifle and fights from range, backing away when you close in. | Use rocks to break its line of fire, then rush it, or answer with an Energy Rifle of your own. |
| Brute Alien | Raids from day 35 · sites from Shield Level 5 | A slow, heavy alien with a club. Its smash hits players and the shield harder than any other alien. | Its overhead smash has a long wind-up. Back off when it lifts the club, hit it after the smash, or wear it down from range. |

The new lines match the config. The Brute has the highest `attackDamage`
(35) and `shieldDamageRawUnits` (5) and the longest windup (0.8 s). The Rifle
Alien keeps `preferredDistance` 32 and retreats inside 24 studs
([GameConfig:1350-1475](../../src/shared/Config/GameConfig.luau)).

## What counts as discovered

The game server decides every discovery; the client never reports one.

- **Ores:** picking up, dragging or storing any `{Ore}_Fragment` or
  `{Ore}_Chunk`, or any accepted mining hit on a node of that ore.
- **Items:** the item enters your hands (drag or pickup), your sack or your
  loadout, or you craft it, eat it, or use a Battery from the ground to
  recharge your rifle. The class kit's Ration Bar goes straight into the
  sack at the start of a run, so it counts on everyone's first run. The
  starting Pickaxe counts when you pick it up in the opening.
- **Aliens, Encountered:** a living alien of that type is within
  `ENCOUNTER_RADIUS_STUDS` (60, the health bar's range) of your living
  character. No line of sight is needed.
- **Aliens, Defeated:** a player kills an alien of that type, and you are the
  killer or within `ENCOUNTER_RADIUS_STUDS` of it when it dies. That keeps
  "your party killed one" while staying personal (decisions 5 and 6).
  Defeated implies Encountered: a rifle kill from beyond 60 studs takes a
  new entry straight to Defeated.
- **Not counted:** the opening's alien corpses (created dead,
  [EnemySystem:2563-2577](../../src/server/Systems/EnemySystem.luau)), and a
  kill whose killer died before it landed, because `OnEnemyDefeated` only
  fires for a living run player (L2614). Both are accepted.
- **Personal:** a teammate's pickup, craft or kill far away doesn't count for
  you.

## What players see

**In a run.** The first time ever that you discover something, a HUD
notice says "New Index Entry: Iron". When an alien you already had reaches
Defeated, it says "Index Updated: Sword Alien Counter". An entry that goes
straight from nothing to Defeated gets only the "New Index Entry" notice.
The notice goes through `HUDNotificationSources.Publish`, which queues up to
8 notices and shows 3 at a time
([HUDNotifications:265](../../src/shared/UI/HUDNotifications.luau), HUDConfig
L748-751). For an ore, the notice reuses the existing `discovery:<Name>` key,
so it replaces that run's "Coal Discovered!" row instead of stacking a
second row. Later runs show only the usual per-run "Coal Discovered!",
because the index already has it.

**In the lobby.**

- An **Index** button sits on the lobby screen, with a badge counting
  entries that are still NEW. The lobby has no HUD with buttons today
  (only the mobile sprint button), so the artist adds a small `LobbyHUD`.
- The run recap card gains one line, "3 new index entries", when the run
  added any. The count is entries whose saved `RunId` matches the recap's
  `runId`.
- The index screen has three tabs (Ores, Items, Aliens), each showing
  progress like "4/9" and a NEW badge if any of its entries are new.
- Each tab is a scrolling grid of cards. A locked card shows a black
  silhouette of the model and "???". An unlocked card shows the model in
  colour and the name, plus a NEW tag until opened. An alien card that has
  reached Defeated shows a small check.
- Tapping a card opens its detail panel: a larger model turning slowly, the
  name, a type line ("ORE · CRYSTAL", "FOOD", "WEAPON", "ALIEN"), the range
  and source lines, the body text and, for aliens, the counter tip. Opening
  the detail clears that entry's NEW tag. A locked entry's detail shows only
  the silhouette and "???".
- Reduced motion (the existing `HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE`)
  stops the turning and shortens the tweens to snaps.

Rough phone sketch (844×390, landscape); the artist owns the real layout:

```
+------------------------------------------------------------------+
| INDEX                                                        [X] |
| [ORES 4/9 •] [ITEMS 6/20] [ALIENS 1/3]                           |
| +------+ +------+ +------+ +------+  | +------------------------+ |
| | coal | | iron | | ???  | | ???  |  | |    (turning model)    | |
| | NEW  | |      | | blk  | | blk  |  | | IRON          ORE·METAL| |
| +------+ +------+ +------+ +------+  | | Comes into range at    | |
| +------+ +------+ +------+ +------+  | | Shield Level 1         | |
| | ...  | | ...  | | ...  | | ...  |  | | Search basalt crests...| |
| +------+ +------+ +------+ +------+  | | Fuels the generator.   | |
|        (grid scrolls by touch)       | +------------------------+ |
+------------------------------------------------------------------+
```

## Server and client split

### Game server

**New `IndexSystem`** (`src/server/Systems/IndexSystem.luau`) owns all
discovery writes.

- `IndexSystem.Discover(player, entryId, stage)` checks that the run is
  active, the player is a run player with a loaded profile, and the id is in
  the catalog. It writes only an upgrade (never lowers a stage), sets
  `New = true` and `RunId`, bumps `Index.Revision`, wakes the player's save
  thread, and sends the popup packet.
- **`Discover` never yields.** Some hooks fire synchronously in the middle of
  a pickup, before the world item is destroyed (`notifyLoadoutItemPickedUp`
  then `destroyRecord`, [WorldItemSystem:2300-2301, 789-797](../../src/server/Systems/WorldItemSystem.luau)).
  A yield there would leave the item in the world, where it could be picked
  up twice.
- **Run id.** `RunSettlementSystem.settle` makes a fresh `local-<GUID>` when
  `RunSessionSystem.GetRunId()` is empty (Studio, L261-264), so an index
  write made earlier would never match the recap. One shared helper,
  `RunSessionSystem.GetEffectiveRunId()`, creates that local id once per
  server and both systems use it.
- It keeps a per-run set per player of entries already recorded, so repeat
  pickups return early without touching the profile.
- **Hooks.** It subscribes to signals from the systems below. Where a system
  has no signal at its success point, this change adds one, in the
  subscription style of `EnemySystem.OnEnemyDefeated` (L2647). The systems
  never call `IndexSystem`, so they don't depend on it.

| Event | Where | Signal |
|-------|-------|--------|
| Mining hit accepted | `MiningSystem` L322 (`oreType` known) | new `OnHitAccepted(player, oreType)` |
| Drag started | `WorldItemSystem.TryBeginDrag` success tail L1661-1668 | new `OnDragStarted(player, itemType)` |
| Pickup into loadout: weapons, the opening's starter Pickaxe (L2281), and upgrades used from the ground (L2326) | `WorldItemSystem` L2300, L2326 | existing `OnLoadoutItemPickedUp` |
| Sack store, and the class kit added at run start | `SackSystem.finishStore` L284; the kit path L387-406 | new `OnStored(player, storedItem)` (world items only) |
| Craft | `CraftingSystem.TryCraft` success L689-694 | new `OnCrafted(player, recipeId, outputItemType)` |
| Eat | `HungerSystem.TryEat` success L241 (keep the item type that L236 drops today) | new `OnEaten(player, itemType)` |
| Battery used from the ground | `RangedWeaponSystem` L616 | new `OnBatteryUsed(player, itemType)` |
| Alien killed | `EnemySystem` L2615 | existing `OnEnemyDefeated(player, model)` |

`LoadoutSystem` needs no signal. Its other caller is `CraftingSystem` (L709),
and `OnCrafted` already credits the crafter.

- `IndexRules.ResolveEntryId(itemType)` maps a pickup id to an entry
  through a reverse map built from `MiningConfig.RESOURCES[…].pickupItemTypes`
  (so `Coal_Fragment` and `Coal_Chunk` become `Coal`), not by splitting on
  `_`, because `Lunar_MRE` has one. Food and gear ids map to themselves.
  Corpses, astronauts and unknown ids return nil and are ignored.
- **Encountered** comes from a loop every `ENCOUNTER_POLL_SECONDS` (0.5 s,
  `task.wait`, not a RunService callback). It checks every model tagged
  `Enemy` with `EnemyDead ~= true` (16 at most) against each run player's
  living root part (6 at most), skipping types the player already has. It
  reads only `EnemyType` and the pivot, both already set on the model
  ([EnemyFactory:336-339](../../src/server/Modules/EnemyFactory.luau)). When
  every run player has all three aliens, the loop has nothing to check and
  returns early each tick.
- **Defeated:** in `OnEnemyDefeated`, read `EnemyType` and the pivot, then
  credit the killer and every living run player within
  `ENCOUNTER_RADIUS_STUDS`.
- **Saving (decision 7).**
  - **Writes.** Every write goes through a new
    `PlayerDataService.UpdateIndex(player, mutator): boolean`, shaped like
    `UpdateTutorial` (L466). It edits the live profile table at once and
    bumps `Index.Revision`.
  - **Save thread.** Each player gets one deferred save thread. The first
    discovery saves right away; later ones within `SAVE_THROTTLE_SECONDS`
    (15 s) join one trailing save. The throttle stays above DataStore's one
    write per key per 6 seconds.
  - **Confirmation.** The save calls
    `SaveAndConfirm(player, "IndexRevision:<n>")`, with a new branch in
    `savedDataHasMarker` (L555-626) that confirms when the saved
    `Index.Revision >= n`. It can't use a nil marker, because that accepts any
    save (L556-557), even one that began before the write. An unknown
    prefix would never confirm (L624). The `ClassRevision:` branch
    (L618-623) is the model.
  - **Retries.** A save that doesn't confirm is retried on the next throttle
    tick while the profile is active, so a failed save doesn't wait for the
    300 s autosave. The thread skips the save when an autosave has already
    carried the revision.
  - **Leaving.** `EndSession` on leave saves the rest
    ([PlayerDataService:880-893](../../src/server-shared/Data/PlayerDataService.luau)).
  - **Crash.** A server crash loses only discoveries since the last
    confirmed save. That's normally 15 s or less, and longer only while
    DataStore saves are failing.

### Lobby server

**New `IndexLobbySystem`** (`src/lobby/server/Systems/IndexLobbySystem.luau`):

- Sends the owner an `IndexSnapshot` once their profile is ready, and again
  after each accepted mark-seen.
- Handles `IndexRequest` MarkSeen (see [Remotes](#remotes)): it sets `New = false`
  through `PlayerDataService.UpdateIndex`. No forced save, because a NEW tag
  is cosmetic; autosave and `EndSession` cover it.
- `RejoinSystem.sendPendingRecapSnapshot` (L71-92) adds
  `newIndexEntries`, counted with `IndexRules.CountForRun(index, runId)`.
  The count is worked out when the snapshot is sent, so the saved receipt,
  `NormalizePendingRunRecap` and `NormalizeSettlementReceipt` don't change.

### Clients

- **Game:** a small `IndexNotificationController` listens for
  `IndexDiscovered`, resolves the display name through `IndexRules` and
  calls `HUDNotificationSources.Publish` with a new `Sources.IndexEntry`.
- **Lobby:** a new `IndexController` (`src/lobby/client/Controllers/`)
  binds the artist's `LobbyHUD` button and `IndexUI` screen, builds the
  cards from the template, fills the text from `IndexRules`, mounts the
  models, and sends `IndexRequest` MarkSeen when a NEW entry's detail opens. Until the
  artist's ScreenGuis exist it does nothing, so the server side can ship
  first and players start collecting right away.
- **Recap card:** `FoundationApp`'s `PendingRunRecap` view (L1170-1194) shows
  the new line when `newIndexEntries > 0`, in the card's existing text
  style.

## Remotes

All three are ByteNet packets in [Network.luau](../../src/shared/Modules/Network.luau),
which both places already load.

| Packet | Direction | Payload | Validation |
|--------|-----------|---------|------------|
| `IndexDiscovered` | game server → owner | `{ entryId: string, stage: uint8, upgraded: bool }` | Server-built; owner only (`sendTo`). `upgraded` is false for a straight-to-Defeated entry, so the client picks the right notice. |
| `IndexSnapshot` | lobby server → owner | `{ entries: { { id: string, stage: uint8, isNew: bool } } }` | Server-built from the profile; owner only. |
| `IndexRequest` | lobby client → server | `{ action: uint8, entryId: string }`; `Network.IndexRequestAction` is `Sync = 1` or `MarkSeen = 2` | Nil player rejected. The profile must be ready (`PlayerDataService.IsReady`). Rate-limited with the `allowReliableRequest` pattern (`GameConfig.NETWORK`), and the rate-limit table is cleared on `PlayerRemoving`. `Sync` resends the snapshot. For `MarkSeen`, `entryId` must be at most `MAX_ENTRY_ID_LENGTH` bytes, be in the catalog, and be an entry the player has with `New == true`. Otherwise it's dropped silently. ByteNet's typed fields mean NaN, numbers and tables never reach the handler as an id. |

`PendingRunRecapSnapshot` in [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau)
(L180-193) gains `newIndexEntries: uint8`.

There is no client-to-server "I discovered X" remote, so a client cannot
add entries.

## Data saved

A new top-level profile table, added to `ProfileTemplate.Create()`:

```lua
Index = {
	Revision = 0, -- bumped on every write; the save marker checks it
	Entries = {}, -- [entryId] = { Stage = 1 | 2, New = boolean, RunId = string }
},
```

- **Stage:** 1 is Discovered (Encountered for aliens), 2 is Defeated (aliens
  only). `RunId` is the run of the entry's latest stage change, and it
  feeds the recap count.
- **No `SchemaVersion` bump.** This follows the precedent of `Settings`,
  which was added without one: `profile:Reconcile()` adds the missing table
  (L811), and `normalizeData` guards it like `Unlocks` (L167-189).
- **`IndexRules.Normalize` cleans the data on load.**
  - It drops entries whose `Stage` isn't 1 or 2, and lowers a 2 to 1 on a
    known id that isn't an alien.
  - It coerces `New` to boolean, and drops a `RunId` that isn't a string of
    at most 96 bytes (the repo's run-id bound, RunSessionSystem L169).
  - A bad `Revision` resets to 0.
  - It keeps unknown ids and their stages, so content that's removed and
    later restored doesn't lose progress; the UI ignores them.
- **Size:** at most 32 small records.
- **Existing players** start with an empty table (decision 19).

## Models in the lobby

Decision 13 needs a model per entry in the lobby's `ReplicatedStorage`. The
lobby syncs no models today.

- **Already in the repo:** 9 ore chunk models as `.rbxmx`
  (`default.project.json` L170+). Their file names use the ore's
  `authoredName`, so Rosalite's is `Rosalight_Chunk` (L314-318;
  [MiningConfig:101](../../src/shared/Config/MiningConfig.luau)). Also 6 foods
  as `.rbxm` (`assets/models/expedition-runtime/native/Food_*.rbxm`, L72-89).
  `lobby.project.json` maps the same files into
  `ReplicatedStorage.IndexModels.<entryId>`. No copies.
- **Only in the game place file:** Lunar MRE, Battery, the 12 tools, weapons
  and upgrades, and the 3 alien rigs. Each is exported once from the dev place
  to `assets/models/index/<entryId>.rbxmx`, with scripts, sounds and
  attributes stripped, then mapped the same way. Done 2026-11-03 with
  `tools/index-models/` (see "Build notes"; the original `.rbxm` route
  carried about 1 MB of collision data).
  - **The 3 alien rigs are exported posed** at the first frame of their idle
    animation, with each joint's pose baked into the rig before saving
    (human, 2026-11-03). A clone that plays no animation would show the rest
    T-pose.
- **Mounting.** The controller clones the model straight into the card's
  ViewportFrame. Still, anchored models need no `WorldModel`. The clone is
  anchored and non-colliding, with any `GameplayCollider` part hidden (the
  ore chunks carry one). The camera is framed from `GetBoundingBox` with
  `CAMERA_FIELD_OF_VIEW` and `CAMERA_PADDING`, plus an optional per-entry
  yaw in `IndexConfig`. (verify) The chunks' `SurfaceAppearance` renders in a
  ViewportFrame on a phone.
- **Locked:** the ViewportFrame's `ImageColor3` is `LOCKED_IMAGE_COLOR`
  (black), which turns the model into a silhouette.
- **Turning:** only the detail panel's model turns, through one
  `RenderStepped` connection that's live only while the screen is open. Each
  frame it builds one CFrame and calls `PivotTo` once (no tables), with a
  comment saying why (hard rule 7). Grid cards stay still.
- **Cost:** only the open tab's cards hold models (20 at most), and models
  for other tabs are destroyed. The models are small files, since meshes are
  uploaded asset ids (a chunk is about 8 KB). The real phone cost is texture
  memory and frame time with 20 viewports open (verify); if it's too much,
  cards could fill in only when scrolled into view.

## UI handoff

Per [figma-workflow](../ui/figma-workflow.md):

1. Claude drafts phone (844×390), then tablet and desktop frames in the
   existing Figma file from this spec.
2. The human approves.
3. The artist (or Claude through the `robloxstudio` MCP, if the human says
   so) builds the tree in the lobby place and saves
   `assets/ui/IndexUI.rbxm` and `assets/ui/LobbyHUD.rbxm`.

The code binds to these names. The suffixes follow the design system
([hud-design-system](../ui/hud-design-system.md) L96-104). `V` there is a
StringValue holding an image id, so ViewportFrames get a new `M` ("model")
suffix, which gets added to that table.

```
LobbyHUD (ScreenGui)
  IndexB (ImageButton)            -- opens IndexUI
    NewBadgeF (Frame)
      CountT (TextLabel)          -- NEW count; hidden at 0
IndexUI (ScreenGui, Enabled=false)
  RootF
    TitleT
    CloseB
    TabsF
      OresB / ItemsB / AliensB    -- each holds LabelT, ProgressT, NewBadgeF
    GridF (ScrollingFrame + UIGridLayout)
      CardTemplateF (Visible=false; cloned per entry)
        ModelM (ViewportFrame)
        NameT
        NewBadgeF
        DefeatedF                 -- aliens only
    DetailF
      ModelM (ViewportFrame)
      NameT
      TypeT
      RangeT
      SourceT
      BodyT
      CounterT                    -- aliens only
      BackB                       -- phone: returns from detail to grid
```

Two notes for the artist (added in the 2026-11-03 build):

- Set `DetailF.Active = true`, so on a phone a tap on the detail panel
  doesn't reach the cards under it. The controller also ignores card taps
  inside a visible `DetailF`.
- The controller sets a `Selected` boolean attribute on each tab button.
  Style the selected tab from it; the controller changes no colours.

Motion follows the UI rules in `AGENTS.md`: open and close fades,
press feedback and a short tab-switch fade, using `IndexConfig.UI` durations
(0.1-0.3 s) and never blocking input.

### Figma draft (2026-11-03)

Section `Items & Aliens Index (draft)` on page `02 / Components and exports`
(<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=164-1416>).
Its notes panel lists the style sources and limits.

- **Frames:**
  - Phone 844×390: the lobby button, the Ores tab with nothing open, Coal
    open, and the Aliens tab with Sword Alien open.
  - Tablet 1024×768: the lobby button, Items with Ration Bar open, and a
    locked Brute Alien open.
  - Desktop 1920×1080: the lobby button, and Ores with Iron open.
- **Components:** `Index/Card` (Idle and Open, with New, Defeated and Name
  properties), `Index/Tab` and `Index/Button`. They reuse the approved
  Fabricator menu v2 look ([FabricatorMenu](../systems/FabricatorMenu.md))
  and the `HUD / Artist` colour variables.
- **Text:** the panel copy is real `IndexRules.Describe` output, from an
  offline dump through the rules-test bundle.
- **Layout:** one tree for all three sizes. Tabs and the card grid sit on
  the left and `DetailF` on the right, hidden until a card is tapped.
  - Phone: 4 columns, text at least 12 px, and `BackB` inside the panel.
  - Tablet: 4 columns. Desktop: 5 columns.
- **`IndexB` position:** top-left under the Roblox top bar, Position
  (0, 12, 0, 12) with the default safe insets.
  - A read-only survey of the lobby UI found it's the only spot free on all
    three sizes.
  - The party roster is on the right edge (`LobbyPlayerListView.luau`), the
    rejoin card is top centre (`FoundationApp.luau`), and the touch controls
    take the bottom corners.
- **Card art:** stand-ins for the live viewports.
  - The ores and foods are headless Blender renders of the real GLBs
    (`lunar-ores/chunk4/*_Chunk.glb`,
    `outcrop-food-resources-2026-09-30/*.glb`), with the colliders removed.
  - The aliens are rendered from `aliens-v2/*/anims/idle.blend` at the first
    idle frame.
  - Locked cards use the same render in black.
  - The gear items show the flat HUD icons.
  - The Lunar MRE shows an empty tile, as the game does until it's exported.
- **Empty labels:** `SourceT` is empty for ores, and every panel field except
  `NameT` is empty for a locked entry. The build should collapse empty labels
  (`AutomaticSize`), because the controller doesn't hide them.
- **Card names are title case** ("Coal", "Lunar Bracelet T1"), like the
  fabricator's item rows. The detail panel's `NameT` stays upper case. The
  controller uses `IndexRules.GetNoticeName` for cards.

**Review decisions (human, 2026-11-03):**

1. **Aliens show their idle pose, not the T-pose.** Their rest pose is a
   T-pose, and a plain `ViewportFrame` clone plays no animation. So the
   three alien rigs are exported to the lobby already posed, at the first
   frame of their idle (see "Models in the lobby"). The Figma cards were
   re-rendered posed.
2. **The Index button icon is smaller:** 80 px at desktop scale, down from
   96. The "Index" label under it stays. On a phone the icon is 44 px, the
   minimum touch size.
3. **`LobbyHUD` hides while the class menu or the party picker is open**,
   and an open index closes. The controller watches
   `GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE` and
   `GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME` on the local
   player, the same attributes `LobbySprintController` uses. Before this,
   `ClassMenuController` hid only `FoundationHUD` and `TouchGui`.

### Built in code (2026-11-03)

The human asked Claude to build the screens instead of the artist. They're
built in code by
[IndexLayout](../../src/lobby/client/UI/IndexLayout.luau), not as a Studio
tree saved in the lobby place. This follows the fabricator menu, the other
HUD-style screen built from an approved draft
([FabricatorMenuLayout](../../src/client/UI/FabricatorMenuLayout.luau)).

- **Why code:**
  - The repo stays the source of truth. Nothing depends on someone saving
    the lobby place in Studio.
  - Only the game place was open in Studio, so a lobby tree couldn't be
    built there.
  - The phone, tablet and desktop sizes from the Figma frames go in
    `IndexConfig.UI.LAYOUT`. Sizes in between are interpolated, and the
    screen is laid out again when its size changes.
- **Names:** the same names as the tree above. `IndexController.Start`
  builds both ScreenGuis into PlayerGui, unless StarterGui or PlayerGui
  already has ScreenGuis with those names. That way an artist's Studio
  version can still replace it.
- **Extra pieces outside the controller's names:**
  - `DimF`, a dim that reaches past the safe area.
  - `HintF`, the "Tap a card…" note behind `DetailF`.
  - `LineL`, `LineR` and `Underline`, the brush art.
  - The check mark inside `DefeatedF`.
- **Styling:** it follows the controller's state.
  - Tabs follow the `Selected` attribute.
  - The open entry's card follows a new `Open` attribute, which the
    controller now sets.
  - The counter tip is dim while it reads `COPY.COUNTER_LOCKED`.
  - `SourceT` and other empty labels collapse, because the panel stacks only
    visible, non-empty labels.
- **Changes from the Figma frames:**
  - Side margins are 4 to 8 px narrower, to fit the scrollbar and card
    borders and keep 4, 4 and 5 columns. The tablet panel is 326 px wide.
  - The dim is darker (0.55 alpha) than the Figma backdrop, because the
    real lobby world sits behind it.
  - Phone tabs and buttons are at least 44 px tall.
- **Index icon:**
  - The book icon is `assets/ui/icons/IndexBook.png`, exported white at
    256 px from the Figma component.
  - Uploading it through Studio's MCP image upload timed out twice; Studio
    never fetched the file. Studio's log showed every web request timing out,
    `localhost` included: the network stall a Studio restart clears.
  - Until it's uploaded and its id is put in `LAYOUT.ASSETS.INDEX_ICON`, a
    drawn book shape stands in.
- **Checked in Studio** (game dev place, Edit, a temporary copy in CoreGui,
  real ore chunk models in the viewports):
  - Columns: 4 at 844×390, 3 at a notched phone's 750×369 safe area, 4 at
    1024×768 and 5 at 1920×1080.
  - The longest entries (Coal's craft list, the Sword Alien with its counter
    tip) end inside the panel at every size.
  - Tabs and Close are at least 44 px tall.
  - The open card, selected tab and locked or learned counter take their
    styles.
- **Not checked:**
  - How it looks: `screen_capture` timed out, probably from the same stall.
  - A lobby playtest, because the lobby place wasn't open in Studio.

## Config

New [IndexConfig](../../src/shared/Config/IndexConfig.luau):

| Key | Value | Meaning |
|-----|-------|---------|
| `ENABLED` | true | Master switch for tracking and the screen. |
| `STAGES` | `{ Discovered = 1, Defeated = 2 }` | Saved stage values. |
| `ENCOUNTER_RADIUS_STUDS` | 60 | Same as `ENEMIES.HEALTH_BAR.MAX_DISTANCE_STUDS`. |
| `ENCOUNTER_POLL_SECONDS` | 0.5 | Encounter loop period. |
| `SAVE_THROTTLE_SECONDS` | 15 | Minimum gap between forced saves per player. |
| `MAX_ENTRY_ID_LENGTH` | 64 | `IndexRequest` MarkSeen bound. |
| `MAX_RUN_ID_LENGTH` | 96 | Saved `RunId` bound (matches RunSessionSystem L169). |
| `TABS` | Ores, Items, Aliens | Tab order. |
| `ENTRIES` | ordered list per tab | `{ id, kind }`, plus `fixedSources` (the Pickaxe), the Pickaxe `typeText` and `description`, the Lunar MRE `noticeName`, and the alien `specialty` and `counter`. |
| `COPY` | strings | "???", "Comes into range at Shield Level %d", "Crafted at the fabricator", "Found in %s", "Fuels the shield generator.", "Used to craft: %s", "Health %d · %s", "Raids from day %d · sites from Shield Level %d", "Defeat one to learn how to counter it.", "%d/%d", "%d new index entries". |
| `UI` | durations, easing, `SPIN_DEGREES_PER_SECOND` (30), `LOCKED_IMAGE_COLOR`, `CAMERA_FIELD_OF_VIEW`, `CAMERA_PADDING`, GUI names | Lobby screen. |
| `MODELS` | folder name; ore → `<Ore>_Chunk` | Model lookup. |

`HUDConfig.NOTIFICATIONS.COPY` gains `INDEX_ENTRY_NEW` ("New Index Entry: %s") and
`INDEX_ENTRY_DEFEATED` ("Index Updated: %s Counter") for the in-run notice.

## Tests

- **`IndexRulesTests`** (`src/server/Tests/`), added to the default list in
  `run-rules-tests.mjs`:
  - **Catalog completeness:** every ore, consumable, recipe output, the
    the Pickaxe and every `ENEMIES.TYPES` entry has
    exactly one entry, and the Emergency Fuel Cell has none. No duplicates,
    no unknown kinds.
  - `ResolveEntryId` for fragments, chunks, food, gear, corpses and unknown
    ids.
  - `GetRangeLevel` and the source lines match every row in [Entries](#entries).
  - Alien first raid day and site level.
  - Stage rules: no downgrade, Defeated only for aliens, an upgrade sets
    `New` and `RunId`.
  - `Normalize` with bad types, NaN, huge strings and unknown ids.
  - `CountForRun` and the per-tab progress counts.
- **Lobby view harness**
  (`tools/hud/run-index-tests.mjs` + `.luau`, like the health bar
  harness):
  - tabs, progress text, locked, unlocked, NEW and Defeated card states
  - the detail text per kind
  - `IndexRequest` MarkSeen sent once per NEW entry
  - the NEW badge count
  - the controller does nothing without the ScreenGuis
- **Studio (dev place), game server:** use `StudioDebugHook` plus stand-ins:
  - an ore pickup, a craft, eating and an alien kill write the profile
  - the throttled save fires
  - a far teammate gets nothing
  - `IndexDiscovered` reaches the owner only
- **Studio, lobby:** the snapshot arrives; mark-seen with junk payloads
  (very long or garbage strings, unknown ids, already-seen ids, before the
  profile is ready) is dropped without errors.

## Playtest acceptance

1. A new profile's index shows 32 locked cards: Ores 0/9, Items 0/20,
   Aliens 0/3.
2. The first coal you ever mine shows "New Index Entry: Coal" once, in place
   of "Coal Discovered!". A later run shows the usual "Coal Discovered!" and no
   index notice.
3. Picking up food, crafting a knife and eating each unlock once.
4. An alien within 60 studs unlocks its card without the counter tip.
   Killing one adds the counter tip and the check.
5. A teammate's pickup or kill far away doesn't unlock anything for you.
6. Dying, leaving mid-run, or losing the run keeps everything found.
7. Back in the lobby: the recap card says "N new index entries", the NEW
   tags and the button badge match, and opening an entry clears its tag,
   which stays cleared after a rejoin.
8. Every range, source and alien line matches the tables in this spec.
9. **Phone (844×390):** the Index button is reachable with a thumb, the grid
   scrolls by touch, tabs and cards are easy to tap, and the detail text is
   readable. Check tablet and desktop too.
10. Frame time stays steady on a phone with the Items tab open (20 models).
    The detail model turns; reduced motion stops it.
11. Spamming `IndexRequest` MarkSeen with very long or garbage ids does nothing and
    logs no errors.

## Out of scope

Rewards, badges and titles (decision 18); personal stats (17); POIs,
regions, caches and astronauts (1); viewing the index during a run (11); 2D
icons (13); backfilling existing players (19); party-shared unlocks (6).

## Build order

Each step is one reviewable commit.

1. `IndexConfig`, `IndexRules`, the shared name helper and `IndexRulesTests`.
2. The profile field and `Normalize`, `PlayerDataService.UpdateIndex` and
   the `IndexRevision:` save marker, `RunSessionSystem.GetEffectiveRunId`, the
   new signals, `IndexSystem`, `IndexDiscovered`, and the in-run notice.
   Discoveries start saving here, before any lobby screen exists.
3. `IndexLobbySystem`, `IndexSnapshot`, `IndexRequest` MarkSeen, and the recap
   line.
4. Model export and the `lobby.project.json` mapping.
5. Figma frames, then the human's approval, then the artist's Studio build
   (outside the code steps).
6. The lobby `IndexController` and its offline harness, then a Studio
   playtest at three sizes.

## Risks

- **Profile change:** it's additive and loaded through `Reconcile`, and old
  servers ignore the new table. Mistakes in `Normalize` could wipe entries,
  so its tests cover bad data first.
- **DataStore budget:** at most one forced save per player per 15 s, on top
  of the autosave.
- **Lobby download size** grows by about 30 models, mostly MeshParts that
  reference uploaded meshes. (verify) the lobby join time on a phone.
- **Six systems gain a signal** (Mining, WorldItem, Sack, Crafting, Hunger,
  RangedWeapon). Each is a one-line fire at an existing
  success point; nothing else in them changes.
- **Rosalite and Veridite** look purposeless in the index (see the open
  question above).

## Review (2026-11-02)

A fresh Claude reviewer checked the first draft against the code (no shared
conclusions). It confirmed the entry tables, raid days, site levels, alien
stats and notice limits. Changes made from its findings:

- **Saving was unsafe.** A nil save marker confirms any save, failed forced
  saves weren't retried, and a yielding `Discover` inside a pickup callback
  could duplicate the item. Now `Discover` never yields, writes go through
  `UpdateIndex`, and one throttled save thread per player confirms an
  `IndexRevision:<n>` marker and retries. The crash claim is now stated
  honestly.
- **The Emergency Fuel Cell is unobtainable**, so it's out: 32 entries.
- **Missed paths added:** a Battery used from the ground, and the class
  kit's Ration Bar. The `LoadoutSystem` signal is dropped, because
  `OnLoadoutItemPickedUp` already covers pickups, the starter Pickaxe and
  upgrades.
- **Normalize:** the stage-2 rule now applies to known ids only, and the
  `RunId` bound is 96.
- **Studio run ids:** a shared `GetEffectiveRunId`, so the recap count
  works in Studio.
- **Models:** ore chunks map by `authoredName` (Rosalight), colliders are
  hidden, and there's no `WorldModel`. `V` was taken, so the viewport suffix
  is `M`.
- **Smaller fixes:**
  - the cache-level lookup chain and POI ground items
  - oxygen upgrades use `DESCRIPTIONS`
  - the reverse map for `ResolveEntryId`
  - the notice rule for straight-to-Defeated
  - the `IsReady` and `PlayerRemoving` checks on `IndexRequest` MarkSeen
  - names: `Create`, `NOTIFICATIONS.COPY`, `DISPLAY_NAME`

## Build notes (2026-11-03)

Changes made while building, each small enough to decide without a new
approval round. Sources: the commits for steps 1–3.

- **One lobby request packet.** `IndexMarkSeen` became `IndexRequest` with a
  `Sync` action as well as `MarkSeen`. The lobby client asks for its snapshot
  when it starts, because a snapshot sent before the controller listens would
  be lost.
- **`IndexDiscovered` gained `upgraded: bool`.** Without it the client
  couldn't tell a straight-to-Defeated entry ("New Index Entry") from an
  upgrade ("Index Updated: … Counter").
- **The recap line sits in the card's status line:** "REWARDS SECURED // 3 NEW
  INDEX ENTRIES". The message line under it has room for only two lines on a
  phone. FoundationApp formats it from `IndexConfig.COPY`.
- **Class kits are read from `ClassConfig`**, not declared in
  `fixedSources`. "Packed in every class kit" shows only when every class
  carries the item.
- **`noticeName`** keeps "Lunar MRE" from title-casing to "Lunar Mre".
- **`IndexStatus` Studio debug command** reads the first player's saved index
  (`Rev=…:Saved=…:Coal=1*,…`) to check saving in a playtest.
- **Models:** all 32 are mapped (step 4, 2026-11-03).
  - **Why not `.rbxm`:** `SerializationService:SerializeInstancesAsync`
    works, but the 17 game-place models came to about 1 MB, almost all
    MeshPart collision data. That was too much to copy out of Studio
    through `execute_luau` while its network was stalled.
  - **The route used:**
    - `tools/index-models/dump_index_models.luau` prints a short text dump
      of each source's parts, surface maps, joints and welds.
    - `build_index_models.py` writes lean `.rbxmx` files, shaped like the
      ore chunk files: anchored, visible parts only, `CollisionFidelity`
      Box.
    - Tools become plain Models. The aliens' Humanoid, joints and invisible
      root are dropped.
  - **Aliens:** posed from the first keyframe of each rig's
    `anims/idle.rbxmx`. That is the file the uploader sends
    (`tools/model-install/upload_fbx_open_cloud.py:73`); the uploaded ids
    are in [aliens.md](../assets/aliens.md).
  - **Turns:** `MODELS.YAW_DEGREES` turns the aliens 180°, because they face
    −Z and the camera sits on +Z. Pickaxe, Space Knife and Energy Rifle turn
    90°, because they lie along Z. The controller turns the model, not the
    camera, so the turned face gets the viewport's light.
  - **Unverified:** how they look in the lobby (verify).
- **The lobby `IndexController` was written before the artist's screens**
  (steps 5 and 6 reordered). It binds by the names above, does nothing until
  they exist, and is covered offline by `IndexControllerTests`.


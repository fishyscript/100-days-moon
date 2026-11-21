# SackSystem

## Purpose

Implements the storage bracelet inventory: storing eligible world items, dropping the last stored entry, capacity updates, spill/restore hooks, and class starting-item grants. [SackSystem.luau](../../src/server/Systems/SackSystem.luau)

## Code

- Server: [SackSystem.luau](../../src/server/Systems/SackSystem.luau), [LoadoutSystem.luau](../../src/server/Systems/LoadoutSystem.luau), and [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau).
- Client: [InteractionController.luau](../../src/client/Controllers/InteractionController.luau) sends store/drop actions; [HotbarController.luau](../../src/client/Controllers/HotbarController.luau) receives sack feedback.
- Shared: [Network.luau](../../src/shared/Modules/Network.luau), [GameTypes.luau](../../src/shared/Modules/GameTypes.luau), [TutorialRules.luau](../../src/shared/Modules/TutorialRules.luau), [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau).
- Related: [equipment design](../DESIGN.md#run-equipment-upgrades), [ClassSystem](ClassSystem.md), [RescueSystem](RescueSystem.md).
- `OnStored(callback(player, itemType))` fires when a world item enters a sack, through `finishStore` or the class kit's `TryGrantStartingItem`. Astronauts and corpses don't fire it. [IndexSystem](IndexSystem.md) subscribes to it (added 2026-11-03). [Server](../../src/server/Systems/SackSystem.luau).

## Remotes and data

`SackRequest { action, item? }` supports StoreDragged, StoreWorldItem, and DropLast; `SackResult { action, reason }` reports the outcome. Server checks include request-window limit, action permission, equipped storage, capacity, cooldown, storable item, and competing drags. WorldItemSystem owns nearby/dragged item validation. Failed drop restoration retains the inventory entry. [SackSystem.luau](../../src/server/Systems/SackSystem.luau), [Network.luau](../../src/shared/Modules/Network.luau)

DropLast feeds fuel (a fuel-carrying world item or a corpse) straight into the generator when the player faces it within drop reach: `feedGenerator` asks `ShieldGenerator.ResolveHandFeedPosition`, restores the item there with context `Feed` and hands it to `ConsumeHandFedItem`. Anything else, or a feed the generator declines, drops normally (added 2026-11-07, [ShieldGenerator](ShieldGenerator.md#bracelet-drops-at-the-generator-2026-11-07)). [SackSystem.luau](../../src/server/Systems/SackSystem.luau)

Per-player tables publish capacity/count/top-item/fuel/raw-Iron attributes. Custom stored kinds use registered restorers: `(item, position, context, player?) -> BasePart?`, returning the restored world-item handle, or nil to keep the entry stored. Contexts are `Drop` (re-fit to the player's drop spot), `Spill` (exact spot, no dropper) and `Feed` (exact spot, the player is the dropper). Rejoin take/restore/release APIs exist; player removal spills remaining entries. No direct datastore write occurs here. [SackSystem.luau](../../src/server/Systems/SackSystem.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `SACK` top-item/fuel/raw-Iron attribute names and store/drop cooldowns; `LOADOUT.STORAGE_SLOT`; `MINING.RESOURCES`, `RESOURCE_ORDER`, `PICKUP_FORM_ORDER`; `NETWORK.REQUEST_WINDOW_SECONDS`, `MAX_REQUESTS_PER_SECOND`; `WORLD_ITEMS.ITEM_SIZE`, `SPILL_RADIUS`; `CONSUMABLES`, `CLASSES.STARTING_ITEM_TYPES`, and `RUN.STATE_REPLICATION_INTERVAL_SECONDS`. [Server reads](../../src/server/Systems/SackSystem.luau); input bindings use `SACK` in [InteractionController.luau](../../src/client/Controllers/InteractionController.luau).

## Known issues

- Failed spills enter a pending queue and are retried by Start instead of immediately discarding their stored identities. (verify) Exercise recovery after world-item capacity becomes available again. [SackSystem.luau](../../src/server/Systems/SackSystem.luau)
- (verify) Exercise full-capacity rejection and failed drop placement with touch controls; source preserves the last entry on a failed restore, but no playtest was run here. [SackSystem.luau](../../src/server/Systems/SackSystem.luau)

## Ore and fuel counts (2026-11-21)

- `syncAttributes` also publishes `SackOreCount` (mined ore pickups, the `MINING.RESOURCES`
  pickup item types) and `SackFuelCount` (items with a fuel value: ore and corpses), named in
  `GameConfig.SACK`. `SackCount` still counts everything.
- Why: the class's starting `RationBar` goes in the moment the bracelet has room, so the Store
  Ore lesson started at 1/2 (human's playtest). The lesson now reads `SackOreCount` and the
  adaptive guidance's carrying-fuel check reads `SackFuelCount`
  ([FoundationUIController](FoundationUIController.md#store-ore-counts-ore-only-2026-11-21)).
- Checked: `tools/onboarding/run-day-one-lessons-tests.mjs`; in Studio both attributes publish as 0
  before the bracelet. A bracelet plus ration in Studio was not set up (no debug command gives the
  bracelet) (verify on the next playtest: the card should start at 0/2).

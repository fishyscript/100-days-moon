# LoadoutSystem

## Purpose

Owns server-managed equipment slots, Tool ownership/equipping, starter acquisition, upgrades, emergency weapons, and rejoin snapshots. [LoadoutSystem.luau](../../src/server/Systems/LoadoutSystem.luau)

## Code

- Server: [LoadoutSystem.luau](../../src/server/Systems/LoadoutSystem.luau), with [ItemModelFactory.luau](../../src/server/Modules/ItemModelFactory.luau) for tool artwork.
- Client: [HotbarController.luau](../../src/client/Controllers/HotbarController.luau), assisted by [HotbarItemPreview.luau](../../src/client/UI/HotbarItemPreview.luau) for viewport models and [LunarControls.luau](../../src/client/UI/LunarControls.luau) for input UI.
- Shared: [Network.luau](../../src/shared/Modules/Network.luau), [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau), and client [RangedWeaponCatalog.luau](../../src/shared/Modules/RangedWeaponCatalog.luau).
- Related: [equipment design](../DESIGN.md#run-equipment-upgrades), [UpgradeSystem](UpgradeSystem.md), [SackSystem](SackSystem.md).

## Remotes and data

Starting slot state is empty; opening equipment comes through world-item acquisition. Emergency-weapon APIs exist, but their presence does not establish that the current opening grants an emergency weapon. [LoadoutSystem.luau](../../src/server/Systems/LoadoutSystem.luau)

Handles `LoadoutRequest { slot }`. Equip checks slot validity, run action permission, existing slot item, expected Tool identity/ownership, and equip cooldown; selecting the equipped slot unequips it. `LoadoutDropRequest` is handled by WorldItemSystem, not this module. [LoadoutSystem.luau](../../src/server/Systems/LoadoutSystem.luau), [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau), [Network.luau](../../src/shared/Modules/Network.luau)

Replicates `HotbarSlot{slot}ItemType`, `EquippedSlot`, and `EquippedItemType`; managed Tools also carry item/slot attributes. Run end clears equipment. Rejoin snapshot APIs serialize/restore slots in memory; no datastore write occurs here. [LoadoutSystem.luau](../../src/server/Systems/LoadoutSystem.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): server reads `LOADOUT.HOTBAR_SIZE`, `PICKAXE_SLOT`, `STORAGE_SLOT`, `EQUIP_COOLDOWN_SECONDS`, `GROUND_TOOLS`, and `CRAFTING.ACTIVE_ATTRIBUTE_NAME`. Hotbar presentation reads `LOADOUT.PRESENTATION`, `AUDIO.GENERAL`, `RUN_OPENING.NOTICES`, and preview settings in `CRAFTING.PREVIEW`/`PREVIEW_FOLDER_NAME`; catalogs supply upgrade/weapon details. [Server](../../src/server/Systems/LoadoutSystem.luau), [hotbar](../../src/client/Controllers/HotbarController.luau), [preview](../../src/client/UI/HotbarItemPreview.luau)

## Known issues

- (verify) Authored hotbar slots must be GuiButtons with selection indicators; validate viewport previews and touch equip behavior in Studio. [HotbarController.luau](../../src/client/Controllers/HotbarController.luau)

## Held tools (2026-11-22)

- `LoadoutSystem.HoldsItemType(player, itemType)` reports whether any slot holds a type (the held
  tools are one of each). Used by the fabricator gate and `GeneratorRepairSystem.HasHammer`.
- The Repair Hammer is an ordinary addable ground tool now (not an upgrade), droppable, so it goes
  to the first free slot like the knife and rifle ([HeldToolSystem](HeldToolSystem.md)).
- Known, unchanged: the first free slot can be 1 or 2 when those are empty, as for the knife. The
  hammer's recipe unlocks only after the T1 bracelet, so in a normal run slots 1 and 2 are taken
  first; a teammate's dropped hammer picked up before the bracelet is the exception.

## Starter bracelet grant (2026-11-25)

From spec [starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md).
- `LoadoutSystem.GrantStarterStorage(player, itemType)` is idempotent. If the storage slot already
  holds a storage tier, it only records the bracelet as acquired; otherwise it calls `TryReplaceItem`.
- While `BRACELET_ONBOARDING.GRANT_ON_ARRIVAL` is on, `findAvailablePickupSlot` never gives
  `STORAGE_SLOT` to anything that isn't a storage item, so a picked-up tool can't block the grant
  (full review, 2026-11-25).

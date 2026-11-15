# UpgradeSystem

## Purpose

Connects world-item upgrade consumption to oxygen-capacity progression or loadout replacement. [UpgradeSystem.luau](../../src/server/Systems/UpgradeSystem.luau)

## Code

- Server: [UpgradeSystem.luau](../../src/server/Systems/UpgradeSystem.luau) registers callbacks with [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau), dispatching to [Oxygen.luau](../../src/server/Systems/Oxygen.luau) or [LoadoutSystem.luau](../../src/server/Systems/LoadoutSystem.luau).
- Shared: [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau) validates and indexes Storage, Mining, Oxygen and Repair families.
- Client requests are in [InteractionController.luau](../../src/client/Controllers/InteractionController.luau); recipes are covered in [CraftingSystem](CraftingSystem.md).
- Related: [equipment design](../DESIGN.md#run-equipment-upgrades), [crafting balance](../CRAFTING_BALANCE.md).

## Remotes and data

No direct remote or saved state in UpgradeSystem. WorldItemSystem handles the Use action, validates the item/revision/ownership/range, calls the registered apply callback, and consumes the output only after success. The callback rejects unknown or non-upgrade outputs; the receiving systems enforce progression. [UpgradeSystem.luau](../../src/server/Systems/UpgradeSystem.luau), [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau)

## Config

No direct GameConfig read in the registration module. [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau) reads `UPGRADES.DEFINITIONS`, `UPGRADES.OXYGEN_TIER_ATTRIBUTE_NAME`, `GROUND_TOOLS`, `OXYGEN.MAX`, `LOADOUT.STORAGE_SLOT`, and `LOADOUT.PICKAXE_SLOT` from [GameConfig.luau](../../src/shared/Config/GameConfig.luau).

UpgradeCatalog also reads `OXYGEN.PLANNED_CRAFTED_TANK_MAX` to validate the strongest configured capacity tier. [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau)

## Known issues

- (verify) Check each upgrade's authored world model and interaction prompt in Studio; registration errors if another upgrade handler was already installed. [UpgradeSystem.luau](../../src/server/Systems/UpgradeSystem.luau)

## Repair family (2026-11-15)

- `UPGRADES.DEFINITIONS.RepairHammer = { family = "Repair", tier = 1 }`. UpgradeCatalog accepts the
  `Repair` family only at tier 1 with no predecessor, hotbar slot, storage, mining or oxygen fields,
  requires a `GROUND_TOOLS` entry, marks it an upgrade output, and adds `IsRepairTool(itemType)`.
  [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau)
- UpgradeSystem routes it to `GeneratorRepairSystem.CanReceiveHammer` / `TryGrantHammer`
  ([ShieldGenerator note](ShieldGenerator.md#repair-hammer-2026-11-15)). Spec:
  [repair-hammer](../specs/repair-hammer.md).
- Client: `InteractionController` offers Use on a hammer output while the local player doesn't own
  one; once owned, the requirement line reads `ACTION_LABELS.REQUIREMENTS.Repair` ("ALREADY OWNED").

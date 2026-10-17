# GrinderSystem

## Purpose

Claims grindable world items at the camp grinder, queues processing, and credits the shared crafting-material pool before destroying successfully processed inputs. Power loss releases active and queued inputs. [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau)

## Code

- Server: [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau), [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau), and [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau).
- Shared: [GrinderIntakeRules.luau](../../src/shared/Modules/GrinderIntakeRules.luau) supplies intake geometry; [CraftingCatalog.luau](../../src/shared/Modules/CraftingCatalog.luau) resolves materials.
- Client item handling is grouped in [WorldItemSystem](WorldItemSystem.md); there is no dedicated grinder controller.
- Related: [mining design](../DESIGN.md#mining), [crafting balance](../CRAFTING_BALANCE.md).

## Remotes and data

No grinder packet listener: input arrives through touch, overlap scans, and WorldItemSystem release/drag callbacks. Claims check power, machine readiness, item definition, capture geometry, contributor resolution, and an exclusive world-item lock. `GrinderContributorUserId` is configured on the claimed input. Processing credits materials through `CraftingSystem.AddMaterial`; failure restores/unlocks the item. Successful inputs receive `OpeningCoalProcessed` before destruction. Queue state is local to the server. [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CRAFTING.GRINDER` (`ITEMS`, model/hitbox/collision/tray names, intake dimensions, sound, contributor attribute, scan interval, processing/shake settings), `CRAFTING.GAME_MAP_NAME`, `CRAFTING.CRAFT_AREA_NAME`, `MINING.RESOURCE_ORDER`, `MINING.RESOURCES`, and `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`. [Reads](../../src/server/Systems/GrinderSystem.luau)

## Known issues

- (verify) Check the authored tray/collision geometry and shared generator/grinder intake boundary in Studio; source contains geometry-dependent claiming and release paths. [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau), [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau)

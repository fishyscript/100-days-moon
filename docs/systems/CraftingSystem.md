# CraftingSystem

## Purpose

Owns the shared material pool, crew-scaled recipe stock, fabrication validation, and physical output lifecycle. A single pending output occupies the fabrication slot until the output rules release it. [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau)

## Code

- Server: [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau); [CraftingFlowSystem](CraftingFlowSystem.md) owns entry and packet handling.
- Client: [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau) renders recipes/materials and sends crafting requests.
- Shared: [CraftingCatalog.luau](../../src/shared/Modules/CraftingCatalog.luau), [CraftingOutputRules.luau](../../src/shared/Modules/CraftingOutputRules.luau), [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau), [BraceletOnboardingRules.luau](../../src/shared/Modules/BraceletOnboardingRules.luau); server artwork comes through [ItemModelFactory.luau](../../src/server/Modules/ItemModelFactory.luau).
- Related: [crafting design](../DESIGN.md#crafting), [balance](../CRAFTING_BALANCE.md), [item models](../ITEM_MODELS.md).

## Remotes and data

The client sends `CraftingRequest { recipeId }` and receives `CraftingResult { accepted, reason, recipeId, message, outputId }`; the server listener lives in CraftingFlowSystem. `TryCraft` checks living participation, active session, generator power, machine readiness, pending-output occupancy, recipe validity, onboarding restrictions, shield tier, stock, affordability, and permanent-upgrade eligibility. Output creation, spending, and stock consumption do not yield between validation and purchase. [Network.luau](../../src/shared/Modules/Network.luau), [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau), [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau)

Materials and stock are shared server tables mirrored to each player's prefixed attributes; stock limits use original crew size. Outputs carry IDs, recipe/creator attributes, and drag authorization. Rejoin snapshot APIs exist, but this module does not save a datastore. [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau)

Production permits physical spare non-upgrade weapons even when personal weapon slots are full; upgrade progression is checked before fabrication, with the opening bracelet handled separately. Grabbing a ready output frees the fabrication slot while its authorized drag lifecycle continues; grabbing is not itself equipment acquisition. [Output validation/lifecycle](../../src/server/Systems/CraftingSystem.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CRAFTING` includes `MATERIAL_ORDER`, `MATERIALS`, `RECIPES`, `MAX_MATERIAL_COUNT`, material/stock attribute prefixes, `OUTPUT`, preview/layout settings, and authored instance names; other reads include `BRACELET_ONBOARDING`, `GROUND_TOOLS`, `WORLD_ITEMS.DEFINITIONS`, `WORLD_ITEMS.ITEM_SIZE`, `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`, and `FOUNDATION.RUN_SESSION.RESTORE_RETRY_SECONDS`. UI also reads `GENERATOR.STARTING_LEVEL`, `LOADOUT.HOTBAR_SIZE`, and `ONBOARDING_PRESENTATION.COAL_RESERVED_MESSAGE`. [Server](../../src/server/Systems/CraftingSystem.luau), [catalog](../../src/shared/Modules/CraftingCatalog.luau), [client](../../src/client/Controllers/CraftingUIController.luau)

## Known issues

- (verify) Confirm authored fabrication plate, output placement, recipe holograms, and mobile selection in Studio. Their presence/layout and visual acceptance are not established by this source review. [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau), [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau)

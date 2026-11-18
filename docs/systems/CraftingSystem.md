# CraftingSystem

## Purpose

Owns the shared material pool, crew-scaled recipe stock, fabrication validation, and physical output lifecycle. A single pending output occupies the fabrication slot until the output rules release it. [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau)

## Code

- Server: [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau); [CraftingFlowSystem](CraftingFlowSystem.md) owns entry and packet handling.
- Client: [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau) renders recipes/materials and sends crafting requests.
- Shared: [CraftingCatalog.luau](../../src/shared/Modules/CraftingCatalog.luau), [CraftingOutputRules.luau](../../src/shared/Modules/CraftingOutputRules.luau), [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau), [BraceletOnboardingRules.luau](../../src/shared/Modules/BraceletOnboardingRules.luau); server artwork comes through [ItemModelFactory.luau](../../src/server/Modules/ItemModelFactory.luau).
- Related: [crafting design](../DESIGN.md#crafting), [balance](../CRAFTING_BALANCE.md), [item models](../ITEM_MODELS.md).
- `OnCrafted(callback(player, recipeId, outputItemType))` fires once per accepted `TryCraft`, after stock is consumed. [IndexSystem](IndexSystem.md) subscribes to it (added 2026-11-03). [Server](../../src/server/Systems/CraftingSystem.luau).

## Remotes and data

The client sends `CraftingRequest { recipeId }` and receives `CraftingResult { accepted, reason, recipeId, message, outputId }`; the server listener lives in CraftingFlowSystem. `TryCraft` checks living participation, active session, generator power, machine readiness, pending-output occupancy, recipe validity, onboarding restrictions, shield tier, stock, affordability, and permanent-upgrade eligibility. Output creation, spending, and stock consumption do not yield between validation and purchase. [Network.luau](../../src/shared/Modules/Network.luau), [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau), [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau)

Materials and stock are shared server tables mirrored to each player's prefixed attributes; stock limits use original crew size. Outputs carry IDs, recipe/creator attributes, and drag authorization. Rejoin snapshot APIs exist, but this module does not save a datastore. [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau)

Production permits physical spare non-upgrade weapons even when personal weapon slots are full; upgrade progression is checked before fabrication, with the opening bracelet handled separately. Grabbing a ready output frees the fabrication slot while its authorized drag lifecycle continues; grabbing is not itself equipment acquisition. [Output validation/lifecycle](../../src/server/Systems/CraftingSystem.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CRAFTING` includes `MATERIAL_ORDER`, `MATERIALS`, `RECIPES`, `MAX_MATERIAL_COUNT`, material/stock attribute prefixes, `OUTPUT`, preview/layout settings, and authored instance names; other reads include `BRACELET_ONBOARDING`, `GROUND_TOOLS`, `WORLD_ITEMS.DEFINITIONS`, `WORLD_ITEMS.ITEM_SIZE`, `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`, and `FOUNDATION.RUN_SESSION.RESTORE_RETRY_SECONDS`. UI also reads `GENERATOR.STARTING_LEVEL`, `LOADOUT.HOTBAR_SIZE`, and `ONBOARDING_PRESENTATION.COAL_RESERVED_MESSAGE`. [Server](../../src/server/Systems/CraftingSystem.luau), [catalog](../../src/shared/Modules/CraftingCatalog.luau), [client](../../src/client/Controllers/CraftingUIController.luau)

## Arm animation

After output creation, material spending and stock consumption succeed,
`TryCraft` writes `CraftAnimSeconds` (number, `CRAFTING.OUTPUT.REVEAL_SECONDS`)
then `CraftAnimStartedAt` (number, `Workspace:GetServerTimeNow()`) onto the
resolved fabricator Model. Rejected crafts and paid-output restoration do not
start a clip. No remote or saved data is added.
[Acceptance path](../../src/server/Systems/CraftingSystem.luau),
[config](../../src/shared/Config/GameConfig.luau),
[offline acceptance tests](../../src/server/Tests/FabricatorArmRigTests.luau).

The client enters during the reveal, works until its end, then exits for
`ARM_ANIMATION.EXIT_SECONDS` (0.5 s). Native multi-client timing, arm clearance
and phone/tablet/desktop appearance remain (verify).
[Controller](../../src/client/Controllers/FabricatorArmController.luau),
[approved spec](../specs/fabricator-arm-animation.md).

## Repair Hammer recipe (2026-11-15)

`CRAFTING.RECIPES.RepairHammer` (index 12, Shield Level 1, 2 Coal, 1 per crew member) builds an
upgrade output of the new `Repair` family. `canReceiveRecipeOutput` already asks the upgrade
handler, so a player who owns a hammer is refused with `UpgradePrerequisite` before anything is
spent. The fabricator menu lists it in the `MINING` tab and shows an owned hammer as `Owned`
([FabricatorMenu](FabricatorMenu.md#owned-state-2026-11-15)). Spec:
[repair-hammer](../specs/repair-hammer.md).

## Known issues

- (verify) Confirm authored fabrication plate, output placement, the fabricator menu's recipe list ([FabricatorMenu](FabricatorMenu.md); the old recipe hologram was retired 2026-10-20), and mobile selection in Studio. Their presence/layout and visual acceptance are not established by this source review. [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau), [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau)

## Blueprint gate (2026-11-17)

- `CRAFTING.RECIPES.Flare / MedGel / Scanner` (indexes 13 to 15) carry `requiresBlueprint`;
  [CraftingCatalog](../../src/shared/Modules/CraftingCatalog.luau) validates it against
  `CACHES.BLUEPRINTS`. Their outputs are storable world items, built like the battery's.
- `TryCraft` checks, after the generator level and before stock, `IsBlueprintUnlocked(recipeId)`
  and refuses with `CraftingResultReason.BlueprintRequired` (13). The answer comes from the gate
  [BlueprintSystem](BlueprintSystem.md) registers with `RegisterBlueprintGate`; with no gate a
  blueprint recipe stays locked. [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau)
- [CraftingFlowSystem](../../src/server/Systems/CraftingFlowSystem.luau) maps the reason to
  `NOTIFICATION.MESSAGE_BLUEPRINT_REQUIRED`.
- Silver, Rosalite and Veridite joined `FABRICATOR_MATERIAL_ORDER`; the pool and grinder already
  handled them ([balance](../CRAFTING_BALANCE.md#blueprint-recipes--november-17-2026)).
- Spec: [exploration-content](../specs/exploration-content.md).

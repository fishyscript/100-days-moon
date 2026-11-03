# HungerSystem

## Purpose

Maintains per-player hunger, movement-sensitive sprint depletion, class drain modifiers, eating, and periodic starvation damage. Protected opening phases and cinematics pause depletion. [HungerSystem.luau](../../src/server/Systems/HungerSystem.luau)

## Code

- Server: [HungerSystem.luau](../../src/server/Systems/HungerSystem.luau); [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau) consumes validated physical food.
- Food inspect text ends with `RESTORES n% HUNGER`, computed from each `CONSUMABLES[...].hungerRestore` and `HUNGER.MAX` in [WorldItemInfoRules](../../src/shared/Modules/WorldItemInfoRules.luau) (QA I37).
- Client: [InteractionController.luau](../../src/client/Controllers/InteractionController.luau) requests eating; [VitalsHUDController.luau](../../src/client/Controllers/VitalsHUDController.luau) renders hunger. The low/starving warning shows when hunger crosses into low and again at zero, hides after `HUNGER.WARNING_DURATION_SECONDS` (6 s) or on tap/click, and re-arms only after hunger recovers (QA I08, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- Shared/server helpers: [Network.luau](../../src/shared/Modules/Network.luau), [RunOpeningRules.luau](../../src/shared/Modules/RunOpeningRules.luau), and [ExpeditionClassState.luau](../../src/server/Modules/ExpeditionClassState.luau).
- Food comes from recovered-food markers handled by [ConsumableSpawner](../../src/server/Systems/ConsumableSpawner.luau), existing buried supplies and POI loot ([OutcropSystem](../../src/server/Systems/OutcropSystem.luau), [POILootSystem](../../src/server/Systems/POILootSystem.luau)), and the class food kit ([ClassConfig](../../src/shared/Config/ClassConfig.luau), [ClassSystem](../../src/server/Systems/ClassSystem.luau)). The current kit grants a Ration Bar; `Lunar_MRE` remains a supported consumable with its existing restoration value ([GameConfig](../../src/shared/Config/GameConfig.luau)). No replacement food source or hunger tuning was added in the 2026-10-19 removal.
- Related: [Hunger, health, and sprint](../DESIGN.md#hunger-health-and-sprint), [ConsumableSpawner](ConsumableSpawner.md), [ClassSystem](ClassSystem.md).
- `OnEaten(callback(player, itemType))` fires after `TryEat` consumes the item, whether or not hunger was restored, because the item is gone either way. [IndexSystem](IndexSystem.md) subscribes to it (added 2026-11-03). [Server](../../src/server/Systems/HungerSystem.luau).

## Remotes and data

`ConsumableRequest { action, item? }` accepts the Eat action and a BasePart after request-window limiting. `TryEat` checks run action permission, hunger state, cooldown, and missing hunger; WorldItemSystem checks food registration/tags, ownership/state, finite positions, and range before destruction. [Network.luau](../../src/shared/Modules/Network.luau), [HungerSystem.luau](../../src/server/Systems/HungerSystem.luau), [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau)

Server tables replicate `Hunger` and `MaxHunger` attributes. Character spawn resets hunger; `SetHungerForRejoin` accepts finite values and clamps them. This module does not write a datastore. [HungerSystem.luau](../../src/server/Systems/HungerSystem.luau)

## Config

Rates (2026-10-19, human request "reduce the rate of hunger consumption"):
- full to empty takes 900 s walking, which is 7.5 in-game days (was 600 s)
- sprinting doubles the drain (was 3x), so 450 s (was 200 s)

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `HUNGER.MAX`, `BASE_DEPLETION_DURATION_SECONDS`, `SPRINT_DEPLETION_MULTIPLIER`, `UPDATE_INTERVAL_SECONDS`, `LOW_WARNING_RATIO`, `STARVATION_DAMAGE`, `STARVATION_DAMAGE_INTERVAL_SECONDS`, `EAT_COOLDOWN_SECONDS`; `SPRINT.MOVEMENT_SPEED_THRESHOLD`, `SPRINT_SPEED_DETECTION_THRESHOLD`; `NETWORK.REQUEST_WINDOW_SECONDS`, `MAX_REQUESTS_PER_SECOND`; `RUN_OPENING.ATTRIBUTES.PHASE`. [Reads](../../src/server/Systems/HungerSystem.luau)

Delegated consumption settings are `WORLD_ITEMS.GRAB_DISTANCE`, `WORLD_ITEMS.MAX_DRAG_DISTANCE`, and `CONSUMABLES[*].hungerRestore`. [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau)

## Known issues
- (verify) Confirm the touch eating control and hunger meter against the authored GameHUD; their bindings are implemented in [InteractionController.luau](../../src/client/Controllers/InteractionController.luau) and [VitalsHUDController.luau](../../src/client/Controllers/VitalsHUDController.luau), but this documentation pass did not run them.

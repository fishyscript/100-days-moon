# Expedition classes

## Purpose

Apply the expedition's frozen class choice, starting kit, health modifier, and nearby Medic healing. [ClassSystem](../../src/server/Systems/ClassSystem.luau) owns the periodic healing/kit pass; class purchases belong to [LobbyClassShopSystem](LobbyClassShopSystem.md). See [CLASS_INTEGRATION](../CLASS_INTEGRATION.md) for broader integration context.

## Code

- [ClassSystem](../../src/server/Systems/ClassSystem.luau): priority 77; tracks damage/heal timing for living authorized ready participants, delivers kits through SackSystem, and chooses a single qualifying heal per target across overlapping Medics. It skips inactive runs and cinematics.
- [ExpeditionClassState](../../src/server/Modules/ExpeditionClassState.luau): binds run/user records, publishes the expedition class attribute, exposes modifiers/readiness, applies maximum health from a cached humanoid baseline, and preserves kit records across supported same-server rejoins.
- [ExpeditionClassRules](../../src/shared/Modules/ExpeditionClassRules.luau): pure record/kit/healing rules. [ClassRules](../../src/shared/Modules/ClassRules.luau): validates class IDs and resolves modifiers.
- [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau) binds the route's frozen participant class (or saved class in Studio). [SackSystem](../../src/server/Systems/SackSystem.luau) grants starting items. Relevant test sources: [ExpeditionClassStateTests](../../src/server-shared/Tests/ExpeditionClassStateTests.luau) and [ExpeditionClassTests](../../src/server-shared/Tests/ExpeditionClassTests.luau).

## Remotes and data

No class-selection remote exists in this game [system](../../src/server/Systems/ClassSystem.luau). [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau) authorizes the roster/class snapshot; [ExpeditionClassState](../../src/server/Modules/ExpeditionClassState.luau) publishes the expedition class attribute and keeps per-run kit records in server memory. Persisted ownership/equipped selection remains with [PlayerDataSystem](PlayerDataSystem.md).

## Config

[ClassConfig](../../src/shared/Config/ClassConfig.luau), exposed as `GameConfig.CLASSES`, defines default class, definitions, starting items, modifier defaults, attributes, and `RUNTIME.UPDATE_INTERVAL_SECONDS`. The [system](../../src/server/Systems/ClassSystem.luau) reads the update interval and Medic amount/radius/damage cooldown/heal interval via class modifiers; [state](../../src/server/Modules/ExpeditionClassState.luau) applies `maxHealthMultiplier`. Other gameplay systems consume remaining modifiers separately.

## Known issues

- (verify) [CLASS_INTEGRATION](../CLASS_INTEGRATION.md) still describes pre-equipped starting pickaxe/bracelet and a Food ration. Current [LoadoutSystem](../../src/server/Systems/LoadoutSystem.luau) starts slots empty, [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau) supplies claimed pickaxes, and [ClassConfig](../../src/shared/Config/ClassConfig.luau) lists `RationBar` kits. Reconcile that historical equipment statement before using it as a current acceptance criterion.
- (verify) Medic overlap, damage cooldown, new-character cooldown, and one-time kit behavior need current gameplay checks. Available test sources were not run during this documentation pass.
- [ExpeditionClassState](../../src/server/Modules/ExpeditionClassState.luau) retains run/user records after unbinding; its comment assumes a reserved server hosts only one run. Reusing a server for multiple runs would need that contract reviewed.

## Exclusive classes: the Pioneer (2026-11-08)

- **What it is:** `ClassConfig.EXCLUSIVE_ORDER` lists classes earned outside the shop.
  - Today that's only the **Pioneer**: oxygen drain ×0.85 and movement ×1.05, with no
    drawback, granted on Daily Rewards' Day 7
    ([LobbyDailyRewardSystem](LobbyDailyRewardSystem.md)).
  - It's in `ORDER` but not `SHOP_ORDER` or `STOCK_ODDS`, so it's never stocked, bought or
    rerolled. Its `exclusive` texts replace price and stock in the class menu.
- **Granting:** `ClassRules.TryGrant` owns a class at no cost without equipping it.
- **Equipping:** `TryEquip`, the `Equip` shop action, `ClassShopSystem`'s equip check and
  `GetEquippedClassId` accept any valid **owned** class. Before this they accepted only
  shop classes, so an exclusive class would have reached runs as the Recruit.
- **New modifier:** `oxygenDrainMultiplier` (default 1), applied to normal drain in
  [Oxygen](../../src/server/Systems/Oxygen.luau) through `ExpeditionClassState`. The
  scripted opening refuel isn't affected.

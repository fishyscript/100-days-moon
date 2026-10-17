# Player data and persistence

## Purpose

Own each player's session-locked persistent mission profile across both places, including settings, class ownership/stock, tutorial state, currency, run stats, and settlement recovery. [Game PlayerDataSystem](../../src/server/Systems/PlayerDataSystem.luau) and [Lobby PlayerDataSystem](../../src/lobby/server/Systems/PlayerDataSystem.luau) are priority-1 adapters to the same service. Related release context: [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau): profile loading/release/readiness, schema migration/normalization, safe attributes, snapshots, class/tutorial/settings mutations, settlement messaging, and marker-based save confirmation.
- [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau): schema-3 data shape and defaults. [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau): idempotent grant/settlement/recap/first-contact mutations.
- [Vendored ProfileStore](../../src/server-shared/Vendor/ProfileStore.luau): sessions and durable messages; [vendor notice](../../src/server-shared/Vendor/PROFILESTORE_NOTICE.md) and [license](../../src/server-shared/Vendor/PROFILESTORE_LICENSE.txt) record provenance.
- [ClassRules](../../src/shared/Modules/ClassRules.luau), [ClassStockRules](../../src/shared/Modules/ClassStockRules.luau), [TutorialRules](../../src/shared/Modules/TutorialRules.luau), and [RunSettlementRules](../../src/shared/Modules/RunSettlementRules.luau) normalize and validate their data domains. Related consumers: [RunSettlementSystem](RunSettlementSystem.md), [TutorialProgressSystem](TutorialProgressSystem.md), and [LobbyClassShopSystem](LobbyClassShopSystem.md).

## Remotes and data

[FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) defines `ProfileSnapshot` and `SettingsRequest {action, revision, enabled}`. The [service](../../src/server-shared/Data/PlayerDataService.luau) checks player presence/table shape, throttles requests, and supports Sync or boolean reduced-motion changes; settings revisions are not used as mutation preconditions. Settings saves are debounced/retried. Profile snapshots and safe attributes expose readiness, currency/stats, and reduced motion, with class attributes handled separately.

[ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau) includes `Currencies`, `Stats`, `Settings`, `Tutorial`, `Classes`, `ClassShop`, `Unlocks`, recent settlement/acknowledgement ledgers, and `PendingRunRecap`. [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) refuses newer schemas, kicks on failed loading/session loss, and uses a mock store in Studio. `SaveAndConfirm` subscribes to `OnAfterSave`, requests Save, and checks the marker against saved data. Durable settlement/first-contact messages are validated and processed through the same profile service; [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau) prevents repeated grants/settlements while entries remain in their ledgers.

## Config

`FOUNDATION.PROFILE` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau): store/key/schema, ledger cap, load/readiness/save confirmation/retry timing, settings cooldown/debounce. `FOUNDATION.TUTORIAL` supplies tutorial versions/masks/grant ID/reward/receipt constants; class attributes/defaults come from [ClassConfig](../../src/shared/Config/ClassConfig.luau) through [GameConfig](../../src/shared/Config/GameConfig.luau). These are read by the [service](../../src/server-shared/Data/PlayerDataService.luau) and shared rule modules above.

## Known issues

- (verify) Production session locking, failed saves, schema migration, and durable message replay require published-server verification. The [Studio mock branch](../../src/server-shared/Data/PlayerDataService.luau) cannot establish production persistence.
- [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau) bounds settlement/recap acknowledgement history by the configured ledger cap; deduplication is not an unbounded lifetime run ledger. Confirm retention expectations before changing delivery behavior.

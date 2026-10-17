# Storage bracelet onboarding

## Purpose

Ensure the frozen expedition crew can acquire a first storage bracelet, reserve the remaining coal requirement, and recover paid crafted outputs without paying twice. [BraceletOnboardingSystem](../../src/server/Systems/BraceletOnboardingSystem.luau) owns the server ledger; [BraceletOnboardingRules](../../src/shared/Modules/BraceletOnboardingRules.luau) defines its transactions.

## Code

- [BraceletOnboardingSystem](../../src/server/Systems/BraceletOnboardingSystem.luau): priority 39; freezes the roster once, records acquisition/final departure, publishes demand/reserved coal, binds physical receipt identity, and handles purchase/redeem/lost-output recovery APIs.
- [BraceletOnboardingRules](../../src/shared/Modules/BraceletOnboardingRules.luau): participant/receipt state, unfunded/outstanding/physical counts, recipe and coal rules, missing/rebind/redeem transitions.
- [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau) begins the crew ledger and marks final departures. [CraftingSystem](../../src/server/Systems/CraftingSystem.luau) consumes recipe/receipt APIs; [OpeningCoalSystem](OpeningCoalSystem.md) uses remaining demand. Related crafting reference: [CRAFTING_BALANCE](../CRAFTING_BALANCE.md).
- Guidance copy: the CollectCoal and GrindCoal cues show progress, `COAL n/3 - PICK UP LOOSE PIECES` and `COAL n/3 - TAKE COAL TO GRINDER`. `n` is the player's refined-Coal attribute and the total is `BRACELET_ONBOARDING.COAL_COST`, both read in [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau) and formatted in [OpeningCueArbiter](../../src/shared/Modules/OpeningCueArbiter.luau) (QA I03, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

## Remotes and data

No direct packet handlers or persistent profile records in [BraceletOnboardingSystem](../../src/server/Systems/BraceletOnboardingSystem.luau). Workspace attributes publish unacquired/outstanding/unfunded counts and reserved coal; the player acquired attribute and item receipt/`CraftedOutputId` attributes connect physical items to the in-memory ledger. [Rules](../../src/shared/Modules/BraceletOnboardingRules.luau) reserve `coalCost × max(0, unacquired − outstandingPaid)` and permit only the first-bracelet recipe until acquisition.

The [system](../../src/server/Systems/BraceletOnboardingSystem.luau) requires valid participant/item/physical identity, nondeparted status, and unfunded demand before a nonyielding material-spend callback commits a paid receipt. Redeeming verifies identity and recipient eligibility, applies the nonyielding loadout mutation, then retires the receipt; authored unreceipted pickups still require an empty acquisition slot. Destroyed/lost paid outputs become missing receipts for replacement, with stale physical IDs rejected by [rules](../../src/shared/Modules/BraceletOnboardingRules.luau).

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `BRACELET_ONBOARDING`: this [system](../../src/server/Systems/BraceletOnboardingSystem.luau) reads first recipe/item type, coal cost, acquired/receipt/count/reserved-coal attribute names, and output recovery minimum Y/maximum distance. Supply sizing/recovery interval keys in the same block belong to consuming systems, rather than this ledger's own loop.

## Known issues

- (verify) Teammate craft/pickup, disappearing paid output, repeated pickup failure, and final departure while outputs exist need integrated testing. Caller callbacks must honor the [system's](../../src/server/Systems/BraceletOnboardingSystem.luau) explicit nonyielding transaction contract.
- The [ledger](../../src/server/Systems/BraceletOnboardingSystem.luau) is run-local and freezes only once. It is not a cross-server durable inventory/receipt store.

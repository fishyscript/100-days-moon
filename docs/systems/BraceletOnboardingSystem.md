# Storage bracelet onboarding

## Purpose

Ensure the frozen expedition crew can acquire a first storage bracelet, reserve the remaining coal requirement, and recover paid crafted outputs without paying twice. [BraceletOnboardingSystem](../../src/server/Systems/BraceletOnboardingSystem.luau) owns the server ledger; [BraceletOnboardingRules](../../src/shared/Modules/BraceletOnboardingRules.luau) defines its transactions.

## Code

- [BraceletOnboardingSystem](../../src/server/Systems/BraceletOnboardingSystem.luau): priority 39; freezes the roster once, records acquisition/final departure, publishes demand/reserved coal, binds physical receipt identity, and handles purchase/redeem/lost-output recovery APIs.
- [BraceletOnboardingRules](../../src/shared/Modules/BraceletOnboardingRules.luau): participant/receipt state, unfunded/outstanding/physical counts, recipe and coal rules, missing/rebind/redeem transitions.
- [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau) begins the crew ledger and marks final departures. [CraftingSystem](../../src/server/Systems/CraftingSystem.luau) consumes recipe/receipt APIs; [OpeningCoalSystem](OpeningCoalSystem.md) uses remaining demand. Related crafting reference: [CRAFTING_BALANCE](../CRAFTING_BALANCE.md).
- Guidance copy: the MineCoal, CollectCoal and GrindCoal step cards show progress, "Mine Coal n/3", "Grab Coal n/3" and "Grind Coal n/3" (step cards since 2026-11-08, [FoundationUIController](FoundationUIController.md#tutorial-overhaul-part-1-2026-11-08); before that `COAL n/3 - PICK UP LOOSE PIECES` and `COAL n/3 - TAKE COAL TO GRINDER`). `n` includes the player's refined-Coal attribute plus pending coal yield already claimed by the grinder for that player, excluding processed items; reaching `BRACELET_ONBOARDING.COAL_COST` advances guidance to the fabricator while processing finishes. [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau) reads these counts using [OpeningLessonRules](../../src/shared/Modules/OpeningLessonRules.luau), and [OpeningCueArbiter](../../src/shared/Modules/OpeningCueArbiter.luau) formats the copy (QA I03, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

- Off-screen arrow (2026-10-19, playtest notes prompt A): the `EdgeChevron` in [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau) shows only while the cue target is off screen or hidden. Its occlusion ray used to stop on loose WorldItems, most likely the coal the player carries, so it stayed up while the player looked at the grinder (the cause is reproduced offline in `tools/onboarding/run-guidance-target-tests.mjs`; (verify) in play). Now it skips WorldItems and nearly transparent parts (`HINTS.OCCLUSION_*`) and tests a model's bounding-box center as well as its pivot. The arrow was restyled for the new HUD: a heavy white chevron with a soft shadow and the notification's green dot at its tail, nudging toward the target (`HINTS.EDGE_CHEVRON_STYLE` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau)). Before/after shots: `docs/qa/2026-10-19-night/A-arrow-*.jpg`.

- Refined notices no longer freeze guidance (2026-10-20). [FoundationApp](../../src/shared/UI/Foundation/FoundationApp.luau) pauses AdaptiveGuidance while a personal opening notice shows. The "+N Coal Refined" notices were among them, so after each grinder refine the coal objective stayed on the old step for a few seconds. Refined-material notices now enter that queue with `blocksGuidance = false`. Their order, timing and `FoundationPrimaryNoticeVisible` are unchanged, and every other personal notice still pauses guidance. Studio, with `DeliverCoal:3`: the objective switched to "Craft a Tier 1 Storage Bracelet!" while "+2 Coal Refined (3 Total)" was still showing. A raid also pauses guidance by design, so test this outside raids. Test: [run-drag-acceptance-tests.mjs](../../tools/onboarding/run-drag-acceptance-tests.mjs).

## Remotes and data

No direct packet handlers or persistent profile records in [BraceletOnboardingSystem](../../src/server/Systems/BraceletOnboardingSystem.luau). Workspace attributes publish unacquired/outstanding/unfunded counts and reserved coal; the player acquired attribute and item receipt/`CraftedOutputId` attributes connect physical items to the in-memory ledger. [Rules](../../src/shared/Modules/BraceletOnboardingRules.luau) reserve `coalCost × max(0, unacquired − outstandingPaid)` and permit only the first-bracelet recipe until acquisition.

The [system](../../src/server/Systems/BraceletOnboardingSystem.luau) requires valid participant/item/physical identity, nondeparted status, and unfunded demand before a nonyielding material-spend callback commits a paid receipt. Redeeming verifies identity and recipient eligibility, applies the nonyielding loadout mutation, then retires the receipt; authored unreceipted pickups still require an empty acquisition slot. Destroyed/lost paid outputs become missing receipts for replacement, with stale physical IDs rejected by [rules](../../src/shared/Modules/BraceletOnboardingRules.luau).

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `BRACELET_ONBOARDING`: this [system](../../src/server/Systems/BraceletOnboardingSystem.luau) reads first recipe/item type, coal cost, acquired/receipt/count/reserved-coal attribute names, and output recovery minimum Y/maximum distance. Supply sizing/recovery interval keys in the same block belong to consuming systems, rather than this ledger's own loop.

## Known issues

- (verify) Teammate craft/pickup, disappearing paid output, repeated pickup failure, and final departure while outputs exist need integrated testing. Caller callbacks must honor the [system's](../../src/server/Systems/BraceletOnboardingSystem.luau) explicit nonyielding transaction contract.
- The [ledger](../../src/server/Systems/BraceletOnboardingSystem.luau) is run-local and freezes only once. It is not a cross-server durable inventory/receipt store.

## Crew coal can't go in a bracelet on day 1 in a party (found 2026-11-22)

- **Report** (human, playtest 2026-11-22): "the bracelet doesn't work when you craft it on day 1 before
  the first raid. It works a bit later though."
- Solo the bracelet works on day 1 (Studio: crafted through the real fabricator packets and
  `CraftAndUse:0`, capacity 5, a corpse stored with reason 0).
- With two or more players, `WorldItemSystem.IsStorableItem` refuses opening coal
  (`OpeningRequiredCoal`) while `HasUnfundedDemand()` is true, i.e. until every crewmate has a
  bracelet, because the coal ledger would respawn a stored piece. The client still shows "[F] Store"
  over it and the refusal is the generic "Can't Do That Right Now", so the bracelet looks broken until
  the friend crafts theirs.
- **Fixed the same day (option B, the human's choice):** bracelets carry crew coal. It stays crew coal
  in and out of the bracelet, recovery never respawns it while stored, and it isn't fuel until every
  bracelet is paid for. See [bracelet-crew-coal](../specs/bracelet-crew-coal.md) and
  [OpeningCoalSystem](OpeningCoalSystem.md#crew-coal-in-a-bracelet-2026-11-22).

## Starter bracelet on arrival (2026-11-25)

From spec [starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md), part 1 (human, chat, 2026-11-25: "Approve all"). The test-launch funnel lost 27%
of players between Generator Started and Bracelet Equipped.

- **Grant:** every participant gets the T1 bracelet after the intro, with no crafting.
  - `RunOpeningSystem.grantStarterBracelet` runs on each tick of the opening loop, from
    CollectPickaxes on. It calls `LoadoutSystem.GrantStarterStorage`, which goes through
    `TryReplaceItem` and so `RecordAcquired`.
  - It decides by slot 2's contents, not the acquired flag: a rejoin snapshot restored after an early
    grant can take the bracelet away, and it is then granted again.
  - It waits for `ClassState.IsReady`, as placement does.
- **Switch:** `BRACELET_ONBOARDING.GRANT_ON_ARRIVAL = true`. Setting it to false restores the
  crafted flow; the coal ledger is kept in the code for that.
- **With the grant on:**
  - `IsRecipeAllowed(..., granted)` hides the T1 recipe and unlocks the whole catalog
    (server, menu rules, client).
  - Reserved coal and the unfunded count publish 0, and `HasUnfundedDemand()` is false. That turns
    off the crew-coal gates in OpeningCoalSystem, SackSystem, WorldItemSystem and CraftingSystem.
  - The opening's Mine/Grab/Grind Coal and Craft/Equip Bracelet steps never show.
    `OpeningLessonRules.ResolveStep` returns nil once the bracelet is acquired.
  - The T2 and T3 upgrades are unchanged.
- **Funnel step 9 "Bracelet Equipped"** now fires the first time the player holds a storage tier
  (`OnboardingAnalyticsSystem`, watching `EquippedItemType`). It used to fire when a crafted
  bracelet appeared, so comparisons across 2026-11-25 need a note.
- **Checks:** rules and runner suites. Studio (game dev place): after `SkipOpening`, slot 2 held
  `LunarBraceletT1`, `OpeningBraceletAcquired` was true, and reserved coal and unfunded were 0.
- **Not verified:** a late joiner and a rejoin in a multi-client test; a phone.

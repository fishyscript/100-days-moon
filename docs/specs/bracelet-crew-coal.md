# Bracelet on day 1: storing crew coal

Status: **waiting for the human's choice** (2026-11-22, Claude, playtest bug side session).

## The report

Human, 2026-11-22 playtest (via the main session): "the bracelet doesn't work when you craft it on
day 1 before the first raid. It works a bit later though, not exactly sure when."

## What actually happens

Solo, in Studio, a day-1 bracelet works: crafted and used through both the `CraftAndUse:0` hook and
the real fabricator packets (session open, craft, Use), it equips into slot 2 with capacity 5, and
storing an alien corpse with the real `SackRequest` succeeds (reason 0).

The gate that changes later is the **crew coal reserve**:

- [OpeningCoalSystem](../../src/server/Systems/OpeningCoalSystem.luau) tags opening coal drops
  `OpeningRequiredCoal` and respawns any piece that goes missing while
  `BraceletOnboardingSystem.HasUnfundedDemand()` is true, so every crew member can still pay for a
  first bracelet.
- While that demand exists, [WorldItemSystem.IsStorableItem](../../src/server/Systems/WorldItemSystem.luau)
  refuses reserved coal, and `GetFuelValue` returns nothing for it. A stored piece would look lost
  to the coal ledger and be respawned, duplicating it.
- Demand is `unacquired − paid-but-unredeemed` over the frozen crew
  ([BraceletOnboardingRules.GetCounts](../../src/shared/Modules/BraceletOnboardingRules.luau)). The
  roster is the lobby route's party (`RunSessionSystem.GetExpectedParticipantUserIds`), and a member
  leaves it only by disconnecting mid-run.
- So with two or more players, the first player's new bracelet can't store any opening coal until
  **every** crewmate has a bracelet. Solo, the reserve clears the moment your own bracelet is made,
  which is why Studio solo never shows it.
- The client still shows "[F] Store" over that coal (it only reads the item's `Storable`
  attribute), and the refusal is the generic "Can't Do That Right Now". To the player, the bracelet
  "doesn't work", then starts working once the friend crafts theirs.

Other bracelet items (corpses, ore that isn't opening coal, food) store normally on day 1.

## Options

### A. Bug fix only (rules unchanged)

- Server: `SackSystem` returns a new `SackReason.Reserved` for reserved coal instead of `Invalid`.
- Client: no Store hint or touch Store button over reserved coal while
  `Workspace.OpeningBraceletUnfundedCount > 0`; the refusal reads e.g. "Crew Coal: Grind It for Your
  Team's Bracelets" (copy in `HUDConfig`, final wording the human's).
- Network: one new `SackReason` value (uint8, no packet shape change).
- Tests: SackSystem/WorldItem fixture case for the reason; hint rules case.
- Size: small. The bracelet still can't hold crew coal on day 1 in a party.

### B. Let bracelets carry crew coal (rule change)

- Reserved coal can be stored. In the sack it keeps its drop identity, and the coal ledger counts it
  as **held**, not missing, so nothing respawns. Dropping, spilling on death and rejoin restore keep
  the identity and `OpeningRequiredCoal`.
- While demand exists it still can't fuel the generator from the sack (`feedGenerator` refuses it;
  the grinder still takes it, including the parallel session's planned bracelet drop into the grinder).
- Server-only state; no saved data. New ledger status in `OpeningCoalRules`; `SackSystem` stored items
  gain an optional coal identity; `WorldItemSystem.IsStorableItem` drops the reserved-coal refusal.
- Tests: ledger rules (held → dropped → processed, held → spilled, held at run end), sack store/drop
  round trip, generator refusal from the sack.
- Size: medium, touches fuel and the opening economy, so a full review.

Recommendation: **B** if crew coal in a bracelet should simply work (and it pairs with the bracelet
grinder drop); **A** if the reserve should stay strict. Either way, fix the misleading Store prompt.

## Open question (verify)

- A party member who never arrives stays in the bracelet roster (no departure event fires for
  someone who never joined), so the reserve might never clear in that run. Not reproduced; needs a
  check of `route.participantUserIds` when a teleport fails.

## Acceptance checks (either option)

1. Two players (Studio Test > 2 players, or a live server): A crafts a bracelet, B hasn't. Under A,
   no Store hint over opening coal and the specific message on F; under B, A stores and drops coal,
   B can still craft from it, and no extra coal appears.
2. Solo: unchanged (bracelet stores coal right after crafting).
3. Generator: crew coal from a bracelet doesn't fuel the generator while any crewmate lacks a
   bracelet (B).
4. Touch (Galaxy A06 emulation): the Store button follows the same rule.

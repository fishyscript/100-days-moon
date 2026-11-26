--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.BraceletOnboardingRules)

local BraceletOnboardingRulesTests = {}

function BraceletOnboardingRulesTests.Run(): { casesTested: number }
	local tested = 0
	local function expect(value: boolean, message: string)
		assert(value, message)
		tested += 1
	end
	local state = Rules.NewState({ 101, 202, 303 })
	local counts = Rules.GetCounts(state)
	expect(counts.unacquired == 3 and counts.outstanding == 0, "late original crew must reserve demand upfront")
	expect(Rules.GetReservedCoal(3, 0, 3) == 9, "three unfunded bracelets need nine Coal")
	expect(not Rules.CanSpendCoal(9, 1, 9), "ordinary recipe spent reserved Coal")
	expect(Rules.CanSpendCoal(10, 1, 9), "ordinary recipe cannot spend surplus Coal")
	expect(
		not Rules.IsRecipeAllowed(false, "SpaceKnife", "LunarBraceletT1"),
		"fresh participant bypassed personal gate"
	)
	expect(Rules.IsRecipeAllowed(false, "LunarBraceletT1", "LunarBraceletT1"), "first bracelet recipe is locked")
	expect(Rules.IsRecipeAllowed(true, "SpaceKnife", "LunarBraceletT1"), "equipping bracelet did not unlock catalog")
	expect(
		not Rules.IsRecipeAllowed(true, "LunarBraceletT1", "LunarBraceletT1", true),
		"granted bracelet recipe still offered"
	)
	expect(
		not Rules.IsRecipeAllowed(false, "LunarBraceletT1", "LunarBraceletT1", true),
		"granted bracelet recipe offered before the grant"
	)
	expect(Rules.IsRecipeAllowed(false, "SpaceKnife", "LunarBraceletT1", true), "granted mode locked the catalog")
	expect(Rules.TryPurchase(state, "paid-a", 101, "physical-a"), "eligible first purchase rejected")
	expect(not Rules.TryPurchase(state, "paid-a", 202, "duplicate"), "same receipt purchased twice")
	counts = Rules.GetCounts(state)
	expect(counts.outstanding == 1 and counts.unfunded == 2, "paid unredeemed output did not reduce reserve")
	expect(Rules.GetReservedCoal(counts.unacquired, counts.outstanding, 3) == 6, "paid output was reserved twice")
	expect(not Rules.CanRedeem(state, "paid-a", 999, "physical-a"), "nonparticipant redeemed output")
	expect(not Rules.CanRedeem(state, "paid-a", 202, "stale-id"), "stale physical id redeemed output")
	expect(Rules.CanRedeem(state, "paid-a", 202, "physical-a"), "eligible teammate cannot redeem")
	expect(Rules.MarkOutputMissing(state, "paid-a", "physical-a"), "lost physical output not marked missing")
	counts = Rules.GetCounts(state)
	expect(counts.outstanding == 1 and counts.unfunded == 2, "lost output erased paid obligation")
	expect(Rules.GetNextMissingReceiptId(state) == "paid-a", "lost paid output not offered for restoration")
	expect(Rules.BindOutput(state, "paid-a", "physical-restored"), "paid output cannot restore without new purchase")
	expect(not Rules.MarkOutputMissing(state, "paid-a", "physical-a"), "old destruction removed restored binding")
	expect(not Rules.CanRedeem(state, "paid-a", 202, "physical-a"), "old physical output redeemable after restore")
	expect(Rules.CanRedeem(state, "paid-a", 202, "physical-restored"), "restored receipt cannot redeem")
	expect(Rules.RedeemReceipt(state, "paid-a", "physical-restored"), "valid paid receipt rejected")
	expect(Rules.RecordAcquired(state, 202), "successful equip did not acquire bracelet")
	expect(not Rules.RedeemReceipt(state, "paid-a", "physical-restored"), "receipt redeemed twice")
	expect(not Rules.CanRedeem(state, "paid-a", 303, "physical-restored"), "redeemed receipt still eligible")
	counts = Rules.GetCounts(state)
	expect(
		counts.unacquired == 2 and counts.outstanding == 0 and counts.unfunded == 2,
		"redeem did not retire both demand and obligation"
	)
	expect(Rules.TryPurchase(state, "paid-b", 202, "physical-b"), "equipped crafter cannot fund teammate")
	expect(Rules.RemoveParticipant(state, 101), "final departure did not remove participant demand")
	counts = Rules.GetCounts(state)
	expect(
		counts.unacquired == 1 and counts.outstanding == 1 and counts.unfunded == 0,
		"departure destroyed paid obligation"
	)
	expect(not Rules.TryPurchase(state, "excess", 202, "physical-excess"), "fully funded demand allowed extra purchase")
	expect(Rules.MarkOutputMissing(state, "paid-b", "physical-b"), "second missing output not tracked")
	expect(Rules.GetNextMissingReceiptId(state) == "paid-b", "crafter departure cancelled restoration for survivor")
	expect(Rules.RemoveParticipant(state, 303), "final elimination did not remove demand")
	expect(Rules.GetReservedCoal(0, 1, 3) == 0, "surplus paid output created negative reserve")
	expect(Rules.GetNextMissingReceiptId(state) == nil, "no-demand run restored unnecessary output")
	expect(not Rules.RecordAcquired(state, 999), "unknown participant added to fixed roster")

	local solo = Rules.NewState({ 404 })
	expect(Rules.TryPurchase(solo, "solo-paid", 404, "solo-output"), "solo purchase rejected")
	expect(Rules.GetCounts(solo).unacquired == 1, "craft or grab counted as equipment acquisition")
	expect(
		not Rules.TryPurchase(solo, "solo-double", 404, "solo-other"),
		"solo duplicate purchase passed before redemption"
	)
	return { casesTested = tested }
end

return table.freeze(BraceletOnboardingRulesTests)

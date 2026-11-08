--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)

export type TestReport = {
	casesTested: number,
	classesTested: number,
}

local ClassRulesTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[ClassRulesTests] {message}`, 3)
	end
end

local function profile(starDust: number, classes: any?): any
	return {
		Currencies = { StarDust = starDust },
		Classes = classes or ClassRules.NormalizeProfileClasses(nil),
	}
end

function ClassRulesTests.Run(): TestReport
	local casesTested = 0
	local classesTested = 0

	local migrated = ClassRules.NormalizeProfileClasses(nil)
	expect(migrated.Owned.Astronaut == true, "missing state did not grant the default class")
	expect(migrated.Equipped == "Astronaut", "missing state did not equip the default class")
	expect(migrated.Revision == 0, "missing state did not start at revision zero")
	casesTested += 3

	local preserved = ClassRules.NormalizeProfileClasses({
		Owned = {
			Astronaut = false,
			Medic = true,
			FutureSpecialist = true,
			ForgedFalse = false,
		},
		Equipped = "FutureSpecialist",
		Revision = 7.8,
	})
	expect(preserved.Owned.Astronaut == true, "normalization removed the default class")
	expect(preserved.Owned.Medic == true, "normalization removed a configured owned class")
	expect(preserved.Owned.FutureSpecialist == true, "normalization removed a future owned class")
	expect(preserved.Owned.ForgedFalse == nil, "false ownership became ownership")
	expect(preserved.Equipped == "Astronaut", "unknown class remained equipped")
	expect(preserved.Revision == 7, "revision was not normalized to uint32")
	casesTested += 6

	for _, classId in ClassConfig.ORDER do
		expect(ClassRules.IsValidClassId(classId), `{classId} was rejected`)
		local definition = ClassConfig.DEFINITIONS[classId]
		expect(definition ~= nil, `{classId} definition is missing`)
		expect(
			definition ~= nil and definition.startingItems[1] == "RationBar",
			`{classId} does not start with RationBar`
		)
		expect(definition ~= nil and #definition.startingItems == 1, `{classId} has an unexpected class kit item`)
		classesTested += 1
	end
	expect(not ClassRules.IsValidClassId(""), "empty class id was accepted")
	expect(not ClassRules.IsValidClassId("Commander"), "unknown class id was accepted")
	casesTested += 2

	local invalid = profile(500)
	local changed, reason = ClassRules.TryPurchase(invalid, "Commander")
	expect(not changed and reason == ClassRules.MutationResult.InvalidClass, "invalid purchase was accepted")
	expect(invalid.Currencies.StarDust == 500, "invalid purchase changed currency")
	expect(invalid.Classes.Revision == 0, "invalid purchase changed revision")
	casesTested += 3

	local poor = profile(749)
	changed, reason = ClassRules.TryPurchase(poor, "Medic")
	expect(not changed and reason == ClassRules.MutationResult.InsufficientFunds, "unaffordable purchase was accepted")
	expect(poor.Currencies.StarDust == 749 and poor.Classes.Owned.Medic == nil, "failed purchase partially mutated")
	casesTested += 2

	local buyer = profile(1_500)
	changed, reason = ClassRules.TryPurchase(buyer, "Medic")
	expect(changed and reason == ClassRules.MutationResult.Unlocked, "valid purchase was rejected")
	expect(buyer.Currencies.StarDust == 750, "purchase debited the wrong amount")
	expect(buyer.Classes.Owned.Medic == true and buyer.Classes.Revision == 1, "purchase did not atomically unlock")
	local afterPurchaseBalance = buyer.Currencies.StarDust
	changed, reason = ClassRules.TryPurchase(buyer, "Medic")
	expect(not changed and reason == ClassRules.MutationResult.AlreadyOwned, "duplicate purchase was not idempotent")
	expect(
		buyer.Currencies.StarDust == afterPurchaseBalance and buyer.Classes.Revision == 1,
		"duplicate purchase charged or advanced revision"
	)
	casesTested += 5

	local equipper = profile(1_000)
	changed, reason = ClassRules.TryEquip(equipper, "Security")
	expect(not changed and reason == ClassRules.MutationResult.NotOwned, "unowned class equipped")
	expect(equipper.Classes.Equipped == "Astronaut" and equipper.Classes.Revision == 0, "failed equip mutated")
	ClassRules.TryPurchase(equipper, "Security")
	ClassRules.TryEquip(equipper, "Astronaut")
	changed, reason = ClassRules.TryEquip(equipper, "Security")
	expect(changed and reason == ClassRules.MutationResult.Equipped, "owned class did not equip")
	expect(equipper.Classes.Equipped == "Security" and equipper.Classes.Revision == 3, "equip state is incorrect")
	changed, reason = ClassRules.TryEquip(equipper, "Security")
	expect(not changed and reason == ClassRules.MutationResult.AlreadyEquipped, "duplicate equip advanced state")
	expect(equipper.Classes.Revision == 3, "duplicate equip changed revision")
	casesTested += 6

	expect(ClassRules.GetModifier("Prospector", "miningDamageMultiplier") == 1.15, "Prospector mining modifier drifted")
	expect(ClassRules.GetModifier("Commander", "miningDamageMultiplier") == 1, "unknown class was not neutral")
	expect(ClassRules.GetModifier("Medic", "medicHealRadiusStuds") == 10, "Medic radius drifted")
	casesTested += 3

	local ownedIds = ClassRules.GetOwnedClassIds(preserved)
	expect(table.find(ownedIds, "Astronaut") ~= nil, "owned snapshot omitted Astronaut")
	expect(table.find(ownedIds, "Medic") ~= nil, "owned snapshot omitted Medic")
	expect(table.find(ownedIds, "FutureSpecialist") == nil, "owned snapshot exposed a disabled class")
	casesTested += 3

	-- The Pioneer: earned on Daily Rewards' Day 7, never bought or stocked
	-- (docs/specs/lobby-daily-rewards.md).
	expect(ClassRules.IsExclusiveClassId("Pioneer"), "Pioneer is not exclusive")
	expect(not ClassRules.IsShopClassId("Pioneer"), "Pioneer is a shop class")
	expect((ClassConfig.SHOP.STOCK_ODDS :: any).Pioneer == nil, "Pioneer has stock odds")
	expect(ClassRules.GetModifier("Pioneer", "oxygenDrainMultiplier") == 0.85, "Pioneer oxygen modifier drifted")
	expect(ClassRules.GetModifier("Pioneer", "movementSpeedMultiplier") == 1.05, "Pioneer speed modifier drifted")
	expect(ClassRules.GetModifier("Scout", "oxygenDrainMultiplier") == 1, "a shop class changed oxygen drain")
	casesTested += 6

	local earner = profile(5_000)
	changed, reason = ClassRules.TryEquip(earner, "Pioneer")
	expect(not changed and reason == ClassRules.MutationResult.NotOwned, "unowned Pioneer equipped")
	changed, reason = ClassRules.TryShopMutation(earner, "Unlock", "Pioneer", 0, 1_000, false, function()
		return 0
	end, false)
	expect(not changed and reason == ClassRules.MutationResult.InvalidClass, "Pioneer could be bought")
	expect(earner.Currencies.StarDust == 5_000 and earner.Classes.Owned.Pioneer == nil, "refused unlock mutated")
	changed, reason = ClassRules.TryGrant(earner, "Pioneer")
	expect(changed and reason == ClassRules.MutationResult.Unlocked, "Pioneer grant failed")
	expect(
		earner.Classes.Owned.Pioneer == true
			and earner.Classes.Equipped == "Astronaut"
			and earner.Classes.Revision == 1
			and earner.Currencies.StarDust == 5_000,
		"grant must own without equipping, charging or skipping the revision"
	)
	changed, reason = ClassRules.TryGrant(earner, "Pioneer")
	expect(not changed and reason == ClassRules.MutationResult.AlreadyOwned, "duplicate grant succeeded")
	expect(earner.Classes.Revision == 1, "duplicate grant changed revision")
	changed, reason = ClassRules.TryGrant(earner, "Commander")
	expect(not changed and reason == ClassRules.MutationResult.InvalidClass, "unknown class granted")
	changed, reason = ClassRules.TryShopMutation(earner, "Equip", "Pioneer", 1, 1_000, false, function()
		return 0
	end, false)
	expect(changed and reason == ClassRules.MutationResult.Equipped, "owned Pioneer did not equip through the shop")
	expect(ClassRules.GetEquippedClassId(earner.Classes) == "Pioneer", "equipped Pioneer fell back to Recruit")
	expect(ClassRules.GetSnapshot(earner.Classes).equippedClassId == "Pioneer", "snapshot dropped the Pioneer")
	expect(
		ClassRules.NormalizeProfileClasses(earner.Classes).Equipped == "Pioneer",
		"normalising dropped the equipped Pioneer"
	)
	casesTested += 12

	local report: TestReport = table.freeze({
		casesTested = casesTested,
		classesTested = classesTested,
	})
	print(`[ClassRulesTests] Passed {report.casesTested} rule cases across {report.classesTested} classes`)
	return report
end

return table.freeze(ClassRulesTests)

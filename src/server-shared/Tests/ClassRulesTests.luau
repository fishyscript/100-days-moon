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

	local report: TestReport = table.freeze({
		casesTested = casesTested,
		classesTested = classesTested,
	})
	print(`[ClassRulesTests] Passed {report.casesTested} rule cases across {report.classesTested} classes`)
	return report
end

return table.freeze(ClassRulesTests)

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.OpeningLessonRules)
local Tests = {}

function Tests.Run()
	local first, last, nextIndex = Rules.GetSearchBatch(1, 13, 6)
	assert(first == 1 and last == 6 and nextIndex == 7)
	first, last, nextIndex = Rules.GetSearchBatch(nextIndex, 13, 6)
	assert(first == 7 and last == 12 and nextIndex == 13)
	first, last, nextIndex = Rules.GetSearchBatch(nextIndex, 13, 6)
	assert(first == 13 and last == 13 and nextIndex == 1)
	first, last, nextIndex = Rules.GetSearchBatch(13, 2, 6)
	assert(first == 1 and last == 2 and nextIndex == 1)
	assert(Rules.ResolveStep(false, false, false, 0, 3, false) == "MineCoal")
	assert(Rules.ResolveStep(false, false, false, 0, 3, true) == "CollectCoal")
	assert(Rules.ResolveStep(false, false, true, 0, 3, true) == "GrindCoal")
	assert(Rules.ResolveStep(false, false, false, 3, 3, true) == "CraftBracelet")
	assert(Rules.ResolveStep(false, true, false, 0, 3, false) == "EquipBracelet")
	assert(Rules.ResolveStep(true, true, true, 3, 3, true) == nil)
	assert(Rules.ResolveStep(false, false, false, 9, 3, true, 0) == "WaitForBracelet")
	assert(Rules.ResolveStep(false, true, false, 9, 3, true, 0) == "EquipBracelet")
	assert(Rules.ResolveStep(false, false, true, 0, 3, true, 0) == "WaitForBracelet")
	assert(Rules.GetCraftableCount(8, 2, 6, true, false, 2) == 1)
	assert(Rules.GetCraftableCount(6, 2, 6, true, false, 2) == 0)
	assert(Rules.GetCraftableCount(8, 2, 6, false, false, 2) == 4)
	assert(Rules.GetCraftableCount(9, 3, 6, true, true, 2) == 2)
	assert(Rules.GetCraftableCount(9, 3, 0, true, true, 0) == 0)
	assert(Rules.GetCraftableCount(2, 3, 3, true, true, 1) == 0)
	print("[OpeningLessonRulesTests] Passed 19 lesson/card cases")
	return { casesTested = 19 }
end

return table.freeze(Tests)

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.OpeningLessonRules)
local Tests = {}

function Tests.Run(): { casesTested: number }
	assert(
		Rules.ResolveStep(false, false, true, 3, 3, true, 1) == "CraftBracelet",
		"funded coal takes priority over carrying more"
	)
	assert(Rules.GetPendingCoalYield("Coal", 1, 42, 42, true, false) == 1)
	assert(Rules.GetPendingCoalYield("Coal", 2, 42, 42, true, false) == 2)
	assert(Rules.GetPendingCoalYield("Iron", 2, 42, 42, true, false) == 0)
	assert(Rules.GetPendingCoalYield("Coal", 1, 43, 42, true, false) == 0)
	assert(Rules.GetPendingCoalYield("Coal", 1, nil, 42, true, false) == 0)
	assert(Rules.GetPendingCoalYield("Coal", 1, 42, 42, false, false) == 0)
	assert(Rules.GetPendingCoalYield("Coal", 1, 42, 42, true, true) == 0)
	local pending = Rules.GetPendingCoalYield("Coal", 2, 42, 42, true, false)
	assert(Rules.ResolveStep(false, false, false, 1 + pending, 3, true, 1) == "CraftBracelet")
	assert(Rules.ResolveStep(false, false, false, pending, 3, true, 1) == "CollectCoal")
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
	print("[OpeningLessonRulesTests] Passed 29 lesson/card cases")
	return { casesTested = 29 }
end

return table.freeze(Tests)

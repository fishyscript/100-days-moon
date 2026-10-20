--!strict

local OpeningLessonRules = {}

function OpeningLessonRules.GetSearchBatch(nextIndex: number, count: number, budget: number): (number, number, number)
	local first = if nextIndex >= 1 and nextIndex <= count then nextIndex else 1
	local last = math.min(count, first + math.max(1, budget) - 1)
	return first, last, if last < count then last + 1 else 1
end

export type Step = "MineCoal" | "CollectCoal" | "GrindCoal" | "CraftBracelet" | "EquipBracelet" | "WaitForBracelet"

function OpeningLessonRules.GetPendingCoalYield(
	materialId: string,
	yieldCount: number,
	contributorUserId: unknown,
	localUserId: number,
	inWorkspace: boolean,
	processed: boolean
): number
	return if materialId == "Coal"
			and contributorUserId == localUserId
			and inWorkspace
			and not processed
		then yieldCount
		else 0
end

function OpeningLessonRules.ResolveStep(
	acquired: boolean,
	outputAvailable: boolean,
	carryingCoal: boolean,
	sharedCoal: number,
	coalCost: number,
	dropsAvailable: boolean,
	unfundedCount: number?
): Step?
	if acquired then
		return nil
	elseif outputAvailable then
		return "EquipBracelet"
	elseif unfundedCount ~= nil and unfundedCount <= 0 then
		return "WaitForBracelet"
	elseif sharedCoal >= coalCost then
		return "CraftBracelet"
	elseif carryingCoal then
		return "GrindCoal"
	elseif dropsAvailable then
		return "CollectCoal"
	end
	return "MineCoal"
end

function OpeningLessonRules.GetCraftableCount(
	materialCount: number,
	cost: number,
	reservedCoal: number,
	isCoal: boolean,
	isBracelet: boolean,
	unfundedCount: number
): number
	if cost <= 0 or materialCount ~= materialCount or materialCount == math.huge then
		return 0
	end
	local available = if isCoal and not isBracelet then math.max(0, materialCount - reservedCoal) else materialCount
	local count = math.max(0, math.floor(available / cost))
	return if isBracelet then math.min(count, math.max(0, unfundedCount)) else count
end

return table.freeze(OpeningLessonRules)

--!strict

export type Phase = "Blackout" | "CollectPickaxes" | "FirstContact" | "RestoreGenerator" | "NormalRun"
export type RaidResolution = "Retry" | "AdvanceWithReward" | "AdvanceWithoutReward" | "Ignore"
export type Action = "Combat" | "Equip" | "Move" | "StarterPickaxe"

local RunOpeningRules = {}
local PHASE_ORDER: { [string]: number } = {
	Blackout = 1,
	CollectPickaxes = 2,
	FirstContact = 3,
	RestoreGenerator = 4,
	NormalRun = 5,
}

function RunOpeningRules.IsPhase(value: any): boolean
	return type(value) == "string" and PHASE_ORDER[value] ~= nil
end

function RunOpeningRules.IsTransitionAllowed(fromPhase: Phase, toPhase: Phase): boolean
	local from = PHASE_ORDER[fromPhase]
	return from ~= nil and PHASE_ORDER[toPhase] == from + 1
end

function RunOpeningRules.ShouldProtectVitals(phase: Phase): boolean
	return phase == "Blackout" or phase == "CollectPickaxes" or phase == "FirstContact"
end

function RunOpeningRules.CanPerformAction(phase: any, action: Action?): boolean
	-- Unspecified actions are world interactions; First Contact keeps only combat essentials.
	return phase ~= "FirstContact"
		or action == "Combat"
		or action == "Equip"
		or action == "Move"
		or action == "StarterPickaxe"
end

function RunOpeningRules.CanAcceptFuel(phase: any): boolean
	return phase == nil or phase == "RestoreGenerator" or phase == "NormalRun"
end

function RunOpeningRules.ShouldDrainGeneratorFuel(phase: any): boolean
	return phase == nil or phase == "NormalRun"
end

function RunOpeningRules.ShouldConfineToStartupCamp(phase: Phase): boolean
	return phase == "Blackout" or phase == "CollectPickaxes"
end

function RunOpeningRules.ShouldShowDayAndStatus(phase: Phase): boolean
	return phase == "RestoreGenerator" or phase == "NormalRun"
end

-- The pickaxe collection deadline: none until the first claim, then that claim's time plus
-- the collection window, set once. Later claims never move it (QA hotfix 4: one player
-- spam-grabbing must still leave teammates the full window).
function RunOpeningRules.GetCollectionDeadline(
	currentEndsAt: number?,
	hasClaimedPickaxe: boolean,
	now: number,
	collectionSeconds: number
): number?
	if currentEndsAt ~= nil or not hasClaimedPickaxe then
		return currentEndsAt
	end
	return now + collectionSeconds
end

function RunOpeningRules.ShouldBeginFirstContact(
	now: number,
	collectionEndsAt: number,
	missingClaims: number,
	hasClaimedPickaxe: boolean
): boolean
	return hasClaimedPickaxe and (missingClaims <= 0 or now >= collectionEndsAt)
end

function RunOpeningRules.ResolveRaidOutcome(outcome: string, abortCount: number, retryLimit: number): RaidResolution
	if outcome == "Cleared" then
		return "AdvanceWithReward"
	elseif outcome == "Aborted" then
		return if abortCount <= retryLimit then "Retry" else "AdvanceWithoutReward"
	end
	return "Ignore"
end

function RunOpeningRules.GetMissingRequiredFuelCount(
	requiredRaw: number,
	consumedRaw: number,
	corpseRaw: number,
	availableCount: number
): number
	return math.max(0, math.ceil(math.max(0, requiredRaw - consumedRaw) / corpseRaw) - availableCount)
end

function RunOpeningRules.GetRefuelingDrainSeconds(now: number, revealEndsAt: number, interval: number): number
	return math.clamp(now - revealEndsAt, 0, interval)
end

return table.freeze(RunOpeningRules)

--!strict

export type Phase = "Blackout" | "RestoreGenerator" | "Preparation" | "FirstContact" | "NormalRun"
export type RaidResolution = "Retry" | "AdvanceWithReward" | "AdvanceWithoutReward" | "Ignore"

local RunOpeningRules = {}

local PHASE_ORDER: { [Phase]: number } = {
	Blackout = 1,
	RestoreGenerator = 2,
	Preparation = 3,
	FirstContact = 4,
	NormalRun = 5,
}

function RunOpeningRules.IsPhase(value: any): boolean
	return type(value) == "string" and (PHASE_ORDER :: { [string]: number })[value] ~= nil
end

function RunOpeningRules.IsTransitionAllowed(fromPhase: Phase, toPhase: Phase): boolean
	if fromPhase == "Blackout" then
		return toPhase == "RestoreGenerator" or toPhase == "Preparation"
	elseif fromPhase == "RestoreGenerator" then
		return toPhase == "Preparation"
	elseif fromPhase == "Preparation" then
		return toPhase == "FirstContact"
	elseif fromPhase == "FirstContact" then
		return toPhase == "NormalRun"
	end
	return false
end

function RunOpeningRules.ResolveAfterBlackout(generatorReady: boolean): Phase
	return if generatorReady then "Preparation" else "RestoreGenerator"
end

function RunOpeningRules.ShouldProtectVitals(phase: Phase): boolean
	return phase == "Blackout" or phase == "RestoreGenerator" or phase == "Preparation"
end

function RunOpeningRules.ShouldDrainGeneratorFuel(phase: any): boolean
	return phase ~= "Preparation"
end

function RunOpeningRules.CanActivateOxygenReserve(
	phase: any,
	hasEverActivated: boolean,
	shieldActive: boolean,
	alreadyUsed: boolean
): boolean
	return phase == "FirstContact" and hasEverActivated and not shieldActive and not alreadyUsed
end

function RunOpeningRules.ShouldConfineToStartupCamp(phase: Phase): boolean
	return phase == "Blackout" or phase == "RestoreGenerator"
end

function RunOpeningRules.ShouldShowDayAndStatus(phase: Phase): boolean
	return phase == "Preparation" or phase == "FirstContact" or phase == "NormalRun"
end

function RunOpeningRules.GetPreparationTimeline(
	startedAt: number,
	durationSeconds: number,
	fallbackRemainingSeconds: number,
	warningSeconds: number,
	dropLeadSeconds: number
): (number, number, number)
	local warningAt = startedAt + durationSeconds
	local fallbackAt = warningAt - math.min(durationSeconds, fallbackRemainingSeconds)
	local hostilesNotBefore = warningAt + warningSeconds + dropLeadSeconds
	return fallbackAt, warningAt, hostilesNotBefore
end

function RunOpeningRules.ResolveRaidOutcome(outcome: string, abortCount: number, retryLimit: number): RaidResolution
	if outcome == "Cleared" then
		return "AdvanceWithReward"
	elseif outcome == "Aborted" then
		return if abortCount <= retryLimit then "Retry" else "AdvanceWithoutReward"
	end
	return "Ignore"
end

function RunOpeningRules.GetMissingEmergencyCellCount(
	spawnCount: number,
	consumedCount: number,
	liveCount: number
): number
	return math.max(0, spawnCount - math.max(0, consumedCount) - math.max(0, liveCount))
end

return table.freeze(RunOpeningRules)

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type Phase = "Blackout" | "CollectPickaxes" | "RestoreGenerator" | "FirstContact" | "NormalRun"

local PHASES = GameConfig.RUN_OPENING.PHASES

local RunOpeningPresentationRules = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

function RunOpeningPresentationRules.NormalizePhase(value: any): Phase?
	if
		value == PHASES.BLACKOUT
		or value == PHASES.RESTORE_GENERATOR
		or value == PHASES.COLLECT_PICKAXES
		or value == PHASES.FIRST_CONTACT
		or value == PHASES.NORMAL_RUN
	then
		return value :: Phase
	end
	return nil
end

function RunOpeningPresentationRules.IsSnapshotActive(phaseValue: any): boolean
	return RunOpeningPresentationRules.NormalizePhase(phaseValue) ~= nil
end

function RunOpeningPresentationRules.IsSharedOpeningCuePhase(phaseValue: any): boolean
	local phase = RunOpeningPresentationRules.NormalizePhase(phaseValue)
	return phase == PHASES.BLACKOUT
		or phase == PHASES.RESTORE_GENERATOR
		or phase == PHASES.COLLECT_PICKAXES
		or phase == PHASES.FIRST_CONTACT
end

function RunOpeningPresentationRules.ShouldShowOperationalHud(phaseValue: any, startupPowerRestored: boolean): boolean
	local phase = RunOpeningPresentationRules.NormalizePhase(phaseValue)
	if phase == nil then
		return startupPowerRestored
	end
	return phase == PHASES.RESTORE_GENERATOR or phase == PHASES.NORMAL_RUN
end

function RunOpeningPresentationRules.ShouldShowDayCounter(
	phaseValue: any,
	revision: any,
	completedRevision: any,
	completedAt: any,
	now: number,
	currentDay: number
): boolean
	if phaseValue ~= PHASES.NORMAL_RUN then
		return false
	end
	if currentDay > 1 then
		return true
	end
	return isFiniteNumber(revision)
		and revision > 0
		and completedRevision == revision
		and isFiniteNumber(completedAt)
		and now >= completedAt + GameConfig.ONBOARDING_PRESENTATION.DAY_COUNTER_DELAY_SECONDS
end

function RunOpeningPresentationRules.ShouldAnimateDayCounter(revision: any, completedRevision: any): boolean
	return isFiniteNumber(revision) and revision > 0 and completedRevision ~= revision
end

function RunOpeningPresentationRules.ResolveCueText(phaseValue: any, phaseEndsAtValue: any, now: number): string?
	local phase = RunOpeningPresentationRules.NormalizePhase(phaseValue)
	if phase == PHASES.RESTORE_GENERATOR then
		return "RESTORE POWER"
	elseif phase == PHASES.COLLECT_PICKAXES then
		return "COLLECT A PICKAXE"
	elseif phase == PHASES.FIRST_CONTACT then
		return GameConfig.RAIDS.PRESENTATION.FIRST_CONTACT_OBJECTIVE_TEXT
	end
	return nil
end

function RunOpeningPresentationRules.ResolveRaidCueText(
	raidStateValue: any,
	raidNumberValue: any,
	enemiesRemainingValue: any,
	openingPhaseValue: any
): string?
	local states = GameConfig.RAIDS.STATES
	local presentation = GameConfig.RAIDS.PRESENTATION
	if
		raidStateValue == states.DROPPING
		or raidStateValue == states.ACTIVE
		or raidStateValue == states.INTERMISSION
	then
		local enemiesRemaining = if isFiniteNumber(enemiesRemainingValue)
			then math.max(0, math.floor(enemiesRemainingValue :: number))
			else 0
		local suffix = if enemiesRemaining == 1
			then presentation.ENEMY_LEFT_SINGULAR_TEXT
			else presentation.ENEMY_LEFT_PLURAL_TEXT
		local objective = if RunOpeningPresentationRules.NormalizePhase(openingPhaseValue) == PHASES.FIRST_CONTACT
			then presentation.FIRST_CONTACT_OBJECTIVE_TEXT
			else presentation.DEFEND_OBJECTIVE_TEXT
		return `{objective} // {enemiesRemaining} {suffix}`
	elseif
		raidStateValue == states.CLEARED
		and isFiniteNumber(raidNumberValue)
		and (raidNumberValue :: number) > 1
		and RunOpeningPresentationRules.NormalizePhase(openingPhaseValue) ~= PHASES.FIRST_CONTACT
	then
		return presentation.RAID_SURVIVED_TEXT
	end
	return nil
end

return table.freeze(RunOpeningPresentationRules)

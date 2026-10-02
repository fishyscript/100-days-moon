--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)

export type TestReport = {
	casesTested: number,
}

local RunOpeningPresentationRulesTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RunOpeningPresentationRulesTests] {message}`, 3)
	end
end

function RunOpeningPresentationRulesTests.Run(): TestReport
	local phases = GameConfig.RUN_OPENING.PHASES
	expect(not RunOpeningPresentationRules.ShouldShowOperationalHud(phases.BLACKOUT, true), "Blackout showed HUD")
	expect(
		not RunOpeningPresentationRules.ShouldShowOperationalHud(phases.RESTORE_GENERATOR, true),
		"Restore showed HUD"
	)
	expect(RunOpeningPresentationRules.ShouldShowOperationalHud(phases.PREPARATION, false), "Preparation hid HUD")
	expect(RunOpeningPresentationRules.ShouldShowOperationalHud(phases.FIRST_CONTACT, false), "FirstContact hid HUD")
	expect(RunOpeningPresentationRules.ShouldShowOperationalHud(phases.NORMAL_RUN, false), "NormalRun hid HUD")
	expect(RunOpeningPresentationRules.ShouldShowOperationalHud(nil, true), "compatibility fallback was ignored")
	expect(not RunOpeningPresentationRules.ShouldShowOperationalHud(nil, false), "invalid phase bypassed fallback")

	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.RESTORE_GENERATOR, nil, 100) == "RESTORE POWER",
		"Restore cue copy changed"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.PREPARATION, 110.01, 100) == "FIRST CONTACT IN 11",
		"Preparation countdown did not round up"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.PREPARATION, 90, 100) == "FIRST CONTACT IN 0",
		"Preparation countdown became negative"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.FIRST_CONTACT, nil, 100) == "DEFEND THE SHIELD",
		"FirstContact cue copy changed"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.BLACKOUT, nil, 100) == "RESTORE POWER",
		"Blackout did not give the immediate shared objective"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.NORMAL_RUN, nil, 100) == nil,
		"NormalRun retained an opening cue"
	)
	local raidStates = GameConfig.RAIDS.STATES
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.ACTIVE, 1, 1, phases.FIRST_CONTACT)
			== "DEFEND THE SHIELD // 1 ENEMY LEFT",
		"singular raid count copy drifted"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.INTERMISSION, 2, 4, phases.NORMAL_RUN)
			== "DEFEND THE SHIELD // 4 ENEMIES LEFT",
		"plural raid count copy drifted"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.DROPPING, 1, 3, phases.FIRST_CONTACT)
			== "DEFEND THE SHIELD // 3 ENEMIES LEFT",
		"wave deployment dropped the compact raid objective"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.CLEARED, 1, 0, phases.FIRST_CONTACT) == nil,
		"opening raid rendered the normal clear message"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.CLEARED, 1, 0, phases.NORMAL_RUN) == nil,
		"opening raid rendered the normal clear message after the phase advanced"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.CLEARED, 2, 0, phases.NORMAL_RUN) == "RAID SURVIVED",
		"normal raid did not render its compact clear message"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.CINEMATIC, 2, 5, phases.NORMAL_RUN) == nil,
		"cinematic rendered the combat objective"
	)
	for _, notice in
		{
			GameConfig.RUN_OPENING.NOTICES.EMERGENCY_WEAPON_GRANTED,
			GameConfig.RUN_OPENING.NOTICES.EMERGENCY_WEAPON_EXPIRING,
			GameConfig.RUN_OPENING.NOTICES.RECOVERY_COMPLETE,
		}
	do
		expect(#notice <= 52, "compact opening notice copy exceeded the two-line readability budget")
	end

	local report: TestReport = table.freeze({
		casesTested = 23,
	})
	print(`[RunOpeningPresentationRulesTests] Passed {report.casesTested} presentation cases`)
	return report
end

return table.freeze(RunOpeningPresentationRulesTests)

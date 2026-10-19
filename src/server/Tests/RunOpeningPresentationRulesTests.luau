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
	expect(RunOpeningPresentationRules.ShouldAnimateDayCounter(1, nil), "first mount skipped counter reveal")
	expect(not RunOpeningPresentationRules.ShouldAnimateDayCounter(1, 1), "remount replayed completed counter reveal")
	expect(RunOpeningPresentationRules.ShouldAnimateDayCounter(2, 1), "new run inherited old counter completion")
	local phases = GameConfig.RUN_OPENING.PHASES
	expect(not RunOpeningPresentationRules.ShouldShowOperationalHud(phases.BLACKOUT, true), "Blackout showed HUD")
	expect(
		RunOpeningPresentationRules.ShouldShowOperationalHud(phases.RESTORE_GENERATOR, false),
		"Restore hid the post-raid vitals"
	)
	expect(
		not RunOpeningPresentationRules.ShouldShowOperationalHud(phases.COLLECT_PICKAXES, true),
		"Pickaxes showed HUD"
	)
	expect(
		not RunOpeningPresentationRules.ShouldShowOperationalHud(phases.FIRST_CONTACT, true),
		"FirstContact showed HUD"
	)
	expect(RunOpeningPresentationRules.ShouldShowOperationalHud(phases.NORMAL_RUN, false), "NormalRun hid HUD")
	expect(RunOpeningPresentationRules.ShouldShowOperationalHud(nil, true), "compatibility fallback was ignored")
	expect(not RunOpeningPresentationRules.ShouldShowOperationalHud(nil, false), "invalid phase bypassed fallback")
	expect(
		not RunOpeningPresentationRules.ShouldShowDayCounter(phases.NORMAL_RUN, 1, nil, nil, 100, 1),
		"day counter preceded animation"
	)
	expect(
		not RunOpeningPresentationRules.ShouldShowDayCounter(phases.NORMAL_RUN, 2, 1, 90, 100, 1),
		"old completion revealed new run"
	)
	expect(
		not RunOpeningPresentationRules.ShouldShowDayCounter(phases.NORMAL_RUN, 1, 1, 100, 100.99, 1),
		"day counter skipped one-second hold"
	)
	expect(
		RunOpeningPresentationRules.ShouldShowDayCounter(phases.NORMAL_RUN, 1, 1, 100, 101, 1),
		"completed Day1 did not reveal"
	)
	expect(
		not RunOpeningPresentationRules.ShouldShowDayCounter(phases.RESTORE_GENERATOR, 1, 1, 100, 102, 1),
		"day counter revealed before power"
	)
	expect(
		RunOpeningPresentationRules.ShouldShowDayCounter(phases.NORMAL_RUN, 1, nil, nil, 200, 2),
		"late rejoin required obsolete Day1 cue"
	)

	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.RESTORE_GENERATOR, nil, 100) == "RESTORE POWER",
		"Restore cue copy changed"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.COLLECT_PICKAXES, 110.01, 100) == "COLLECT A PICKAXE",
		"Pickaxe objective was missing"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText("Preparation", 90, 100) == nil,
		"Retired preparation phase remained active"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.FIRST_CONTACT, nil, 100) == "FIGHT OFF THE ALIENS",
		"FirstContact cue copy changed"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.BLACKOUT, nil, 100) == nil,
		"Blackout exposed a premature fuel objective"
	)
	expect(
		RunOpeningPresentationRules.ResolveCueText(phases.NORMAL_RUN, nil, 100) == nil,
		"NormalRun retained an opening cue"
	)
	local raidStates = GameConfig.RAIDS.STATES
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.ACTIVE, 1, 1, phases.FIRST_CONTACT)
			== "FIGHT OFF THE ALIENS // 1 ENEMY LEFT",
		"singular raid count copy drifted"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.INTERMISSION, 2, 4, phases.NORMAL_RUN)
			== "DEFEND THE SHIELD // 4 ENEMIES LEFT",
		"plural raid count copy drifted"
	)
	expect(
		RunOpeningPresentationRules.ResolveRaidCueText(raidStates.DROPPING, 1, 3, phases.FIRST_CONTACT)
			== "FIGHT OFF THE ALIENS // 3 ENEMIES LEFT",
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
		casesTested = 32,
	})
	print(`[RunOpeningPresentationRulesTests] Passed {report.casesTested} presentation cases`)
	return report
end

return table.freeze(RunOpeningPresentationRulesTests)

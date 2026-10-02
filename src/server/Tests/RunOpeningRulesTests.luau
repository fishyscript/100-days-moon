--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)

export type TestReport = {
	transitionCasesTested: number,
	presentationCasesTested: number,
	timelineCasesTested: number,
	raidCasesTested: number,
	fuelCasesTested: number,
	survivalCasesTested: number,
}

local RunOpeningRulesTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RunOpeningRulesTests] {message}`, 3)
	end
end

function RunOpeningRulesTests.Run(): TestReport
	local allowedTransitions = {
		{ "Blackout", "RestoreGenerator" },
		{ "Blackout", "Preparation" },
		{ "RestoreGenerator", "Preparation" },
		{ "Preparation", "FirstContact" },
		{ "FirstContact", "NormalRun" },
	}
	for _, transition in allowedTransitions do
		expect(
			RunOpeningRules.IsTransitionAllowed(
				transition[1] :: RunOpeningRules.Phase,
				transition[2] :: RunOpeningRules.Phase
			),
			`legal transition {transition[1]} -> {transition[2]} was rejected`
		)
	end
	local rejectedTransitions = {
		{ "RestoreGenerator", "Blackout" },
		{ "Preparation", "RestoreGenerator" },
		{ "FirstContact", "Preparation" },
		{ "NormalRun", "Blackout" },
		{ "Preparation", "NormalRun" },
	}
	for _, transition in rejectedTransitions do
		expect(
			not RunOpeningRules.IsTransitionAllowed(
				transition[1] :: RunOpeningRules.Phase,
				transition[2] :: RunOpeningRules.Phase
			),
			`illegal transition {transition[1]} -> {transition[2]} passed`
		)
	end
	expect(RunOpeningRules.ResolveAfterBlackout(false) == "RestoreGenerator", "unpowered Blackout skipped Restore")
	expect(RunOpeningRules.ResolveAfterBlackout(true) == "Preparation", "pre-powered Blackout did not catch up")

	for _, phase in { "Blackout", "RestoreGenerator", "Preparation" } do
		expect(RunOpeningRules.ShouldProtectVitals(phase :: RunOpeningRules.Phase), `{phase} did not protect vitals`)
	end
	for _, phase in { "FirstContact", "NormalRun" } do
		expect(not RunOpeningRules.ShouldProtectVitals(phase :: RunOpeningRules.Phase), `{phase} protected vitals`)
	end
	for _, phase in { "Blackout", "RestoreGenerator" } do
		expect(
			RunOpeningRules.ShouldConfineToStartupCamp(phase :: RunOpeningRules.Phase),
			`{phase} did not confine players to the startup camp`
		)
	end
	for _, phase in { "Preparation", "FirstContact", "NormalRun" } do
		expect(
			not RunOpeningRules.ShouldConfineToStartupCamp(phase :: RunOpeningRules.Phase),
			`{phase} retained the startup camp barrier`
		)
	end
	for _, phase in { "Blackout", "RestoreGenerator" } do
		expect(
			not RunOpeningRules.ShouldShowDayAndStatus(phase :: RunOpeningRules.Phase),
			`{phase} showed Day/Status too early`
		)
	end
	for _, phase in { "Preparation", "FirstContact", "NormalRun" } do
		expect(RunOpeningRules.ShouldShowDayAndStatus(phase :: RunOpeningRules.Phase), `{phase} hid Day/Status`)
	end

	local fallbackAt, warningAt, hostilesNotBefore = RunOpeningRules.GetPreparationTimeline(100, 40, 10, 10, 2)
	expect(fallbackAt == 130, "fallback did not occur at T-10")
	expect(warningAt == 140, "Preparation did not end at the warning start")
	expect(hostilesNotBefore == 152, "hostile boundary skipped warning/drop time")
	local clampedFallbackAt = RunOpeningRules.GetPreparationTimeline(100, 3, 10, 0.5, 0.25)
	expect(clampedFallbackAt == 100, "short Preparation fallback was not clamped")
	local opening = GameConfig.RUN_OPENING
	expect(opening.PREPARATION_SECONDS == 60, "beta Preparation must allow 60 usable seconds")
	local configuredFallbackAt, configuredWarningAt, configuredHostilesNotBefore =
		RunOpeningRules.GetPreparationTimeline(
			100,
			opening.PREPARATION_SECONDS,
			opening.FALLBACK_REMAINING_SECONDS,
			GameConfig.RAIDS.WARNING_SECONDS,
			GameConfig.RAIDS.DROP_LEAD_SECONDS
		)
	expect(configuredFallbackAt == 150, "fallback must leave 50 seconds for voluntary preparation")
	expect(configuredWarningAt == 160, "configured Preparation did not end after 60 seconds")
	expect(configuredHostilesNotBefore == 170.25, "configured warning/drop hostile boundary changed")

	expect(not RunOpeningRules.ShouldDrainGeneratorFuel("Preparation"), "preparation consumed combat fuel")
	expect(RunOpeningRules.ShouldDrainGeneratorFuel("FirstContact"), "first fight stopped normal fuel drain")
	expect(RunOpeningRules.ShouldDrainGeneratorFuel("NormalRun"), "normal survival fuel drain was disabled")
	expect(RunOpeningRules.ShouldDrainGeneratorFuel(nil), "missing opening state disabled normal fuel drain")
	expect(RunOpeningRules.CanActivateOxygenReserve("FirstContact", true, false, false), "first collapse lost reserve")
	expect(
		not RunOpeningRules.CanActivateOxygenReserve("FirstContact", true, false, true),
		"repeat collapse refilled reserve"
	)
	expect(
		not RunOpeningRules.CanActivateOxygenReserve("FirstContact", false, false, false),
		"initial blackout spent reserve"
	)
	expect(
		not RunOpeningRules.CanActivateOxygenReserve("FirstContact", true, true, false),
		"powered shield spent reserve"
	)
	expect(
		not RunOpeningRules.CanActivateOxygenReserve("NormalRun", true, false, false),
		"later raid received opening reserve"
	)

	expect(RunOpeningRules.ResolveRaidOutcome("Cleared", 0, 1) == "AdvanceWithReward", "clear lost reward")
	expect(RunOpeningRules.ResolveRaidOutcome("Aborted", 1, 1) == "Retry", "first abort did not retry")
	expect(
		RunOpeningRules.ResolveRaidOutcome("Aborted", 2, 1) == "AdvanceWithoutReward",
		"second abort did not fail open"
	)
	expect(RunOpeningRules.ResolveRaidOutcome("Cancelled", 0, 1) == "Ignore", "cancelled raid advanced opening")

	expect(RunOpeningRules.GetMissingEmergencyCellCount(4, 0, 4) == 0, "full emergency capacity respawned")
	expect(RunOpeningRules.GetMissingEmergencyCellCount(4, 1, 2) == 1, "lost emergency cell was not replaced")
	expect(RunOpeningRules.GetMissingEmergencyCellCount(4, 3, 1) == 0, "consumed cells were replaced")
	expect(RunOpeningRules.GetMissingEmergencyCellCount(4, 0, 0) == 4, "empty opening did not seed four cells")
	local emergencyFuel = opening.EMERGENCY_FUEL
	expect(
		type(emergencyFuel.HIGHLIGHT_NAME) == "string"
			and emergencyFuel.HIGHLIGHT_NAME ~= ""
			and typeof(emergencyFuel.HIGHLIGHT_COLOR) == "Color3"
			and emergencyFuel.HIGHLIGHT_FILL_TRANSPARENCY == 1
			and emergencyFuel.HIGHLIGHT_OUTLINE_TRANSPARENCY == 0,
		"emergency fuel no longer starts with an outline-only highlight"
	)

	local report: TestReport = table.freeze({
		transitionCasesTested = #allowedTransitions + #rejectedTransitions + 2,
		presentationCasesTested = 15,
		timelineCasesTested = 8,
		raidCasesTested = 4,
		fuelCasesTested = 5,
		survivalCasesTested = 9,
	})
	print(
		`[RunOpeningRulesTests] Passed {report.transitionCasesTested} transition cases, {report.presentationCasesTested} presentation cases, {report.timelineCasesTested} timeline cases, {report.raidCasesTested} raid cases, {report.fuelCasesTested} fuel cases, and {report.survivalCasesTested} survival cases`
	)
	return report
end

return table.freeze(RunOpeningRulesTests)

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local OpeningCueArbiter = require(ReplicatedStorage.Shared.Modules.OpeningCueArbiter)

export type TestReport = { casesTested: number }
local OpeningCueArbiterTests = {}

local function input(overrides: { [string]: any }): OpeningCueArbiter.ResolveInput
	local result: any = {
		phase = GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR,
		phaseElapsed = 30,
		firstTime = true,
		helpRequested = true,
		blocked = false,
		carryingFuel = false,
		targetAvailable = true,
		targetInView = true,
		fighterEngaged = false,
		contextTargetInView = false,
	}
	for key, value in overrides do
		result[key] = value
	end
	return result
end

function OpeningCueArbiterTests.Run(): TestReport
	local cases = 0
	local function check(condition: boolean, message: string)
		cases += 1
		assert(condition, `[OpeningCueArbiterTests] {message}`)
	end
	local phases = GameConfig.RUN_OPENING.PHASES
	local scenarios = {
		{ values = {}, id = "RestoreEmergencyFuel", telemetry = "FuelHighlight" },
		{ values = { carryingFuel = true }, id = "RestoreGeneratorIntake", telemetry = "InsertFuel" },
		{ values = { phase = phases.FIRST_CONTACT }, id = "FirstContactAction", telemetry = "WeaponPulse" },
		{
			values = { phase = phases.FIRST_CONTACT, shieldActive = false, fuelBlocked = true },
			id = "RecoveryClearAliens",
			telemetry = "WeaponPulse",
		},
		{
			values = { phase = phases.FIRST_CONTACT, shieldActive = false, fuelBlocked = false },
			id = "RecoveryRefuel",
			telemetry = "InsertFuel",
		},
		{
			values = {
				phase = phases.NORMAL_RUN,
				shieldActive = false,
				openingReserveUsed = true,
				openingRecoveryPending = true,
			},
			id = "RecoveryRefuel",
			telemetry = "InsertFuel",
		},
		{
			values = { phase = phases.NORMAL_RUN, shieldActive = true, oxygenTier = 0, postVictoryHintElapsed = 1 },
			id = "PostVictoryOxygen",
			telemetry = "CraftItem",
		},
		{
			values = { phase = phases.NORMAL_RUN, contextTargetKind = "Ore" },
			id = "ContextOre",
			telemetry = "MineResource",
		},
		{
			values = { phase = phases.NORMAL_RUN, contextTargetKind = "Grinder" },
			id = "ContextGrinder",
			telemetry = "ProcessResource",
		},
		{
			values = { phase = phases.NORMAL_RUN, contextTargetKind = "Fabricator" },
			id = "ContextFabricator",
			telemetry = "CraftItem",
		},
	}
	for _, scenario in scenarios do
		for _, firstTime in { true, false } do
			local values: any = input(scenario.values)
			values.firstTime = firstTime
			values.helpRequested = false
			check(OpeningCueArbiter.Resolve(values) == nil, `{scenario.id} leaked while Guide Me was off`)
			values.helpRequested = nil
			check(OpeningCueArbiter.Resolve(values) == nil, `{scenario.id} treated an unset Guide Me flag as enabled`)
			values.helpRequested = true
			local cue = OpeningCueArbiter.Resolve(values)
			check(cue ~= nil and cue.id == scenario.id, `{scenario.id} did not resume when Guide Me was enabled`)
			values.blocked = true
			check(OpeningCueArbiter.Resolve(values) == nil, `{scenario.id} leaked behind a blocking screen`)
			values.blocked = false
			values.helpRequested = false
			check(OpeningCueArbiter.Resolve(values) == nil, `{scenario.id} remained after disabling Guide Me`)
			if cue ~= nil then
				local telemetry = OpeningCueArbiter.GetTelemetryCueId(cue)
				check(telemetry == scenario.telemetry, `{scenario.id} telemetry drifted`)
				check(
					telemetry ~= nil and GameConfig.ONBOARDING_ANALYTICS.CUE_IDS[telemetry] == true,
					"cue bypassed telemetry whitelist"
				)
			end
		end
	end
	for _, enabled in { true, false } do
		for _, phase in { phases.BLACKOUT, phases.PREPARATION } do
			check(
				OpeningCueArbiter.Resolve(input({ phase = phase, helpRequested = enabled, contextTargetKind = "Ore" }))
					== nil,
				"preparation introduced a mandatory coaching task"
			)
		end
	end
	local carried = OpeningCueArbiter.Resolve(input({ carryingFuel = true, targetInView = false }))
	check(
		carried ~= nil and carried.targetKind == "GeneratorIntake" and carried.targetPresentation == "EdgeChevron",
		"carried fuel did not retarget the intake"
	)
	check(
		OpeningCueArbiter.Resolve(input({ targetAvailable = false })) == nil,
		"restore guidance highlighted missing fuel"
	)
	local clearAliens = OpeningCueArbiter.Resolve(input({
		phase = phases.FIRST_CONTACT,
		shieldActive = false,
		fuelBlocked = true,
		carryingFuel = true,
		fighterEngaged = true,
	}))
	check(
		clearAliens ~= nil and clearAliens.instruction == "CLEAR THE ALIENS" and not clearAliens.pulseInteract,
		"blocked intake prompted the wrong action"
	)
	check(
		OpeningCueArbiter.Resolve(input({ phase = phases.FIRST_CONTACT, phaseElapsed = 0 })) == nil,
		"fighter cue appeared before its action window"
	)
	check(
		OpeningCueArbiter.Resolve(input({ phase = phases.FIRST_CONTACT, fighterEngaged = true })) == nil,
		"fighter cue remained after successful contact"
	)
	check(OpeningCueArbiter.Resolve(input({
		phase = phases.NORMAL_RUN,
		shieldActive = false,
		openingReserveUsed = true,
		openingRecoveryPending = false,
	})) == nil, "later collapse reused opening recovery")
	for _, override: any in
		{
			{ oxygenTier = 1, postVictoryHintElapsed = 1 },
			{ oxygenTier = 0, postVictoryHintElapsed = GameConfig.RUN_OPENING.POST_VICTORY_GUIDANCE_SECONDS },
			{ oxygenTier = 0, postVictoryHintElapsed = -1 },
			{ oxygenTier = 0 },
		}
	do
		override.phase = phases.NORMAL_RUN
		override.shieldActive = true
		check(
			OpeningCueArbiter.Resolve(input(override)) == nil,
			"enabled Guide Me pinned the oxygen hint beyond its window"
		)
	end
	local afterHint = OpeningCueArbiter.Resolve(input({
		phase = phases.NORMAL_RUN,
		shieldActive = true,
		oxygenTier = 0,
		postVictoryHintElapsed = GameConfig.RUN_OPENING.POST_VICTORY_GUIDANCE_SECONDS,
		contextTargetKind = "Ore",
	}))
	check(afterHint ~= nil and afterHint.id == "ContextOre", "expired oxygen hint blocked contextual help")
	local visibleContext = OpeningCueArbiter.Resolve(
		input({ phase = phases.NORMAL_RUN, contextTargetKind = "Grinder", contextTargetInView = true })
	)
	check(
		visibleContext ~= nil and visibleContext.targetPresentation == "Highlight",
		"visible contextual target did not use one highlight"
	)
	for _, reason in { "Shown", "Resolved", "Escalated", "HelpRequested" } do
		check(GameConfig.ONBOARDING_ANALYTICS.CUE_REASONS[reason] == true, `missing telemetry reason {reason}`)
	end
	local forbidden =
		{ "camera", "swipe", "joystick", "wasd", "look", "movement", "knife", "iron", "fabricator occupied" }
	for _, copy in OpeningCueArbiter.GetPlayerFacingCopy() do
		for _, term in forbidden do
			check(string.find(string.lower(copy), term, 1, true) == nil, `copy retained removed coaching: {term}`)
		end
	end
	local report: TestReport = table.freeze({ casesTested = cases })
	print(`[OpeningCueArbiterTests] Passed {report.casesTested} adaptive-cue cases`)
	return report
end

return table.freeze(OpeningCueArbiterTests)

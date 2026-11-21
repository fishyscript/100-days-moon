--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local OpeningCueArbiter = require(ReplicatedStorage.Shared.Modules.OpeningCueArbiter)
local OpeningLessonRules = require(ReplicatedStorage.Shared.Modules.OpeningLessonRules)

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
		pickaxeClaimed = true,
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
	local fuel = OpeningCueArbiter.Resolve(input({}))
	check(
		fuel ~= nil and fuel.instruction == "CARRY ALIEN BODY TO GENERATOR",
		"fuel cue did not name the alien body and its destination"
	)
	local coalCost = GameConfig.BRACELET_ONBOARDING.COAL_COST
	local previousInstruction: string? = nil
	for deposited = 0, coalCost - 1 do
		local step = OpeningLessonRules.ResolveStep(false, false, false, deposited, coalCost, true, 1)
		local coalInput = input({ phase = phases.NORMAL_RUN, braceletStep = step, braceletCoal = deposited })
		local coalCue = OpeningCueArbiter.Resolve(coalInput)
		check(
			coalCue ~= nil and coalCue.instruction == `COAL {deposited}/{coalCost} - PICK UP LOOSE PIECES`,
			"loose Coal cue did not reflect the refined balance after a partial deposit"
		)
		check(
			coalCue ~= nil and coalCue.instruction ~= previousInstruction,
			"accepted Coal deposit repeated the previous count"
		)
		previousInstruction = if coalCue ~= nil then coalCue.instruction else nil
		coalInput.braceletStep = OpeningLessonRules.ResolveStep(false, false, true, deposited, coalCost, true, 1)
		local grindCue = OpeningCueArbiter.Resolve(coalInput)
		check(
			grindCue ~= nil and grindCue.instruction == `COAL {deposited}/{coalCost} - TAKE COAL TO GRINDER`,
			"carried Coal cue lost progress toward the same lesson requirement"
		)
	end
	local funded = OpeningCueArbiter.Resolve(input({
		phase = phases.NORMAL_RUN,
		braceletStep = OpeningLessonRules.ResolveStep(false, false, false, coalCost, coalCost, true, 1),
		braceletCoal = coalCost,
	}))
	check(
		funded ~= nil
			and funded.id == "BraceletCraftBracelet"
			and funded.instruction == "CRAFT A TIER 1 STORAGE BRACELET",
		"fully funded bracelet did not retain its existing craft cue"
	)
	local scenarios = {
		{ values = {}, id = "RestoreEmergencyFuel", telemetry = "FuelHighlight" },
		{ values = { carryingFuel = true }, id = "RestoreGeneratorIntake", telemetry = "InsertFuel" },
		{
			values = { phase = phases.COLLECT_PICKAXES, pickaxeClaimed = false },
			id = "CollectPickaxe",
			telemetry = "WeaponPulse",
		},
		{
			values = { phase = phases.FIRST_CONTACT, shieldActive = false },
			id = "FirstContactAction",
			telemetry = "WeaponPulse",
		},
		{
			values = { phase = phases.NORMAL_RUN, braceletStep = "MineCoal" },
			id = "BraceletMineCoal",
			telemetry = "MineResource",
		},
		{
			values = { phase = phases.NORMAL_RUN, braceletStep = "CollectCoal" },
			id = "BraceletCollectCoal",
			telemetry = "FuelHighlight",
		},
		{
			values = { phase = phases.NORMAL_RUN, braceletStep = "GrindCoal" },
			id = "BraceletGrindCoal",
			telemetry = "ProcessResource",
		},
		{
			values = { phase = phases.NORMAL_RUN, braceletStep = "CraftBracelet" },
			id = "BraceletCraftBracelet",
			telemetry = "CraftItem",
		},
		{
			values = { phase = phases.NORMAL_RUN, braceletStep = "EquipBracelet" },
			id = "BraceletEquipBracelet",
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
		for _, phase in { phases.BLACKOUT, "Preparation" } do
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
	check(clearAliens == nil, "obsolete fuel-recovery task interrupted invincible FirstContact")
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
	for _, step in { "MineCoal", "CollectCoal", "GrindCoal", "CraftBracelet", "EquipBracelet" } do
		check(
			OpeningCueArbiter.Resolve(input({ phase = phases.NORMAL_RUN, braceletStep = step, oxygenUrgent = true }))
				== nil,
			"oxygen did not interrupt bracelet coaching"
		)
		check(
			OpeningCueArbiter.Resolve(input({ phase = phases.NORMAL_RUN, braceletStep = step, raidThreat = true }))
				== nil,
			"raid did not interrupt bracelet coaching"
		)
	end
	for _, carryingFuel in { false, true } do
		local urgentRestore = OpeningCueArbiter.Resolve(input({
			phase = phases.RESTORE_GENERATOR,
			carryingFuel = carryingFuel,
			pickaxeClaimed = false,
			oxygenUrgent = true,
		}))
		check(
			urgentRestore ~= nil and urgentRestore.targetKind == (if carryingFuel then "GeneratorIntake" else "Fuel"),
			"urgent oxygen hid the fuel action needed to restore breathable shelter"
		)
	end
	for _, phase in { phases.FIRST_CONTACT, phases.NORMAL_RUN } do
		local unclaimed = OpeningCueArbiter.Resolve(input({
			phase = phase,
			pickaxeClaimed = false,
			braceletStep = "MineCoal",
		}))
		check(
			unclaimed ~= nil and unclaimed.targetKind == "Pickaxe" and unclaimed.targetPresentation == "Highlight",
			"an unclaimed starter pickaxe stopped guiding after collection expired"
		)
	end
	local grinder = OpeningCueArbiter.Resolve(
		input({ phase = phases.NORMAL_RUN, braceletStep = "GrindCoal", targetInView = false })
	)
	check(grinder ~= nil and grinder.targetPresentation == "EdgeChevron", "offscreen grinder had no arrow")
	local drops = OpeningCueArbiter.Resolve(
		input({ phase = phases.NORMAL_RUN, braceletStep = "CollectCoal", targetInView = false })
	)
	check(drops ~= nil and drops.targetPresentation == "Highlight", "individual coal drops lost their highlights")
	local claimed = OpeningCueArbiter.Resolve(input({ phase = phases.COLLECT_PICKAXES, pickaxeClaimed = true }))
	check(
		claimed ~= nil and claimed.targetPresentation == "None" and not claimed.pulseInteract,
		"claimed pickaxe stayed highlighted"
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
	-- Goal line (tutorial overhaul Part 3): after the bracelet and lessons, below both, above
	-- the station hints; gone in a raid; kept without marks through low oxygen.
	local goalInput = input({
		phase = phases.NORMAL_RUN,
		goalId = "GeneratorLevel3",
		goalTargetKind = "Ore",
		contextTargetKind = "Grinder",
	})
	local goalCue = OpeningCueArbiter.Resolve(goalInput)
	check(goalCue ~= nil and goalCue.id == "GoalGeneratorLevel3", "the goal cue outranks the station hints")
	check(goalCue ~= nil and goalCue.instruction ~= nil, "the goal cue carries an instruction for its pill")
	check(goalCue ~= nil and goalCue.targetPresentation == "Highlight", "a goal with a target in view highlights it")
	check(goalCue ~= nil and not goalCue.pulseInteract, "the goal line never pulses the action button")
	goalInput.targetInView = false
	local offscreenGoal = OpeningCueArbiter.Resolve(goalInput)
	check(
		offscreenGoal ~= nil and offscreenGoal.targetPresentation == "EdgeChevron",
		"an offscreen goal target gets the chevron"
	)
	goalInput.targetInView = true
	goalInput.goalTargetKind = nil
	local plainGoal = OpeningCueArbiter.Resolve(goalInput)
	check(plainGoal ~= nil and plainGoal.targetPresentation == "None", "a goal without a target shows no marks")
	goalInput.goalTargetKind = "Ore"
	goalInput.lessonStep = "OxygenCapacity"
	local lessonFirst = OpeningCueArbiter.Resolve(goalInput)
	check(lessonFirst ~= nil and lessonFirst.id == "LessonOxygenCapacity", "a lesson outranks the goal line")
	goalInput.lessonStep = nil
	goalInput.braceletStep = "MineCoal"
	local braceletFirst = OpeningCueArbiter.Resolve(goalInput)
	check(braceletFirst ~= nil and braceletFirst.id == "BraceletMineCoal", "the bracelet steps outrank the goal line")
	goalInput.braceletStep = nil
	goalInput.raidThreat = true
	check(OpeningCueArbiter.Resolve(goalInput) == nil, "a raid hides the goal line")
	goalInput.raidThreat = false
	goalInput.oxygenUrgent = true
	local oxygenGoal = OpeningCueArbiter.Resolve(goalInput)
	check(
		oxygenGoal ~= nil and oxygenGoal.id == "GoalGeneratorLevel3" and oxygenGoal.targetPresentation == "None",
		"low oxygen keeps the goal line up without marks"
	)
	goalInput.goalId = nil
	check(OpeningCueArbiter.Resolve(goalInput) == nil, "low oxygen still hides every other cue")
	goalInput.oxygenUrgent = false
	goalInput.goalId = "GeneratorLevel3"
	goalInput.helpRequested = false
	check(OpeningCueArbiter.Resolve(goalInput) == nil, "Guide Me off hides the goal line")
	-- The rescue lesson: the astronaut first, then wherever the carry step says.
	local rescueInput =
		input({ phase = phases.NORMAL_RUN, lessonStep = "RescueAstronaut", contextTargetKind = "Grinder" })
	local rescueCue = OpeningCueArbiter.Resolve(rescueInput)
	check(
		rescueCue ~= nil and rescueCue.id == "LessonRescueAstronaut" and rescueCue.targetKind == "Astronaut",
		"the rescue lesson points at the astronaut"
	)
	check(rescueCue ~= nil and rescueCue.instruction ~= nil, "the rescue lesson has its instruction")
	rescueInput.lessonStep = "ReturnAstronaut"
	local carryCue = OpeningCueArbiter.Resolve(rescueInput)
	check(
		carryCue ~= nil and carryCue.id == "LessonReturnAstronaut" and carryCue.targetKind == "GeneratorIntake",
		"carrying it home points at the generator"
	)
	rescueInput.lessonTargetKind = "Astronaut"
	local pickUpCue = OpeningCueArbiter.Resolve(rescueInput)
	check(
		pickUpCue ~= nil and pickUpCue.id == "LessonReturnAstronaut" and pickUpCue.targetKind == "Astronaut",
		"an astronaut lying free is the carry step's target"
	)
	rescueInput.targetAvailable = false
	local noTargetCue = OpeningCueArbiter.Resolve(rescueInput)
	check(noTargetCue ~= nil and noTargetCue.targetPresentation == "None", "no astronaut in sight, no marks")
	local raidStates = GameConfig.RAIDS.STATES
	for _, state in
		{ raidStates.CINEMATIC, raidStates.WARNING, raidStates.DROPPING, raidStates.ACTIVE, raidStates.INTERMISSION }
	do
		check(OpeningCueArbiter.IsRaidThreat(state), `{state} counts as a raid threat`)
	end
	local notThreats: { any } = { raidStates.IDLE, raidStates.CLEARED, raidStates.ABORTED, 3 }
	for _, state in notThreats do
		check(not OpeningCueArbiter.IsRaidThreat(state), `{tostring(state)} is not a raid threat`)
	end
	check(not OpeningCueArbiter.IsRaidThreat(nil), "no raid state is not a raid threat")
	local goalInRaid = OpeningCueArbiter.Resolve(input({
		phase = phases.NORMAL_RUN,
		goalId = "GeneratorLevel",
		raidThreat = OpeningCueArbiter.IsRaidThreat(raidStates.WARNING),
	}))
	check(goalInRaid == nil, "the goal line hides from the raid warning on")
	local report: TestReport = table.freeze({ casesTested = cases })
	print(`[OpeningCueArbiterTests] Passed {report.casesTested} adaptive-cue cases`)
	return report
end

return table.freeze(OpeningCueArbiterTests)

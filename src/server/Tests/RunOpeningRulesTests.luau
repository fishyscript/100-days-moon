--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local Tests = {}
function Tests.Run()
	local checks = 0
	local function expect(ok: boolean, message: string)
		assert(ok, message)
		checks += 1
	end
	expect(
		GameConfig.ONBOARDING_ANALYTICS.OPENING_VERSION == GameConfig.RUN_OPENING.VERSION,
		"analytics opening version mismatch"
	)
	expect(
		GameConfig.ONBOARDING_ANALYTICS.ONBOARDING_STEPS.FirstContactStarted.step
			< GameConfig.ONBOARDING_ANALYTICS.ONBOARDING_STEPS.RestoredPower.step,
		"analytics expects power before first contact"
	)
	expect(
		GameConfig.ONBOARDING_ANALYTICS.ONBOARDING_STEPS.CraftedBracelet ~= nil,
		"personal bracelet craft is missing from funnel"
	)
	local phases = { "Blackout", "CollectPickaxes", "FirstContact", "RestoreGenerator", "NormalRun" }
	for _, phase in phases do
		expect(Rules.CanPerformAction(phase) == (phase ~= "FirstContact"), `world actions during {phase}`)
		for _, action in { "Combat", "Equip", "Move", "StarterPickaxe" } do
			expect(Rules.CanPerformAction(phase, action :: any), `{action} must remain available during {phase}`)
		end
	end
	expect(Rules.CanPerformAction(nil), "uninitialized opening must preserve existing action behavior")
	for index, phase in phases do
		expect(Rules.IsPhase(phase), `unknown phase {phase}`)
		for nextIndex, nextPhase in phases do
			expect(
				Rules.IsTransitionAllowed(phase :: any, nextPhase :: any) == (nextIndex == index + 1),
				`incorrect transition {phase} -> {nextPhase}`
			)
		end
		expect(Rules.ShouldProtectVitals(phase :: any) == (index <= 3), `wrong protection for {phase}`)
		expect(Rules.ShouldShowDayAndStatus(phase :: any) == (index >= 4), `wrong visibility for {phase}`)
	end
	for _, case in
		{
			{ phase = "Blackout", confined = true },
			{ phase = "CollectPickaxes", confined = true },
			{ phase = "FirstContact", confined = false },
			{ phase = "RestoreGenerator", confined = false },
			{ phase = "NormalRun", confined = false },
		}
	do
		expect(
			Rules.ShouldConfineToStartupCamp(case.phase :: any) == case.confined,
			`startup confinement blocks raid or corpse access during {case.phase}`
		)
	end
	expect(not Rules.IsPhase("Preparation"), "retired Preparation remained valid")
	expect(Rules.GetCollectionDeadline(nil, false, 100, 30) == nil, "no deadline before the first claim")
	expect(Rules.GetCollectionDeadline(nil, true, 100, 30) == 130, "the first claim starts the window")
	expect(Rules.GetCollectionDeadline(130, true, 125, 30) == 130, "later claims don't move the deadline")
	expect(not Rules.ShouldBeginFirstContact(10000, math.huge, 1, false), "no deadline never expires")
	expect(Rules.ShouldBeginFirstContact(100, 130, 0, true), "all claims should skip remaining collection time")
	expect(not Rules.ShouldBeginFirstContact(129, 130, 1, true), "missing claim skipped collection")
	expect(Rules.ShouldBeginFirstContact(130, 130, 1, true), "armed crew did not advance at the deadline")
	expect(not Rules.ShouldBeginFirstContact(130, 130, 1, false), "deadline bypassed the first pickup")
	expect(not Rules.ShouldBeginFirstContact(1000, 130, 1, false), "idle crew started a raid without a pickup")
	expect(not Rules.ShouldBeginFirstContact(100, 130, 0, false), "no eligible claims was mistaken for a pickup")
	expect(not Rules.ShouldBeginFirstContact(1000, 130, 0, false), "expired empty crew started a raid")
	expect(Rules.ResolveRaidOutcome("Cleared", 0, 1) == "AdvanceWithReward", "clear lost reward")
	expect(Rules.ResolveRaidOutcome("Aborted", 1, 1) == "Retry", "first abort did not retry")
	expect(Rules.ResolveRaidOutcome("Aborted", 2, 1) == "AdvanceWithoutReward", "second abort deadlocked")
	expect(Rules.GetMissingRequiredFuelCount(50, 0, 20, 2) == 1, "three corpses must cover startup")
	expect(Rules.GetMissingRequiredFuelCount(50, 20, 20, 1) == 1, "lost unconsumed corpse not replaced")
	expect(Rules.GetMissingRequiredFuelCount(50, 40, 20, 1) == 0, "consumed identities were duplicated")
	expect(Rules.GetMissingRequiredFuelCount(50, 60, 20, 0) == 0, "fully consumed fuel was replaced")
	expect(
		Rules.GetRefuelingDrainSeconds(100.8, 100.5, 0.5) > 0.29
			and Rules.GetRefuelingDrainSeconds(100.8, 100.5, 0.5) < 0.31,
		"reveal grace overcharged drain"
	)
	expect(Rules.GetRefuelingDrainSeconds(100.4, 100.5, 0.5) == 0, "oxygen drained before reveal")
	expect(GameConfig.RUN_OPENING.BLACKOUT_SECONDS == 1, "blackout timing changed")
	expect(GameConfig.RUN_OPENING.PICKAXES.COLLECTION_SECONDS == 30, "collection deadline changed")
	expect(GameConfig.RUN_OPENING.REFUELING.STARTING_OXYGEN == 20, "post combat oxygen seed changed")
	expect(GameConfig.RUN_OPENING.REFUELING.DRAIN_PER_SECOND == 1, "refueling drain changed")
	expect(GameConfig.OXYGEN.SUFFOCATION_DAMAGE_PER_SECOND == 5, "suffocation must be globally 5 HP/s")
	print(`[RunOpeningRulesTests] Passed {checks} cases`)
	return { casesTested = checks }
end
return table.freeze(Tests)

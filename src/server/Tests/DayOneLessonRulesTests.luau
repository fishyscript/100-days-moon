--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.DayOneLessonRules)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local LESSONS = TUTORIAL.DAY_ONE_LESSONS
local Tests = {}

type Observation = Rules.Observation

local function observation(overrides: { [string]: any }?): Observation
	local value: { [string]: any } = {
		storedCount = 0,
		minedCount = 0,
		carryingOre = false,
		deliveries = 0,
		generatorLevel = 1,
		insideShield = true,
		shieldActive = true,
		oxygenTier = 0,
		raidWarning = false,
		tutorialRescued = false,
		tutorialAstronaut = true,
		astronautFreed = false,
	}
	if overrides ~= nil then
		for key, override in overrides do
			value[key] = override
		end
	end
	return value :: any
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end

	-- The save bit sits above every observation bit and survives observation and migration.
	check(bit32.band(TUTORIAL.DAY_ONE_LESSONS_DONE_BIT, TUTORIAL.OBSERVED_ALL_MASK) == 0, "the lessons bit is free")
	check(
		bit32.band(TUTORIAL.SAVED_OBSERVED_MASK, TUTORIAL.DAY_ONE_LESSONS_DONE_BIT) ~= 0,
		"the saved mask keeps the lessons bit"
	)
	local doneMask, changed = TutorialRules.RecordDayOneLessonsDone(5)
	check(changed and TutorialRules.IsDayOneLessonsDone(doneMask), "recording sets the lessons bit")
	local again, changedAgain = TutorialRules.RecordDayOneLessonsDone(doneMask)
	check(not changedAgain and again == doneMask, "recording twice changes nothing")
	local observedMask = TutorialRules.RecordObserved(doneMask, "OpenFabricator")
	check(TutorialRules.IsDayOneLessonsDone(observedMask), "a new observation keeps the lessons bit")
	local migrated = TutorialRules.MigratePersistedRecord(TUTORIAL.VERSION, "Active", 0, doneMask, false)
	check(TutorialRules.IsDayOneLessonsDone(migrated.ObservedMask), "loading a profile keeps the lessons bit")
	local terminalV2 = TutorialRules.MigratePersistedRecord(TUTORIAL.V2_VERSION, "Completed", 7, 0, false)
	check(not TutorialRules.IsDayOneLessonsDone(terminalV2.ObservedMask), "old finished profiles still see the lessons")
	check(TutorialRules.CanCompleteDayOneLessons(true, 2, 1, true), "the server accepts finished lessons")
	check(not TutorialRules.CanCompleteDayOneLessons(false, 2, 1, true), "the server needs the bracelet")
	check(not TutorialRules.CanCompleteDayOneLessons(true, 1, 1, true), "the server needs generator level 2")
	check(not TutorialRules.CanCompleteDayOneLessons(true, 2, 0, true), "the server needs an oxygen upgrade")
	check(not TutorialRules.CanCompleteDayOneLessons(true, 0 / 0, 1, true), "a NaN level is refused")
	check(not TutorialRules.CanCompleteDayOneLessons(true, 2, 1, false), "the server needs the rescue")
	check(TutorialRules.IsFullGuidance(0) and TutorialRules.IsFullGuidance(1), "first two runs get full guidance")
	check(not TutorialRules.IsFullGuidance(TUTORIAL.FULL_GUIDANCE_RUNS), "later runs are quiet")
	check(TutorialRules.IsFullGuidance(0 / 0), "an unknown count gets guidance")

	-- The runs counter: two bits above the lessons bit, counted at each run start, capped.
	local runsField = bit32.replace(0, 3, TUTORIAL.RUNS_STARTED_FIRST_BIT, TUTORIAL.RUNS_STARTED_BIT_WIDTH)
	check(
		bit32.band(runsField, bit32.bor(TUTORIAL.OBSERVED_ALL_MASK, TUTORIAL.DAY_ONE_LESSONS_DONE_BIT)) == 0,
		"the run bits are free"
	)
	check(bit32.band(TUTORIAL.SAVED_OBSERVED_MASK, runsField) == runsField, "the saved mask keeps the run bits")
	check(3 > TUTORIAL.FULL_GUIDANCE_RUNS, "the two bits hold the cap")
	local mask, prior = TutorialRules.RecordRunStarted(TUTORIAL.DAY_ONE_LESSONS_DONE_BIT + 5, 0)
	check(prior == 0 and TutorialRules.GetRunsStarted(mask) == 1, "the first run counts as one")
	check(TutorialRules.IsDayOneLessonsDone(mask) and bit32.band(mask, 5) == 5, "counting keeps the other bits")
	mask, prior = TutorialRules.RecordRunStarted(mask, 0)
	check(prior == 1 and TutorialRules.GetRunsStarted(mask) == 2, "the second run")
	check(TutorialRules.IsFullGuidance(prior), "the second run still gets full guidance")
	mask, prior = TutorialRules.RecordRunStarted(mask, 0)
	check(prior == 2 and TutorialRules.GetRunsStarted(mask) == 2, "the count stops at the cap")
	check(not TutorialRules.IsFullGuidance(prior), "the third run is quiet")
	local legacyMask, legacyPrior = TutorialRules.RecordRunStarted(0, 7)
	check(
		legacyPrior == 2 and TutorialRules.GetRunsStarted(legacyMask) == 2,
		"settled runs set the floor for old profiles"
	)
	local _, oneRunPrior = TutorialRules.RecordRunStarted(0, 1)
	check(oneRunPrior == 1, "one settled run counts as one prior run")
	local _, nanPrior = TutorialRules.RecordRunStarted(0, 0 / 0)
	check(nanPrior == 0, "a NaN settled count is ignored")
	local loadedRuns = TutorialRules.MigratePersistedRecord(TUTORIAL.VERSION, "Active", 0, mask, false)
	check(TutorialRules.GetRunsStarted(loadedRuns.ObservedMask) == 2, "loading a profile keeps the run count")

	-- A full pass, one lesson at a time.
	local now = 100
	local state = Rules.Start(observation({ minedCount = 2 }), now)
	check(Rules.GetLesson(state) == "MineOre" and Rules.GetCardStep(state, now) == "MineOre", "starts at mine ore")
	local payoff
	state, payoff = Rules.Step(state, observation({ minedCount = 2 }), false, now)
	check(payoff == nil and Rules.GetLesson(state) == "MineOre", "pieces already on the ground aren't mining")
	state, payoff = Rules.Step(state, observation({ minedCount = 3 }), false, now)
	check(payoff == "MineOre" and Rules.GetLesson(state) == "PickUpOre", "a new piece from your swing pays off")
	check(Rules.GetCardStep(state, now) == nil, "a short gap after the done mark")
	now += LESSONS.QUICK_PAYOFF_SECONDS
	check(LESSONS.QUICK_PAYOFF_SECONDS < LESSONS.QUIET_PAYOFF_SECONDS, "the quick steps wait less than a quiet payoff")
	check(Rules.GetCardStep(state, now) == "PickUpOre", "then the pick-up card")
	state, payoff = Rules.Step(state, observation({ minedCount = 3 }), false, now)
	check(payoff == nil, "nothing in hand yet")
	state, payoff = Rules.Step(state, observation({ minedCount = 2, carryingOre = true }), false, now)
	check(payoff == "PickUpOre" and Rules.GetLesson(state) == "StoreOre", "carrying a piece pays off")
	now += LESSONS.QUICK_PAYOFF_SECONDS
	check(Rules.GetCardStep(state, now) == "StoreOre", "then the store card")
	state, payoff = Rules.Step(state, observation({ storedCount = 1 }), true, now)
	check(payoff == nil and state.payoff == "StoreOre", "a paused payoff waits")
	check(Rules.GetCardStep(state, now) == "StoreOre", "the card stays while its payoff waits")
	state, payoff = Rules.Step(state, observation({ storedCount = 1 }), false, now)
	check(payoff == "StoreOre" and Rules.GetLesson(state) == "FuelGenerator", "one store pays off, then fuel")
	check(Rules.GetCardStep(state, now) == nil, "no card while the payoff is read")
	state, payoff = Rules.Step(state, observation({ storedCount = 2, deliveries = 1 }), false, now + 1)
	check(payoff == nil, "a delivery during the payoff gap doesn't count")
	now += LESSONS.PAYOFF_SECONDS
	check(Rules.GetCardStep(state, now) == "FuelGenerator", "the fuel card shows after the gap")
	state, payoff = Rules.Step(state, observation({ deliveries = 1 }), false, now)
	check(payoff == nil, "no new delivery yet")
	state, payoff = Rules.Step(state, observation({ deliveries = 2 }), false, now)
	check(payoff == "FuelGenerator" and Rules.GetLesson(state) == "OxygenCapacity", "a delivery (anyone's) pays off")
	now += LESSONS.PAYOFF_SECONDS
	state, payoff = Rules.Step(state, observation({ deliveries = 2 }), false, now)
	check(payoff == nil and Rules.GetLesson(state) == "OxygenCapacity", "the oxygen card waits for the tank")
	state, payoff = Rules.Step(state, observation({ deliveries = 2, oxygenTier = 1 }), false, now)
	check(payoff == "OxygenCapacity" and Rules.GetLesson(state) == "DomeAir", "the oxygen upgrade pays off, then air")
	now += LESSONS.PAYOFF_SECONDS
	check(Rules.GetCardStep(state, now) == "LeaveShield", "the dome lesson starts with stepping outside")
	local function withTank(overrides: { [string]: any }): Observation
		local merged: { [string]: any } = { oxygenTier = 1 }
		for key, value in overrides do
			merged[key] = value
		end
		return observation(merged)
	end
	state, payoff = Rules.Step(state, withTank({ deliveries = 2, insideShield = true }), false, now)
	check(payoff == nil, "still inside")
	state, payoff =
		Rules.Step(state, withTank({ deliveries = 2, insideShield = false, shieldActive = false }), false, now)
	check(payoff == nil and Rules.GetCardStep(state, now) == "LeaveShield", "a collapsed shield isn't stepping outside")
	state, payoff = Rules.Step(state, withTank({ deliveries = 2, insideShield = false }), true, now)
	check(payoff == nil and Rules.GetCardStep(state, now) == "LeaveShield", "outside while paused keeps the card")
	state, payoff = Rules.Step(state, withTank({ deliveries = 2, insideShield = false }), false, now)
	check(payoff == "DomeAirOutside" and Rules.GetLesson(state) == "DomeAir", "stepping out pays off its half")
	now += LESSONS.PAYOFF_SECONDS
	check(Rules.GetCardStep(state, now) == "ReturnShield", "then the card asks to come back")
	state, payoff = Rules.Step(state, withTank({ deliveries = 2, insideShield = true }), false, now)
	check(payoff == "DomeAirInside" and Rules.GetLesson(state) == "GeneratorLevel", "coming back finishes it")
	now += LESSONS.PAYOFF_SECONDS
	state, payoff = Rules.Step(state, withTank({ deliveries = 3, generatorLevel = 2 }), false, now)
	check(payoff == "GeneratorLevel" and Rules.GetLesson(state) == "RescueAstronaut", "level 2 pays off, then rescue")
	now += LESSONS.PAYOFF_SECONDS
	-- The rescue lesson: find and free the astronaut, then carry it inside the shield.
	local rescueBase = { deliveries = 3, generatorLevel = 2, oxygenTier = 1 }
	local function rescueObservation(overrides: { [string]: any }): Observation
		local merged = table.clone(rescueBase)
		for key, value in overrides do
			merged[key] = value
		end
		return observation(merged)
	end
	check(Rules.GetCardStep(state, now) == "RescueAstronaut", "the rescue card asks to rescue the astronaut")
	state, payoff = Rules.Step(state, rescueObservation({}), false, now)
	check(payoff == nil and Rules.GetCardStep(state, now) == "RescueAstronaut", "still stranded")
	state, payoff = Rules.Step(state, rescueObservation({ astronautFreed = true }), false, now)
	check(payoff == nil and Rules.GetCardStep(state, now) == "ReturnAstronaut", "freeing it asks to carry it home")
	state, payoff = Rules.Step(state, rescueObservation({ astronautFreed = false }), false, now)
	check(Rules.GetCardStep(state, now) == "RescueAstronaut", "a rolled-back rescue asks again")
	state, payoff = Rules.Step(state, rescueObservation({ astronautFreed = true, tutorialRescued = true }), true, now)
	check(payoff == nil and state.payoff == "RescueAstronaut", "a delivery during a pause waits for its payoff")
	state, payoff = Rules.Step(state, rescueObservation({ astronautFreed = true, tutorialRescued = true }), false, now)
	check(payoff == "RescueAstronaut" and Rules.GetLesson(state) == "RaidWarning", "the delivery pays off")
	now += LESSONS.PAYOFF_SECONDS
	check(Rules.GetCardStep(state, now) == nil, "the raid lesson has no card")
	state, payoff = Rules.Step(state, observation({ raidWarning = true }), true, now)
	check(payoff == nil and not Rules.IsDone(state), "the raid payoff waits for the raid to end")
	state, payoff = Rules.Step(state, observation({ raidWarning = false }), false, now + 30)
	check(payoff == "RaidWarning" and Rules.IsDone(state), "after the raid the last payoff shows, and all are done")
	state, payoff = Rules.Step(state, observation({ raidWarning = true }), false, now + 60)
	check(payoff == nil and Rules.IsDone(state), "nothing after the last lesson")

	-- Lessons whose action already happened are skipped without a payoff.
	local skipping = Rules.Start(observation({ storedCount = 3 }), 0)
	check(Rules.GetLesson(skipping) == "FuelGenerator", "ore in the bracelet skips mining, picking up and storing")
	local carrying = Rules.Start(observation({ carryingOre = true }), 0)
	check(Rules.GetLesson(carrying) == "MineOre", "ore in hand at the start still shows Mine Ore")
	carrying, payoff = Rules.Step(carrying, observation({ carryingOre = true }), false, 0)
	check(payoff == "MineOre", "and finishes it at once (it was mined)")
	skipping.index = table.find(Rules.ORDER, "DomeAir") :: number
	skipping.stage = 1
	skipping, payoff =
		Rules.Step(skipping, observation({ generatorLevel = 2, oxygenTier = 1, tutorialRescued = true }), false, 0)
	check(payoff == "DomeAirInside" and Rules.GetLesson(skipping) == "RaidWarning", "done lessons are skipped")
	local noAstronaut =
		Rules.Start(observation({ storedCount = 2, generatorLevel = 2, oxygenTier = 1, tutorialAstronaut = false }), 0)
	noAstronaut.index = table.find(Rules.ORDER, "GeneratorLevel") :: number
	noAstronaut.stage = 0
	noAstronaut, payoff = Rules.Step(
		noAstronaut,
		observation({ generatorLevel = 3, oxygenTier = 1, tutorialAstronaut = false }),
		false,
		0
	)
	check(
		payoff == "GeneratorLevel" and Rules.GetLesson(noAstronaut) == "RaidWarning",
		"no tutorial astronaut skips the rescue lesson"
	)
	local rescuedAlready =
		Rules.Start(observation({ storedCount = 2, generatorLevel = 2, oxygenTier = 1, tutorialRescued = true }), 0)
	check(Rules.GetLesson(rescuedAlready) == "FuelGenerator", "an earlier rescue doesn't skip the lessons before it")
	local deliveryBaseline = Rules.Start(observation({ storedCount = 2, deliveries = 5 }), 0)
	deliveryBaseline, payoff = Rules.Step(deliveryBaseline, observation({ storedCount = 2, deliveries = 5 }), false, 0)
	check(payoff == nil, "deliveries before the lesson don't count")
	deliveryBaseline, payoff = Rules.Step(deliveryBaseline, observation({ deliveries = 0 / 0 }), false, 0)
	check(payoff == nil, "a NaN count is ignored")

	-- Store ore counts successful stores while its card is up, not what the bracelet holds.
	check(LESSONS.STORE_ORE_COUNT == 1, "one piece to store (docs/specs/day-one-ore-steps.md)")
	local storeIndex = table.find(Rules.ORDER, "StoreOre") :: number
	local stores = Rules.Start(observation(), 0)
	stores.index = storeIndex
	stores, payoff = Rules.Step(stores, observation({ storedCount = 0 / 0 }), false, 0)
	check(payoff == nil and Rules.GetStoreCount(stores) == 0, "a NaN ore count is ignored")
	stores, payoff = Rules.Step(stores, observation({ storedCount = 1 }), false, 0)
	check(payoff == "StoreOre" and Rules.GetStoreCount(stores) == 1, "one store finishes the lesson")
	local dropped = Rules.Start(observation(), 0)
	dropped.index = storeIndex
	dropped.lastStored = 2
	dropped, payoff = Rules.Step(dropped, observation({ storedCount = 1 }), false, 0)
	check(payoff == nil and Rules.GetStoreCount(dropped) == 0, "ore leaving the bracelet isn't a store")
	local burst = Rules.Start(observation(), 0)
	burst.index = storeIndex
	burst = Rules.Step(burst, observation({ storedCount = 5 }), true, 0)
	check(Rules.GetStoreCount(burst) == LESSONS.STORE_ORE_COUNT, "the card's count stops at its goal")
	burst = Rules.Step(burst, observation({ storedCount = 0 }), true, 0)
	check(burst.payoff == "StoreOre", "a finished lesson stays finished after the ore leaves")

	-- Every lesson's ids line up with the card and payoff copy.
	check(#Rules.ORDER == 9, "nine lessons")
	check(
		Rules.ORDER[1] == "MineOre"
			and Rules.ORDER[2] == "PickUpOre"
			and Rules.ORDER[3] == "StoreOre"
			and Rules.ORDER[4] == "FuelGenerator",
		"mine, pick up, store, then fuel"
	)
	-- A piece stored straight off the ground (PC: F while aiming) covers mining, picking up and
	-- storing: Mine Ore finishes, and ore now in the bracelet skips the next two to fuel.
	local direct = Rules.Start(observation(), 0)
	direct, payoff = Rules.Step(direct, observation({ storedCount = 1 }), false, 0)
	check(
		payoff == "MineOre" and Rules.GetLesson(direct) == "FuelGenerator",
		"a direct store doesn't stall the ore steps"
	)
	local directLater = Rules.Start(observation(), 0)
	directLater.index = table.find(Rules.ORDER, "PickUpOre") :: number
	directLater, payoff = Rules.Step(directLater, observation({ storedCount = 1 }), false, 0)
	check(payoff == "PickUpOre", "a direct store during Pick Up Ore finishes it too")
	-- A piece mined in the gap before the Mine Ore card shows still counts once it does.
	local gap = Rules.Start(observation(), 0)
	gap.resumeAt = 5
	gap, payoff = Rules.Step(gap, observation({ minedCount = 1 }), false, 1)
	check(payoff == nil, "nothing finishes before the card shows")
	gap, payoff = Rules.Step(gap, observation({ minedCount = 1 }), false, 5)
	check(payoff == "MineOre", "a drop during the gap finishes Mine Ore when the card shows")
	local minedNan = Rules.Start(observation(), 0)
	minedNan, payoff = Rules.Step(minedNan, observation({ minedCount = 0 / 0 }), false, 0)
	check(payoff == nil, "a NaN mined count is ignored")
	minedNan, payoff = Rules.Step(minedNan, observation({ minedCount = "3" :: any }), false, 0)
	check(payoff == nil, "a non-number mined count is ignored")
	check(
		table.find(Rules.ORDER, "OxygenCapacity") == table.find(Rules.ORDER, "FuelGenerator") :: number + 1,
		"the oxygen tank follows the first fuel delivery"
	)
	check(
		table.find(Rules.ORDER, "RescueAstronaut") == table.find(Rules.ORDER, "GeneratorLevel") :: number + 1,
		"the rescue follows generator level 2"
	)
	-- The oxygen lesson's arrow (GetOxygenTarget).
	local costs = { Iron = 1, Coal = 1 }
	local order = { "Coal", "Iron", "Lunacite" }
	local target, material = Rules.GetOxygenTarget(costs, order, {}, nil)
	check(target == "Gather" and material == "Coal", "nothing ground: gather the first material in order")
	target, material = Rules.GetOxygenTarget(costs, order, { Coal = 1 }, nil)
	check(target == "Gather" and material == "Iron", "coal ground: gather iron")
	target, material = Rules.GetOxygenTarget(costs, order, { Coal = 1 }, "Iron")
	check(target == "Grinder" and material == "Iron", "carrying the missing iron: the grinder")
	target, material = Rules.GetOxygenTarget(costs, order, { Coal = 1 }, "Coal")
	check(target == "Gather" and material == "Iron", "carrying coal already paid for: still gather iron")
	target = Rules.GetOxygenTarget(costs, order, { Coal = 3, Iron = 1 }, "Coal")
	check(target == "Fabricator", "paid: the fabricator")
	target, material = Rules.GetOxygenTarget(costs, order, { Coal = 0 / 0, Iron = 1 }, nil)
	check(target == "Gather" and material == "Coal", "a NaN count reads as zero")
	target, material = Rules.GetOxygenTarget({ Silver = 2 }, order, {}, nil)
	check(target == "Gather" and material == "Silver", "a material outside the order still counts")
	return { casesTested = cases }
end

return Tests

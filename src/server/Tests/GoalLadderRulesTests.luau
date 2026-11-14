--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.GoalLadderRules)

local LADDER = GameConfig.FOUNDATION.TUTORIAL.GOAL_LADDER
local Tests = {}

type Observation = Rules.Observation

local function observation(overrides: { [string]: any }?): Observation
	local value: { [string]: any } = {
		generatorLevel = 2,
		day = 1,
		rescues = 0,
		storedCount = 0,
		carrying = false,
		nearDeliveries = 0,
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
	local idle = LADDER.IDLE_SECONDS
	local reveal = LADDER.REVEAL_SECONDS

	-- The ladder itself: known kinds, unique ids, positive whole targets, ranks in order.
	local seen: { [string]: boolean } = {}
	for index, goal in Rules.GOALS do
		check(goal.kind == "GeneratorLevel" or goal.kind == "Day" or goal.kind == "Rescues", `goal {index} kind`)
		check(not seen[goal.id], `goal {goal.id} is unique`)
		seen[goal.id] = true
		check(goal.value >= 1 and goal.value % 1 == 0, `goal {goal.id} target is a positive whole number`)
		check(Rules.GetRank(goal.id) == index, `goal {goal.id} rank`)
		check(Rules.GetGoal(goal.id) == goal, `goal {goal.id} lookup`)
	end
	-- Every goal must be reachable, or the ladder would stop at it for good.
	for _, goal in Rules.GOALS do
		if goal.kind == "GeneratorLevel" then
			check(goal.value <= #GameConfig.GENERATOR.LEVELS, `goal {goal.id} is a real generator level`)
		elseif goal.kind == "Day" then
			check(goal.value <= GameConfig.RUN.TOTAL_DAYS_TO_WIN, `goal {goal.id} is within the run`)
		else
			check(goal.value <= GameConfig.RESCUE.MAX_DELIVERED, `goal {goal.id} is within the rescues`)
		end
	end
	check(Rules.GetGoal(nil) == nil and Rules.GetGoal("Nope") == nil, "unknown goals resolve to nil")
	check(Rules.GetRank("Nope") == nil, "unknown goals have no rank")

	-- The first goal not met is shown; met goals are skipped; none once all are met.
	local first = Rules.Current(observation())
	check(first ~= nil and first.id == Rules.GOALS[1].id, "a fresh run shows the first goal")
	local everything = observation({ generatorLevel = 99, day = 999, rescues = 99 })
	check(Rules.Current(everything) == nil, "no goal once every goal is met")
	for index, goal in Rules.GOALS do
		local overrides: { [string]: any } = { generatorLevel = 99, day = 999, rescues = 99 }
		if goal.kind == "GeneratorLevel" then
			overrides.generatorLevel = goal.value - 1
		elseif goal.kind == "Day" then
			overrides.day = goal.value - 1
		else
			overrides.rescues = goal.value - 1
		end
		local current = Rules.Current(observation(overrides))
		-- An earlier goal of the same kind with a lower target is also unmet; the first one wins.
		check(current ~= nil and (Rules.GetRank(current.id) :: number) <= index, `goal {goal.id} shows while unmet`)
	end
	local nan = Rules.Current(observation({ generatorLevel = 0 / 0, day = math.huge, rescues = -math.huge }))
	check(nan ~= nil and nan.id == Rules.GOALS[1].id, "non-finite values count as zero")

	-- The idle clock: marks show only after IDLE_SECONDS without progress.
	local state = Rules.Start(observation(), 0)
	check(not Rules.MarksAllowed(state, idle - 0.01), "no marks before the idle time")
	check(Rules.MarksAllowed(state, idle), "marks at the idle time")
	state = Rules.Step(state, observation(), idle - 1)
	check(not Rules.MarksAllowed(state, idle - 1), "a quiet step doesn't reset the clock or show marks early")

	-- A stored item is progress.
	state = Rules.Start(observation(), 0)
	state = Rules.Step(state, observation({ storedCount = 1 }), 50)
	check(not Rules.MarksAllowed(state, 50 + idle - 0.01), "storing restarts the idle clock")
	check(Rules.MarksAllowed(state, 50 + idle), "marks come back after another idle stretch")
	state = Rules.Step(state, observation({ storedCount = 0 }), 55)
	check(state.lastProgressAt == 50, "emptying the bracelet is not progress")

	-- Picking something up is progress; holding it isn't, so a lost carrier still gets marks.
	state = Rules.Start(observation(), 0)
	state = Rules.Reveal(state, 10)
	check(Rules.MarksAllowed(state, 10), "a tap shows the marks at once")
	check(not Rules.MarksAllowed(state, 10 + reveal), "a tap's marks end after REVEAL_SECONDS")
	state = Rules.Step(state, observation({ carrying = true }), 12)
	check(not Rules.MarksAllowed(state, 12), "picking something up ends a tap's reveal")
	check(state.lastProgressAt == 12, "picking something up restarts the idle clock")
	state = Rules.Step(state, observation({ carrying = true }), 30)
	check(state.lastProgressAt == 12, "holding an item is not progress")
	check(Rules.MarksAllowed(state, 12 + idle), "a player wandering with an item gets marks after the idle time")
	state = Rules.Reveal(state, 40)
	state = Rules.Step(state, observation({ carrying = true }), 41)
	check(Rules.MarksAllowed(state, 41), "a tap while already carrying keeps its marks")

	-- While the line is paused (a raid, low oxygen, a menu) the idle clock holds still.
	state = Rules.Start(observation(), 0)
	state = Rules.Step(state, observation(), idle + 30, true)
	check(state.lastProgressAt == idle + 30, "a pause holds the idle clock")
	check(not Rules.MarksAllowed(state, idle + 31), "marks don't pop on the moment the line comes back")
	state = Rules.Step(state, observation(), idle + 31, false)
	check(Rules.MarksAllowed(state, idle * 2 + 30), "after a pause the full idle time applies again")

	-- A delivery near the player ends a reveal and restarts the clock.
	state = Rules.Start(observation(), 0)
	state = Rules.Reveal(state, 5)
	state = Rules.Step(state, observation({ nearDeliveries = 1 }), 6)
	check(not Rules.MarksAllowed(state, 6), "a nearby delivery ends the reveal")
	check(state.lastProgressAt == 6, "a nearby delivery restarts the idle clock")

	-- Reaching a goal moves to the next one with a fresh clock.
	state = Rules.Start(observation(), 0)
	check(Rules.MarksAllowed(state, idle + 5), "idle before the goal is reached")
	local nextLevel = (Rules.GOALS[1] :: Rules.Goal).value
	state = Rules.Step(state, observation({ generatorLevel = nextLevel }), idle + 5)
	check(state.goalId ~= Rules.GOALS[1].id, "the next goal shows once the first is met")
	check(not Rules.MarksAllowed(state, idle + 5), "a new goal starts quiet")

	-- With every goal met there is nothing to mark, even when idle or tapped.
	state = Rules.Start(everything, 0)
	check(state.goalId == nil, "no goal once every goal is met")
	state = Rules.Reveal(state, 1)
	check(not Rules.MarksAllowed(state, idle * 2), "no marks without a goal")

	return { casesTested = cases }
end

return Tests

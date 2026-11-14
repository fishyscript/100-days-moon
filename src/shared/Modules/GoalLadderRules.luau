--!strict

-- Goal line (docs/specs/tutorial-overhaul.md, Part 3). After the Day 1 lessons the player
-- always has one next goal from FOUNDATION.TUTORIAL.GOAL_LADDER. Its marks come back only
-- after a stretch without progress, or at once when the player taps the line. Client
-- presentation only: nothing here is trusted by the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local LADDER = GameConfig.FOUNDATION.TUTORIAL.GOAL_LADDER

export type GoalKind = "GeneratorLevel" | "Day" | "Rescues"
export type Goal = { id: string, kind: GoalKind, value: number }

export type Observation = {
	generatorLevel: number,
	day: number,
	rescues: number,
	-- Items in the player's bracelet; a rise means the player gathered something.
	storedCount: number,
	-- The player is carrying an item right now.
	carrying: boolean,
	-- Fuel deliveries seen near the player so far.
	nearDeliveries: number,
}

export type State = {
	goalId: string?,
	lastStored: number,
	lastNearDeliveries: number,
	lastCarrying: boolean,
	-- The idle clock: marks show once this is IDLE_SECONDS old.
	lastProgressAt: number,
	-- A tap shows the marks until this time, unless progress ends it sooner.
	revealUntil: number,
}

local GOALS: { Goal } = LADDER.GOALS :: any

local GoalLadderRules = {}

GoalLadderRules.GOALS = GOALS

local function finite(value: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return value
end

local function measure(goal: Goal, observation: Observation): number
	if goal.kind == "GeneratorLevel" then
		return finite(observation.generatorLevel)
	elseif goal.kind == "Day" then
		return finite(observation.day)
	end
	return finite(observation.rescues)
end

function GoalLadderRules.GetGoal(id: string?): Goal?
	if id == nil then
		return nil
	end
	for _, goal in GOALS do
		if goal.id == id then
			return goal
		end
	end
	return nil
end

-- The ladder's position of a goal (1-based), or nil for an unknown id.
function GoalLadderRules.GetRank(id: string?): number?
	for index, goal in GOALS do
		if goal.id == id then
			return index
		end
	end
	return nil
end

-- The first goal not met yet, or nil once every goal is met.
function GoalLadderRules.Current(observation: Observation): Goal?
	for _, goal in GOALS do
		if measure(goal, observation) < goal.value then
			return goal
		end
	end
	return nil
end

function GoalLadderRules.Start(observation: Observation, now: number): State
	local goal = GoalLadderRules.Current(observation)
	return {
		goalId = if goal ~= nil then goal.id else nil,
		lastStored = finite(observation.storedCount),
		lastNearDeliveries = finite(observation.nearDeliveries),
		lastCarrying = observation.carrying == true,
		lastProgressAt = now,
		revealUntil = -math.huge,
	}
end

-- One observation. A new goal, a stored item, picking something up or a delivery near the
-- player is progress: it restarts the idle clock and ends a tap's reveal. Holding an item
-- isn't, so a lost player wandering with fuel still gets the arrow to the generator.
-- `paused`: the line isn't on screen (a raid, low oxygen, a menu), so the clock holds still
-- and the marks don't pop on the moment it comes back.
function GoalLadderRules.Step(state: State, observation: Observation, now: number, paused: boolean?): State
	local goal = GoalLadderRules.Current(observation)
	local goalId = if goal ~= nil then goal.id else nil
	local stored = finite(observation.storedCount)
	local nearDeliveries = finite(observation.nearDeliveries)
	local carrying = observation.carrying == true
	local progressed = goalId ~= state.goalId
		or stored > state.lastStored
		or nearDeliveries > state.lastNearDeliveries
		or (carrying and not state.lastCarrying)
	return {
		goalId = goalId,
		lastStored = stored,
		lastNearDeliveries = nearDeliveries,
		lastCarrying = carrying,
		lastProgressAt = if progressed or paused == true then now else state.lastProgressAt,
		revealUntil = if progressed then -math.huge else state.revealUntil,
	}
end

-- The player tapped the goal line: show its marks now.
function GoalLadderRules.Reveal(state: State, now: number): State
	return {
		goalId = state.goalId,
		lastStored = state.lastStored,
		lastNearDeliveries = state.lastNearDeliveries,
		lastCarrying = state.lastCarrying,
		lastProgressAt = state.lastProgressAt,
		revealUntil = now + LADDER.REVEAL_SECONDS,
	}
end

function GoalLadderRules.MarksAllowed(state: State, now: number): boolean
	return state.goalId ~= nil and (now - state.lastProgressAt >= LADDER.IDLE_SECONDS or now < state.revealUntil)
end

return table.freeze(GoalLadderRules)

--!strict

-- Goal line (docs/specs/tutorial-overhaul.md, Part 3) for AdaptiveGuidance. Watches the
-- replicated state the goal ladder needs, runs GoalLadderRules every refresh, and lets a tap
-- on the goal line show its marks at once.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GoalLadderRules = require(ReplicatedStorage.Shared.Modules.GoalLadderRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local LADDER = TUTORIAL.GOAL_LADDER
local LESSONS = TUTORIAL.DAY_ONE_LESSONS
local localPlayer = Players.LocalPlayer

export type View = {
	-- The goal to show, or nil (not started, or every goal met).
	goalId: string?,
	-- The goal's highlight, arrow and trail may show: idle long enough, or tapped.
	marks: boolean,
}

local EMPTY_VIEW: View = table.freeze({ goalId = nil, marks = false })

local function noop() end

local function numberAttribute(instance: Instance?, name: string): number
	local value = if instance ~= nil then instance:GetAttribute(name) else nil
	return if type(value) == "number" and value == value and math.abs(value) < math.huge then value else 0
end

local function generatorMarker(): Instance?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	return if gameMap ~= nil then gameMap:FindFirstChild(LESSONS.GENERATOR_MARKER_NAME) else nil
end

local function braceletAcquired(): boolean
	return localPlayer:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) == true
		or numberAttribute(localPlayer, LESSONS.SACK_CAPACITY_ATTRIBUTE_NAME) > 0
end

local function isCarrying(): boolean
	for _, item in CollectionService:GetTagged("WorldItem") do
		if item:GetAttribute("State") == "Dragged" and item:GetAttribute("DragOwnerUserId") == localPlayer.UserId then
			return true
		end
	end
	return false
end

local function removePacketListener(packet: any, callback: (...any) -> ())
	local listeners = packet.getListeners()
	for index = #listeners, 1, -1 do
		if listeners[index] == callback then
			table.remove(listeners, index)
		end
	end
end

local function observe(nearDeliveries: number): GoalLadderRules.Observation
	return {
		generatorLevel = numberAttribute(generatorMarker(), LESSONS.GENERATOR_LEVEL_ATTRIBUTE_NAME),
		day = numberAttribute(Workspace, LADDER.DAY_ATTRIBUTE_NAME),
		rescues = numberAttribute(Workspace, LADDER.RESCUED_ATTRIBUTE_NAME),
		storedCount = numberAttribute(localPlayer, LESSONS.SACK_COUNT_ATTRIBUTE_NAME),
		carrying = isCarrying(),
		nearDeliveries = nearDeliveries,
	}
end

-- `enabled`: Guide Me is on, the run is past the opening and the Day 1 lessons are done
-- (saved, or finished this run). The ladder itself waits for the bracelet. `paused`: the line
-- is off screen or blocked (a raid, low oxygen, a menu), so the idle clock holds. Returns the
-- view and a reveal function for a tap on the goal line.
local function useGoalLadder(enabled: boolean, paused: boolean): (View, () -> ())
	local view, setView = React.useState(EMPTY_VIEW)
	local stateRef = React.useRef(nil :: GoalLadderRules.State?)
	local nearRef = React.useRef(0)
	local tickRef = React.useRef(nil :: (() -> ())?)
	local pausedRef = React.useRef(paused)
	pausedRef.current = paused

	-- Every client hears every delivery; one at the intake near this player counts as theirs.
	React.useEffect(function(): () -> ()
		local function onDelivery(data: any): ()
			local character = localPlayer.Character
			local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
			local position = if type(data) == "table" then data.position else nil
			if
				root ~= nil
				and root:IsA("BasePart")
				and typeof(position) == "Vector3"
				and (root.Position - position).Magnitude <= LADDER.NEAR_FUEL_STUDS
			then
				nearRef.current += 1
			end
		end
		Network.Packets.GeneratorFuelBurst.listen(onDelivery)
		return function(): ()
			removePacketListener(Network.Packets.GeneratorFuelBurst, onDelivery)
		end
	end, {})

	React.useEffect(function(): () -> ()
		if not enabled then
			stateRef.current = nil
			setView(EMPTY_VIEW)
			return noop
		end
		local cancelled = false
		local current: View = EMPTY_VIEW
		local function tick(): ()
			-- A returning player meets the bracelet steps first; the idle clock starts after them.
			if not braceletAcquired() then
				stateRef.current = nil
				if current.goalId ~= nil or current.marks then
					current = EMPTY_VIEW
					setView(EMPTY_VIEW)
				end
				return
			end
			local now = os.clock()
			local observation = observe(nearRef.current)
			local previous = stateRef.current
			local state = if previous == nil
				then GoalLadderRules.Start(observation, now)
				else GoalLadderRules.Step(previous, observation, now, pausedRef.current)
			stateRef.current = state
			local marks = GoalLadderRules.MarksAllowed(state, now)
			if state.goalId ~= current.goalId or marks ~= current.marks then
				current = { goalId = state.goalId, marks = marks }
				setView(current)
			end
		end
		tickRef.current = tick
		local loop = task.spawn(function(): ()
			while not cancelled do
				tick()
				task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
			end
		end)
		return function(): ()
			cancelled = true
			tickRef.current = nil
			if coroutine.status(loop) ~= "dead" and coroutine.running() ~= loop then
				task.cancel(loop)
			end
		end
	end, { enabled })

	local function reveal(): ()
		local state = stateRef.current
		local tick = tickRef.current
		if state == nil or state.goalId == nil or tick == nil then
			return
		end
		stateRef.current = GoalLadderRules.Reveal(state, os.clock())
		tick()
	end

	return view, reveal
end

return useGoalLadder

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local DayTransitionRules = require(ReplicatedStorage.Shared.Modules.DayTransitionRules)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local RescueSystem = require(script.Parent.RescueSystem)
local RunState = require(script.Parent.RunState)

local DayCycle = {
	Priority = 100,
	CurrentDay = 1,
}

local activeSignal = Instance.new("BindableEvent")
local dayAdvanced = Instance.new("BindableEvent")
local infiniteMilestone = Instance.new("BindableEvent")
local openingCompleted = Instance.new("BindableEvent")
local normalDayStartedAtClock: number? = nil
local normalDayLength: number = GameConfig.RUN.DAY_LENGTH_SECONDS
local dayOneRevision = 0
local DAY_ENDS_AT_ATTRIBUTE: string = GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE
local DAY_PAUSED_ATTRIBUTE: string = GameConfig.RUN.DAY_PAUSED_ATTRIBUTE
local RAID_STATE_ATTRIBUTE: string = GameConfig.RAIDS.ATTRIBUTES.STATE
local DAY_PAUSE_RAID_STATES: { [string]: boolean } = {}
for _, state in GameConfig.RUN.DAY_PAUSE_RAID_STATES do
	DAY_PAUSE_RAID_STATES[state] = true
end
-- When the current raid pause began (os.clock), or nil while the day is counting.
local pausedAtClock: number? = nil
-- The dev panel's Hold day timer (docs/specs/dev-panel.md): pauses the day like a raid does.
local devHeld = false

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

-- Normal runs stop counting at the win day; infinite runs go on (docs/specs/infinite-mode.md).
local function canAdvance(): boolean
	return RunModeRules.CanAdvance(RunState.GetMode(), DayCycle.CurrentDay)
end

local function getDayLength(): number
	return if isStudioFastMode() then GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS else GameConfig.RUN.DAY_LENGTH_SECONDS
end

local function publishEndsAt(endsAt: number)
	local current = workspace:GetAttribute(DAY_ENDS_AT_ATTRIBUTE)
	if type(current) ~= "number" or math.abs(current - endsAt) > GameConfig.RUN.DAY_ENDS_AT_TOLERANCE_SECONDS then
		workspace:SetAttribute(DAY_ENDS_AT_ATTRIBUTE, endsAt)
	end
end

local function publish(remaining: number)
	workspace:SetAttribute("CurrentDay", DayCycle.CurrentDay)
	workspace:SetAttribute("DayTimeRemaining", math.max(0, math.ceil(remaining)))
	local counting = RunState.IsActive() and normalDayStartedAtClock ~= nil and canAdvance()
	publishEndsAt(if counting then workspace:GetServerTimeNow() + math.max(0, remaining) else 0)
end

-- A raid stops the day timer (docs/specs/generator-health-and-oxygen-bubble.md), so a long
-- raid no longer brings the next one sooner. Read from RaidDirector's Workspace attribute,
-- which avoids a require cycle (RaidDirector requires DayCycle).
local function isRaidPausing(): boolean
	local state = workspace:GetAttribute(RAID_STATE_ATTRIBUTE)
	return type(state) == "string" and DAY_PAUSE_RAID_STATES[state] == true
end

local function resetForOpening()
	DayCycle.CurrentDay = 1
	normalDayStartedAtClock = nil
	pausedAtClock = nil
	devHeld = false
	workspace:SetAttribute(DevPanelConfig.ATTRIBUTES.DAY_HELD, nil)
	workspace:SetAttribute(DAY_PAUSED_ATTRIBUTE, false)
	workspace:SetAttribute(GameConfig.INFINITE_MODE.MILESTONE_ATTRIBUTE, false)
	workspace:SetAttribute(GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE, 0)
	workspace:SetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT, 0)
	workspace:SetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_REVISION, dayOneRevision)
	normalDayLength = getDayLength()
	workspace:SetAttribute("DayLengthSeconds", normalDayLength)
	publish(normalDayLength)
end

local function advanceNormalDay(): boolean
	if not RunState.IsActive() or normalDayStartedAtClock == nil or not canAdvance() then
		return false
	end

	local previousDay = DayCycle.CurrentDay
	local advance = RunModeRules.AdvanceDay(RunState.GetMode(), previousDay, 1 + RescueSystem.GetDeliveredCount())
	DayCycle.CurrentDay = advance.day
	workspace:SetAttribute(
		GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE,
		workspace:GetServerTimeNow() + DayTransitionRules.GetDuration(previousDay, DayCycle.CurrentDay)
	)
	workspace:SetAttribute("CurrentDay", DayCycle.CurrentDay)
	dayAdvanced:Fire(previousDay, DayCycle.CurrentDay)
	if advance.crossedMilestone then
		workspace:SetAttribute(GameConfig.INFINITE_MODE.MILESTONE_ATTRIBUTE, true)
		infiniteMilestone:Fire(DayCycle.CurrentDay)
	end
	if advance.won then
		workspace:SetAttribute("DayTimeRemaining", 0)
		publishEndsAt(0)
		RunState.EndRun("Won")
	end
	return true
end

function DayCycle.AdvanceDay()
	if advanceNormalDay() then
		normalDayStartedAtClock = os.clock()
	end
end

function DayCycle.CompleteOpening(): boolean
	if not RunState.IsActive() or DayCycle.CurrentDay ~= 1 or normalDayStartedAtClock ~= nil then
		return false
	end

	DayCycle.CurrentDay = 1
	normalDayStartedAtClock = os.clock()
	normalDayLength = getDayLength()
	workspace:SetAttribute("DayLengthSeconds", normalDayLength)
	publish(normalDayLength)
	dayOneRevision += 1
	workspace:SetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT, workspace:GetServerTimeNow())
	workspace:SetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_REVISION, dayOneRevision)
	openingCompleted:Fire()
	return true
end

function DayCycle.HasCompletedOpening(): boolean
	return normalDayStartedAtClock ~= nil
end

-- Studio fast mode, or a dev run the dev panel started (docs/specs/dev-panel.md). Fast mode's
-- timing changes stay on isStudioFastMode(); this is only who may call the Studio helpers.
local function canUseStudioDayHook(): boolean
	return DevAccess.CanUseDebugHelpers() and RunState.IsActive() and normalDayStartedAtClock ~= nil and canAdvance()
end

function DayCycle.StudioEndDayNow(): boolean
	if not canUseStudioDayHook() then
		return false
	end
	-- Exactly one elapsed day; the existing loop gives the next day its full length.
	normalDayStartedAtClock = os.clock() - normalDayLength
	-- During a raid the pause counts from now, so the day ends as soon as the raid does.
	if pausedAtClock ~= nil then
		pausedAtClock = os.clock()
	end
	return true
end

-- Holds or releases the day timer for the dev panel. While held the day doesn't end, so no
-- recurring raid comes; releasing resumes the day where it stopped.
function DayCycle.SetDevHold(held: boolean): boolean
	if not DevAccess.CanUseDebugHelpers() or not RunState.IsActive() then
		return false
	end
	devHeld = held
	workspace:SetAttribute(DevPanelConfig.ATTRIBUTES.DAY_HELD, if held then true else nil)
	return true
end

function DayCycle.IsDevHeld(): boolean
	return devHeld
end

function DayCycle.StudioSetDayBeforeBoundary(day: number): boolean
	if
		not canUseStudioDayHook()
		or type(day) ~= "number"
		or day ~= day
		or math.abs(day) == math.huge
		or day % 1 ~= 0
		or day < DayCycle.CurrentDay
		or day + 1 + RescueSystem.GetDeliveredCount() >= RunModeRules.GetMaxDay(RunState.GetMode())
	then
		return false
	end
	-- Do not publish the intermediate day: HUDBanner reacts to every attribute increase.
	-- The caller must sync cadence and request the boundary without yielding.
	local previousDay = DayCycle.CurrentDay
	DayCycle.CurrentDay = day
	-- A jump over day 100 in an infinite run counts as passing it, so Studio tests see the
	-- milestone notice and resupply that a played run gets.
	local milestone = GameConfig.INFINITE_MODE.MILESTONE_DAY
	if RunState.IsInfinite() and previousDay < milestone and day >= milestone then
		workspace:SetAttribute(GameConfig.INFINITE_MODE.MILESTONE_ATTRIBUTE, true)
		infiniteMilestone:Fire(day)
	end
	return true
end

function DayCycle.GetPresentationEndsAt(): number
	local value = workspace:GetAttribute(GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE)
	return if type(value) == "number" and value == value then value else 0
end

function DayCycle.GetCurrentDay(): number
	return DayCycle.CurrentDay
end

function DayCycle.OnDayAdvanced(callback: (number, number) -> ()): RBXScriptConnection
	return dayAdvanced.Event:Connect(callback)
end

-- Fires when the opening hands over to a normal Day 1 (CompleteOpening). Day 1 starts
-- without a day change, so OnDayAdvanced doesn't fire for it.
function DayCycle.OnOpeningCompleted(callback: () -> ()): RBXScriptConnection
	return openingCompleted.Event:Connect(callback)
end

-- Fires once, with the new day, when an infinite run passes the milestone day.
function DayCycle.OnInfiniteMilestone(callback: (number) -> ()): RBXScriptConnection
	return infiniteMilestone.Event:Connect(callback)
end

function DayCycle.Init()
	resetForOpening()
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			resetForOpening()
			activeSignal:Fire()
		else
			publishEndsAt(0)
			pausedAtClock = nil
			workspace:SetAttribute(DAY_PAUSED_ATTRIBUTE, false)
		end
	end)
end

function DayCycle.Start()
	if not RunState.IsActive() then
		activeSignal.Event:Wait()
	end

	while RunState.IsActive() and normalDayStartedAtClock == nil do
		task.wait(GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS)
	end

	while RunState.IsActive() and canAdvance() do
		local dayLength = normalDayLength
		local dayStartedAt = normalDayStartedAtClock
		if dayStartedAt == nil then
			task.wait(GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS)
			continue
		end

		if isRaidPausing() or devHeld then
			if pausedAtClock == nil then
				pausedAtClock = os.clock()
				local remaining = math.max(0, dayLength - (os.clock() - dayStartedAt))
				workspace:SetAttribute("DayTimeRemaining", math.max(0, math.ceil(remaining)))
				workspace:SetAttribute(DAY_PAUSED_ATTRIBUTE, true)
				publishEndsAt(0)
			end
			task.wait(GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS)
			continue
		end
		local pausedAt = pausedAtClock
		if pausedAt ~= nil then
			-- The day resumes where it stopped.
			normalDayStartedAtClock = dayStartedAt + (os.clock() - pausedAt)
			pausedAtClock = nil
			workspace:SetAttribute(DAY_PAUSED_ATTRIBUTE, false)
			continue
		end

		local elapsed = math.max(0, os.clock() - dayStartedAt)
		if elapsed >= dayLength then
			local completedDays = math.max(1, math.floor(elapsed / dayLength))
			for _ = 1, completedDays do
				if not advanceNormalDay() or not RunState.IsActive() then
					break
				end
			end
			if not RunState.IsActive() then
				workspace:SetAttribute("DayTimeRemaining", 0)
				publishEndsAt(0)
				break
			end
			normalDayStartedAtClock = dayStartedAt + completedDays * dayLength
			elapsed = math.max(0, os.clock() - (normalDayStartedAtClock :: number))
		end
		publish(dayLength - elapsed)
		task.wait(
			math.clamp(
				dayLength - elapsed,
				GameConfig.RUN.DAY_BOUNDARY_MIN_WAIT_SECONDS,
				GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS
			)
		)
	end
end

return DayCycle

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DayTransitionRules = require(ReplicatedStorage.Shared.Modules.DayTransitionRules)
local RescueSystem = require(script.Parent.RescueSystem)
local RunState = require(script.Parent.RunState)

local DayCycle = {
	Priority = 100,
	CurrentDay = 1,
}

local activeSignal = Instance.new("BindableEvent")
local dayAdvanced = Instance.new("BindableEvent")
local normalDayStartedAtClock: number? = nil
local normalDayLength: number = GameConfig.RUN.DAY_LENGTH_SECONDS
local dayOneRevision = 0
local DAY_ENDS_AT_ATTRIBUTE: string = GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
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
	local counting = RunState.IsActive()
		and normalDayStartedAtClock ~= nil
		and DayCycle.CurrentDay < GameConfig.RUN.TOTAL_DAYS_TO_WIN
	publishEndsAt(if counting then workspace:GetServerTimeNow() + math.max(0, remaining) else 0)
end

local function resetForOpening()
	DayCycle.CurrentDay = 1
	normalDayStartedAtClock = nil
	workspace:SetAttribute(GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE, 0)
	workspace:SetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT, 0)
	workspace:SetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_REVISION, dayOneRevision)
	normalDayLength = getDayLength()
	workspace:SetAttribute("DayLengthSeconds", normalDayLength)
	publish(normalDayLength)
end

local function advanceNormalDay(): boolean
	if
		not RunState.IsActive()
		or normalDayStartedAtClock == nil
		or DayCycle.CurrentDay >= GameConfig.RUN.TOTAL_DAYS_TO_WIN
	then
		return false
	end

	local previousDay = DayCycle.CurrentDay
	local advanceAmount = 1 + RescueSystem.GetDeliveredCount()
	DayCycle.CurrentDay = math.min(GameConfig.RUN.TOTAL_DAYS_TO_WIN, previousDay + advanceAmount)
	workspace:SetAttribute(
		GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE,
		workspace:GetServerTimeNow() + DayTransitionRules.GetDuration(previousDay, DayCycle.CurrentDay)
	)
	workspace:SetAttribute("CurrentDay", DayCycle.CurrentDay)
	dayAdvanced:Fire(previousDay, DayCycle.CurrentDay)
	if DayCycle.CurrentDay >= GameConfig.RUN.TOTAL_DAYS_TO_WIN then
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
	return true
end

function DayCycle.HasCompletedOpening(): boolean
	return normalDayStartedAtClock ~= nil
end

local function canUseStudioDayHook(): boolean
	return isStudioFastMode()
		and RunState.IsActive()
		and normalDayStartedAtClock ~= nil
		and DayCycle.CurrentDay < GameConfig.RUN.TOTAL_DAYS_TO_WIN
end

function DayCycle.StudioEndDayNow(): boolean
	if not canUseStudioDayHook() then
		return false
	end
	-- Exactly one elapsed day; the existing loop gives the next day its full length.
	normalDayStartedAtClock = os.clock() - normalDayLength
	return true
end

function DayCycle.StudioSetDayBeforeBoundary(day: number): boolean
	if
		not canUseStudioDayHook()
		or type(day) ~= "number"
		or day ~= day
		or math.abs(day) == math.huge
		or day % 1 ~= 0
		or day < DayCycle.CurrentDay
		or day + 1 + RescueSystem.GetDeliveredCount() >= GameConfig.RUN.TOTAL_DAYS_TO_WIN
	then
		return false
	end
	-- Do not publish the intermediate day: HUDBanner reacts to every attribute increase.
	-- The caller must sync cadence and request the boundary without yielding.
	DayCycle.CurrentDay = day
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

function DayCycle.Init()
	resetForOpening()
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			resetForOpening()
			activeSignal:Fire()
		else
			publishEndsAt(0)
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

	while RunState.IsActive() and DayCycle.CurrentDay < GameConfig.RUN.TOTAL_DAYS_TO_WIN do
		local dayLength = normalDayLength
		local dayStartedAt = normalDayStartedAtClock
		if dayStartedAt == nil then
			task.wait(GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS)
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

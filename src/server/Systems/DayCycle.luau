--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RescueSystem = require(script.Parent.RescueSystem)
local RunState = require(script.Parent.RunState)

local DayCycle = {
	Priority = 100,
	CurrentDay = 1,
}

local activeSignal = Instance.new("BindableEvent")
local dayAdvanced = Instance.new("BindableEvent")
local normalDayStartedAtClock: number? = nil

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getDayLength(): number
	return if isStudioFastMode() then GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS else GameConfig.RUN.DAY_LENGTH_SECONDS
end

local function publish(remaining: number)
	workspace:SetAttribute("CurrentDay", DayCycle.CurrentDay)
	workspace:SetAttribute("DayTimeRemaining", math.max(0, math.ceil(remaining)))
end

local function resetForOpening()
	DayCycle.CurrentDay = 1
	normalDayStartedAtClock = nil
	local dayLength = getDayLength()
	workspace:SetAttribute("DayLengthSeconds", dayLength)
	publish(dayLength)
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
	workspace:SetAttribute("CurrentDay", DayCycle.CurrentDay)
	dayAdvanced:Fire(previousDay, DayCycle.CurrentDay)
	if DayCycle.CurrentDay >= GameConfig.RUN.TOTAL_DAYS_TO_WIN then
		workspace:SetAttribute("DayTimeRemaining", 0)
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

	local previousDay = DayCycle.CurrentDay
	DayCycle.CurrentDay = 2
	normalDayStartedAtClock = os.clock()
	local dayLength = getDayLength()
	workspace:SetAttribute("DayLengthSeconds", dayLength)
	publish(dayLength)
	dayAdvanced:Fire(previousDay, DayCycle.CurrentDay)
	return true
end

function DayCycle.HasCompletedOpening(): boolean
	return normalDayStartedAtClock ~= nil and DayCycle.CurrentDay >= 2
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

	local dayLength = getDayLength()
	while RunState.IsActive() and DayCycle.CurrentDay < GameConfig.RUN.TOTAL_DAYS_TO_WIN do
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
				break
			end
			normalDayStartedAtClock = dayStartedAt + completedDays * dayLength
			elapsed = math.max(0, os.clock() - (normalDayStartedAtClock :: number))
		end
		publish(dayLength - elapsed)
		task.wait(GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS)
	end
end

return DayCycle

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

local function getDayLength(): number
	local useFastMode = RunService:IsStudio() and workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
	return if useFastMode then GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS else GameConfig.RUN.DAY_LENGTH_SECONDS
end

local function publish(remaining: number)
	workspace:SetAttribute("CurrentDay", DayCycle.CurrentDay)
	workspace:SetAttribute("DayTimeRemaining", math.max(0, math.ceil(remaining)))
end

local function advanceDay()
	if not RunState.IsActive() or DayCycle.CurrentDay >= GameConfig.RUN.TOTAL_DAYS_TO_WIN then
		return
	end
	local previousDay = DayCycle.CurrentDay
	local advanceAmount = 1 + RescueSystem.GetDeliveredCount()
	DayCycle.CurrentDay = math.min(GameConfig.RUN.TOTAL_DAYS_TO_WIN, DayCycle.CurrentDay + advanceAmount)
	workspace:SetAttribute("CurrentDay", DayCycle.CurrentDay)
	if DayCycle.CurrentDay >= GameConfig.RUN.TOTAL_DAYS_TO_WIN then
		workspace:SetAttribute("DayTimeRemaining", 0)
		RunState.EndRun("Won")
	end
	dayAdvanced:Fire(previousDay, DayCycle.CurrentDay)
end

function DayCycle.AdvanceDay()
	advanceDay()
end

function DayCycle.GetCurrentDay(): number
	return DayCycle.CurrentDay
end

function DayCycle.OnDayAdvanced(callback: (number, number) -> ()): RBXScriptConnection
	return dayAdvanced.Event:Connect(callback)
end

function DayCycle.Init()
	DayCycle.CurrentDay = 1
	local dayLength = getDayLength()
	workspace:SetAttribute("DayLengthSeconds", dayLength)
	publish(dayLength)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			activeSignal:Fire()
		end
	end)
end

function DayCycle.Start()
	if not RunState.IsActive() then
		activeSignal.Event:Wait()
	end

	local dayLength = getDayLength()
	workspace:SetAttribute("DayLengthSeconds", dayLength)
	local dayStartedAt = os.clock()
	publish(dayLength)

	while RunState.IsActive() and DayCycle.CurrentDay < GameConfig.RUN.TOTAL_DAYS_TO_WIN do
		local now = os.clock()
		local elapsed = now - dayStartedAt
		if elapsed >= dayLength then
			local completedDays = math.floor(elapsed / dayLength)
			for _ = 1, completedDays do
				advanceDay()
				if not RunState.IsActive() then
					break
				end
			end
			dayStartedAt += completedDays * dayLength
			elapsed = now - dayStartedAt
		end
		publish(dayLength - elapsed)
		task.wait(GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS)
	end
end

return DayCycle

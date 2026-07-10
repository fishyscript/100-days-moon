--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type RunStateName = "Waiting" | "Active" | "Won" | "Lost"

local RunState = {
	Priority = 10,
}

local currentState: RunStateName = "Waiting"
local participants: { [number]: boolean } = {}
local firstPlayerAdded = Instance.new("BindableEvent")
local stateChanged = Instance.new("BindableEvent")
local playerReadyCheckInterval = GameConfig.RUN.PLAYER_READY_CHECK_INTERVAL_SECONDS

local function setState(nextState: RunStateName)
	if currentState == nextState then
		return
	end
	currentState = nextState
	workspace:SetAttribute("RunState", nextState)
	stateChanged:Fire(nextState)
end

local function evaluateLoss()
	if currentState ~= "Active" then
		return
	end
	for _, isAlive in participants do
		if isAlive then
			return
		end
	end
	setState("Lost")
end

local function waitForReadyPlayers(): { Player }
	local deadline = os.clock() + GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS
	while true do
		local players = Players:GetPlayers()
		if #players == 0 then
			return {}
		end

		local readyPlayers: { Player } = {}
		for _, player in players do
			if player:GetAttribute("IsAlive") == true then
				table.insert(readyPlayers, player)
			end
		end

		if #readyPlayers == #players or os.clock() >= deadline then
			return readyPlayers
		end
		task.wait(playerReadyCheckInterval)
	end
end

function RunState.GetState(): RunStateName
	return currentState
end

function RunState.IsActive(): boolean
	return currentState == "Active"
end

function RunState.IsParticipant(player: Player): boolean
	return participants[player.UserId] ~= nil
end

function RunState.CanPlayerAct(player: Player): boolean
	return currentState == "Active" and participants[player.UserId] == true and player:GetAttribute("IsAlive") == true
end

function RunState.ReportAlive(player: Player)
	if currentState == "Waiting" or participants[player.UserId] ~= nil then
		participants[player.UserId] = true
	end
end

function RunState.ReportDeath(player: Player)
	if participants[player.UserId] == nil then
		return
	end
	participants[player.UserId] = false
	evaluateLoss()
end

function RunState.EndRun(result: "Won" | "Lost")
	if currentState ~= "Active" then
		return
	end
	setState(result)
end

function RunState.OnStateChanged(callback: (RunStateName) -> ())
	return stateChanged.Event:Connect(callback)
end

function RunState.Init()
	if playerReadyCheckInterval <= 0 then
		error("[RunState] Player ready check interval must be positive", 2)
	end

	workspace:SetAttribute("RunState", currentState)
	workspace:SetAttribute("CurrentDay", 1)
	workspace:SetAttribute("DayTimeRemaining", GameConfig.RUN.DAY_LENGTH_SECONDS)

	Players.PlayerAdded:Connect(function(player)
		if #Players:GetPlayers() == 1 then
			firstPlayerAdded:Fire()
		end
		if currentState ~= "Waiting" then
			player:SetAttribute("RunParticipant", false)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		if currentState == "Waiting" then
			participants[player.UserId] = nil
		elseif participants[player.UserId] ~= nil then
			participants[player.UserId] = false
			evaluateLoss()
		end
	end)
end

function RunState.Start()
	if #Players:GetPlayers() == 0 then
		firstPlayerAdded.Event:Wait()
	end

	local useFastMode = RunService:IsStudio() and workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
	local startDelay = if useFastMode
		then GameConfig.STUDIO_TEST.RUN_START_DELAY_SECONDS
		else GameConfig.RUN.START_DELAY_SECONDS
	if startDelay > 0 then
		task.wait(startDelay)
	end

	local readyPlayers = waitForReadyPlayers()
	table.clear(participants)
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RunParticipant", false)
	end
	for _, player in readyPlayers do
		participants[player.UserId] = true
		player:SetAttribute("RunParticipant", true)
	end

	if next(participants) == nil then
		warn("[RunState] No ready players remained when the run start window closed")
		return
	end
	setState("Active")
	evaluateLoss()
end

return RunState

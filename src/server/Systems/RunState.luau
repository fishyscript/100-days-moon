--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type RunStateName = "Waiting" | "Active" | "Won" | "Lost"

type ExpectedParty = {
	size: number,
	userIds: { [number]: boolean },
}

local RunState = {
	Priority = 10,
}

local currentState: RunStateName = "Waiting"
local participants: { [number]: boolean } = {}
local expectedParty: ExpectedParty? = nil
local initialJoinDataInspected = false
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

local function parseExpectedParty(player: Player): ExpectedParty?
	local joinData = player:GetJoinData()
	if joinData.SourcePlaceId ~= GameConfig.PLACE_IDS.LOBBY then
		return nil
	end

	local teleportData = joinData.TeleportData
	if type(teleportData) ~= "table" then
		return nil
	end
	local teleportRecord = teleportData :: { [string]: any }
	if
		teleportRecord.kind ~= GameConfig.LOBBY_QUEUE.TELEPORT_DATA_KIND
		or teleportRecord.version ~= GameConfig.LOBBY_QUEUE.TELEPORT_DATA_VERSION
	then
		return nil
	end

	local rawExpectedUserIds = teleportRecord.expectedUserIds
	if type(rawExpectedUserIds) ~= "table" then
		return nil
	end

	local userIds: { [number]: boolean } = {}
	local size = 0
	for index, userId in rawExpectedUserIds do
		if type(index) ~= "number" or index < 1 or index % 1 ~= 0 or index > GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE then
			return nil
		end
		if type(userId) ~= "number" or userId <= 0 or userId % 1 ~= 0 or userIds[userId] then
			return nil
		end

		userIds[userId] = true
		size += 1
	end

	if size < 1 or size > GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE then
		return nil
	end
	for index = 1, size do
		if rawExpectedUserIds[index] == nil then
			return nil
		end
	end
	if not userIds[player.UserId] then
		return nil
	end

	return {
		size = size,
		userIds = userIds,
	}
end

local function inspectInitialJoinData(player: Player)
	if initialJoinDataInspected then
		return
	end
	initialJoinDataInspected = true
	expectedParty = parseExpectedParty(player)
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

local function waitForExpectedPlayers(party: ExpectedParty): { Player }
	local deadline = os.clock() + GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS
	while true do
		local connectedPlayers = Players:GetPlayers()
		if #connectedPlayers == 0 then
			return {}
		end

		local readyPlayers: { Player } = {}
		for _, player in connectedPlayers do
			if party.userIds[player.UserId] and player:GetAttribute("IsAlive") == true then
				table.insert(readyPlayers, player)
			end
		end

		if #readyPlayers == party.size or os.clock() >= deadline then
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

function RunState.GetParticipantCount(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if participants[player.UserId] ~= nil then
			count += 1
		end
	end
	return count
end

function RunState.IsPlayerAliveInRun(player: Player): boolean
	return currentState == "Active" and participants[player.UserId] == true and player:GetAttribute("IsAlive") == true
end

function RunState.CanPlayerAct(player: Player): boolean
	return RunState.IsPlayerAliveInRun(player)
		and player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true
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
		inspectInitialJoinData(player)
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
	if not initialJoinDataInspected then
		local firstPlayer = Players:GetPlayers()[1]
		if firstPlayer then
			inspectInitialJoinData(firstPlayer)
		end
	end

	local useFastMode = RunService:IsStudio() and workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
	local startDelay = if useFastMode
		then GameConfig.STUDIO_TEST.RUN_START_DELAY_SECONDS
		else GameConfig.RUN.START_DELAY_SECONDS
	if startDelay > 0 then
		task.wait(startDelay)
	end

	local party = expectedParty
	local readyPlayers: { Player }
	if party then
		readyPlayers = waitForExpectedPlayers(party)
	else
		readyPlayers = waitForReadyPlayers()
	end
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

--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)

type RunStateName = "Waiting" | "Active" | "Won" | "Lost"

type ExpectedParty = {
	size: number,
	userIds: { [number]: boolean },
}

local RunState = {
	Priority = 10,
}

local currentState: RunStateName = "Waiting"
local currentMode: RunModeRules.Mode = "Normal"
local cinematicActive = false
local participants: { [number]: boolean } = {}
local expectedParty: ExpectedParty? = nil
local originalCrewSize: number? = nil
local originalCrewUserIds: { [number]: boolean } = {}
local initialJoinDataInspected = false
local awaitingExternalExpectedParty = false
local firstPlayerAdded = Instance.new("BindableEvent")
local stateChanged = Instance.new("BindableEvent")
local cinematicChanged = Instance.new("BindableEvent")
local playerReadyCheckInterval = GameConfig.RUN.PLAYER_READY_CHECK_INTERVAL_SECONDS

local function waitForPlayableWorld(): boolean
	local mapConfig = GameConfig.MAP_GENERATION
	local gameMap = workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		warn("[RunState] Workspace.GameMap is missing while waiting for the playable world")
		return false
	end
	local playableLevel = mapConfig.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL
	local readyAttribute = `{mapConfig.ATTRIBUTES.LEVEL_READY_PREFIX}{playableLevel}`
	while #Players:GetPlayers() > 0 do
		if gameMap:GetAttribute(mapConfig.ATTRIBUTES.STATE) == mapConfig.STATES.FAILED then
			warn("[RunState] World generation failed before the playable area became ready")
			return false
		end
		if gameMap:GetAttribute(readyAttribute) == true then
			return true
		end
		task.wait(mapConfig.PROGRESSIVE.READINESS_POLL_SECONDS)
	end
	return false
end

local function setCinematicActive(nextActive: boolean)
	if cinematicActive == nextActive then
		return
	end
	cinematicActive = nextActive
	workspace:SetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME, nextActive)
	cinematicChanged:Fire(nextActive)
end

local function setState(nextState: RunStateName)
	if currentState == nextState then
		return
	end
	if nextState ~= "Active" then
		setCinematicActive(false)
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
	-- An infinite run that passed day 100 ends as a win (docs/specs/infinite-mode.md).
	setState(RunModeRules.GetWipeResult(currentMode, workspace:GetAttribute("CurrentDay")))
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
	local teleportData = player:GetJoinData().TeleportData
	if type(teleportData) == "table" then
		local record = teleportData :: { [string]: any }
		if
			record.kind == GameConfig.FOUNDATION.RUN_SESSION.TELEPORT_DATA_KIND
			and record.version == GameConfig.FOUNDATION.RUN_SESSION.TELEPORT_DATA_VERSION
		then
			awaitingExternalExpectedParty = true
			return
		end
	end
	expectedParty = parseExpectedParty(player)
end

local function isReadyToParticipate(player: Player): boolean
	return player:GetAttribute("IsAlive") == true
		and player:GetAttribute("RunSessionAuthorized") ~= false
		and PlayerDataService.IsReady(player)
end

local function waitForReadyPlayers(): { Player }
	local deadline = os.clock()
		+ math.max(GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS, GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS)
	while true do
		local players = Players:GetPlayers()
		if #players == 0 then
			return {}
		end

		local readyPlayers: { Player } = {}
		for _, player in players do
			if isReadyToParticipate(player) then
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
	local arrivalDeadline = os.clock() + GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS
	local profileDeadline = os.clock() + GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS
	while true do
		local connectedPlayers = Players:GetPlayers()
		if #connectedPlayers == 0 then
			return {}
		end

		local readyPlayers: { Player } = {}
		local hasConnectedUnreadyPlayer = false
		for _, player in connectedPlayers do
			if party.userIds[player.UserId] then
				if isReadyToParticipate(player) then
					table.insert(readyPlayers, player)
				else
					hasConnectedUnreadyPlayer = true
				end
			end
		end

		local timestamp = os.clock()
		if
			#readyPlayers == party.size
			or timestamp >= profileDeadline
			or (timestamp >= arrivalDeadline and not hasConnectedUnreadyPlayer)
		then
			return readyPlayers
		end
		task.wait(playerReadyCheckInterval)
	end
end

-- Sets the run mode from the server-written route; only while the run is still waiting.
function RunState.SetMode(mode: unknown): boolean
	if currentState ~= "Waiting" then
		return false
	end
	currentMode = RunModeRules.Normalize(mode)
	workspace:SetAttribute(GameConfig.RUN.MODE_ATTRIBUTE, currentMode)
	return true
end

function RunState.GetMode(): RunModeRules.Mode
	return currentMode
end

function RunState.IsInfinite(): boolean
	return RunModeRules.IsInfinite(currentMode)
end

function RunState.GetState(): RunStateName
	return currentState
end

function RunState.GetOriginalCrewSize(): number?
	return originalCrewSize
end

function RunState.IsActive(): boolean
	return currentState == "Active"
end

function RunState.IsParticipant(player: Player): boolean
	return participants[player.UserId] ~= nil
end

-- The run's configured roster, including members who haven't arrived or are rejoining.
function RunState.GetOriginalCrewUserIds(): { number }
	local userIds: { number } = {}
	for userId in originalCrewUserIds do
		table.insert(userIds, userId)
	end
	table.sort(userIds)
	return userIds
end

function RunState.IsOriginalParticipantUserId(userId: number): boolean
	return originalCrewUserIds[userId] == true
end

function RunState.IsOriginalParticipant(player: Player): boolean
	return originalCrewUserIds[player.UserId] == true and player:GetAttribute("RunSessionAuthorized") ~= false
end

-- The dev panel's god mode (docs/specs/dev-panel.md): no damage, no oxygen or hunger drain. The
-- attribute is server-set by DevPanelSystem, and counts only in a dev run.
function RunState.IsDevGodMode(player: Player): boolean
	return DevRun.IsActive() and player:GetAttribute(DevPanelConfig.ATTRIBUTES.GOD_MODE) == true
end

function RunState.CanPlayerTakeDamage(player: Player): boolean
	if not RunState.IsPlayerAliveInRun(player) or cinematicActive or RunState.IsDevGodMode(player) then
		return false
	end
	local phase = workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
	return not (RunOpeningRules.IsPhase(phase) and RunOpeningRules.ShouldProtectVitals(phase))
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

function RunState.GetParticipantUserIds(): { number }
	local userIds: { number } = {}
	for userId in participants do
		table.insert(userIds, userId)
	end
	table.sort(userIds)
	return userIds
end

function RunState.IsParticipantUserId(userId: number): boolean
	return participants[userId] ~= nil
end

function RunState.IsPlayerAliveInRun(player: Player): boolean
	return currentState == "Active" and participants[player.UserId] == true and player:GetAttribute("IsAlive") == true
end

function RunState.IsCinematicActive(): boolean
	return cinematicActive
end

function RunState.SetCinematicActive(active: boolean): boolean
	if active and currentState ~= "Active" then
		return false
	end
	setCinematicActive(active)
	return true
end

function RunState.OnCinematicChanged(callback: (boolean) -> ()): RBXScriptConnection
	return cinematicChanged.Event:Connect(callback)
end

function RunState.CanPlayerAct(player: Player, action: RunOpeningRules.Action?): boolean
	return RunState.IsPlayerAliveInRun(player)
		and not cinematicActive
		and player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true
		and RunOpeningRules.CanPerformAction(workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE), action)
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

function RunState.ConfigureExpectedParty(userIds: { number }): boolean
	if currentState ~= "Waiting" or #userIds < 1 or #userIds > GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE then
		return false
	end
	local mapped: { [number]: boolean } = {}
	for index, userId in userIds do
		if
			type(index) ~= "number"
			or index < 1
			or index % 1 ~= 0
			or index > GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE
			or type(userId) ~= "number"
			or userId <= 0
			or userId % 1 ~= 0
			or mapped[userId]
		then
			return false
		end
		mapped[userId] = true
	end
	for index = 1, #userIds do
		if userIds[index] == nil then
			return false
		end
	end
	expectedParty = {
		size = #userIds,
		userIds = mapped,
	}
	awaitingExternalExpectedParty = false
	initialJoinDataInspected = true
	return true
end

function RunState.RestoreParticipant(player: Player, isAlive: boolean): boolean
	if currentState ~= "Active" or player.Parent ~= Players then
		return false
	end
	participants[player.UserId] = isAlive
	player:SetAttribute("RunParticipant", true)
	player:SetAttribute("IsAlive", isAlive)
	if not isAlive then
		evaluateLoss()
	end
	return true
end

function RunState.ExpireParticipant(userId: number)
	if currentState ~= "Active" or participants[userId] == nil then
		return
	end
	participants[userId] = false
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
	workspace:SetAttribute(GameConfig.RUN.MODE_ATTRIBUTE, currentMode)
	-- Studio skips lobby routing, so a Workspace attribute set before Play picks the mode.
	if RunService:IsStudio() then
		RunState.SetMode(workspace:GetAttribute(GameConfig.INFINITE_MODE.STUDIO_MODE_ATTRIBUTE))
	end
	workspace:SetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME, cinematicActive)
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
			if player:GetAttribute("RunSessionGraceActive") ~= true then
				participants[player.UserId] = false
				evaluateLoss()
			end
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
	if awaitingExternalExpectedParty and expectedParty == nil then
		local expectedPartyDeadline = os.clock() + GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS
		while
			awaitingExternalExpectedParty
			and expectedParty == nil
			and #Players:GetPlayers() > 0
			and os.clock() < expectedPartyDeadline
		do
			task.wait(playerReadyCheckInterval)
		end
	end
	if not waitForPlayableWorld() then
		return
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
	-- Freeze the admitted Studio crew, or the configured expedition roster even
	-- when a roster member arrives late. Rejoins never resize expedition stock.
	originalCrewSize = if party then party.size else #readyPlayers
	table.clear(originalCrewUserIds)
	if party then
		for userId in party.userIds do
			originalCrewUserIds[userId] = true
		end
	else
		for _, player in readyPlayers do
			originalCrewUserIds[player.UserId] = true
		end
	end
	setState("Active")
	evaluateLoss()
end

return RunState

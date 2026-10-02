--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)

type SprintRequestData = {
	enabled: boolean,
}

type PlayerSprintState = {
	intent: boolean,
	active: boolean,
	humanoid: Humanoid?,
	characterAddedConnection: RBXScriptConnection?,
	characterRemovingConnection: RBXScriptConnection?,
	characterChildConnection: RBXScriptConnection?,
	queueSelectionChangedConnection: RBXScriptConnection?,
	humanoidDiedConnection: RBXScriptConnection?,
	walkSpeedConnection: RBXScriptConnection?,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

local SPRINTING_ATTRIBUTE = "IsSprinting"

local LobbySprintSystem = {
	Priority = 76,
}

local statesByPlayer: { [Player]: PlayerSprintState } = {}
local requestWindows: { [Player]: RequestWindow } = {}

local function validateConfig()
	if
		GameConfig.LOBBY_MOVEMENT.WALK_SPEED <= 0
		or GameConfig.LOBBY_MOVEMENT.SPRINT_SPEED <= GameConfig.LOBBY_MOVEMENT.WALK_SPEED
		or GameConfig.NETWORK.REQUEST_WINDOW_SECONDS <= 0
		or GameConfig.NETWORK.MAX_REQUESTS_PER_SECOND <= 0
	then
		error("[LobbySprintSystem] Sprint configuration is invalid", 2)
	end
end

local function allowRequest(player: Player): boolean
	local now = os.clock()
	local requestWindow = requestWindows[player]
	if requestWindow == nil or now - requestWindow.startedAt >= GameConfig.NETWORK.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = {
			startedAt = now,
			count = 1,
		}
		return true
	end
	if requestWindow.count >= GameConfig.NETWORK.MAX_REQUESTS_PER_SECOND then
		return false
	end
	requestWindow.count += 1
	return true
end

local function getExpectedWalkSpeed(state: PlayerSprintState): number
	return if state.active then GameConfig.LOBBY_MOVEMENT.SPRINT_SPEED else GameConfig.LOBBY_MOVEMENT.WALK_SPEED
end

local function applySprintState(player: Player, state: PlayerSprintState)
	local humanoid = state.humanoid
	local character = player.Character
	local canUseHumanoid = humanoid ~= nil
		and character ~= nil
		and humanoid.Parent ~= nil
		and humanoid.Health > 0
		and humanoid:IsDescendantOf(character)
	state.active = state.intent and canUseHumanoid
	player:SetAttribute(SPRINTING_ATTRIBUTE, state.active)

	if humanoid ~= nil and humanoid.Parent ~= nil then
		local expectedWalkSpeed = getExpectedWalkSpeed(state)
		if humanoid.WalkSpeed ~= expectedWalkSpeed then
			humanoid.WalkSpeed = expectedWalkSpeed
		end
	end
end

local function disconnectHumanoid(state: PlayerSprintState)
	if state.humanoidDiedConnection ~= nil then
		state.humanoidDiedConnection:Disconnect()
		state.humanoidDiedConnection = nil
	end
	if state.walkSpeedConnection ~= nil then
		state.walkSpeedConnection:Disconnect()
		state.walkSpeedConnection = nil
	end
	state.humanoid = nil
end

local function bindHumanoid(player: Player, state: PlayerSprintState, humanoid: Humanoid)
	disconnectHumanoid(state)
	state.humanoid = humanoid
	state.humanoidDiedConnection = humanoid.Died:Connect(function()
		if statesByPlayer[player] ~= state or state.humanoid ~= humanoid then
			return
		end
		state.intent = false
		applySprintState(player, state)
	end)
	state.walkSpeedConnection = humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		if statesByPlayer[player] ~= state or state.humanoid ~= humanoid then
			return
		end
		local expectedWalkSpeed = getExpectedWalkSpeed(state)
		if humanoid.WalkSpeed ~= expectedWalkSpeed then
			humanoid.WalkSpeed = expectedWalkSpeed
		end
	end)
	applySprintState(player, state)
end

local function bindCharacter(player: Player, state: PlayerSprintState, character: Model)
	if state.characterChildConnection ~= nil then
		state.characterChildConnection:Disconnect()
		state.characterChildConnection = nil
	end
	disconnectHumanoid(state)
	state.intent = false
	state.active = false
	player:SetAttribute(SPRINTING_ATTRIBUTE, false)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		bindHumanoid(player, state, humanoid)
		return
	end

	state.characterChildConnection = character.ChildAdded:Connect(function(child)
		if not child:IsA("Humanoid") or player.Character ~= character or statesByPlayer[player] ~= state then
			return
		end
		if state.characterChildConnection ~= nil then
			state.characterChildConnection:Disconnect()
			state.characterChildConnection = nil
		end
		bindHumanoid(player, state, child)
	end)
end

local function clearCharacter(player: Player, state: PlayerSprintState, character: Model)
	if player.Character ~= character then
		return
	end
	if state.characterChildConnection ~= nil then
		state.characterChildConnection:Disconnect()
		state.characterChildConnection = nil
	end
	disconnectHumanoid(state)
	state.intent = false
	state.active = false
	player:SetAttribute(SPRINTING_ATTRIBUTE, false)
end

local function setupPlayer(player: Player)
	if statesByPlayer[player] ~= nil then
		return
	end

	local state: PlayerSprintState = {
		intent = false,
		active = false,
		humanoid = nil,
		characterAddedConnection = nil,
		characterRemovingConnection = nil,
		characterChildConnection = nil,
		queueSelectionChangedConnection = nil,
		humanoidDiedConnection = nil,
		walkSpeedConnection = nil,
	}
	statesByPlayer[player] = state
	player:SetAttribute(SPRINTING_ATTRIBUTE, false)
	state.characterAddedConnection = player.CharacterAdded:Connect(function(character)
		if statesByPlayer[player] == state then
			bindCharacter(player, state, character)
		end
	end)
	state.characterRemovingConnection = player.CharacterRemoving:Connect(function(character)
		if statesByPlayer[player] == state then
			clearCharacter(player, state, character)
		end
	end)
	state.queueSelectionChangedConnection = player
		:GetAttributeChangedSignal(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME)
		:Connect(function()
			if
				statesByPlayer[player] == state
				and player:GetAttribute(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true
			then
				state.intent = false
				applySprintState(player, state)
			end
		end)

	local character = player.Character
	if character ~= nil then
		bindCharacter(player, state, character)
	end
end

local function cleanupPlayer(player: Player)
	local state = statesByPlayer[player]
	if state == nil then
		return
	end
	if state.characterAddedConnection ~= nil then
		state.characterAddedConnection:Disconnect()
	end
	if state.characterRemovingConnection ~= nil then
		state.characterRemovingConnection:Disconnect()
	end
	if state.characterChildConnection ~= nil then
		state.characterChildConnection:Disconnect()
	end
	if state.queueSelectionChangedConnection ~= nil then
		state.queueSelectionChangedConnection:Disconnect()
	end
	disconnectHumanoid(state)
	statesByPlayer[player] = nil
	requestWindows[player] = nil
end

function LobbySprintSystem.SetSprintIntent(player: Player, enabled: boolean): boolean
	local state = statesByPlayer[player]
	if state == nil or player.Parent ~= Players then
		return false
	end

	if not enabled then
		state.intent = false
		applySprintState(player, state)
		return true
	end

	if player:GetAttribute(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true then
		state.intent = false
		applySprintState(player, state)
		return false
	end
	local humanoid = state.humanoid
	if humanoid == nil or humanoid.Health <= 0 then
		state.intent = false
		applySprintState(player, state)
		return false
	end

	state.intent = true
	applySprintState(player, state)
	return state.active
end

function LobbySprintSystem.Init()
	validateConfig()
	Network.Packets.SprintRequest.listen(function(data: SprintRequestData, player: Player?)
		if player ~= nil and (not data.enabled or allowRequest(player)) then
			LobbySprintSystem.SetSprintIntent(player, data.enabled)
		end
	end)
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(cleanupPlayer)

	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return LobbySprintSystem

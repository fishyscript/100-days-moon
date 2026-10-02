--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local HungerSystem = require(script.Parent.HungerSystem)
local RunState = require(script.Parent.RunState)

type SprintRequestData = {
	enabled: boolean,
}

type PlayerSprintState = {
	intent: boolean,
	active: boolean,
	lastEnableRequestAt: number,
	humanoid: Humanoid?,
	characterAddedConnection: RBXScriptConnection?,
	characterChildConnection: RBXScriptConnection?,
	hungerChangedConnection: RBXScriptConnection?,
	aliveChangedConnection: RBXScriptConnection?,
	craftingChangedConnection: RBXScriptConnection?,
	classChangedConnection: RBXScriptConnection?,
	humanoidDiedConnection: RBXScriptConnection?,
	walkSpeedConnection: RBXScriptConnection?,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

local SPRINTING_ATTRIBUTE = "IsSprinting"

local SprintSystem = {
	Priority = 76,
}

local statesByPlayer: { [Player]: PlayerSprintState } = {}
local requestWindows: { [Player]: RequestWindow } = {}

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

local function validateConfig()
	if
		GameConfig.SPRINT.WALK_SPEED <= 0
		or GameConfig.SPRINT.SPRINT_SPEED <= GameConfig.SPRINT.WALK_SPEED
		or GameConfig.SPRINT.REQUEST_COOLDOWN_SECONDS < 0
		or GameConfig.SPRINT.MOVEMENT_SPEED_THRESHOLD < 0
		or GameConfig.SPRINT.SPRINT_SPEED_DETECTION_THRESHOLD <= GameConfig.SPRINT.WALK_SPEED
		or GameConfig.SPRINT.SPRINT_SPEED_DETECTION_THRESHOLD > GameConfig.SPRINT.SPRINT_SPEED
	then
		error("[SprintSystem] Sprint speeds and request settings are invalid", 2)
	end
end

local function getExpectedWalkSpeed(player: Player, state: PlayerSprintState): number
	local baseSpeed = if state.active then GameConfig.SPRINT.SPRINT_SPEED else GameConfig.SPRINT.WALK_SPEED
	return baseSpeed * ClassState.GetModifier(player, "movementSpeedMultiplier")
end

local function applySprintState(player: Player, state: PlayerSprintState)
	local humanoid = state.humanoid
	local character = player.Character
	local canUseHumanoid = humanoid ~= nil
		and character ~= nil
		and humanoid.Parent ~= nil
		and humanoid.Health > 0
		and humanoid:IsDescendantOf(character)
	local active = state.intent and canUseHumanoid and HungerSystem.CanSprint(player)
	state.active = active
	player:SetAttribute(SPRINTING_ATTRIBUTE, active)

	if humanoid ~= nil and humanoid.Parent ~= nil then
		local expectedWalkSpeed = getExpectedWalkSpeed(player, state)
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
		local expectedWalkSpeed = getExpectedWalkSpeed(player, state)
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

local function setupPlayer(player: Player)
	if statesByPlayer[player] ~= nil then
		return
	end

	local state: PlayerSprintState = {
		intent = false,
		active = false,
		lastEnableRequestAt = -math.huge,
		humanoid = nil,
		characterAddedConnection = nil,
		characterChildConnection = nil,
		hungerChangedConnection = nil,
		aliveChangedConnection = nil,
		craftingChangedConnection = nil,
		classChangedConnection = nil,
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
	state.hungerChangedConnection = player:GetAttributeChangedSignal("Hunger"):Connect(function()
		if statesByPlayer[player] ~= state then
			return
		end
		local hunger = HungerSystem.GetHunger(player)
		if hunger == nil or hunger <= 0 then
			state.intent = false
		end
		applySprintState(player, state)
	end)
	state.aliveChangedConnection = player:GetAttributeChangedSignal("IsAlive"):Connect(function()
		if statesByPlayer[player] ~= state then
			return
		end
		if player:GetAttribute("IsAlive") ~= true then
			state.intent = false
		end
		applySprintState(player, state)
	end)
	state.classChangedConnection = player
		:GetAttributeChangedSignal(GameConfig.CLASSES.ATTRIBUTES.EXPEDITION_CLASS_ID)
		:Connect(function()
			if statesByPlayer[player] == state then
				applySprintState(player, state)
			end
		end)
	state.craftingChangedConnection = player
		:GetAttributeChangedSignal(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME)
		:Connect(function()
			if statesByPlayer[player] ~= state then
				return
			end
			if player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true then
				state.intent = false
			end
			applySprintState(player, state)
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
	if state.characterChildConnection ~= nil then
		state.characterChildConnection:Disconnect()
	end
	if state.hungerChangedConnection ~= nil then
		state.hungerChangedConnection:Disconnect()
	end
	if state.aliveChangedConnection ~= nil then
		state.aliveChangedConnection:Disconnect()
	end
	if state.classChangedConnection ~= nil then
		state.classChangedConnection:Disconnect()
	end
	if state.craftingChangedConnection ~= nil then
		state.craftingChangedConnection:Disconnect()
	end
	disconnectHumanoid(state)
	statesByPlayer[player] = nil
	requestWindows[player] = nil
end

function SprintSystem.SetSprintIntent(player: Player, enabled: boolean): boolean
	local state = statesByPlayer[player]
	if state == nil or player.Parent ~= Players then
		return false
	end

	if not enabled then
		state.intent = false
		applySprintState(player, state)
		return true
	end

	local now = os.clock()
	if now - state.lastEnableRequestAt < GameConfig.SPRINT.REQUEST_COOLDOWN_SECONDS then
		return false
	end
	state.lastEnableRequestAt = now
	local humanoid = state.humanoid
	if not HungerSystem.CanSprint(player) or humanoid == nil or humanoid.Health <= 0 then
		state.intent = false
		applySprintState(player, state)
		return false
	end

	state.intent = true
	applySprintState(player, state)
	return state.active
end

function SprintSystem.Init()
	validateConfig()

	Network.Packets.SprintRequest.listen(function(data: SprintRequestData, player: Player?)
		if player ~= nil and allowRequest(player) then
			SprintSystem.SetSprintIntent(player, data.enabled)
		end
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(cleanupPlayer)
	RunState.OnStateChanged(function(nextState)
		for player, state in statesByPlayer do
			if nextState ~= "Active" then
				state.intent = false
			end
			applySprintState(player, state)
		end
	end)

	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return SprintSystem

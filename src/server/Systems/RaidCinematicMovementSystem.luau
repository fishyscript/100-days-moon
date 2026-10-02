--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(script.Parent.RunState)
local SprintSystem = require(script.Parent.SprintSystem)

type LockRecord = {
	character: Model,
	root: BasePart,
	wasAnchored: boolean,
	anchoredChanged: RBXScriptConnection?,
}

type PlayerConnections = {
	characterAdded: RBXScriptConnection,
	characterRemoving: RBXScriptConnection,
	participantChanged: RBXScriptConnection,
	aliveChanged: RBXScriptConnection,
}

local RaidCinematicMovementSystem = {
	Priority = 77,
}

local lockRecords: { [Player]: LockRecord } = {}
local playerConnections: { [Player]: PlayerConnections } = {}
local cinematicGeneration = 0

local function shouldLock(player: Player): boolean
	return RunState.IsCinematicActive()
		and RunState.IsParticipant(player)
		and player:GetAttribute("RunParticipant") == true
		and player:GetAttribute("IsAlive") == true
end

local function releasePlayer(player: Player)
	local record = lockRecords[player]
	if record == nil then
		return
	end
	lockRecords[player] = nil
	if record.anchoredChanged ~= nil then
		record.anchoredChanged:Disconnect()
		record.anchoredChanged = nil
	end
	if record.root.Parent ~= nil and player.Character == record.character then
		record.root.Anchored = record.wasAnchored
	end
end

local function lockCurrentCharacter(player: Player, generation: number)
	if generation ~= cinematicGeneration or not shouldLock(player) then
		return
	end
	local character = player.Character
	if character == nil or character.Parent == nil then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end

	local existing = lockRecords[player]
	if existing ~= nil then
		if existing.character == character and existing.root == root then
			if not root.Anchored then
				root.Anchored = true
			end
			return
		end
		releasePlayer(player)
	end

	SprintSystem.SetSprintIntent(player, false)
	local record: LockRecord = {
		character = character,
		root = root,
		wasAnchored = root.Anchored,
		anchoredChanged = nil,
	}
	lockRecords[player] = record
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = true
	record.anchoredChanged = root:GetPropertyChangedSignal("Anchored"):Connect(function()
		if lockRecords[player] == record and shouldLock(player) and root.Parent ~= nil and not root.Anchored then
			root.Anchored = true
		end
	end)
end

local function reconcilePlayer(player: Player)
	local generation = cinematicGeneration
	if not shouldLock(player) then
		releasePlayer(player)
		return
	end

	SprintSystem.SetSprintIntent(player, false)
	local character = player.Character
	if character == nil then
		return
	end
	if character:FindFirstChild("HumanoidRootPart") ~= nil then
		lockCurrentCharacter(player, generation)
		return
	end

	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS)
		if root ~= nil and player.Character == character then
			lockCurrentCharacter(player, generation)
		end
	end)
end

local function watchPlayer(player: Player)
	if playerConnections[player] ~= nil then
		return
	end
	playerConnections[player] = {
		characterAdded = player.CharacterAdded:Connect(function()
			task.defer(reconcilePlayer, player)
		end),
		characterRemoving = player.CharacterRemoving:Connect(function(character)
			local record = lockRecords[player]
			if record ~= nil and record.character == character then
				releasePlayer(player)
			end
		end),
		participantChanged = player:GetAttributeChangedSignal("RunParticipant"):Connect(function()
			reconcilePlayer(player)
		end),
		aliveChanged = player:GetAttributeChangedSignal("IsAlive"):Connect(function()
			reconcilePlayer(player)
		end),
	}
	if RunState.IsCinematicActive() then
		task.defer(reconcilePlayer, player)
	end
end

local function unwatchPlayer(player: Player)
	releasePlayer(player)
	local connections = playerConnections[player]
	if connections == nil then
		return
	end
	connections.characterAdded:Disconnect()
	connections.characterRemoving:Disconnect()
	connections.participantChanged:Disconnect()
	connections.aliveChanged:Disconnect()
	playerConnections[player] = nil
end

function RaidCinematicMovementSystem.Init()
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(unwatchPlayer)
	RunState.OnCinematicChanged(function(active)
		cinematicGeneration += 1
		if active then
			for _, player in Players:GetPlayers() do
				reconcilePlayer(player)
			end
			return
		end
		for player in lockRecords do
			releasePlayer(player)
		end
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return RaidCinematicMovementSystem

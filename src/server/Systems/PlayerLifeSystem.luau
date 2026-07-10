--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)

local PlayerLifeSystem = {
	Priority = 70,
}

local deathHandled: { [Player]: boolean } = {}

local function getDropPosition(player: Player): Vector3
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return Vector3.zero
end

local function ragdoll(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.AutoRotate = false
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end

	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Name ~= "RootJoint" then
			local part0 = descendant.Part0
			local part1 = descendant.Part1
			if part0 and part1 then
				local attachment0 = Instance.new("Attachment")
				attachment0.Name = `{descendant.Name}Ragdoll0`
				attachment0.CFrame = descendant.C0
				attachment0.Parent = part0

				local attachment1 = Instance.new("Attachment")
				attachment1.Name = `{descendant.Name}Ragdoll1`
				attachment1.CFrame = descendant.C1
				attachment1.Parent = part1

				local socket = Instance.new("BallSocketConstraint")
				socket.Name = `{descendant.Name}RagdollSocket`
				socket.Attachment0 = attachment0
				socket.Attachment1 = attachment1
				socket.LimitsEnabled = true
				socket.UpperAngle = GameConfig.RAGDOLL.SOCKET_UPPER_ANGLE
				socket.TwistLimitsEnabled = true
				socket.TwistLowerAngle = GameConfig.RAGDOLL.SOCKET_TWIST_LOWER_ANGLE
				socket.TwistUpperAngle = GameConfig.RAGDOLL.SOCKET_TWIST_UPPER_ANGLE
				socket.Parent = part0
				descendant.Enabled = false
			end
		elseif descendant:IsA("BasePart") then
			descendant.CanCollide = descendant.Name ~= "HumanoidRootPart"
			local canSetOwnership = descendant:CanSetNetworkOwnership()
			if canSetOwnership then
				descendant:SetNetworkOwner(nil)
			end
		end
	end
end

local function handleDeath(player: Player, character: Model)
	if deathHandled[player] then
		return
	end
	deathHandled[player] = true
	player:SetAttribute("IsAlive", false)
	RunState.ReportDeath(player)
	SackSystem.SpillContents(player, getDropPosition(player))
	ragdoll(character)
end

local function prepareCharacter(player: Player, character: Model)
	deathHandled[player] = false
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	player:SetAttribute("IsAlive", true)
	RunState.ReportAlive(player)
	humanoid.Died:Connect(function()
		handleDeath(player, character)
	end)
end

local function loadWaitingPlayer(player: Player)
	player:SetAttribute("IsAlive", false)
	player:SetAttribute("RunParticipant", false)
	if RunState.GetState() ~= "Waiting" then
		return
	end

	local ok, message = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok then
		warn(`[PlayerLifeSystem] Failed to load {player.Name}: {message}`)
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		prepareCharacter(player, character)
	end)
	task.spawn(loadWaitingPlayer, player)
end

function PlayerLifeSystem.IsAlive(player: Player): boolean
	return player:GetAttribute("IsAlive") == true
end

function PlayerLifeSystem.KillForOxygen(player: Player)
	if not PlayerLifeSystem.IsAlive(player) then
		return
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		humanoid.Health = 0
	end
end

function PlayerLifeSystem.GetAlivePlayers(): { Player }
	local alive = {}
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) and PlayerLifeSystem.IsAlive(player) then
			table.insert(alive, player)
		end
	end
	return alive
end

function PlayerLifeSystem.Init()
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		SackSystem.SpillContents(player, getDropPosition(player))
		deathHandled[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return PlayerLifeSystem

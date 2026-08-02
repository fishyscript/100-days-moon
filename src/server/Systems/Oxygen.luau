--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerLifeSystem = require(script.Parent.PlayerLifeSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

local Oxygen = {
	Priority = 80,
}

local activeSignal = Instance.new("BindableEvent")

local function validateConfig()
	if GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER < 1 then
		error("[Oxygen] Sprint drain multiplier must be at least 1", 2)
	end
end

local function isActivelySprinting(player: Player, root: BasePart): boolean
	if player:GetAttribute("IsSprinting") ~= true then
		return false
	end

	local velocity = root.AssemblyLinearVelocity
	local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	return horizontalSpeed == horizontalSpeed
		and horizontalSpeed < math.huge
		and horizontalSpeed > GameConfig.SPRINT.MOVEMENT_SPEED_THRESHOLD
end

local function initializePlayer(player: Player)
	player:SetAttribute("Oxygen", GameConfig.OXYGEN.MAX)
	player:SetAttribute("MaxOxygen", GameConfig.OXYGEN.MAX)
	player:SetAttribute("IsInsideShield", false)
	player.CharacterAdded:Connect(function()
		player:SetAttribute("Oxygen", GameConfig.OXYGEN.MAX)
		player:SetAttribute("IsInsideShield", false)
	end)
end

local function updatePlayer(player: Player)
	if not RunState.IsParticipant(player) or not PlayerLifeSystem.IsAlive(player) then
		return
	end

	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return
	end

	local isInsideShield = ShieldGenerator.IsPositionInsideActiveShield(root.Position)
	player:SetAttribute("IsInsideShield", isInsideShield)

	local current = player:GetAttribute("Oxygen")
	local oxygen = if type(current) == "number" then current else GameConfig.OXYGEN.MAX
	local drainMultiplier = if isActivelySprinting(player, root) then GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER else 1
	local rate = if isInsideShield
		then GameConfig.OXYGEN.REGEN_PER_SECOND
		else -GameConfig.OXYGEN.DRAIN_PER_SECOND * drainMultiplier
	local nextOxygen = math.clamp(oxygen + rate * GameConfig.OXYGEN.UPDATE_INTERVAL_SECONDS, 0, GameConfig.OXYGEN.MAX)
	player:SetAttribute("Oxygen", nextOxygen)

	if nextOxygen <= 0 then
		PlayerLifeSystem.ApplyOxygenDamage(player)
	end
end

function Oxygen.Init()
	validateConfig()
	Players.PlayerAdded:Connect(initializePlayer)
	for _, player in Players:GetPlayers() do
		initializePlayer(player)
	end
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			activeSignal:Fire()
		end
	end)
end

function Oxygen.Start()
	if not RunState.IsActive() then
		activeSignal.Event:Wait()
	end
	while RunState.IsActive() do
		for _, player in Players:GetPlayers() do
			updatePlayer(player)
		end
		task.wait(GameConfig.OXYGEN.UPDATE_INTERVAL_SECONDS)
	end
end

return Oxygen

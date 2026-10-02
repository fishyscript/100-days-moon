--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local PlayerLifeSystem = require(script.Parent.PlayerLifeSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)

local Oxygen = {
	Priority = 80,
}

local activeSignal = Instance.new("BindableEvent")
local OXYGEN_TIER_ATTRIBUTE_NAME = UpgradeCatalog.GetOxygenTierAttributeName()
local RESERVE = GameConfig.RUN_OPENING.OXYGEN_RESERVE
local reserveUsedByUserId: { [number]: boolean } = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function validateConfig()
	local baseMaximum = UpgradeCatalog.GetOxygenMaxForTier(0)
	if
		not isFiniteNumber(GameConfig.OXYGEN.MAX)
		or GameConfig.OXYGEN.MAX <= 0
		or not isFiniteNumber(GameConfig.OXYGEN.STARTING)
		or GameConfig.OXYGEN.STARTING <= 0
		or GameConfig.OXYGEN.STARTING > GameConfig.OXYGEN.MAX
	then
		error("[Oxygen] Starting oxygen must be positive and no greater than maximum oxygen", 2)
	end
	if baseMaximum ~= GameConfig.OXYGEN.MAX then
		error("[Oxygen] Oxygen capacity tier 0 must match the configured base maximum", 2)
	end
	if GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER < 1 then
		error("[Oxygen] Sprint drain multiplier must be at least 1", 2)
	end
	if
		not isFiniteNumber(GameConfig.OXYGEN.TUTORIAL_DRAIN_MULTIPLIER)
		or GameConfig.OXYGEN.TUTORIAL_DRAIN_MULTIPLIER <= 0
		or GameConfig.OXYGEN.TUTORIAL_DRAIN_MULTIPLIER >= 1
	then
		error("[Oxygen] Tutorial drain multiplier must be between 0 and 1", 2)
	end
	if
		not isFiniteNumber(GameConfig.OXYGEN.LOW_WARNING_RATIO)
		or GameConfig.OXYGEN.LOW_WARNING_RATIO <= 0
		or GameConfig.OXYGEN.LOW_WARNING_RATIO >= 1
		or not isFiniteNumber(GameConfig.OXYGEN.SUFFOCATION_DAMAGE_PER_SECOND)
		or GameConfig.OXYGEN.SUFFOCATION_DAMAGE_PER_SECOND <= 0
	then
		error("[Oxygen] Warning ratio and suffocation damage must be positive and finite", 2)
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

function Oxygen.GetCapacityTier(player: Player): number
	local tier = player:GetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME)
	if
		type(tier) == "number"
		and tier == tier
		and tier >= 0
		and tier % 1 == 0
		and UpgradeCatalog.GetOxygenMaxForTier(tier) ~= nil
	then
		return tier
	end
	return 0
end

function Oxygen.GetMaxOxygen(player: Player): number
	return UpgradeCatalog.GetOxygenMaxForTier(Oxygen.GetCapacityTier(player)) or GameConfig.OXYGEN.MAX
end

function Oxygen.RestoreCapacityTier(player: Player, tier: number): boolean
	if player.Parent ~= Players or not isFiniteNumber(tier) or tier < 0 or tier % 1 ~= 0 then
		return false
	end
	local maximum = UpgradeCatalog.GetOxygenMaxForTier(tier)
	if maximum == nil or not isFiniteNumber(maximum) or maximum < GameConfig.OXYGEN.STARTING then
		return false
	end
	player:SetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME, tier)
	player:SetAttribute("MaxOxygen", maximum)
	return true
end

function Oxygen.CanApplyCapacityUpgrade(player: Player, itemType: string): boolean
	if player.Parent ~= Players or not RunState.IsPlayerAliveInRun(player) then
		return false
	end
	return UpgradeCatalog.Get(itemType) ~= nil
		and UpgradeCatalog.CanApplyOxygenUpgrade(Oxygen.GetCapacityTier(player), itemType)
end

function Oxygen.TryApplyCapacityUpgrade(player: Player, itemType: string): boolean
	if not Oxygen.CanApplyCapacityUpgrade(player, itemType) then
		return false
	end
	local item = UpgradeCatalog.Get(itemType)
	if item == nil then
		return false
	end
	return Oxygen.RestoreCapacityTier(player, item.tier)
end

local function initializePlayer(player: Player)
	player:SetAttribute(RESERVE.USED_ATTRIBUTE_NAME, false)
	player:SetAttribute(RESERVE.ENDS_AT_ATTRIBUTE_NAME, 0)
	player:SetAttribute("Oxygen", GameConfig.OXYGEN.STARTING)
	player:SetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME, 0)
	player:SetAttribute("MaxOxygen", GameConfig.OXYGEN.MAX)
	player:SetAttribute("IsInsideShield", false)
	player.CharacterAdded:Connect(function()
		player:SetAttribute("Oxygen", GameConfig.OXYGEN.STARTING)
		player:SetAttribute("IsInsideShield", false)
	end)
end

local function areVitalsProtected(): boolean
	local phase = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
	return RunOpeningRules.IsPhase(phase) and RunOpeningRules.ShouldProtectVitals(phase :: RunOpeningRules.Phase)
end

local function updatePlayer(player: Player)
	if
		areVitalsProtected()
		or RunState.IsCinematicActive()
		or not RunState.IsParticipant(player)
		or not PlayerLifeSystem.IsAlive(player)
	then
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
	local oxygen = if type(current) == "number" then current else GameConfig.OXYGEN.STARTING
	local reserveEndsAt = player:GetAttribute(RESERVE.ENDS_AT_ATTRIBUTE_NAME)
	if type(reserveEndsAt) == "number" and Workspace:GetServerTimeNow() < reserveEndsAt then
		return
	end
	local drainMultiplier = if isActivelySprinting(player, root) then GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER else 1
	if TutorialProgressSystem.IsTutorialActive(player) then
		drainMultiplier *= GameConfig.OXYGEN.TUTORIAL_DRAIN_MULTIPLIER
	end
	local rate = if isInsideShield
		then GameConfig.OXYGEN.REGEN_PER_SECOND
		else -GameConfig.OXYGEN.DRAIN_PER_SECOND * drainMultiplier
	local nextOxygen =
		math.clamp(oxygen + rate * GameConfig.OXYGEN.UPDATE_INTERVAL_SECONDS, 0, Oxygen.GetMaxOxygen(player))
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
	ShieldGenerator.OnPowerChanged(function(active, hasEverActivated)
		local phase = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
		if not RunState.IsActive() then
			return
		end
		for _, player in Players:GetPlayers() do
			if
				RunState.IsPlayerAliveInRun(player)
				and RunOpeningRules.CanActivateOxygenReserve(
					phase,
					hasEverActivated,
					active,
					reserveUsedByUserId[player.UserId] == true
				)
			then
				reserveUsedByUserId[player.UserId] = true
				player:SetAttribute("Oxygen", Oxygen.GetMaxOxygen(player))
				player:SetAttribute(RESERVE.USED_ATTRIBUTE_NAME, true)
				player:SetAttribute(
					RESERVE.ENDS_AT_ATTRIBUTE_NAME,
					Workspace:GetServerTimeNow() + RESERVE.DURATION_SECONDS
				)
			end
		end
	end)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			table.clear(reserveUsedByUserId)
			for _, player in Players:GetPlayers() do
				player:SetAttribute(RESERVE.USED_ATTRIBUTE_NAME, false)
				player:SetAttribute(RESERVE.ENDS_AT_ATTRIBUTE_NAME, 0)
			end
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

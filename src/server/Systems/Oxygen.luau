--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AirZoneRules = require(ReplicatedStorage.Shared.Modules.AirZoneRules)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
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
local capacityUpgraded = Instance.new("BindableEvent")
local OXYGEN_TIER_ATTRIBUTE_NAME = UpgradeCatalog.GetOxygenTierAttributeName()
local REFUELING = GameConfig.RUN_OPENING.REFUELING
local AIR_ZONE_ATTRIBUTE_NAME = GameConfig.OXYGEN.AIR_ZONE_ATTRIBUTE_NAME
local lastUpdateAtByPlayer: { [Player]: number } = {}
-- Air zones by owner id (a finished Signal Beacon is "Beacon:<siteId>"). Cleared on every run
-- state change, so none outlives its run.
local airZones: { [string]: AirZoneRules.Zone } = {}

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
	if not isFiniteNumber(GameConfig.OXYGEN.REFILL_SECONDS) or GameConfig.OXYGEN.REFILL_SECONDS <= 0 then
		error("[Oxygen] Refill duration must be positive and finite", 2)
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
	if not Oxygen.RestoreCapacityTier(player, item.tier) then
		return false
	end
	capacityUpgraded:Fire(player)
	return true
end

-- Fills a living run player's tank to their maximum at once (the Lava Tube's air pocket). False
-- for a player who isn't alive in the run.
function Oxygen.Refill(player: Player): boolean
	if player.Parent ~= Players or not RunState.IsPlayerAliveInRun(player) then
		return false
	end
	player:SetAttribute("Oxygen", Oxygen.GetMaxOxygen(player))
	return true
end

-- Fires when a player uses an oxygen-capacity upgrade (not when a tier is restored).
function Oxygen.OnCapacityUpgraded(callback: (Player) -> ()): RBXScriptConnection
	return capacityUpgraded.Event:Connect(callback)
end

local function clearAirZones()
	table.clear(airZones)
	for _, player in Players:GetPlayers() do
		player:SetAttribute(AIR_ZONE_ATTRIBUTE_NAME, false)
	end
end

-- Adds or replaces the air zone `id`, or removes it when `zone` is nil. Inside one, a living
-- player refills over time like in the dome (docs/specs/beacon-oxygen-zone.md). False for an
-- invalid zone, which is refused with a warning. Server only: no client can reach it.
function Oxygen.SetAirZone(id: string, zone: AirZoneRules.Zone?): boolean
	if zone == nil then
		airZones[id] = nil
		return true
	end
	local problem = AirZoneRules.ValidateZone(zone)
	if problem ~= nil then
		warn(`[Oxygen] Refused air zone {id}: {problem}`)
		return false
	end
	airZones[id] = table.freeze(table.clone(zone))
	return true
end

local function initializePlayer(player: Player)
	player:SetAttribute("Oxygen", GameConfig.OXYGEN.STARTING)
	player:SetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME, 0)
	player:SetAttribute("MaxOxygen", GameConfig.OXYGEN.MAX)
	player:SetAttribute("IsInsideShield", false)
	player:SetAttribute(AIR_ZONE_ATTRIBUTE_NAME, false)
	player.CharacterAdded:Connect(function()
		player:SetAttribute("Oxygen", GameConfig.OXYGEN.STARTING)
		player:SetAttribute("IsInsideShield", false)
		player:SetAttribute(AIR_ZONE_ATTRIBUTE_NAME, false)
	end)
end

local function areVitalsProtected(): boolean
	local phase = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
	return RunOpeningRules.IsPhase(phase) and RunOpeningRules.ShouldProtectVitals(phase :: RunOpeningRules.Phase)
end

local function updatePlayer(player: Player)
	local now = Workspace:GetServerTimeNow()
	local elapsed = math.max(0, now - (lastUpdateAtByPlayer[player] or now))
	lastUpdateAtByPlayer[player] = now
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
	local zoneRefillSeconds = AirZoneRules.GetRefillSeconds(airZones, root.Position)
	player:SetAttribute(AIR_ZONE_ATTRIBUTE_NAME, zoneRefillSeconds ~= nil)
	-- The dev panel's god mode (docs/specs/dev-panel.md): a full tank; the dome attributes above
	-- still follow the player so the visor, light and sound change as usual.
	if RunState.IsDevGodMode(player) then
		player:SetAttribute("Oxygen", Oxygen.GetMaxOxygen(player))
		return
	end

	local current = player:GetAttribute("Oxygen")
	local oxygen = if type(current) == "number" then current else GameConfig.OXYGEN.STARTING
	local maximum = Oxygen.GetMaxOxygen(player)
	local interval = elapsed
	local phase = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
	local rate: number
	if phase == GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR then
		if player:GetAttribute(REFUELING.SEEDED_ATTRIBUTE_NAME) ~= true then
			return
		end
		local revealEndsAt = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.VITALS_REVEAL_ENDS_AT)
		interval = RunOpeningRules.GetRefuelingDrainSeconds(
			Workspace:GetServerTimeNow(),
			if type(revealEndsAt) == "number" then revealEndsAt else 0,
			interval
		)
		if interval <= 0 then
			return
		end
		rate = -REFUELING.DRAIN_PER_SECOND
	else
		local drainMultiplier = if isActivelySprinting(player, root)
			then GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER
			else 1
		if TutorialProgressSystem.IsTutorialActive(player) then
			drainMultiplier *= GameConfig.OXYGEN.TUTORIAL_DRAIN_MULTIPLIER
		end
		-- The run's class (the Pioneer breathes 15% easier); 1 for every other class.
		drainMultiplier *= ClassState.GetModifier(player, "oxygenDrainMultiplier")
		-- The dome and air zones never add up: the faster source wins.
		local refillSeconds = AirZoneRules.ResolveRefillSeconds(
			if isInsideShield then GameConfig.OXYGEN.REFILL_SECONDS else nil,
			zoneRefillSeconds
		)
		rate = if refillSeconds ~= nil
			then maximum / refillSeconds
			else -GameConfig.OXYGEN.DRAIN_PER_SECOND * drainMultiplier
	end
	local nextOxygen = math.clamp(oxygen + rate * interval, 0, maximum)
	player:SetAttribute("Oxygen", nextOxygen)

	if nextOxygen <= 0 then
		local suffocationSeconds = if rate < 0 then math.max(0, interval - oxygen / -rate) else 0
		PlayerLifeSystem.ApplyOxygenDamage(player, suffocationSeconds)
	end
end

function Oxygen.Init()
	validateConfig()
	Players.PlayerAdded:Connect(initializePlayer)
	Players.PlayerRemoving:Connect(function(player)
		lastUpdateAtByPlayer[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		initializePlayer(player)
	end

	RunState.OnStateChanged(function(state)
		clearAirZones()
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

--!strict

-- Repairing the generator (docs/specs/generator-health-and-oxygen-bubble.md). Anyone holds the
-- Repair prompt at the generator; while they hold it and stay in range, the server repairs every
-- HEALTH.REPAIR_TICK_SECONDS through ShieldGenerator.RepairGenerator, which applies the hands or
-- Repair Hammer rate. Repairers stack. The prompt shows only while the generator is damaged.
--
-- It also owns the Repair Hammer (docs/specs/repair-hammer.md): using the crafted output sets
-- the player attribute HAS_REPAIR_HAMMER for the run, through UpgradeSystem's Repair family.
-- There is no hotbar slot. Death and leaving clear it; a level-up keeps it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

local HEALTH = GameConfig.GENERATOR.HEALTH
local ATTRIBUTES = HEALTH.ATTRIBUTES
local PROMPT = HEALTH.PROMPT
-- PlayerLifeSystem's alive flag, written false on every death path.
local IS_ALIVE_ATTRIBUTE = "IsAlive"

local GeneratorRepairSystem = { Priority = 41 }

local holders: { [Player]: boolean } = {}
local prompt: ProximityPrompt? = nil
local initialized = false

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- Server-side validation for every repair tick: an acting run participant beside the generator.
local function canRepair(player: Player): boolean
	if
		player.Parent ~= Players
		or not RunState.IsActive()
		or not RunState.IsParticipant(player)
		or not RunState.CanPlayerAct(player, nil)
	then
		return false
	end
	local root = getRoot(player)
	if root == nil then
		return false
	end
	return (root.Position - ShieldGenerator.GetShieldCenter()).Magnitude <= HEALTH.REPAIR_RANGE_STUDS
end

function GeneratorRepairSystem.HasHammer(player: Player): boolean
	return player:GetAttribute(ATTRIBUTES.HAS_REPAIR_HAMMER) == true
end

-- A living run participant who doesn't own one yet. The fabricator asks this before it
-- builds the hammer, and the Use request asks it again before granting.
function GeneratorRepairSystem.CanReceiveHammer(player: Player): boolean
	return player.Parent == Players
		and RunState.IsParticipant(player)
		and RunState.IsPlayerAliveInRun(player)
		and not GeneratorRepairSystem.HasHammer(player)
end

function GeneratorRepairSystem.TryGrantHammer(player: Player): boolean
	if not GeneratorRepairSystem.CanReceiveHammer(player) then
		return false
	end
	player:SetAttribute(ATTRIBUTES.HAS_REPAIR_HAMMER, true)
	return true
end

local function bindHammerOwner(player: Player): ()
	player:SetAttribute(ATTRIBUTES.HAS_REPAIR_HAMMER, false)
	player:GetAttributeChangedSignal(IS_ALIVE_ATTRIBUTE):Connect(function(): ()
		if player:GetAttribute(IS_ALIVE_ATTRIBUTE) ~= true then
			player:SetAttribute(ATTRIBUTES.HAS_REPAIR_HAMMER, false)
		end
	end)
end

local function refreshPrompt(): ()
	local current = prompt
	if current == nil then
		return
	end
	local damaged = RunState.IsActive()
		and ShieldGenerator.GetLevel() >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
		and ShieldGenerator.GetHealth() < ShieldGenerator.GetMaxHealth()
	current.Enabled = damaged
	current.ActionText = if ShieldGenerator.IsCritical() then PROMPT.CRITICAL_ACTION_TEXT else PROMPT.ACTION_TEXT
	if not damaged then
		table.clear(holders)
	end
end

function GeneratorRepairSystem.Init(): ()
	if initialized then
		return
	end
	initialized = true
	local gameMap = Workspace:FindFirstChild("GameMap")
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	if marker == nil or not marker:IsA("BasePart") then
		error("[GeneratorRepairSystem] Missing Workspace.GameMap.GeneratorMarker", 2)
	end
	local created = Instance.new("ProximityPrompt")
	created.Name = PROMPT.NAME
	created.ActionText = PROMPT.ACTION_TEXT
	created.ObjectText = PROMPT.OBJECT_TEXT
	created.HoldDuration = PROMPT.HOLD_DURATION_SECONDS
	created.MaxActivationDistance = HEALTH.REPAIR_RANGE_STUDS
	created.RequiresLineOfSight = PROMPT.REQUIRES_LINE_OF_SIGHT
	created.Enabled = false
	created.Parent = marker
	prompt = created

	-- Holding is the repair; the ring filling up is just progress feedback.
	created.PromptButtonHoldBegan:Connect(function(player: Player): ()
		if canRepair(player) then
			holders[player] = true
		end
	end)
	created.PromptButtonHoldEnded:Connect(function(player: Player): ()
		holders[player] = nil
	end)
	created.Triggered:Connect(function(player: Player): ()
		holders[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player): ()
		holders[player] = nil
		player:SetAttribute(ATTRIBUTES.HAS_REPAIR_HAMMER, false)
	end)
	Players.PlayerAdded:Connect(bindHammerOwner)
	for _, player in Players:GetPlayers() do
		bindHammerOwner(player)
	end
	for _, name in { ATTRIBUTES.HEALTH, ATTRIBUTES.MAX_HEALTH, ATTRIBUTES.CRITICAL } do
		Workspace:GetAttributeChangedSignal(name):Connect(refreshPrompt)
	end
	RunState.OnStateChanged(function(): ()
		refreshPrompt()
	end)
	refreshPrompt()
end

-- One repair tick: every holder still allowed to repair adds `seconds` of work; others drop.
function GeneratorRepairSystem.Tick(seconds: number): ()
	for player in holders do
		if canRepair(player) then
			ShieldGenerator.RepairGenerator(player, seconds)
		else
			holders[player] = nil
		end
	end
end

function GeneratorRepairSystem.Start(): ()
	task.spawn(function(): ()
		while true do
			task.wait(HEALTH.REPAIR_TICK_SECONDS)
			GeneratorRepairSystem.Tick(HEALTH.REPAIR_TICK_SECONDS)
		end
	end)
end

return GeneratorRepairSystem

--!strict

-- Repairing the generator (docs/specs/generator-health-and-oxygen-bubble.md). Anyone holds the
-- Repair prompt at the generator; while they hold it and stay in range, the server repairs every
-- HEALTH.REPAIR_TICK_SECONDS through ShieldGenerator.RepairGenerator at the bare-hands rate.
-- Repairers stack. The prompt shows only while the generator is damaged.
--
-- The Repair Hammer is a held hotbar tool (docs/specs/playtest-2026-11-22-features.md, part 2):
-- HeldToolSystem calls TrySwing for each swing, which repairs HELD_TOOLS.HAMMER's share of the
-- maximum. A player with the hammer out gets nothing from the prompt, so the two never stack.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
local ToolSwingCooldown = require(script.Parent.Parent.Modules.ToolSwingCooldown)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

local HEALTH = GameConfig.GENERATOR.HEALTH
local ATTRIBUTES = HEALTH.ATTRIBUTES
local PROMPT = HEALTH.PROMPT
local HELD_TOOLS = GameConfig.HELD_TOOLS
local HAMMER = HELD_TOOLS.HAMMER
local HAMMER_ITEM_TYPE = HAMMER.ITEM_TYPE

local GeneratorRepairSystem = { Priority = 41 }

local holders: { [Player]: boolean } = {}
-- When each player last swung the hammer (os.clock), so the prompt can't add to it.
local lastSwingAt: { [Player]: number } = {}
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

-- Whether a Repair Hammer sits in the player's hotbar.
function GeneratorRepairSystem.HasHammer(player: Player): boolean
	return LoadoutSystem.HoldsItemType(player, HAMMER_ITEM_TYPE)
end

local function isHoldingHammer(player: Player): boolean
	return LoadoutSystem.GetEquippedItemType(player) == HAMMER_ITEM_TYPE
end

-- One hammer swing, from HeldToolSystem (which has checked the sender may act, is holding the
-- hammer and isn't carrying anything). The swing shares the pickaxe and melee cooldown, so
-- swapping tools can't skip it. Returns the health added: 0 for a swing that hits nothing.
function GeneratorRepairSystem.TrySwing(player: Player): number
	if
		not isHoldingHammer(player)
		or not ToolSwingCooldown.Reserve(player, HAMMER.SWING_SECONDS, HAMMER.SWING_GRACE_SECONDS)
	then
		return 0
	end
	lastSwingAt[player] = os.clock()
	if not canRepair(player) then
		return 0
	end
	local root = getRoot(player)
	if
		root == nil
		or not HeldToolRules.CanHammerRepair(
			(root.Position - ShieldGenerator.GetShieldCenter()).Magnitude,
			HEALTH.REPAIR_RANGE_STUDS,
			ShieldGenerator.GetHealth(),
			ShieldGenerator.GetMaxHealth(),
			ShieldGenerator.GetLevel(),
			GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
		)
	then
		return 0
	end
	return ShieldGenerator.RepairGeneratorByPercent(HAMMER.REPAIR_PERCENT_PER_SWING)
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
		lastSwingAt[player] = nil
	end)
	for _, name in { ATTRIBUTES.HEALTH, ATTRIBUTES.MAX_HEALTH, ATTRIBUTES.CRITICAL } do
		Workspace:GetAttributeChangedSignal(name):Connect(refreshPrompt)
	end
	RunState.OnStateChanged(function(): ()
		refreshPrompt()
	end)
	refreshPrompt()
end

-- One repair tick: every holder still allowed to repair adds `seconds` of work; others drop. A
-- holder with the hammer out, or who swung it within a swing's length, skips: putting the hammer
-- away between swings can't add the prompt's rate to it (full review, 2026-11-22).
function GeneratorRepairSystem.Tick(seconds: number): ()
	local now = os.clock()
	for player in holders do
		if not canRepair(player) then
			holders[player] = nil
		elseif not isHoldingHammer(player) and now - (lastSwingAt[player] or -math.huge) >= HAMMER.SWING_SECONDS then
			ShieldGenerator.RepairGenerator(player, seconds)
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

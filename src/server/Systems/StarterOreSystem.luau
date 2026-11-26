--!strict

-- Makes sure the first oxygen tank's ore (Iron and Coal) is near home: when the camp's
-- generator is restarted and no live rock of a material is within STARTER_ORE.MAX_RADIUS_STUDS,
-- one transient node is added just outside the level-1 shield (spec
-- starter-bracelet-and-replay, A2). Runs once per run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local StarterOreRules = require(ReplicatedStorage.Shared.Modules.StarterOreRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local OreSpawner = require(script.Parent.OreSpawner)
local RunOpeningSystem = require(script.Parent.RunOpeningSystem)

local CONFIG = GameConfig.MINING.STARTER_ORE
local PHASES = GameConfig.RUN_OPENING.PHASES

local StarterOreSystem = {}

local ensured = false

local function getGeneratorPosition(): Vector3?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	return if marker ~= nil and marker:IsA("BasePart") then marker.Position else nil
end

local function getCharacters(): { Instance }
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	return characters
end

-- Returns the materials it could not place (empty when all are present or placed).
function StarterOreSystem.Ensure(): { string }
	local center = getGeneratorPosition()
	if center == nil then
		return table.clone(CONFIG.MATERIALS)
	end
	local live: { string } = {}
	for _, info in OreSpawner.GetNodesNear(center, CONFIG.MAX_RADIUS_STUDS) do
		table.insert(live, info.material)
	end
	local missing = StarterOreRules.GetMissingMaterials(CONFIG.MATERIALS, live)
	if #missing == 0 then
		return missing
	end
	local minRadius = WorldGeometry.GetPhysicalShieldRadius(1) + CONFIG.SHIELD_MARGIN_STUDS
	local candidates = StarterOreRules.GetCandidatePositions(
		center,
		math.min(minRadius, CONFIG.MAX_RADIUS_STUDS),
		CONFIG.MAX_RADIUS_STUDS,
		CONFIG.RING_COUNT,
		CONFIG.STEPS_PER_RING,
		Random.new():NextNumber(0, 2 * math.pi)
	)
	local unplaced: { string } = {}
	local characters = getCharacters()
	local used: { [number]: boolean } = {}
	for _, material in missing do
		local placed = false
		local keepouts = OreSpawner.GetDepositKeepouts(material, CONFIG.NODE_SIZE)
		for index, position in candidates do
			if not used[index] and StarterOreRules.IsClearOfKeepouts(position, keepouts) then
				local model = OreSpawner.SpawnTransientNode(
					material,
					CONFIG.NODE_SIZE,
					position,
					Random.new():NextNumber(0, 2 * math.pi),
					CONFIG.TAG,
					characters
				)
				if model ~= nil then
					used[index] = true
					placed = true
					break
				end
			end
		end
		if not placed then
			warn(`[StarterOreSystem] No spot yet for a starter {material} node within {CONFIG.MAX_RADIUS_STUDS} studs`)
			table.insert(unplaced, material)
		end
	end
	return unplaced
end

function StarterOreSystem.Start()
	if not CONFIG.ENABLED then
		return
	end
	RunOpeningSystem.OnPhaseChanged(function(snapshot)
		-- After the restart the generator is level 1, so a transient node is mineable at once.
		if ensured or snapshot.phase ~= PHASES.NORMAL_RUN then
			return
		end
		ensured = true
		-- A missing marker or a crowded ring is retried a few times (full review, 2026-11-25).
		task.spawn(function()
			for attempt = 1, CONFIG.ATTEMPTS do
				if #StarterOreSystem.Ensure() == 0 then
					return
				end
				if attempt < CONFIG.ATTEMPTS then
					task.wait(CONFIG.RETRY_SECONDS)
				end
			end
		end)
	end)
end

return StarterOreSystem

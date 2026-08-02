--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type GroundToolDefinition = {
	spawnOffsetFromGenerator: Vector3,
	spawnInWorld: boolean?,
}

type SpawnState = {
	activeItem: BasePart?,
}

local GROUND_TOOL_DEFINITIONS: { [string]: GroundToolDefinition } = GameConfig.GROUND_TOOLS :: any

local GroundToolSpawner = {
	Priority = 31,
}

local statesByItemType: { [string]: SpawnState } = {}
local warnedMissingMarker = false

local function getGeneratorMarker(): BasePart?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	if marker and marker:IsA("BasePart") then
		return marker
	end
	if not warnedMissingMarker then
		warnedMissingMarker = true
		warn("[GroundToolSpawner] Missing Workspace.GameMap.GeneratorMarker; no ground tools will spawn")
	end
	return nil
end

local function spawnGroundTool(itemType: string, state: SpawnState, generatorMarker: BasePart)
	local currentItem = state.activeItem
	if currentItem ~= nil and currentItem.Parent ~= nil then
		return
	end

	local definition = GROUND_TOOL_DEFINITIONS[itemType]
	if definition == nil then
		return
	end
	local position = generatorMarker.Position + definition.spawnOffsetFromGenerator
	local item = WorldItemSystem.SpawnLoadoutPickup(itemType, position)
	if item == nil then
		warn(`[GroundToolSpawner] Could not spawn ground tool {itemType}`)
		return
	end

	state.activeItem = item
	item.Destroying:Connect(function()
		if statesByItemType[itemType] == state and state.activeItem == item then
			state.activeItem = nil
		end
	end)
end

local function spawnAll()
	if not RunState.IsActive() then
		return
	end
	local generatorMarker = getGeneratorMarker()
	if generatorMarker == nil then
		return
	end

	for itemType, state in statesByItemType do
		spawnGroundTool(itemType, state, generatorMarker)
	end
end

local function clearAll()
	for _, state in statesByItemType do
		local item = state.activeItem
		state.activeItem = nil
		if item ~= nil then
			WorldItemSystem.DestroyItem(item)
		end
	end
end

function GroundToolSpawner.Init()
	for itemType, definition in GROUND_TOOL_DEFINITIONS do
		if definition.spawnInWorld ~= false then
			statesByItemType[itemType] = {
				activeItem = nil,
			}
		end
	end

	RunState.OnStateChanged(function(state)
		if state == "Active" then
			spawnAll()
		else
			clearAll()
		end
	end)
end

function GroundToolSpawner.Start()
	spawnAll()
end

return GroundToolSpawner

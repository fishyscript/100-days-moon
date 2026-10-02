--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type SpawnDefinition = {
	itemType: string,
	offsetFromGenerator: Vector3,
	requiredGeneratorLevel: number,
}

local DEFINITIONS: { SpawnDefinition } = GameConfig.WORLD_ITEMS.STARTING_SPAWNS :: any
local WORLD_ITEM_DEFINITIONS: { [string]: any } = GameConfig.WORLD_ITEMS.DEFINITIONS :: any

local StartingWorldItemSpawner = {
	Priority = 32,
}

local spawnedItemsByIndex: { [number]: BasePart } = {}
local attemptedEntries: { [number]: boolean } = {}
local warnedMissingMarker = false

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function getGeneratorMarker(): BasePart?
	local gameMap = Workspace:FindFirstChild(GameConfig.CRAFTING.GAME_MAP_NAME)
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	if marker and marker:IsA("BasePart") then
		return marker
	end
	if not warnedMissingMarker then
		warnedMissingMarker = true
		warn("[StartingWorldItemSpawner] Missing Workspace.GameMap.GeneratorMarker; starting items were not spawned")
	end
	return nil
end

local function clearAll()
	for _, item in spawnedItemsByIndex do
		if item.Parent ~= nil then
			WorldItemSystem.DestroyItem(item)
		end
	end
	table.clear(spawnedItemsByIndex)
	table.clear(attemptedEntries)
end

local function spawnEligible()
	if not RunState.IsActive() then
		return
	end
	local marker = getGeneratorMarker()
	if marker == nil then
		return
	end

	for index, definition in DEFINITIONS do
		if attemptedEntries[index] or ShieldGenerator.GetLevel() < definition.requiredGeneratorLevel then
			continue
		end
		attemptedEntries[index] = true
		local item =
			WorldItemSystem.SpawnItem(definition.itemType, marker.Position + definition.offsetFromGenerator, nil)
		if item == nil then
			warn(`[StartingWorldItemSpawner] Could not spawn entry {index} ({definition.itemType})`)
			continue
		end
		spawnedItemsByIndex[index] = item
	end
end

function StartingWorldItemSpawner.Init()
	for index, definition in DEFINITIONS do
		if
			type(definition) ~= "table"
			or type(definition.itemType) ~= "string"
			or definition.itemType == ""
			or WORLD_ITEM_DEFINITIONS[definition.itemType] == nil
			or typeof(definition.offsetFromGenerator) ~= "Vector3"
			or not isFiniteVector3(definition.offsetFromGenerator)
			or type(definition.requiredGeneratorLevel) ~= "number"
			or definition.requiredGeneratorLevel % 1 ~= 0
			or definition.requiredGeneratorLevel < 1
			or definition.requiredGeneratorLevel > #GameConfig.GENERATOR.LEVELS
		then
			error(`[StartingWorldItemSpawner] Invalid GameConfig.WORLD_ITEMS.STARTING_SPAWNS entry {index}`, 2)
		end
	end

	RunState.OnStateChanged(function(state)
		if state == "Active" then
			spawnEligible()
		else
			clearAll()
		end
	end)
	ShieldGenerator.OnLevelChanged(function(_level)
		spawnEligible()
	end)
end

function StartingWorldItemSpawner.Start()
	spawnEligible()
end

return StartingWorldItemSpawner

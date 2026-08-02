--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type MarkerState = {
	marker: BasePart,
	requiredGeneratorLevel: number,
	activeItem: BasePart?,
	respawnGeneration: number,
}

local SPAWN_FOLDER_NAME = "ConsumableSpawns"
local ITEM_TYPE_ATTRIBUTE = "ConsumableType"
local REQUIRED_LEVEL_ATTRIBUTE = "RequiredGeneratorLevel"
local MAX_GENERATOR_LEVEL = #GameConfig.GENERATOR.LEVELS

local ConsumableSpawner = {
	Priority = 31,
}

local statesByMarker: { [BasePart]: MarkerState } = {}
local spawnAtMarker: (MarkerState) -> ()

local function scheduleSpawn(state: MarkerState, delaySeconds: number)
	state.respawnGeneration += 1
	local generation = state.respawnGeneration
	task.delay(delaySeconds, function()
		if
			statesByMarker[state.marker] == state
			and state.respawnGeneration == generation
			and state.activeItem == nil
			and RunState.IsActive()
		then
			spawnAtMarker(state)
		end
	end)
end

spawnAtMarker = function(state: MarkerState)
	if
		not RunState.IsActive()
		or state.marker.Parent == nil
		or ShieldGenerator.GetLevel() < state.requiredGeneratorLevel
	then
		return
	end
	local currentItem = state.activeItem
	if currentItem ~= nil and currentItem.Parent ~= nil then
		return
	end

	local itemTypeAttribute = state.marker:GetAttribute(ITEM_TYPE_ATTRIBUTE)
	local itemType = if type(itemTypeAttribute) == "string" and itemTypeAttribute ~= ""
		then itemTypeAttribute
		else GameConfig.CONSUMABLE_SPAWNER.DEFAULT_ITEM_TYPE
	local definitions: { [string]: any } = GameConfig.CONSUMABLES :: any
	if definitions[itemType] == nil then
		warn(`[ConsumableSpawner] Unknown consumable type {itemType} at {state.marker:GetFullName()}`)
		return
	end

	state.respawnGeneration += 1
	local item = WorldItemSystem.SpawnConsumable(itemType, state.marker.Position)
	if item == nil then
		warn(`[ConsumableSpawner] Could not spawn consumable type {itemType} at {state.marker:GetFullName()}`)
		scheduleSpawn(state, GameConfig.CONSUMABLE_SPAWNER.RETRY_SECONDS)
		return
	end

	state.activeItem = item
	for _, attributeName in { "POIInstanceId", "SocketName" } do
		local value = state.marker:GetAttribute(attributeName)
		if type(value) == "string" and value ~= "" then
			item:SetAttribute(attributeName, value)
		end
	end
	item.Destroying:Connect(function()
		if statesByMarker[state.marker] ~= state or state.activeItem ~= item then
			return
		end

		state.activeItem = nil
		scheduleSpawn(state, GameConfig.CONSUMABLE_SPAWNER.RESPAWN_SECONDS)
	end)
end

local function spawnAll()
	for _, state in statesByMarker do
		spawnAtMarker(state)
	end
end

local function registerMarker(marker: BasePart)
	if statesByMarker[marker] ~= nil then
		return
	end
	local requiredGeneratorLevel = marker:GetAttribute(REQUIRED_LEVEL_ATTRIBUTE)
	if
		type(requiredGeneratorLevel) ~= "number"
		or requiredGeneratorLevel % 1 ~= 0
		or requiredGeneratorLevel < 1
		or requiredGeneratorLevel > MAX_GENERATOR_LEVEL
	then
		error(
			`[ConsumableSpawner] {marker:GetFullName()}.{REQUIRED_LEVEL_ATTRIBUTE} must be an integer from 1 through {MAX_GENERATOR_LEVEL}`,
			2
		)
	end

	local state: MarkerState = {
		marker = marker,
		requiredGeneratorLevel = requiredGeneratorLevel,
		activeItem = nil,
		respawnGeneration = 0,
	}
	statesByMarker[marker] = state
	marker.Destroying:Connect(function()
		if statesByMarker[marker] == state then
			state.respawnGeneration += 1
			statesByMarker[marker] = nil
		end
	end)
	spawnAtMarker(state)
end

local function bindMarkers()
	local gameMap = Workspace:FindFirstChild("GameMap")
	local spawnFolder = if gameMap then gameMap:FindFirstChild(SPAWN_FOLDER_NAME) else nil
	if spawnFolder == nil then
		warn(`[ConsumableSpawner] Missing Workspace.GameMap.{SPAWN_FOLDER_NAME}; no consumables will spawn`)
		return
	end

	for _, child in spawnFolder:GetChildren() do
		if child:IsA("BasePart") then
			registerMarker(child)
		end
	end
	spawnFolder.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") then
			registerMarker(child)
		end
	end)

	if next(statesByMarker) == nil then
		warn(`[ConsumableSpawner] Workspace.GameMap.{SPAWN_FOLDER_NAME} contains no BasePart markers`)
	end
end

function ConsumableSpawner.Init()
	if
		type(GameConfig.CONSUMABLE_SPAWNER.DEFAULT_ITEM_TYPE) ~= "string"
		or GameConfig.CONSUMABLE_SPAWNER.DEFAULT_ITEM_TYPE == ""
		or GameConfig.CONSUMABLE_SPAWNER.RESPAWN_SECONDS < 0
		or GameConfig.CONSUMABLE_SPAWNER.RETRY_SECONDS <= 0
	then
		error("[ConsumableSpawner] Consumable spawn settings are invalid", 2)
	end

	RunState.OnStateChanged(function(state)
		if state == "Active" then
			spawnAll()
		end
	end)
	ShieldGenerator.OnLevelChanged(function(_level)
		spawnAll()
	end)
end

function ConsumableSpawner.Start()
	bindMarkers()
	if RunState.IsActive() then
		spawnAll()
	end
end

return ConsumableSpawner

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type Query = {
	itemType: string?,
	loadoutItemType: string?,
	storedKind: string?,
}

type ResourceDefinition = {
	pickupItemTypes: { Fragment: string, Chunk: string },
	fuelValues: { Fragment: number, Chunk: number },
}

local INFO = GameConfig.WORLD_ITEMS.INFO
local descriptions: { [string]: string } = INFO.DESCRIPTIONS :: any
local resourceDescriptions: { [string]: string } = {}
local foodDescriptions: { [string]: string } = {}
local upgradeDefinitions: { [string]: { family: string, maxOxygen: number? } } = GameConfig.UPGRADES.DEFINITIONS :: any
local grinderItems: { [string]: { yieldCount: number } } = GameConfig.CRAFTING.GRINDER.ITEMS :: any
local resources: { [string]: ResourceDefinition } = GameConfig.MINING.RESOURCES :: any

-- The same per-item yield the server credits, so the UI cannot drift from the grinder.
local function getGrinderYield(itemType: string): number?
	local definition = grinderItems[itemType]
	return if definition ~= nil then definition.yieldCount else nil
end

-- A non-grindable pickup keeps the generic fallback rather than claiming a grinder yield.
local function addResourceDescription(format: string, itemType: string, materialName: string, fuelValue: number)
	local yieldCount = getGrinderYield(itemType)
	if yieldCount == nil then
		return
	end
	local lowerName = string.lower(materialName)
	local description = string.format(format, lowerName, yieldCount, lowerName)
	resourceDescriptions[itemType] = if fuelValue > 0
		then description .. INFO.RESOURCE_FUEL_DESCRIPTION_SUFFIX
		else description
end

local function resolveOxygenDescription(itemType: string): string?
	local definition = upgradeDefinitions[itemType]
	if definition ~= nil and definition.family == "Oxygen" and definition.maxOxygen ~= nil then
		return string.format(INFO.OXYGEN_CAPACITY_DESCRIPTION, definition.maxOxygen)
	end
	return nil
end

for itemType, definition in GameConfig.CONSUMABLES do
	foodDescriptions[itemType] = string.format(
		"%s\nRESTORES %g%% HUNGER",
		descriptions[itemType] or INFO.DEFAULT_DESCRIPTION,
		definition.hungerRestore / GameConfig.HUNGER.MAX * 100
	)
end

for materialName, definition in resources do
	local pickupItemTypes = definition.pickupItemTypes
	local fuelValues = definition.fuelValues
	addResourceDescription(
		INFO.RESOURCE_FRAGMENT_DESCRIPTION,
		pickupItemTypes.Fragment,
		materialName,
		fuelValues.Fragment
	)
	addResourceDescription(INFO.RESOURCE_CHUNK_DESCRIPTION, pickupItemTypes.Chunk, materialName, fuelValues.Chunk)
end

local WorldItemInfoRules = {}

-- Appends the grinder yield to an ore pickup's name, e.g. "COAL CHUNK // +2"; other items pass through.
function WorldItemInfoRules.FormatResourcePickupLabel(itemType: string, label: string): string
	local yieldCount = getGrinderYield(itemType)
	return if yieldCount ~= nil
		then string.format(INFO.RESOURCE_PICKUP_YIELD_LABEL_FORMAT, label, yieldCount)
		else label
end

function WorldItemInfoRules.ResolveDescription(query: Query): string
	if query.storedKind == "Astronaut" then
		return INFO.ASTRONAUT_DESCRIPTION
	elseif query.storedKind == "EnemyCorpse" then
		return INFO.ENEMY_CORPSE_DESCRIPTION
	end

	local itemType = query.itemType
	if itemType ~= nil and itemType ~= "" then
		local description = resolveOxygenDescription(itemType)
			or foodDescriptions[itemType]
			or descriptions[itemType]
			or resourceDescriptions[itemType]
		if description ~= nil and description ~= "" then
			return description
		end
	end

	local loadoutItemType = query.loadoutItemType
	if loadoutItemType ~= nil and loadoutItemType ~= "" then
		local description = resolveOxygenDescription(loadoutItemType)
			or foodDescriptions[loadoutItemType]
			or descriptions[loadoutItemType]
		if description ~= nil and description ~= "" then
			return description
		end
	end

	return INFO.DEFAULT_DESCRIPTION
end

return table.freeze(WorldItemInfoRules)

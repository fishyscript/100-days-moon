--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type Query = {
	itemType: string?,
	loadoutItemType: string?,
	storedKind: string?,
}

local INFO = GameConfig.WORLD_ITEMS.INFO
local descriptions: { [string]: string } = INFO.DESCRIPTIONS :: any
local resourceDescriptions: { [string]: string } = {}
local foodDescriptions: { [string]: string } = {}
local upgradeDefinitions: { [string]: { family: string, maxOxygen: number? } } = GameConfig.UPGRADES.DEFINITIONS :: any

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

for materialName, definition in GameConfig.MINING.RESOURCES do
	local pickupItemTypes = definition.pickupItemTypes
	resourceDescriptions[pickupItemTypes.Fragment] =
		string.format(INFO.RESOURCE_FRAGMENT_DESCRIPTION, string.lower(materialName))
	resourceDescriptions[pickupItemTypes.Chunk] =
		string.format(INFO.RESOURCE_CHUNK_DESCRIPTION, string.lower(materialName))
end

local WorldItemInfoRules = {}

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

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local recipe = CraftingCatalog.GetRecipe("Battery")
	assert(recipe ~= nil, "Rifle battery must have a fabricator recipe")
	assert(recipe.outputItemType == "Battery", "Battery recipe must produce a recharge item")
	local rifle = CraftingCatalog.GetRecipe("EnergyRifle")
	assert(rifle ~= nil and recipe.requiredShieldLevel == rifle.requiredShieldLevel, "Battery must unlock with rifle")
	assert(recipe.costs.Iron == 1 and recipe.costs.Coal == 2, "Battery must cost 1 Iron and 2 Coal")
	assert(GameConfig.GROUND_TOOLS.Battery == nil, "Battery must remain a carryable world item, not equipment")
	assert(GameConfig.WORLD_ITEMS.DEFINITIONS.Battery.storable, "Crafted batteries must fit in bracelet storage")
	assert(GameConfig.RANGED_WEAPONS.RECHARGE_ITEMS.Battery.chargeRestore == 50, "Battery recharge changed")
	for _, spawn in GameConfig.WORLD_ITEMS.STARTING_SPAWNS do
		assert(spawn.itemType ~= "Battery", "Free batteries still spawn at camp")
	end
	local cacheId = GameConfig.POIS.LOOT_PROFILES.ExpeditionCache.cacheId
	local hasBattery = false
	for _, item in GameConfig.CACHES.DEFINITIONS[cacheId].guaranteed do
		if item.spawnKind == "WorldItem" and item.itemType == "Battery" then
			hasBattery = true
		end
	end
	assert(hasBattery, "POI batteries must remain guaranteed in expedition caches")
	return { casesTested = 9 }
end

return table.freeze(Tests)

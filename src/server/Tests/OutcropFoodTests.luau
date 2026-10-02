--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Outcrops = require(ReplicatedStorage.Shared.Config.OutcropConfig)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local cases = 0
	for _, itemType in Outcrops.FOOD_ITEMS do
		local food = (GameConfig.CONSUMABLES :: any)[itemType]
		assert(food ~= nil, "Missing recovered food: " .. itemType)
		assert(food.storable == true and food.expires == false, itemType .. " must remain recoverable and storable")
		assert(
			food.hungerRestore > 0 and food.hungerRestore <= GameConfig.HUNGER.MAX,
			itemType .. " hunger restoration"
		)
		assert(
			type((GameConfig.WORLD_ITEMS.INFO.DESCRIPTIONS :: any)[itemType]) == "string",
			itemType .. " inspection description"
		)
		cases += 4
	end
	return { casesTested = cases }
end
return table.freeze(Tests)

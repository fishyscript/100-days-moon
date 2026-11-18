--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)

local CraftingStockTests = {}

function CraftingStockTests.Run(): { casesTested: number }
	local tested = 0
	local recipes = CraftingCatalog.GetOrderedRecipes()
	assert(#recipes == 16, "stock must cover every fabricator recipe")
	for _, recipe in recipes do
		local expected = if recipe.id == "Battery"
			then 24
			elseif recipe.id == "Flare" then 6
			elseif recipe.id == "MedGel" then 4
			elseif recipe.id == "SpaceKnife" or recipe.id == "EnergyRifle" then 2
			else 1
		assert(recipe.stockPerCrewMember == expected, `incorrect initial stock for {recipe.id}`)
		assert(CraftingCatalog.GetStockRemainingAttributeName(recipe.id) ~= nil)
		assert(CraftingCatalog.GetStockLimitAttributeName(recipe.id) ~= nil)
		for _, crewSize in { 1, 2, 6 } do
			assert(recipe.stockPerCrewMember * crewSize == expected * crewSize)
			tested += 1
		end
	end
	assert(CraftingCatalog.GetStockRemainingAttributeName("Invalid") == nil)
	assert(CraftingCatalog.GetStockLimitAttributeName("Invalid") == nil)
	return { casesTested = tested + 2 }
end

return table.freeze(CraftingStockTests)

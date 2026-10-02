--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)

export type TestReport = {
	casesTested: number,
	recipesTested: number,
}

type ExpectedRecipe = {
	shieldLevel: number,
	itemType: string,
}

local UpgradeCatalogTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[UpgradeCatalogTests] {message}`, 3)
	end
end

local function expectEqual(actual: any, expected: any, message: string)
	if actual ~= expected then
		error(`[UpgradeCatalogTests] {message}: expected {tostring(expected)}, got {tostring(actual)}`, 3)
	end
end

function UpgradeCatalogTests.Run(): TestReport
	local casesTested = 0

	expectEqual(UpgradeCatalog.GetStartingStorageItemType(), "LunarBraceletT1", "starting storage item is incorrect")
	expectEqual(UpgradeCatalog.GetStartingPickaxeItemType(), "Pickaxe", "starting pickaxe is incorrect")
	expectEqual(UpgradeCatalog.GetOxygenTierAttributeName(), "OxygenCapacityTier", "oxygen tier attribute is incorrect")
	expect(not UpgradeCatalog.IsUpgradeOutput("LunarBraceletT1"), "starter bracelet is marked as an upgrade output")
	expect(not UpgradeCatalog.IsUpgradeOutput("Pickaxe"), "starter pickaxe is marked as an upgrade output")
	expect(UpgradeCatalog.IsStorageItem("LunarBraceletT3"), "tier 3 bracelet is not recognized as storage")
	expect(UpgradeCatalog.IsPickaxe("LunarTechPickaxeT4"), "tier 4 pickaxe is not recognized as a pickaxe")
	casesTested += 7

	expect(
		UpgradeCatalog.CanApplyLoadoutUpgrade("LunarBraceletT1", "LunarBraceletT2"),
		"tier 1 bracelet cannot apply its direct upgrade"
	)
	expect(
		not UpgradeCatalog.CanApplyLoadoutUpgrade("LunarBraceletT1", "LunarBraceletT3"),
		"bracelet progression permits skipping a tier"
	)
	expect(
		not UpgradeCatalog.CanApplyLoadoutUpgrade("LunarBraceletT2", "LunarBraceletT2"),
		"bracelet progression permits applying the same tier twice"
	)
	expect(
		UpgradeCatalog.CanApplyLoadoutUpgrade("Pickaxe", "LunarTechPickaxeT2"),
		"starter pickaxe cannot apply its direct upgrade"
	)
	expect(
		not UpgradeCatalog.CanApplyLoadoutUpgrade("Pickaxe", "LunarTechPickaxeT4"),
		"pickaxe progression permits skipping tiers"
	)
	expect(
		not UpgradeCatalog.CanApplyLoadoutUpgrade("LunarBraceletT1", "LunarTechPickaxeT2"),
		"loadout progression permits crossing upgrade families"
	)
	casesTested += 6

	expect(UpgradeCatalog.CanApplyOxygenUpgrade(0, "OxygenCapacityUpgradeT1"), "oxygen tier 1 cannot be applied")
	expect(
		not UpgradeCatalog.CanApplyOxygenUpgrade(0, "OxygenCapacityUpgradeT2"),
		"oxygen progression permits skipping a tier"
	)
	expect(
		not UpgradeCatalog.CanApplyOxygenUpgrade(1, "OxygenCapacityUpgradeT1"),
		"oxygen progression permits applying the same tier twice"
	)
	expect(UpgradeCatalog.CanApplyOxygenUpgrade(2, "OxygenCapacityUpgradeT3"), "oxygen tier 3 cannot be applied")
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(0), 45, "base oxygen maximum is incorrect")
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(1), 75, "tier 1 oxygen maximum is incorrect")
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(2), 110, "tier 2 oxygen maximum is incorrect")
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(3), 150, "tier 3 oxygen maximum is incorrect")
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(4), nil, "unknown oxygen tier returned a maximum")
	casesTested += 9

	expectEqual(UpgradeCatalog.GetStorageCapacity("LunarBraceletT1"), 5, "tier 1 storage capacity is incorrect")
	expectEqual(UpgradeCatalog.GetStorageCapacity("LunarBraceletT2"), 10, "tier 2 storage capacity is incorrect")
	expectEqual(UpgradeCatalog.GetStorageCapacity("LunarBraceletT3"), 15, "tier 3 storage capacity is incorrect")
	expectEqual(UpgradeCatalog.GetStorageCapacity("Pickaxe"), nil, "pickaxe returned a storage capacity")

	local starterPickaxeStats = UpgradeCatalog.GetPickaxeStats("Pickaxe")
	local tierFourPickaxeStats = UpgradeCatalog.GetPickaxeStats("LunarTechPickaxeT4")
	expect(starterPickaxeStats ~= nil, "starter pickaxe stats are missing")
	expect(tierFourPickaxeStats ~= nil, "tier 4 pickaxe stats are missing")
	if starterPickaxeStats ~= nil and tierFourPickaxeStats ~= nil then
		expect(table.isfrozen(starterPickaxeStats), "starter pickaxe stats are mutable")
		expectEqual(starterPickaxeStats.damage, 25, "starter pickaxe damage is incorrect")
		expectEqual(starterPickaxeStats.swingCooldownSeconds, 0.8, "starter pickaxe cooldown is incorrect")
		expectEqual(tierFourPickaxeStats.damage, 75, "tier 4 pickaxe damage is incorrect")
		expectEqual(tierFourPickaxeStats.swingCooldownSeconds, 0.5, "tier 4 pickaxe cooldown is incorrect")
	end
	casesTested += 11

	local expectedRecipes: { [string]: ExpectedRecipe } = {
		LunarTechPickaxeT2 = { shieldLevel = 1, itemType = "LunarTechPickaxeT2" },
		OxygenCapacityUpgradeT1 = { shieldLevel = 1, itemType = "OxygenCapacityUpgradeT1" },
		LunarBraceletT2 = { shieldLevel = 2, itemType = "LunarBraceletT2" },
		LunarTechPickaxeT3 = { shieldLevel = 2, itemType = "LunarTechPickaxeT3" },
		OxygenCapacityUpgradeT2 = { shieldLevel = 2, itemType = "OxygenCapacityUpgradeT2" },
		LunarBraceletT3 = { shieldLevel = 3, itemType = "LunarBraceletT3" },
		LunarTechPickaxeT4 = { shieldLevel = 3, itemType = "LunarTechPickaxeT4" },
		OxygenCapacityUpgradeT3 = { shieldLevel = 3, itemType = "OxygenCapacityUpgradeT3" },
	}
	local recipesTested = 0
	for recipeId, expected in expectedRecipes do
		local recipe = CraftingCatalog.GetRecipe(recipeId)
		expect(recipe ~= nil, `{recipeId} recipe is missing`)
		if recipe ~= nil then
			expectEqual(recipe.outputItemType, expected.itemType, `{recipeId} output is incorrect`)
			expectEqual(recipe.requiredShieldLevel, expected.shieldLevel, `{recipeId} shield level is incorrect`)
			expectEqual(recipe.costs.Coal, 1, `{recipeId} must cost 1 Coal`)
			local materialCount = 0
			for _ in recipe.costs do
				materialCount += 1
			end
			expectEqual(materialCount, 1, `{recipeId} has an unexpected extra material cost`)
			expect(GameConfig.GROUND_TOOLS[expected.itemType] ~= nil, `{recipeId} output is not a registered model`)
			expect(UpgradeCatalog.IsUpgradeOutput(expected.itemType), `{recipeId} output is not an upgrade`)
			local upgradeDefinition = UpgradeCatalog.Get(expected.itemType)
			expect(upgradeDefinition ~= nil, `{recipeId} upgrade definition is missing`)
			if upgradeDefinition ~= nil then
				expect(table.isfrozen(upgradeDefinition), `{recipeId} upgrade definition is mutable`)
			end
		end
		recipesTested += 1
	end

	expect(CraftingCatalog.GetRecipe("LunarBraceletT1") == nil, "starter bracelet has a fabricator recipe")
	casesTested += 1

	local report: TestReport = table.freeze({
		casesTested = casesTested,
		recipesTested = recipesTested,
	})
	print(`[UpgradeCatalogTests] Passed {report.casesTested} progression cases and {report.recipesTested} recipe cases`)
	return report
end

return table.freeze(UpgradeCatalogTests)

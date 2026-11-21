--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local ResourceCatalog = require(ReplicatedStorage.Shared.Config.ResourceCatalog)
local BlueprintRules = require(ReplicatedStorage.Shared.Modules.BlueprintRules)

-- Refined units of `materialId` that the cache at a blueprint recipe's own site always holds,
-- when that site comes into range at the recipe's level.
local function guaranteedAtBlueprintSite(recipe: any, materialId: string): number
	local blueprint = if recipe.requiresBlueprint ~= nil then BlueprintRules.Get(recipe.requiresBlueprint) else nil
	if blueprint == nil then
		return 0
	end
	local pois: any = GameConfig.POIS
	local site = pois.DEFINITIONS[blueprint.siteType]
	if site == nil or site.minimumRevealLevel > recipe.requiredShieldLevel then
		return 0
	end
	local units = 0
	for _, lootProfileId in pois.CONTENT_PROFILES[site.contentProfileId].lootProfileIds do
		local cache = (GameConfig.CACHES.DEFINITIONS :: any)[pois.LOOT_PROFILES[lootProfileId].cacheId]
		for _, item in if cache ~= nil then cache.guaranteed else {} do
			local grindable = (GameConfig.CRAFTING.GRINDER.ITEMS :: any)[item.itemType]
			if grindable ~= nil and grindable.materialId == materialId then
				units += grindable.yieldCount
			end
		end
	end
	return units
end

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
	expect(UpgradeCatalog.IsUpgradeOutput("LunarBraceletT1"), "first bracelet cannot use equipment acquisition")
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
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(1), 120, "tier 1 oxygen maximum is incorrect")
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(2), 210, "tier 2 oxygen maximum is incorrect")
	expectEqual(UpgradeCatalog.GetOxygenMaxForTier(3), 360, "tier 3 oxygen maximum is incorrect")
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
		LunarTechPickaxeT2 = { shieldLevel = 2, itemType = "LunarTechPickaxeT2" },
		OxygenCapacityUpgradeT1 = { shieldLevel = 1, itemType = "OxygenCapacityUpgradeT1" },
		LunarBraceletT2 = { shieldLevel = 2, itemType = "LunarBraceletT2" },
		LunarTechPickaxeT3 = { shieldLevel = 3, itemType = "LunarTechPickaxeT3" },
		OxygenCapacityUpgradeT2 = { shieldLevel = 3, itemType = "OxygenCapacityUpgradeT2" },
		LunarBraceletT3 = { shieldLevel = 4, itemType = "LunarBraceletT3" },
		LunarTechPickaxeT4 = { shieldLevel = 5, itemType = "LunarTechPickaxeT4" },
		OxygenCapacityUpgradeT3 = { shieldLevel = 4, itemType = "OxygenCapacityUpgradeT3" },
	}
	local recipesTested = 0
	for recipeId, expected in expectedRecipes do
		local recipe = CraftingCatalog.GetRecipe(recipeId)
		expect(recipe ~= nil, `{recipeId} recipe is missing`)
		if recipe ~= nil then
			expectEqual(recipe.outputItemType, expected.itemType, `{recipeId} output is incorrect`)
			expectEqual(recipe.requiredShieldLevel, expected.shieldLevel, `{recipeId} shield level is incorrect`)
			local totalCost = 0
			for _, amount in recipe.costs do
				totalCost += amount
			end
			expect(totalCost >= 2, `{recipeId} must not use the single-unit placeholder price`)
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

	-- The Repair Hammer: a one-per-run Repair tool, used from the fabricator, no hotbar slot.
	local hammer = UpgradeCatalog.Get("RepairHammer")
	expect(hammer ~= nil and hammer.family == "Repair" and hammer.tier == 1, "hammer is a tier 1 Repair tool")
	expect(hammer ~= nil and hammer.hotbarSlot == nil, "hammer takes no hotbar slot")
	expect(UpgradeCatalog.IsRepairTool("RepairHammer"), "hammer is a repair tool")
	expect(UpgradeCatalog.IsUpgradeOutput("RepairHammer"), "hammer output is used, not picked up")
	expect(not UpgradeCatalog.IsRepairTool("LunarTechPickaxeT2"), "pickaxes are not repair tools")
	expect(
		not UpgradeCatalog.IsPickaxe("RepairHammer") and not UpgradeCatalog.IsStorageItem("RepairHammer"),
		"hammer is neither a pickaxe nor storage"
	)
	expect(
		not UpgradeCatalog.CanApplyLoadoutUpgrade(nil, "RepairHammer")
			and not UpgradeCatalog.CanApplyOxygenUpgrade(0, "RepairHammer"),
		"hammer never routes to the loadout or oxygen paths"
	)
	local hammerRecipe = CraftingCatalog.GetRecipe("RepairHammer")
	expect(
		hammerRecipe ~= nil
			and hammerRecipe.requiredShieldLevel == 1
			and hammerRecipe.stockPerCrewMember == 1
			and hammerRecipe.costs.Coal == 2
			and next(hammerRecipe.costs, next(hammerRecipe.costs)) == nil,
		"hammer costs 2 Coal at level 1, one per crew member"
	)
	casesTested += 8

	local braceletRecipe = CraftingCatalog.GetRecipe("LunarBraceletT1")
	expect(braceletRecipe ~= nil, "first bracelet has no fabricator recipe")
	if braceletRecipe then
		expectEqual(braceletRecipe.index, 0, "first bracelet must lead the catalog")
		expectEqual(braceletRecipe.costs.Coal, 3, "first bracelet reserve cost differs from recipe")
		expectEqual(braceletRecipe.requiredShieldLevel, 1, "first bracelet is unavailable at restored generator")
	end
	expect(
		UpgradeCatalog.CanApplyLoadoutUpgrade(nil, "LunarBraceletT1"),
		"empty storage slot cannot acquire first bracelet"
	)
	expect(
		not UpgradeCatalog.CanApplyLoadoutUpgrade("LunarBraceletT1", "LunarBraceletT1"),
		"first bracelet can replace itself"
	)
	expect(not UpgradeCatalog.CanApplyLoadoutUpgrade(nil, "LunarBraceletT2"), "empty slot can skip the first bracelet")
	expect(not UpgradeCatalog.CanApplyLoadoutUpgrade(nil, "Pickaxe"), "starting pickaxe became an upgrade")
	casesTested += 8
	local fabricatorMaterials = CraftingCatalog.GetFabricatorMaterials()
	-- The last three pay for the blueprint recipes (2026-11-17).
	expectEqual(#fabricatorMaterials, 7, "fabricator must show seven materials")
	local visible = {}
	for index, materialId in { "Coal", "Iron", "Lunacite", "Crimsonite", "Silver", "Rosalite", "Veridite" } do
		expectEqual(fabricatorMaterials[index].id, materialId, "fabricator material order")
		visible[materialId] = true
	end
	local levels = {}
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		levels[recipe.requiredShieldLevel] = true
		for materialId, amount in recipe.costs do
			expect(visible[materialId] == true, `{recipe.id} uses a hidden material`)
			expect(amount > 0 and amount % 1 == 0, `{recipe.id} has an invalid cost`)
			-- A material from a later region is allowed only when the recipe's own blueprint site
			-- (at the recipe's level) guarantees enough of it: the Crashed Probe's Rosalite pays
			-- for the first Flare.
			expect(
				ResourceCatalog.DEFINITIONS[materialId].firstReliableLevel <= recipe.requiredShieldLevel
					or guaranteedAtBlueprintSite(recipe, materialId) >= amount,
				`{recipe.id} needs material from a later region`
			)
		end
	end
	for level = 1, #GameConfig.GENERATOR.LEVELS do
		expect(levels[level] == true, `shield level {level} has no crafting reward`)
	end

	local report: TestReport = table.freeze({
		casesTested = casesTested,
		recipesTested = recipesTested,
	})
	print(`[UpgradeCatalogTests] Passed {report.casesTested} progression cases and {report.recipesTested} recipe cases`)
	return report
end

return table.freeze(UpgradeCatalogTests)

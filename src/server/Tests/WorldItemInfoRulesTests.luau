--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldItemInfoRules = require(ReplicatedStorage.Shared.Modules.WorldItemInfoRules)

export type TestReport = {
	casesTested: number,
}

local WorldItemInfoRulesTests = {}

local function expectEqual(actual: string, expected: string, message: string): ()
	if actual ~= expected then
		error(`[WorldItemInfoRulesTests] {message}: expected "{expected}", got "{actual}"`, 3)
	end
end

function WorldItemInfoRulesTests.Run(): TestReport
	local info = GameConfig.WORLD_ITEMS.INFO
	local descriptions: { [string]: string } = info.DESCRIPTIONS :: any
	local grinderItems: { [string]: { yieldCount: number } } = GameConfig.CRAFTING.GRINDER.ITEMS :: any
	local casesTested = 0

	expectEqual(
		WorldItemInfoRules.ResolveDescription({ itemType = "Battery" }),
		info.DESCRIPTIONS.Battery,
		"catalog description did not resolve"
	)
	expectEqual(
		WorldItemInfoRules.ResolveDescription({ loadoutItemType = "SpaceKnife" }),
		info.DESCRIPTIONS.SpaceKnife,
		"loadout description did not resolve"
	)
	expectEqual(
		WorldItemInfoRules.ResolveDescription({ itemType = "Iron_Fragment" }),
		string.format(info.RESOURCE_FRAGMENT_DESCRIPTION, "iron", grinderItems.Iron_Fragment.yieldCount, "iron")
			.. info.RESOURCE_FUEL_DESCRIPTION_SUFFIX,
		"resource-fragment description did not resolve"
	)
	expectEqual(
		WorldItemInfoRules.ResolveDescription({ itemType = "Lunacite_Chunk" }),
		string.format(info.RESOURCE_CHUNK_DESCRIPTION, "lunacite", grinderItems.Lunacite_Chunk.yieldCount, "lunacite"),
		"resource-chunk description did not resolve"
	)
	expectEqual(
		WorldItemInfoRules.ResolveDescription({ storedKind = "Astronaut", itemType = "Unknown" }),
		info.ASTRONAUT_DESCRIPTION,
		"astronaut semantics did not override the item fallback"
	)
	expectEqual(
		WorldItemInfoRules.ResolveDescription({ itemType = "FutureItem" }),
		info.DEFAULT_DESCRIPTION,
		"unknown item did not receive a safe fallback"
	)
	casesTested += 6

	for _, itemType in { "OxygenCapacityUpgradeT1", "OxygenCapacityUpgradeT2", "OxygenCapacityUpgradeT3" } do
		local definition = GameConfig.UPGRADES.DEFINITIONS[itemType]
		local expected = string.format("RAISES OXYGEN TANK TO %g", definition.maxOxygen)
		expectEqual(
			WorldItemInfoRules.ResolveDescription({ itemType = itemType }),
			expected,
			`{itemType} did not show its configured tank capacity`
		)
		expectEqual(
			WorldItemInfoRules.ResolveDescription({ loadoutItemType = itemType }),
			expected,
			`{itemType} loadout fallback did not show its configured tank capacity`
		)
		casesTested += 2
	end

	local oxygenDefinition = GameConfig.UPGRADES.DEFINITIONS.OxygenCapacityUpgradeT1
	local originalCapacity = oxygenDefinition.maxOxygen
	oxygenDefinition.maxOxygen = originalCapacity + 1
	local capacityOk, capacityError = pcall(function(): ()
		expectEqual(
			WorldItemInfoRules.ResolveDescription({ itemType = "OxygenCapacityUpgradeT1" }),
			string.format("RAISES OXYGEN TANK TO %g", oxygenDefinition.maxOxygen),
			"oxygen inspect copy did not follow a changed capacity configuration"
		)
	end)
	oxygenDefinition.maxOxygen = originalCapacity
	if not capacityOk then
		error(capacityError)
	end
	casesTested += 1

	for itemType, definition in GameConfig.CONSUMABLES do
		local expected = string.format(
			"%s\nRESTORES %g%% HUNGER",
			descriptions[itemType],
			definition.hungerRestore / GameConfig.HUNGER.MAX * 100
		)
		expectEqual(
			WorldItemInfoRules.ResolveDescription({ itemType = itemType }),
			expected,
			`{itemType} did not show its configured hunger percentage`
		)
		expectEqual(
			WorldItemInfoRules.ResolveDescription({ loadoutItemType = itemType }),
			expected,
			`{itemType} loadout fallback did not show its configured hunger percentage`
		)
		casesTested += 2
	end

	expectEqual(
		WorldItemInfoRules.ResolveDescription({ storedKind = "EnemyCorpse", itemType = "RationBar" }),
		info.ENEMY_CORPSE_DESCRIPTION,
		"corpse semantics did not override food information"
	)
	casesTested += 1

	-- Testers read a Chunk as a duplicated Fragment: every ore pickup must state its own grinder yield,
	-- and only pickups with a shield fuel value may claim to fuel the shield.
	local formats: { [string]: string } = {
		Fragment = info.RESOURCE_FRAGMENT_DESCRIPTION,
		Chunk = info.RESOURCE_CHUNK_DESCRIPTION,
	}
	local resources: { [string]: { pickupItemTypes: { [string]: string }, fuelValues: { [string]: number } } } =
		GameConfig.MINING.RESOURCES :: any
	local forms: { string } = GameConfig.MINING.PICKUP_FORM_ORDER :: any
	for materialName, resource in resources do
		local lowerName = string.lower(materialName)
		for _, form in forms do
			local itemType = resource.pickupItemTypes[form]
			local fuelValue = resource.fuelValues[form]
			local yieldCount = grinderItems[itemType].yieldCount
			local expected = string.format(formats[form], lowerName, yieldCount, lowerName)
			if fuelValue > 0 then
				expected ..= info.RESOURCE_FUEL_DESCRIPTION_SUFFIX
			end
			expectEqual(
				WorldItemInfoRules.ResolveDescription({ itemType = itemType }),
				expected,
				`{itemType} must state its configured grinder yield and only claim shield fuel when it has a fuel value`
			)
			local label = `{string.upper(materialName)} {string.upper(form)}`
			expectEqual(
				WorldItemInfoRules.FormatResourcePickupLabel(itemType, label),
				string.format(info.RESOURCE_PICKUP_YIELD_LABEL_FORMAT, label, yieldCount),
				`{itemType} pickup label must carry its configured grinder yield`
			)
			casesTested += 2
		end
	end

	expectEqual(
		WorldItemInfoRules.ResolveDescription({ itemType = "Coal_Chunk" }),
		"A dense chunk of coal ore. Drop it into the Material Grinder for 2 coal crafting stock."
			.. " It also fuels the shield generator.",
		"Coal_Chunk inspect copy must say a chunk grinds into two coal"
	)
	expectEqual(
		WorldItemInfoRules.ResolveDescription({ itemType = "Crimsonite_Fragment" }),
		"A small piece of crimsonite ore. Drop it into the Material Grinder for 1 crimsonite crafting stock.",
		"crystal inspect copy must not claim to fuel the shield"
	)
	expectEqual(
		WorldItemInfoRules.FormatResourcePickupLabel("Coal_Chunk", "COAL CHUNK"),
		"COAL CHUNK // +2",
		"coal chunk visor label must show its grinder yield"
	)
	expectEqual(
		WorldItemInfoRules.FormatResourcePickupLabel("Battery", "RIFLE BATTERY"),
		"RIFLE BATTERY",
		"non-grindable labels must pass through unchanged"
	)
	casesTested += 4

	local report: TestReport = table.freeze({ casesTested = casesTested })
	print(`[WorldItemInfoRulesTests] Passed {report.casesTested} item-info cases`)
	return report
end

return table.freeze(WorldItemInfoRulesTests)

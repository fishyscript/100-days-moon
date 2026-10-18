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
		string.format(info.RESOURCE_FRAGMENT_DESCRIPTION, "iron"),
		"resource-fragment description did not resolve"
	)
	expectEqual(
		WorldItemInfoRules.ResolveDescription({ itemType = "Lunacite_Chunk" }),
		string.format(info.RESOURCE_CHUNK_DESCRIPTION, "lunacite"),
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

	local coalDescriptions: { [string]: string } = {
		Coal_Fragment = "A small piece of Coal ore. Drop it into the Material Grinder for crafting stock, the shield generator for fuel, or the Organic Processor for food.",
		Coal_Chunk = "A large chunk of Coal ore. Drop it into the Material Grinder for crafting stock, the shield generator for fuel, or the Organic Processor for food.",
		CarbonCore = "A Carbon Core mined from a carbon meteorite. Drag it into the Organic Processor to produce Lunar MREs. It cannot be stored in a bracelet.",
	}
	for itemType, expected in coalDescriptions do
		expectEqual(
			WorldItemInfoRules.ResolveDescription({ itemType = itemType }),
			expected,
			`{itemType} must explain its identity and destination instead of using generic item or ore copy`
		)
		casesTested += 1
	end

	local report: TestReport = table.freeze({ casesTested = casesTested })
	print(`[WorldItemInfoRulesTests] Passed {report.casesTested} item-info cases`)
	return report
end

return table.freeze(WorldItemInfoRulesTests)

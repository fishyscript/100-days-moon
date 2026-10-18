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

	local report: TestReport = table.freeze({ casesTested = casesTested })
	print(`[WorldItemInfoRulesTests] Passed {report.casesTested} item-info cases`)
	return report
end

return table.freeze(WorldItemInfoRulesTests)

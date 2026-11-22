--!strict

-- Blueprints (docs/specs/exploration-content.md, phase 1): which site holds which blueprint,
-- the grant-once rule, crew-shared recipe gating, the per-run reset, stock per crew member,
-- config validation and the BlueprintFound analytics fields.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local BlueprintRules = require(ReplicatedStorage.Shared.Modules.BlueprintRules)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)

type Expected = {
	site: string,
	siteLevel: number,
	material: string,
	amount: number,
	stock: number,
}

local BlueprintRulesTests = {}

-- The approved starting values (the spec's recipe table). The Flare is at the Crashed Probe
-- (level 1) when that site is enabled, else at the cargo lander (level 2).
local PROBE_ENABLED = GameConfig.CRASHED_PROBE.ENABLED
local EXPECTED: { [string]: Expected } = {
	Flare = if PROBE_ENABLED
		then { site = "CrashedProbe", siteLevel = 1, material = "Rosalite", amount = 1, stock = 6 }
		else { site = "CrashedCargoLander", siteLevel = 2, material = "Rosalite", amount = 1, stock = 6 },
	MedGel = { site = "AbandonedDrillSite", siteLevel = 3, material = "Veridite", amount = 1, stock = 4 },
	Scanner = { site = "RoverConvoyWreck", siteLevel = 4, material = "Silver", amount = 2, stock = 1 },
}
local ORDER = { "Flare", "MedGel", "Scanner" }

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, inner in value do
		result[key] = copy(inner)
	end
	return result
end

function BlueprintRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		cases += 1
	end

	-- Config: three blueprints, each with its site, recipe, cost, level and stock.
	local ordered = BlueprintRules.GetOrdered()
	check(#ordered == #ORDER, "three blueprints")
	check(#CraftingCatalog.GetOrderedRecipes() == 16, "the catalog has 16 recipes with the three blueprint recipes")
	local blueprintRecipes = 0
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		if recipe.requiresBlueprint ~= nil then
			blueprintRecipes += 1
		end
	end
	check(blueprintRecipes == #ORDER, "only the three new recipes need a blueprint")
	for index, id in ORDER do
		local expected = EXPECTED[id]
		local blueprint = ordered[index]
		check(blueprint.id == id and BlueprintRules.Get(id) == blueprint, `{id} keeps its place in the order`)
		check(blueprint.siteType == expected.site and blueprint.siteName ~= "", `{id} is found at {expected.site}`)
		check(BlueprintRules.GetForSite(expected.site) == blueprint, `{expected.site} holds {id}`)
		check(BlueprintRules.GetForRecipe(blueprint.recipeId) == blueprint, `{id} unlocks its recipe`)
		check(
			BlueprintRules.GetFoundAttributeName(id) == GameConfig.CACHES.BLUEPRINTS.FOUND_ATTRIBUTE_PREFIX .. id,
			`{id} has a found attribute`
		)
		local site = (GameConfig.POIS.DEFINITIONS :: any)[expected.site]
		check(
			site.enabled and site.minimumRevealLevel == expected.siteLevel,
			`{expected.site} is a level {expected.siteLevel} site`
		)
		local recipe = assert(CraftingCatalog.GetRecipe(blueprint.recipeId))
		check(recipe.requiresBlueprint == id, `{id} recipe names its blueprint`)
		check(recipe.requiredShieldLevel == expected.siteLevel, `{id} unlocks at its site's generator level`)
		check(recipe.stockPerCrewMember == expected.stock, `{id} stock is {expected.stock} per crew member`)
		for _, crewSize in { 1, 2, 4, 6 } do
			check(
				recipe.stockPerCrewMember * crewSize == expected.stock * crewSize,
				`{id} stock for a crew of {crewSize}`
			)
		end
		local costCount = 0
		for materialId, amount in recipe.costs do
			costCount += 1
			check(
				materialId == expected.material and amount == expected.amount,
				`{id} costs {expected.amount} {expected.material}`
			)
		end
		check(costCount == 1, `{id} has one cost`)
		-- The Scanner became a held hotbar tool (playtest 2026-11-22); the other two stay carried.
		if id == "Scanner" then
			check(
				GameConfig.GROUND_TOOLS[recipe.outputItemType] ~= nil
					and (GameConfig.WORLD_ITEMS.DEFINITIONS :: any)[recipe.outputItemType] == nil,
				`{id} output is a hotbar tool`
			)
		else
			check(
				(GameConfig.WORLD_ITEMS.DEFINITIONS :: any)[recipe.outputItemType].storable == true,
				`{id} output is a storable world item`
			)
		end
		check(
			CraftingCatalog.GetMaterial(expected.material) ~= nil,
			`{expected.material} is in the shared material pool`
		)
	end
	local fabricatorMaterials: { [string]: boolean } = {}
	for _, material in CraftingCatalog.GetFabricatorMaterials() do
		fabricatorMaterials[material.id] = true
	end
	for _, materialId in { "Coal", "Iron", "Lunacite", "Crimsonite", "Silver", "Rosalite", "Veridite" } do
		check(fabricatorMaterials[materialId] == true, `{materialId} is a fabricator material`)
		check(
			(GameConfig.CRAFTING.GRINDER.ITEMS :: any)[`{materialId}_Fragment`] ~= nil
				or (GameConfig.MINING.RESOURCES :: any)[materialId] ~= nil,
			`{materialId} can be ground`
		)
		check((GameConfig.CRAFTING.MENU.TEXT.MATERIAL_NAMES :: any)[materialId] ~= nil, `{materialId} has a menu name`)
	end
	check(#CraftingCatalog.GetFabricatorMaterials() == 7, "seven fabricator materials")
	check(BlueprintRules.Get("Missing") == nil and BlueprintRules.GetFoundAttributeName("Missing") == nil, "unknown id")
	check(BlueprintRules.GetForSite("BrokenMassDriver") == nil, "a site without a blueprint")
	check(BlueprintRules.GetForSite(nil) == nil, "a cache with no site type holds nothing")
	check(BlueprintRules.GetForRecipe("SpaceKnife") == nil, "an ordinary recipe needs no blueprint")

	-- Gating: locked without, craftable with, shared by the crew (one state for everyone).
	local state = BlueprintRules.NewState()
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		local needsBlueprint = recipe.requiresBlueprint ~= nil
		check(
			BlueprintRules.IsRecipeUnlocked(state, recipe.id) == not needsBlueprint,
			`{recipe.id} starts {if needsBlueprint then "locked" else "unlocked"}`
		)
	end
	check(BlueprintRules.IsRecipeUnlocked(state, "NotARecipe"), "an unknown id is not blueprint-gated here")
	for _, id in ORDER do
		check(not BlueprintRules.Has(state, id), `{id} is not found at the start of a run`)
	end

	-- A cache at a site with no blueprint grants nothing.
	check(BlueprintRules.Grant(state, "CrimsonImpactAnomaly") == nil, "no grant at a site without a blueprint")
	check(BlueprintRules.Grant(state, nil) == nil, "no grant without a site type")
	check(BlueprintRules.Grant(state, "Flare") == nil, "a blueprint id is not a site type")

	-- Grant once per run: the first cache at the site grants, every later one grants nothing.
	for _, id in ORDER do
		local expected = EXPECTED[id]
		local granted = BlueprintRules.Grant(state, expected.site)
		check(granted ~= nil and granted.id == id, `the first cache at {expected.site} grants {id}`)
		check(BlueprintRules.Has(state, id), `{id} is found`)
		check(BlueprintRules.IsRecipeUnlocked(state, id), `{id} recipe unlocks for the whole crew`)
		for attempt = 2, 4 do
			check(
				BlueprintRules.Grant(state, expected.site) == nil,
				`cache {attempt} at {expected.site} grants nothing new`
			)
		end
		for _, other in ORDER do
			if other ~= id and not BlueprintRules.Has(state, other) then
				check(not BlueprintRules.IsRecipeUnlocked(state, other), `{id} does not unlock {other}`)
			end
		end
	end

	-- A second crew's run is separate state; a reset starts a run with nothing found.
	local otherRun = BlueprintRules.NewState()
	check(not BlueprintRules.IsRecipeUnlocked(otherRun, "Flare"), "another run does not share blueprints")
	BlueprintRules.Reset(state)
	for _, id in ORDER do
		check(not BlueprintRules.Has(state, id), `{id} is cleared by a new run`)
		check(not BlueprintRules.IsRecipeUnlocked(state, id), `{id} recipe locks again in a new run`)
	end
	local again = BlueprintRules.Grant(state, EXPECTED.Flare.site)
	check(again ~= nil and again.id == "Flare", "a new run can find the blueprint again")

	-- Notice and analytics.
	local notice = BlueprintRules.GetNotice("FLARE")
	check(string.find(notice, "FLARE", 1, true) ~= nil and notice ~= "FLARE", "the crew notice names the recipe")
	check(AnalyticsConfig.EVENTS.BlueprintFound == "BlueprintFound", "the event name is in AnalyticsConfig")
	local fields = BlueprintRules.GetAnalyticsFields(ordered[1], 7, 4)
	check(#fields == 3 and fields[1] == "Flare", "three analytics fields, blueprint first")
	for _, field in fields do
		check(type(field) == "string" and field ~= "" and #field <= 32, "analytics fields are short strings")
	end
	check(
		BlueprintRules.GetAnalyticsFields(ordered[2], 0 / 0, -1)[1] == "MedGel",
		"bad day and party values still give fields"
	)

	-- Config validation: every broken shape is refused at load.
	local recipes = GameConfig.CRAFTING.RECIPES
	local sites = GameConfig.POIS.DEFINITIONS
	check(
		pcall(BlueprintRules.ValidateConfig, GameConfig.CACHES.BLUEPRINTS, recipes, sites),
		"the shipped config is valid"
	)
	local function refuses(label: string, mutate: (config: any, recipes: any, sites: any) -> ()): ()
		local config, badRecipes, badSites = copy(GameConfig.CACHES.BLUEPRINTS), copy(recipes), copy(sites)
		mutate(config, badRecipes, badSites)
		check(
			not pcall(BlueprintRules.ValidateConfig, config, badRecipes, badSites),
			`config validation refuses {label}`
		)
	end
	refuses("a missing attribute prefix", function(config)
		config.FOUND_ATTRIBUTE_PREFIX = ""
	end)
	refuses("a missing notice", function(config)
		config.NOTICE_FORMAT = nil
	end)
	refuses("a blueprint missing from ORDER", function(config)
		table.remove(config.ORDER, 3)
	end)
	refuses("a duplicated blueprint", function(config)
		table.insert(config.ORDER, "Flare")
	end)
	refuses("an unknown site", function(config)
		config.DEFINITIONS.Flare.siteType = "LunarBase"
	end)
	refuses("a disabled site", function(_, _, badSites)
		badSites[EXPECTED.Flare.site].enabled = false
	end)
	refuses("two blueprints at one site type", function(config, badRecipes)
		config.DEFINITIONS.MedGel.siteType = EXPECTED.Flare.site
		badRecipes.MedGel.requiredShieldLevel = EXPECTED.Flare.siteLevel
	end)
	refuses("an unknown recipe", function(config)
		config.DEFINITIONS.Scanner.recipeId = "Radar"
	end)
	refuses("a recipe that does not require its blueprint", function(_, badRecipes)
		badRecipes.Flare.requiresBlueprint = nil
	end)
	refuses("a recipe that requires an unknown blueprint", function(_, badRecipes)
		badRecipes.SpaceKnife.requiresBlueprint = "Knife"
	end)
	refuses("a recipe level that differs from its site's level", function(_, badRecipes)
		badRecipes.MedGel.requiredShieldLevel = 2
	end)
	refuses("a site moved without moving the recipe's level", function(config)
		config.DEFINITIONS.Flare.siteType = "CrimsonImpactAnomaly"
	end)
	refuses("a missing site name", function(config)
		config.DEFINITIONS.Scanner.siteName = ""
	end)

	return { casesTested = cases }
end

return table.freeze(BlueprintRulesTests)

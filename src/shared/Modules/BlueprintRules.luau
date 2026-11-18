--!strict

-- Blueprints (docs/specs/exploration-content.md, phase 1): which supply caches hold one, which
-- recipe each unlocks, and the crew's found set for the run. Pure rules: the server owns the
-- state (BlueprintSystem) and mirrors it to Workspace attributes that the fabricator menu reads.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)

export type Definition = {
	id: string,
	recipeId: string,
	siteType: string,
	siteName: string,
}
-- The blueprints a crew has found this run.
export type State = { found: { [string]: boolean } }

type RawDefinition = { recipeId: string, siteType: string, siteName: string }
type RawConfig = {
	FOUND_ATTRIBUTE_PREFIX: string,
	NOTICE_FORMAT: string,
	ORDER: { string },
	DEFINITIONS: { [string]: RawDefinition },
}
type RawRecipe = { requiredShieldLevel: number, requiresBlueprint: string? }
type RawSite = { minimumRevealLevel: number, enabled: boolean }

local CONFIG: RawConfig = GameConfig.CACHES.BLUEPRINTS :: any

local Rules = {}

-- Errors on a blueprint config that can't work. `recipes` is CRAFTING.RECIPES and `sites` is
-- POIS.DEFINITIONS; both are parameters so tests can pass broken ones.
function Rules.ValidateConfig(config: any, recipes: { [string]: any }, sites: { [string]: any }): ()
	if
		type(config) ~= "table"
		or type(config.FOUND_ATTRIBUTE_PREFIX) ~= "string"
		or config.FOUND_ATTRIBUTE_PREFIX == ""
		or type(config.NOTICE_FORMAT) ~= "string"
		or config.NOTICE_FORMAT == ""
		or type(config.ORDER) ~= "table"
		or type(config.DEFINITIONS) ~= "table"
	then
		error("[BlueprintRules] CACHES.BLUEPRINTS is invalid", 2)
	end
	local seen: { [string]: boolean } = {}
	local seenRecipes: { [string]: boolean } = {}
	local seenSites: { [string]: boolean } = {}
	for _, id in config.ORDER do
		local definition = config.DEFINITIONS[id]
		if type(id) ~= "string" or id == "" or seen[id] or type(definition) ~= "table" then
			error(`[BlueprintRules] Invalid blueprint {tostring(id)}`, 2)
		end
		seen[id] = true
		local recipe: RawRecipe? = recipes[definition.recipeId]
		local site: RawSite? = sites[definition.siteType]
		if type(definition.siteName) ~= "string" or definition.siteName == "" then
			error(`[BlueprintRules] Blueprint {id} needs a siteName`, 2)
		elseif type(recipe) ~= "table" or recipe.requiresBlueprint ~= id or seenRecipes[definition.recipeId] then
			error(`[BlueprintRules] Blueprint {id} needs its own recipe with requiresBlueprint = "{id}"`, 2)
		elseif type(site) ~= "table" or site.enabled ~= true or seenSites[definition.siteType] then
			-- One blueprint per site type: a cache grants at most one.
			error(`[BlueprintRules] Blueprint {id} needs its own enabled POI site type`, 2)
		elseif recipe.requiredShieldLevel ~= site.minimumRevealLevel then
			-- The recipe unlocks at the level that reveals the site holding its blueprint.
			error(`[BlueprintRules] Recipe {definition.recipeId} must unlock at its blueprint site's level`, 2)
		end
		seenRecipes[definition.recipeId] = true
		seenSites[definition.siteType] = true
	end
	for id in config.DEFINITIONS do
		if not seen[id] then
			error(`[BlueprintRules] Blueprint {tostring(id)} is missing from ORDER`, 2)
		end
	end
	for recipeId, recipe in recipes do
		local required = recipe.requiresBlueprint
		if required ~= nil and (not seen[required] or config.DEFINITIONS[required].recipeId ~= recipeId) then
			error(`[BlueprintRules] Recipe {tostring(recipeId)} requires an unknown blueprint`, 2)
		end
	end
end

Rules.ValidateConfig(CONFIG, GameConfig.CRAFTING.RECIPES, GameConfig.POIS.DEFINITIONS)

local ordered: { Definition } = {}
local byId: { [string]: Definition } = {}
local bySite: { [string]: Definition } = {}
local byRecipe: { [string]: Definition } = {}
for _, id in CONFIG.ORDER do
	local raw = CONFIG.DEFINITIONS[id]
	local definition: Definition = table.freeze({
		id = id,
		recipeId = raw.recipeId,
		siteType = raw.siteType,
		siteName = raw.siteName,
	})
	table.insert(ordered, definition)
	byId[id] = definition
	bySite[raw.siteType] = definition
	byRecipe[raw.recipeId] = definition
end
table.freeze(ordered)

function Rules.GetOrdered(): { Definition }
	return ordered
end

function Rules.Get(id: string): Definition?
	return byId[id]
end

-- The blueprint a cache at this site type holds, if any.
function Rules.GetForSite(siteType: string?): Definition?
	return if type(siteType) == "string" then bySite[siteType] else nil
end

-- The blueprint this recipe needs; nil for the ordinary recipes.
function Rules.GetForRecipe(recipeId: string): Definition?
	return byRecipe[recipeId]
end

function Rules.GetFoundAttributeName(id: string): string?
	return if byId[id] ~= nil then CONFIG.FOUND_ATTRIBUTE_PREFIX .. id else nil
end

function Rules.NewState(): State
	return { found = {} }
end

function Rules.Has(state: State, id: string): boolean
	return state.found[id] == true
end

-- Opening a cache at `siteType`. Returns the blueprint only the first time the crew finds it,
-- so the caller grants, announces and logs once per run.
function Rules.Grant(state: State, siteType: string?): Definition?
	local definition = Rules.GetForSite(siteType)
	if definition == nil or state.found[definition.id] then
		return nil
	end
	state.found[definition.id] = true
	return definition
end

-- A recipe with no blueprint is always unlocked. The state is the crew's, so one find
-- unlocks the recipe for everyone.
function Rules.IsRecipeUnlocked(state: State, recipeId: string): boolean
	local definition = byRecipe[recipeId]
	return definition == nil or state.found[definition.id] == true
end

-- A new run starts with nothing found.
function Rules.Reset(state: State): ()
	table.clear(state.found)
end

-- The crew notice for a find. The argument is the recipe's display name.
function Rules.GetNotice(recipeDisplayName: string): string
	return string.format(CONFIG.NOTICE_FORMAT, recipeDisplayName)
end

-- BlueprintFound custom fields: which blueprint, the day band, the party size.
function Rules.GetAnalyticsFields(definition: Definition, day: number, partySize: number): { string }
	return { definition.id, AnalyticsBuckets.DayBand(day), AnalyticsBuckets.PartySize(partySize) }
end

return table.freeze(Rules)

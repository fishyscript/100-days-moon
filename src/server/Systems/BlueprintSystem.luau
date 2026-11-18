--!strict

-- Blueprints (docs/specs/exploration-content.md, phase 1). Opening any supply cache at a
-- blueprint's site type unlocks its recipe for the whole crew for the rest of the run. It is an
-- instant unlock with a crew notice, not a pickup, and it never replaces the cache's loot.
--
-- The found set lives here; Workspace attributes mirror it for the fabricator menu. CraftingSystem
-- asks this system (through its blueprint gate) before every craft, so the attributes are
-- presentation only. Rules: Shared.Modules.BlueprintRules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local BlueprintRules = require(ReplicatedStorage.Shared.Modules.BlueprintRules)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local FieldNotice = require(script.Parent.Parent.Modules.FieldNotice)
local CraftingSystem = require(script.Parent.CraftingSystem)
local DayCycle = require(script.Parent.DayCycle)
local LootCacheSystem = require(script.Parent.LootCacheSystem)
local RunState = require(script.Parent.RunState)

-- The largest day an event value reports.
local MAX_DAY = 1_000_000

local BlueprintSystem = {
	-- After CraftingSystem (46) and LootCacheSystem (90), whose hooks it registers with.
	Priority = 92,
}

local state = BlueprintRules.NewState()
local initialized = false
local logCustom: ((Player, string, number, { string }?) -> ())? = nil

local function publish(): ()
	for _, blueprint in BlueprintRules.GetOrdered() do
		local attributeName = BlueprintRules.GetFoundAttributeName(blueprint.id)
		if attributeName ~= nil then
			Workspace:SetAttribute(attributeName, BlueprintRules.Has(state, blueprint.id))
		end
	end
end

local function reset(): ()
	BlueprintRules.Reset(state)
	publish()
end

local function onCacheOpened(player: Player, poiId: string?): ()
	if not RunState.IsActive() then
		return
	end
	-- Nil unless this cache's site holds a blueprint the crew doesn't have yet.
	local blueprint = BlueprintRules.Grant(state, poiId)
	if blueprint == nil then
		return
	end
	publish()
	local recipe = CraftingCatalog.GetRecipe(blueprint.recipeId)
	local notice = BlueprintRules.GetNotice(if recipe then recipe.displayName else blueprint.id)
	for _, member in Players:GetPlayers() do
		if RunState.IsParticipant(member) then
			FieldNotice.Send(member, notice)
		end
	end
	-- Once per blueprint per run (Grant returns it only once), against the opener.
	local log = logCustom
	if log ~= nil and player.Parent == Players then
		local day = DayCycle.GetCurrentDay()
		log(
			player,
			AnalyticsConfig.EVENTS.BlueprintFound,
			AnalyticsBuckets.Count(day, 1, MAX_DAY),
			BlueprintRules.GetAnalyticsFields(blueprint, day, RunState.GetOriginalCrewSize() or 1)
		)
	end
end

function BlueprintSystem.HasBlueprint(blueprintId: string): boolean
	return BlueprintRules.Has(state, blueprintId)
end

-- True for a recipe that needs no blueprint, or whose blueprint the crew has found this run.
function BlueprintSystem.IsRecipeUnlocked(recipeId: string): boolean
	return BlueprintRules.IsRecipeUnlocked(state, recipeId)
end

function BlueprintSystem.Init(): ()
	if initialized then
		return
	end
	initialized = true
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	logCustom = GameAnalytics.LogCustom
	if not CraftingSystem.RegisterBlueprintGate(BlueprintSystem.IsRecipeUnlocked) then
		error("[BlueprintSystem] The crafting blueprint gate was already registered", 2)
	end
	reset()
	LootCacheSystem.OnOpened(onCacheOpened)
	-- Blueprints are per run: leaving Active clears them, as it clears the caches.
	RunState.OnStateChanged(function(nextState: string): ()
		if nextState ~= "Active" then
			reset()
		end
	end)
end

return BlueprintSystem

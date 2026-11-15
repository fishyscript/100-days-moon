--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local BraceletOnboardingRules = require(ReplicatedStorage.Shared.Modules.BraceletOnboardingRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local CONFIG = GameConfig.CRAFTING
local TEXT = CONFIG.MENU.TEXT

-- Keep the catalog type so callers can pass GetOrderedRecipes() directly and
-- rows retain their presentation fields. Live prerequisite/stock signals are
-- supplied by the caller; no attributes or mutable game state are read here.
export type Recipe = CraftingCatalog.RecipeDefinition
export type State =
	"Ready"
	| "ShortOnMaterials"
	| "LockedByShieldLevel"
	| "OutOfStock"
	| "NeedsPreviousTier"
	| "Owned"
	| "CoalReserved"
	| "RequestInFlight"
	| "ItemWaiting"
export type CraftInput = {
	recipe: Recipe,
	materials: { [string]: number },
	shieldLevel: number,
	remainingStock: number,
	prerequisiteMet: boolean,
	coalReserved: boolean,
	requestInFlight: boolean,
	outputSlotOccupied: boolean,
}
export type CraftState = {
	statusText: string,
	state: State,
	labelKey: string,
	label: string,
	notificationKey: string?,
	notification: string?,
	remainingStock: number,
}
export type Category = { id: string, title: string, recipeIds: { string } }
export type Onboarding = { braceletAcquired: boolean }
export type Mark = { kind: "Ready" | "None" | "Lock" | "Stock", text: string }
export type Row = { recipe: Recipe, craftState: CraftState, mark: Mark }
export type Group = { id: string, title: string, rows: { Row } }
export type MaterialRow = { id: string, name: string, have: number, need: number, enough: boolean }

local Rules = {}

function Rules.GetCraftState(input: CraftInput): CraftState
	local recipe = input.recipe
	local state: State = "Ready"
	local labelKey = "CRAFT"
	local label = TEXT.CRAFT
	local statusText = TEXT.STATUS_READY
	local notificationKey: string? = nil
	local notification: string? = nil
	-- UI precedence: request -> occupied -> shield -> stock -> prerequisite ->
	-- reservation -> materials -> ready (approved menu step 1). An owned one-per-run tool
	-- reads Owned ahead of stock, since the owner's own craft may have used the last unit.
	-- TryCraft (CraftingSystem) agrees through stock, but CanAfford (including
	-- reserved coal) runs BEFORE canReceiveRecipeOutput. This UI deliberately
	-- prioritizes the actionable tier hint; it is not a server rejection predictor.
	if input.requestInFlight then
		state = "RequestInFlight"
		labelKey = "CRAFTING"
		label = TEXT.CRAFTING
		statusText = TEXT.STATUS_CRAFTING
	elseif input.outputSlotOccupied then
		state = "ItemWaiting"
		labelKey = "TAKE_ITEM_FIRST"
		label = TEXT.TAKE_ITEM_FIRST
		statusText = TEXT.STATUS_WAITING
		notificationKey = "MESSAGE_PICKUP_FIRST"
	elseif input.shieldLevel < recipe.requiredShieldLevel then
		state = "LockedByShieldLevel"
		labelKey = "SHIELD_LEVEL"
		label = string.format(TEXT.SHIELD_LEVEL, recipe.requiredShieldLevel)
		statusText = string.format(TEXT.STATUS_LOCKED, recipe.requiredShieldLevel)
		notificationKey = "MESSAGE_LOCKED"
	elseif not input.prerequisiteMet and UpgradeCatalog.IsRepairTool(recipe.outputItemType) then
		-- A one-per-run tool has no previous tier: an unmet prerequisite means it is owned.
		state = "Owned"
		labelKey = "OWNED"
		label = TEXT.OWNED
		statusText = TEXT.STATUS_OWNED
		notificationKey = "MESSAGE_ALREADY_OWNED"
	elseif input.remainingStock <= 0 then
		state = "OutOfStock"
		labelKey = "OUT_OF_STOCK"
		label = TEXT.OUT_OF_STOCK
		statusText = TEXT.STATUS_STOCK
		notificationKey = "MESSAGE_OUT_OF_STOCK"
	elseif not input.prerequisiteMet then
		state = "NeedsPreviousTier"
		labelKey = "NEEDS_TIER"
		local upgrade = GameConfig.UPGRADES.DEFINITIONS[recipe.outputItemType]
		local previousTier = if upgrade then upgrade.previousTier or upgrade.tier - 1 else nil
		if previousTier ~= nil then
			label = string.format(TEXT.NEEDS_TIER, previousTier)
			statusText = string.format(TEXT.STATUS_TIER, previousTier)
		else
			labelKey = "NEEDS_PREVIOUS_TIER"
			label = TEXT.NEEDS_PREVIOUS_TIER
			statusText = TEXT.STATUS_PREVIOUS
		end
		notificationKey = "MESSAGE_UPGRADE_PREREQUISITE"
	elseif input.coalReserved then
		state = "CoalReserved"
		labelKey = "RESERVED"
		label = TEXT.RESERVED
		statusText = TEXT.STATUS_RESERVED
		notificationKey = "COAL_RESERVED_MESSAGE"
		notification = GameConfig.ONBOARDING_PRESENTATION.COAL_RESERVED_MESSAGE
	else
		for _, materialId in CONFIG.FABRICATOR_MATERIAL_ORDER do
			local need = recipe.costs[materialId]
			if need and (input.materials[materialId] or 0) < need then
				local missing = need - (input.materials[materialId] or 0)
				local name = TEXT.MATERIAL_NAMES[materialId] or CONFIG.MATERIALS[materialId].displayName
				labelKey = "NEED_MATERIAL"
				label = string.format(TEXT.NEED_MATERIAL, missing, string.upper(name))
				statusText = string.format(TEXT.STATUS_SHORT, missing, name)
				state = "ShortOnMaterials"
				notificationKey = "MESSAGE_INSUFFICIENT"
				break
			end
		end
	end
	if notificationKey and notification == nil then
		notification = CONFIG.NOTIFICATION[notificationKey]
	end
	return {
		state = state,
		statusText = statusText,
		labelKey = labelKey,
		label = label,
		notificationKey = notificationKey,
		notification = notification,
		remainingStock = input.remainingStock,
	}
end

local function priority(state: State): number
	if state == "Ready" then
		return 1
	elseif state == "ShortOnMaterials" then
		return 2
	elseif state == "LockedByShieldLevel" then
		return 4
	else
		return 3
	end
end

local function markFor(recipe: Recipe, state: CraftState): Mark
	if state.state == "Ready" then
		return { kind = "Ready", text = TEXT.ROW_READY }
	elseif state.state == "LockedByShieldLevel" then
		return { kind = "Lock", text = string.format(TEXT.ROW_LOCKED, recipe.requiredShieldLevel) }
	elseif state.state == "OutOfStock" then
		return { kind = "Stock", text = string.format(TEXT.ROW_STOCK, math.max(0, state.remainingStock)) }
	else
		return { kind = "None", text = TEXT.ROW_NONE }
	end
end

-- recipes is CraftingCatalog.GetOrderedRecipes(), not the config dictionary.
-- Validate the entire catalog before filtering, so onboarding cannot mask errors.
-- The caller asserts #errors == 0 at startup. Invalid references are skipped.
function Rules.BuildList(
	recipes: { Recipe },
	categories: { Category },
	stateFor: (Recipe) -> CraftState,
	onboarding: Onboarding,
	filter: string?
): ({ Group }, { string })
	local errors: { string } = {}
	local byId: { [string]: Recipe } = {}
	local categoryFor: { [string]: number } = {}
	local catalogOrder: { [string]: number } = {}
	for index, recipe in recipes do
		byId[recipe.id] = recipe
		catalogOrder[recipe.id] = index
	end
	for index, category in categories do
		for _, id in category.recipeIds do
			if byId[id] == nil then
				table.insert(errors, `Unknown recipe {id} in MENU.CATEGORIES category {category.id}`)
			elseif categoryFor[id] ~= nil then
				table.insert(errors, `Recipe {id} appears more than once in MENU.CATEGORIES`)
			else
				categoryFor[id] = index
			end
		end
	end
	for _, recipe in recipes do
		if categoryFor[recipe.id] == nil then
			table.insert(errors, `Recipe {recipe.id} is missing from MENU.CATEGORIES`)
		end
	end
	local groups: { Group } = {}
	for index, category in categories do
		if filter and filter ~= "ALL" and filter ~= category.id then
			continue
		end
		local rows: { Row } = {}
		for _, recipe in recipes do
			if
				categoryFor[recipe.id] == index
				and BraceletOnboardingRules.IsRecipeAllowed(
					onboarding.braceletAcquired,
					recipe.id,
					GameConfig.BRACELET_ONBOARDING.RECIPE_ID
				)
			then
				local state = stateFor(recipe)
				table.insert(rows, { recipe = recipe, craftState = state, mark = markFor(recipe, state) })
			end
		end
		table.sort(rows, function(a: Row, b: Row): boolean
			local aPriority, bPriority = priority(a.craftState.state), priority(b.craftState.state)
			return if aPriority == bPriority
				then catalogOrder[a.recipe.id] < catalogOrder[b.recipe.id]
				else aPriority < bPriority
		end)
		if #rows > 0 then
			table.insert(groups, { id = category.id, title = category.title, rows = rows })
		end
	end
	return groups, errors
end

function Rules.ResolveSelection(groups: { Group }, selected: string?): string?
	for _, group in groups do
		for _, row in group.rows do
			if row.recipe.id == selected then
				return selected
			end
		end
	end
	local first = groups[1]
	return if first and first.rows[1] then first.rows[1].recipe.id else nil
end

function Rules.BuildMaterialRows(
	recipe: Recipe,
	materials: { [string]: number },
	discovered: { [string]: boolean }
): { MaterialRow }
	local rows: { MaterialRow } = {}
	for _, id in CONFIG.FABRICATOR_MATERIAL_ORDER do
		local need = recipe.costs[id]
		if need ~= nil then
			local have = materials[id] or 0
			table.insert(rows, {
				id = id,
				name = if discovered[id] == true
					then TEXT.MATERIAL_NAMES[id] or CONFIG.MATERIALS[id].displayName
					else CONFIG.UNDISCOVERED_MATERIAL_NAME,
				have = have,
				need = need,
				enough = have >= need,
			})
		end
	end
	return rows
end

return table.freeze(Rules)

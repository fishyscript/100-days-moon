--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local BraceletOnboardingRules = require(ReplicatedStorage.Shared.Modules.BraceletOnboardingRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local BlueprintRules = require(ReplicatedStorage.Shared.Modules.BlueprintRules)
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
	| "NeedsBlueprint"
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
	-- The player already has this upgrade or a higher tier of it (an oxygen tier or a held tool).
	owned: boolean?,
	-- False while the crew hasn't found the blueprint this recipe needs. Nil counts as found,
	-- so recipes without a blueprint need not pass it.
	blueprintFound: boolean?,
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
export type Onboarding = { braceletAcquired: boolean }
export type Mark = { kind: "Ready" | "None" | "Lock" | "Stock" | "Owned" | "Tier", text: string }
export type Row = { recipe: Recipe, craftState: CraftState, mark: Mark }
export type MaterialRow = { id: string, name: string, have: number, need: number, enough: boolean }
-- One generator level's tab and grid (fabricator menu v3).
export type Level = { level: number, unlocked: boolean, rows: { Row }, readyCount: number }
export type ResourceRow = { id: string, name: string, count: number, discovered: boolean }

local Rules = {}

function Rules.GetCraftState(input: CraftInput): CraftState
	local recipe = input.recipe
	local state: State = "Ready"
	local labelKey = "CRAFT"
	local label = TEXT.CRAFT
	local statusText = TEXT.STATUS_READY
	local notificationKey: string? = nil
	local notification: string? = nil
	-- UI precedence: request -> occupied -> shield -> blueprint -> stock -> prerequisite ->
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
	elseif recipe.requiresBlueprint ~= nil and input.blueprintFound == false then
		-- Locked for the whole crew until someone opens a cache at the blueprint's site.
		local blueprint = BlueprintRules.Get(recipe.requiresBlueprint)
		state = "NeedsBlueprint"
		labelKey = "NEEDS_BLUEPRINT"
		label = TEXT.NEEDS_BLUEPRINT
		statusText = string.format(TEXT.STATUS_BLUEPRINT, if blueprint then blueprint.siteName else "")
		notificationKey = "MESSAGE_BLUEPRINT_REQUIRED"
	elseif
		input.owned == true or (not input.prerequisiteMet and UpgradeCatalog.IsRepairTool(recipe.outputItemType))
	then
		-- An upgrade the player already has (or has passed) is owned, not a missing tier. A
		-- one-per-run tool has no previous tier: an unmet prerequisite means it is owned.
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

local function markFor(recipe: Recipe, state: CraftState): Mark
	if state.state == "Ready" then
		return { kind = "Ready", text = TEXT.ROW_READY }
	elseif state.state == "LockedByShieldLevel" then
		return { kind = "Lock", text = string.format(TEXT.ROW_LOCKED, recipe.requiredShieldLevel) }
	elseif state.state == "NeedsBlueprint" then
		-- The same lock tag the level gate uses, with its own reason.
		return { kind = "Lock", text = TEXT.ROW_BLUEPRINT }
	elseif state.state == "OutOfStock" then
		return { kind = "Stock", text = string.format(TEXT.ROW_STOCK, math.max(0, state.remainingStock)) }
	elseif state.state == "Owned" then
		return { kind = "Owned", text = TEXT.ROW_OWNED }
	elseif state.state == "NeedsPreviousTier" then
		return { kind = "Tier", text = state.label }
	else
		return { kind = "None", text = TEXT.ROW_NONE }
	end
end

-- Groups the visible recipes by generator level for the level tabs. Rows keep catalog
-- order, so a card stays put as its state changes. Recipes above levelCount join the last
-- level. Before a bracelet, only the T1 bracelet shows (BraceletOnboardingRules).
function Rules.BuildLevels(
	recipes: { Recipe },
	levelCount: number,
	shieldLevel: number,
	stateFor: (Recipe) -> CraftState,
	onboarding: Onboarding
): { Level }
	local levels: { Level } = {}
	for level = 1, math.max(1, levelCount) do
		table.insert(levels, { level = level, unlocked = shieldLevel >= level, rows = {}, readyCount = 0 })
	end
	for _, recipe in recipes do
		if
			BraceletOnboardingRules.IsRecipeAllowed(
				onboarding.braceletAcquired,
				recipe.id,
				GameConfig.BRACELET_ONBOARDING.RECIPE_ID
			)
		then
			local level = levels[math.clamp(recipe.requiredShieldLevel, 1, #levels)]
			local state = stateFor(recipe)
			table.insert(level.rows, { recipe = recipe, craftState = state, mark = markFor(recipe, state) })
			if state.state == "Ready" then
				level.readyCount += 1
			end
		end
	end
	return levels
end

-- The open tab: the requested level if it exists, else the selected recipe's level, else the
-- first unlocked level with something ready, else level 1.
function Rules.ResolveLevel(levels: { Level }, requested: number?, selectedRecipeId: string?): number
	if requested ~= nil and levels[requested] ~= nil then
		return requested
	end
	for _, level in levels do
		for _, row in level.rows do
			if row.recipe.id == selectedRecipeId then
				return level.level
			end
		end
	end
	for _, level in levels do
		if level.unlocked and level.readyCount > 0 then
			return level.level
		end
	end
	return 1
end

-- Keeps the selection while it is on the open level; otherwise its first card (nil if empty).
function Rules.ResolveLevelSelection(level: Level?, selected: string?): string?
	if level == nil then
		return nil
	end
	for _, row in level.rows do
		if row.recipe.id == selected then
			return selected
		end
	end
	return if level.rows[1] then level.rows[1].recipe.id else nil
end

-- The resource bar: every material the given rows cost, in FABRICATOR_MATERIAL_ORDER. The bar
-- has a fixed design, so a blueprint recipe adds its materials only once the crew has found its
-- blueprint (`blueprintFound`, by recipe id; a missing entry counts as found) or owns some.
function Rules.BuildResourceRows(
	rows: { Row },
	materials: { [string]: number },
	discovered: { [string]: boolean },
	blueprintFound: { [string]: boolean }?
): { ResourceRow }
	local used: { [string]: boolean } = {}
	for _, row in rows do
		local locked = row.recipe.requiresBlueprint ~= nil
			and blueprintFound ~= nil
			and blueprintFound[row.recipe.id] == false
		for id in row.recipe.costs do
			if not locked or (materials[id] or 0) > 0 then
				used[id] = true
			end
		end
	end
	local result: { ResourceRow } = {}
	for _, id in CONFIG.FABRICATOR_MATERIAL_ORDER do
		if used[id] then
			local known = discovered[id] == true
			table.insert(result, {
				id = id,
				name = if known
					then TEXT.MATERIAL_NAMES[id] or CONFIG.MATERIALS[id].displayName
					else CONFIG.UNDISCOVERED_MATERIAL_NAME,
				count = materials[id] or 0,
				discovered = known,
			})
		end
	end
	return result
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

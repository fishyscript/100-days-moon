--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type MaterialDefinition = {
	id: string,
	displayName: string,
	startingCount: number,
	accentColor: Color3,
}

export type RecipeDefinition = {
	stockPerCrewMember: number,
	id: string,
	index: number,
	displayName: string,
	displayType: string,
	outputItemType: string,
	requiredShieldLevel: number,
	description: string,
	previewAssetName: string,
	costs: { [string]: number },
	-- A blueprint id (CACHES.BLUEPRINTS): the crew must find it before anyone can craft this.
	requiresBlueprint: string?,
}

type RawMaterialDefinition = {
	displayName: string,
	startingCount: number,
	accentColor: Color3,
}

type RawRecipeDefinition = {
	stockPerCrewMember: number,
	index: number,
	displayName: string,
	displayType: string,
	outputItemType: string,
	requiredShieldLevel: number,
	description: string,
	previewAssetName: string,
	costs: { [string]: number },
	-- A blueprint id (CACHES.BLUEPRINTS): the crew must find it before anyone can craft this.
	requiresBlueprint: string?,
}

local CONFIG = GameConfig.CRAFTING
local rawMaterialOrder: { string } = CONFIG.MATERIAL_ORDER :: any
local rawMaterials: { [string]: RawMaterialDefinition } = CONFIG.MATERIALS :: any
local rawRecipes: { [string]: RawRecipeDefinition } = CONFIG.RECIPES :: any
local loadoutItemDefinitions: { [string]: any } = GameConfig.GROUND_TOOLS :: any
local worldItemDefinitions: { [string]: any } = GameConfig.WORLD_ITEMS.DEFINITIONS :: any
local blueprintDefinitions: { [string]: { recipeId: string } } = GameConfig.CACHES.BLUEPRINTS.DEFINITIONS :: any

local materialById: { [string]: MaterialDefinition } = {}
local orderedMaterials: { MaterialDefinition } = {}
local fabricatorMaterials: { MaterialDefinition } = {}
local fabricatorMaterialIds: { [string]: boolean } = {}
local recipeById: { [string]: RecipeDefinition } = {}
local orderedRecipes: { RecipeDefinition } = {}

local function isPositiveInteger(value: number): boolean
	return value == value and value < math.huge and value > 0 and value % 1 == 0
end

local function isNonNegativeInteger(value: number): boolean
	return value == value and value < math.huge and value >= 0 and value % 1 == 0
end

if
	CONFIG.MATERIAL_ATTRIBUTE_PREFIX == ""
	or CONFIG.STOCK_REMAINING_ATTRIBUTE_PREFIX == ""
	or CONFIG.STOCK_LIMIT_ATTRIBUTE_PREFIX == ""
	or CONFIG.PREVIEW_FOLDER_NAME == ""
	or type(CONFIG.MATERIAL_ORDER) ~= "table"
	or #rawMaterialOrder == 0
	or type(CONFIG.MAX_RECIPE_MATERIAL_TYPES) ~= "number"
	or not isPositiveInteger(CONFIG.MAX_RECIPE_MATERIAL_TYPES)
then
	error("[CraftingCatalog] Crafting material configuration is invalid", 2)
end

local seenMaterialIds: { [string]: boolean } = {}
for _, materialId in rawMaterialOrder do
	local rawDefinition = rawMaterials[materialId]
	if
		type(materialId) ~= "string"
		or materialId == ""
		or seenMaterialIds[materialId]
		or type(rawDefinition) ~= "table"
		or type(rawDefinition.displayName) ~= "string"
		or rawDefinition.displayName == ""
		or type(rawDefinition.startingCount) ~= "number"
		or not isNonNegativeInteger(rawDefinition.startingCount)
		or typeof(rawDefinition.accentColor) ~= "Color3"
	then
		error(`[CraftingCatalog] Invalid material definition for {materialId}`, 2)
	end

	seenMaterialIds[materialId] = true
	local definition: MaterialDefinition = table.freeze({
		id = materialId,
		displayName = rawDefinition.displayName,
		startingCount = rawDefinition.startingCount,
		accentColor = rawDefinition.accentColor,
	})
	materialById[materialId] = definition
	table.insert(orderedMaterials, definition)
end

for materialId in rawMaterials do
	if not seenMaterialIds[materialId] then
		error(`[CraftingCatalog] Material {materialId} is missing from MATERIAL_ORDER`, 2)
	end
end

for _, materialId in CONFIG.FABRICATOR_MATERIAL_ORDER do
	local material = materialById[materialId]
	if material == nil or fabricatorMaterialIds[materialId] then
		error(`[CraftingCatalog] Invalid fabricator material {materialId}`, 2)
	end
	fabricatorMaterialIds[materialId] = true
	table.insert(fabricatorMaterials, material)
end

for recipeId, rawDefinition in rawRecipes do
	if
		type(recipeId) ~= "string"
		or recipeId == ""
		or type(rawDefinition) ~= "table"
		or type(rawDefinition.index) ~= "number"
		or not isNonNegativeInteger(rawDefinition.index)
		or type(rawDefinition.displayName) ~= "string"
		or rawDefinition.displayName == ""
		or type(rawDefinition.displayType) ~= "string"
		or rawDefinition.displayType == ""
		or type(rawDefinition.outputItemType) ~= "string"
		or rawDefinition.outputItemType == ""
		or (loadoutItemDefinitions[rawDefinition.outputItemType] == nil and worldItemDefinitions[rawDefinition.outputItemType] == nil)
		or type(rawDefinition.requiredShieldLevel) ~= "number"
		or not isPositiveInteger(rawDefinition.requiredShieldLevel)
		or type(rawDefinition.description) ~= "string"
		or rawDefinition.description == ""
		or type(rawDefinition.previewAssetName) ~= "string"
		or rawDefinition.previewAssetName == ""
		or type(rawDefinition.costs) ~= "table"
		or type(rawDefinition.stockPerCrewMember) ~= "number"
		or not isPositiveInteger(rawDefinition.stockPerCrewMember)
		or (
			rawDefinition.requiresBlueprint ~= nil
			and (
				type(rawDefinition.requiresBlueprint) ~= "string"
				or blueprintDefinitions[rawDefinition.requiresBlueprint] == nil
				or blueprintDefinitions[rawDefinition.requiresBlueprint].recipeId ~= recipeId
			)
		)
	then
		error(`[CraftingCatalog] Invalid recipe definition for {recipeId}`, 2)
	end

	local costs: { [string]: number } = {}
	local costCount = 0
	for materialId, amount in rawDefinition.costs do
		if not fabricatorMaterialIds[materialId] or not isPositiveInteger(amount) then
			error(`[CraftingCatalog] Invalid {materialId} cost on recipe {recipeId}`, 2)
		end
		costs[materialId] = amount
		costCount += 1
	end
	if costCount == 0 then
		error(`[CraftingCatalog] Recipe {recipeId} needs at least one material cost`, 2)
	elseif costCount > CONFIG.MAX_RECIPE_MATERIAL_TYPES then
		error(
			`[CraftingCatalog] Recipe {recipeId} has {costCount} material costs; the maximum is {CONFIG.MAX_RECIPE_MATERIAL_TYPES}`,
			2
		)
	end

	local definition: RecipeDefinition = table.freeze({
		stockPerCrewMember = rawDefinition.stockPerCrewMember,
		id = recipeId,
		index = rawDefinition.index,
		displayName = rawDefinition.displayName,
		displayType = rawDefinition.displayType,
		outputItemType = rawDefinition.outputItemType,
		requiredShieldLevel = rawDefinition.requiredShieldLevel,
		description = rawDefinition.description,
		previewAssetName = rawDefinition.previewAssetName,
		costs = table.freeze(costs),
		requiresBlueprint = rawDefinition.requiresBlueprint,
	})
	recipeById[recipeId] = definition
	table.insert(orderedRecipes, definition)
end

table.sort(orderedRecipes, function(a, b)
	if a.index == b.index then
		return a.id < b.id
	end
	return a.index < b.index
end)

for index = 2, #orderedRecipes do
	if orderedRecipes[index - 1].index == orderedRecipes[index].index then
		error(`[CraftingCatalog] Recipe index {orderedRecipes[index].index} is duplicated`, 2)
	end
end

table.freeze(orderedMaterials)
table.freeze(fabricatorMaterials)
table.freeze(orderedRecipes)

local CraftingCatalog = {}

function CraftingCatalog.GetMaterial(materialId: string): MaterialDefinition?
	return materialById[materialId]
end

function CraftingCatalog.GetOrderedMaterials(): { MaterialDefinition }
	return orderedMaterials
end

function CraftingCatalog.GetFabricatorMaterials(): { MaterialDefinition }
	return fabricatorMaterials
end

function CraftingCatalog.GetMaterialAttributeName(materialId: string): string?
	if materialById[materialId] == nil then
		return nil
	end
	return CONFIG.MATERIAL_ATTRIBUTE_PREFIX .. materialId
end

function CraftingCatalog.GetRecipe(recipeId: string): RecipeDefinition?
	return recipeById[recipeId]
end

function CraftingCatalog.GetStockRemainingAttributeName(recipeId: string): string?
	return if recipeById[recipeId] then CONFIG.STOCK_REMAINING_ATTRIBUTE_PREFIX .. recipeId else nil
end

function CraftingCatalog.GetStockLimitAttributeName(recipeId: string): string?
	return if recipeById[recipeId] then CONFIG.STOCK_LIMIT_ATTRIBUTE_PREFIX .. recipeId else nil
end

function CraftingCatalog.GetOrderedRecipes(): { RecipeDefinition }
	return orderedRecipes
end

function CraftingCatalog.GetRecipeCode(recipe: RecipeDefinition): string
	return string.format("RM-%03d", recipe.index)
end

return table.freeze(CraftingCatalog)

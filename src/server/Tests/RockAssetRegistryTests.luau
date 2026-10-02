--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RockAssetRegistry = require(script.Parent.Parent.Modules.RockAssetRegistry)

export type TestReport = {
	assetsRegistered: number,
	invalidAssetsRejected: number,
	categoriesChecked: number,
	expectationsChecked: number,
	cleanupConfirmed: boolean,
}

local RockAssetRegistryTests = {}

local TEST_CONTAINER_NAME = "__RockAssetRegistryTests"
local expectationsChecked = 0

local function fail(message: string): never
	error(`[RockAssetRegistryTests] {message}`, 3)
end

local function expect(condition: boolean, message: string)
	expectationsChecked += 1
	if not condition then
		fail(message)
	end
end

local function getRockConfig(): ({ string }, { [string]: any })
	local mapConfig: any = GameConfig.MAP_GENERATION
	local decorConfig = if type(mapConfig) == "table" then mapConfig.DECOR else nil
	local rockConfig = if type(decorConfig) == "table" then decorConfig.ROCK_ASSETS else nil
	expect(type(rockConfig) == "table", "GameConfig.MAP_GENERATION.DECOR.ROCK_ASSETS is missing")
	expect(type(rockConfig.CATEGORY_ORDER) == "table", "ROCK_ASSETS.CATEGORY_ORDER is missing")
	expect(type(rockConfig.CATEGORIES) == "table", "ROCK_ASSETS.CATEGORIES is missing")
	return rockConfig.CATEGORY_ORDER, rockConfig.CATEGORIES
end

local function getPath(categories: { [string]: any }, categoryId: string): { string }
	local definition = categories[categoryId]
	expect(type(definition) == "table", `category {categoryId} has no definition`)
	expect(type(definition.path) == "table", `category {categoryId} has no path`)
	return definition.path
end

local function ensureModelContainerPath(assetsRoot: Folder, path: { string }): Model
	local current: Instance = assetsRoot
	for _, segment in path do
		local child = current:FindFirstChild(segment)
		if child == nil then
			local model = Instance.new("Model")
			model.Name = segment
			model.Parent = current
			child = model
		end
		expect(child:IsA("Model"), `synthetic path segment {segment} is not an authored Model container`)
		current = child
	end
	return current :: Model
end

local function makeMeshPart(name: string, parent: Instance): MeshPart
	local meshPart = Instance.new("MeshPart")
	meshPart.Name = name
	meshPart.Parent = parent
	return meshPart
end

local function makeModel(name: string, parent: Instance): (Model, MeshPart)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local meshPart = makeMeshPart("Mesh", model)
	return model, meshPart
end

local function populatePrimaryCategory(categoryContainer: Instance): ({ RockAssetRegistry.RockAsset }, number)
	local validAssets: { RockAssetRegistry.RockAsset } = {}

	local zuluMesh = makeMeshPart("ZuluMesh", categoryContainer)
	local surfaceAppearance = Instance.new("SurfaceAppearance")
	surfaceAppearance.Name = "AuthoredSurfaceAppearance"
	surfaceAppearance.Color = Color3.fromRGB(109, 119, 136)
	surfaceAppearance.Parent = zuluMesh
	table.insert(validAssets, zuluMesh)

	local alphaModel, nestedMesh = makeModel("AlphaModel", categoryContainer)
	nestedMesh.Name = "NestedMeshMustNotRegister"
	table.insert(validAssets, alphaModel)

	local middleMesh = makeMeshPart("MiddleMesh", categoryContainer)
	table.insert(validAssets, middleMesh)

	local helperModel = makeModel("HelperModel", categoryContainer)
	local invisibleHelper = Instance.new("Part")
	invisibleHelper.Name = "InvisibleHelper"
	invisibleHelper.Transparency = 1
	invisibleHelper.Parent = helperModel
	table.insert(validAssets, helperModel)

	local visiblePartModel = makeModel("BadVisiblePart", categoryContainer)
	local visiblePart = Instance.new("Part")
	visiblePart.Name = "VisiblePart"
	visiblePart.Transparency = 0
	visiblePart.Parent = visiblePartModel

	local scriptedModel = makeModel("BadScript", categoryContainer)
	local scriptInstance = Instance.new("Script")
	scriptInstance.Name = "RuntimeBehavior"
	scriptInstance.Parent = scriptedModel

	local unarchivableModel = makeModel("BadUnarchivable", categoryContainer)
	local unarchivableFolder = Instance.new("Folder")
	unarchivableFolder.Name = "Unarchivable"
	unarchivableFolder.Archivable = false
	unarchivableFolder.Parent = unarchivableModel

	local _promptedModel, promptedMesh = makeModel("BadPrompt", categoryContainer)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Parent = promptedMesh

	local _clickableModel, clickableMesh = makeModel("BadClickDetector", categoryContainer)
	local clickDetector = Instance.new("ClickDetector")
	clickDetector.Parent = clickableMesh

	local noMeshModel = Instance.new("Model")
	noMeshModel.Name = "BadNoMesh"
	noMeshModel.Parent = categoryContainer
	local noMeshHelper = Instance.new("Part")
	noMeshHelper.Transparency = 1
	noMeshHelper.Parent = noMeshModel

	for _, folderName in { "DuplicateContainerB", "DuplicateContainerA" } do
		local duplicateContainer = Instance.new("Folder")
		duplicateContainer.Name = folderName
		duplicateContainer.Parent = categoryContainer
		makeMeshPart("DuplicateRock", duplicateContainer)
	end

	return validAssets, 8
end

local function runSyntheticTest(assetsRoot: Folder): (number, number, number)
	local categoryOrder, categories = getRockConfig()
	expect(#categoryOrder >= 3, "synthetic coverage requires at least three configured rock categories")

	local primaryCategoryId = categoryOrder[1]
	local emptyCategoryId = categoryOrder[2]
	local missingCategoryId = categoryOrder[3]
	local primaryContainer = ensureModelContainerPath(assetsRoot, getPath(categories, primaryCategoryId))
	ensureModelContainerPath(assetsRoot, getPath(categories, emptyCategoryId))
	for index = 4, #categoryOrder do
		ensureModelContainerPath(assetsRoot, getPath(categories, categoryOrder[index]))
	end

	local validAssets, expectedInvalidCount = populatePrimaryCategory(primaryContainer)
	local registry = RockAssetRegistry.BuildFromAssetsRoot(assetsRoot, false)
	local primaryAssets = registry.assetsByCategory[primaryCategoryId]

	expect(registry.assetCount == #validAssets, `expected {#validAssets} registered assets, got {registry.assetCount}`)
	expect(
		registry.invalidAssetCount == expectedInvalidCount,
		`expected {expectedInvalidCount} rejected assets, got {registry.invalidAssetCount}`
	)
	expect(#primaryAssets == #validAssets, "primary category count does not match the valid source count")
	expect(registry.categoryCounts[primaryCategoryId] == #validAssets, "primary category summary count is wrong")
	expect(primaryAssets[1] == validAssets[2], "Model source was not sorted first by name")
	expect(primaryAssets[2] == validAssets[4], "Model with an invisible helper was rejected or sorted incorrectly")
	expect(primaryAssets[3] == validAssets[3], "direct MeshPart source was not sorted deterministically")
	expect(primaryAssets[4] == validAssets[1], "insertion order leaked into sorted asset order")

	for _, asset in primaryAssets do
		expect(asset.Name ~= "NestedMeshMustNotRegister", "MeshPart nested under a Model was separately registered")
		expect(asset.Name ~= "DuplicateRock", "duplicate source name survived validation")
		expect(asset.Parent == primaryContainer, `registry cloned or reparented source asset {asset.Name}`)
	end

	expect(#registry.assetsByCategory[emptyCategoryId] == 0, "present empty category did not stay empty")
	expect(registry.categoryCounts[emptyCategoryId] == 0, "present empty category summary count is wrong")
	expect(#registry.assetsByCategory[missingCategoryId] == 0, "missing category did not produce an empty result")
	expect(registry.categoryCounts[missingCategoryId] == 0, "missing category summary count is wrong")
	for _, categoryId in categoryOrder do
		expect(registry.assetsByCategory[categoryId] ~= nil, `registry omitted configured category {categoryId}`)
		expect(registry.categoryCounts[categoryId] ~= nil, `registry omitted count for category {categoryId}`)
	end

	expect(table.isfrozen(registry), "registry result is not frozen")
	expect(table.isfrozen(registry.assetsByCategory), "assetsByCategory is not frozen")
	expect(table.isfrozen(primaryAssets), "category asset array is not frozen")
	expect(table.isfrozen(registry.categoryCounts), "categoryCounts is not frozen")
	expect(type(registry.sourceSignature) == "string" and #registry.sourceSignature == 8, "source signature is invalid")
	local repeatedRegistry = RockAssetRegistry.BuildFromAssetsRoot(assetsRoot, false)
	expect(repeatedRegistry.sourceSignature == registry.sourceSignature, "source signature is not deterministic")
	local authoredSurfaceAppearance = validAssets[1]:FindFirstChildOfClass("SurfaceAppearance")
	expect(authoredSurfaceAppearance ~= nil, "synthetic authored SurfaceAppearance is missing")
	local typedSurfaceAppearance = authoredSurfaceAppearance :: SurfaceAppearance
	local originalSurfaceColor = typedSurfaceAppearance.Color
	typedSurfaceAppearance.Color = Color3.fromRGB(95, 113, 126)
	local recoloredRegistry = RockAssetRegistry.BuildFromAssetsRoot(assetsRoot, false)
	expect(
		recoloredRegistry.sourceSignature ~= registry.sourceSignature,
		"SurfaceAppearance.Color change did not invalidate the source signature"
	)
	typedSurfaceAppearance.Color = originalSurfaceColor
	local restoredRegistry = RockAssetRegistry.BuildFromAssetsRoot(assetsRoot, false)
	expect(restoredRegistry.sourceSignature == registry.sourceSignature, "restored source signature did not recover")

	return registry.assetCount, registry.invalidAssetCount, #categoryOrder
end

function RockAssetRegistryTests.Run(): TestReport
	expectationsChecked = 0
	expect(
		ServerStorage:FindFirstChild(TEST_CONTAINER_NAME) == nil,
		`ServerStorage.{TEST_CONTAINER_NAME} already exists; refusing to overwrite it`
	)
	local testContainer = Instance.new("Folder")
	testContainer.Name = TEST_CONTAINER_NAME
	testContainer.Parent = ServerStorage
	local assetsRoot = Instance.new("Folder")
	assetsRoot.Name = "Assets"
	assetsRoot.Parent = testContainer

	local assetsRegistered = 0
	local invalidAssetsRejected = 0
	local categoriesChecked = 0
	local success, failure = pcall(function()
		assetsRegistered, invalidAssetsRejected, categoriesChecked = runSyntheticTest(assetsRoot)
	end)
	testContainer:Destroy()
	local cleanupConfirmed = testContainer.Parent == nil
	if not success then
		error(tostring(failure), 2)
	end
	expect(cleanupConfirmed, "temporary synthetic Assets hierarchy was not destroyed")

	local report: TestReport = table.freeze({
		assetsRegistered = assetsRegistered,
		invalidAssetsRejected = invalidAssetsRejected,
		categoriesChecked = categoriesChecked,
		expectationsChecked = expectationsChecked,
		cleanupConfirmed = cleanupConfirmed,
	})
	print(
		`[RockAssetRegistryTests] Passed {report.expectationsChecked} expectations across {report.categoriesChecked} categories with {report.assetsRegistered} registered and {report.invalidAssetsRejected} rejected assets; cleanup confirmed`
	)
	return report
end

return table.freeze(RockAssetRegistryTests)

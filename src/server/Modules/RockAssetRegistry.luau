--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type RockAsset = Model | MeshPart
export type Registry = {
	assetsByCategory: { [string]: { RockAsset } },
	assetCount: number,
	invalidAssetCount: number,
	categoryCounts: { [string]: number },
	sourceSignature: string,
}

type Candidate = {
	asset: RockAsset,
	fullPath: string,
}

local RockAssetRegistry = {}

local WARNING_PREFIX = "[RockAssetRegistry]"

local function formatNumber(value: number): string
	return string.format("%.6f", value)
end

local function formatCFrame(value: CFrame): string
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = value:GetComponents()
	return table.concat({
		formatNumber(x),
		formatNumber(y),
		formatNumber(z),
		formatNumber(r00),
		formatNumber(r01),
		formatNumber(r02),
		formatNumber(r10),
		formatNumber(r11),
		formatNumber(r12),
		formatNumber(r20),
		formatNumber(r21),
		formatNumber(r22),
	}, ",")
end

local function getRelativePath(root: Instance, instance: Instance): string
	if instance == root then
		return "."
	end
	local segments: { string } = {}
	local current: Instance? = instance
	while current ~= nil and current ~= root do
		table.insert(segments, 1, current.Name)
		current = current.Parent
	end
	return table.concat(segments, "/")
end

local function describeSourceInstance(root: RockAsset, instance: Instance): string
	local fields = {
		getRelativePath(root, instance),
		instance.ClassName,
		if instance.Archivable then "1" else "0",
	}
	if instance == (root :: Instance) then
		local config = GameConfig.MAP_GENERATION.DECOR.ROCK_ASSETS
		-- These metadata fields affect asset selection, tint and authored UV scale.
		for _, name in { config.SHARED_MATERIAL_ATTRIBUTE, config.MATERIAL_FAMILY_ATTRIBUTE } do
			table.insert(fields, `{name}={tostring(instance:GetAttribute(name))}`)
		end
	end
	if instance:IsA("Model") then
		table.insert(fields, formatNumber(instance:GetScale()))
		table.insert(fields, formatCFrame(instance:GetPivot()))
	elseif instance:IsA("BasePart") then
		table.insert(fields, formatNumber(instance.Size.X))
		table.insert(fields, formatNumber(instance.Size.Y))
		table.insert(fields, formatNumber(instance.Size.Z))
		table.insert(fields, formatCFrame(instance.CFrame))
		table.insert(fields, formatCFrame(instance.PivotOffset))
		table.insert(fields, formatNumber(instance.Transparency))
		if instance:IsA("MeshPart") then
			table.insert(fields, instance.MeshId)
			table.insert(fields, instance.TextureID)
		end
	elseif instance:IsA("SurfaceAppearance") then
		-- Runtime server scripts cannot read SurfaceAppearance map content IDs.
		-- Cloning the source preserves those authored maps without inspecting them;
		-- ASSET_SET_VERSION remains the explicit invalidation seam for map swaps.
		table.insert(fields, formatNumber(instance.Color.R))
		table.insert(fields, formatNumber(instance.Color.G))
		table.insert(fields, formatNumber(instance.Color.B))
	end
	return table.concat(fields, "|")
end

local function hashText(hash: number, value: string): number
	for index = 1, #value do
		hash = bit32.bxor(hash, string.byte(value, index))
		hash = (hash * 16_777_619) % 4_294_967_296
	end
	return hash
end

local function computeSourceSignature(categoryOrder: { string }, assetsByCategory: { [string]: { RockAsset } }): string
	local hash = 2_166_136_261
	hash = hashText(hash, "RockAssetRegistry:v2")
	for _, categoryId in categoryOrder do
		hash = hashText(hash, `\ncategory:{categoryId}`)
		for _, asset in assetsByCategory[categoryId] do
			hash = hashText(hash, `\nasset:{asset.Name}`)
			local descriptions = { describeSourceInstance(asset, asset) }
			for _, descendant in asset:GetDescendants() do
				table.insert(descriptions, describeSourceInstance(asset, descendant))
			end
			table.sort(descriptions)
			for _, description in descriptions do
				hash = hashText(hash, `\n{description}`)
			end
		end
	end
	return string.format("%08x", hash)
end

local function warnIfEnabled(enabled: boolean, message: string)
	if enabled then
		warn(`{WARNING_PREFIX} {message}`)
	end
end

local function getConfiguredCategories(): ({ string }, { [string]: any })
	local mapConfig: any = GameConfig.MAP_GENERATION
	local decorConfig = if type(mapConfig) == "table" then mapConfig.DECOR else nil
	local rockConfig = if type(decorConfig) == "table" then decorConfig.ROCK_ASSETS else nil
	if type(rockConfig) ~= "table" then
		error("[RockAssetRegistry] GameConfig.MAP_GENERATION.DECOR.ROCK_ASSETS must be a table", 3)
	end

	local rawCategoryOrder = rockConfig.CATEGORY_ORDER
	local rawCategories = rockConfig.CATEGORIES
	if type(rawCategoryOrder) ~= "table" then
		error("[RockAssetRegistry] ROCK_ASSETS.CATEGORY_ORDER must be an array", 3)
	end
	if type(rawCategories) ~= "table" then
		error("[RockAssetRegistry] ROCK_ASSETS.CATEGORIES must be a table", 3)
	end

	local categoryOrder: { string } = {}
	local claimedCategoryIds: { [string]: boolean } = {}
	for index, rawCategoryId in rawCategoryOrder do
		if type(index) ~= "number" or index ~= #categoryOrder + 1 then
			error("[RockAssetRegistry] ROCK_ASSETS.CATEGORY_ORDER must be a contiguous array", 3)
		end
		if type(rawCategoryId) ~= "string" or rawCategoryId == "" then
			error(`[RockAssetRegistry] ROCK_ASSETS.CATEGORY_ORDER[{index}] must be a non-empty string`, 3)
		end
		if claimedCategoryIds[rawCategoryId] then
			error(`[RockAssetRegistry] Duplicate configured rock category {rawCategoryId}`, 3)
		end
		claimedCategoryIds[rawCategoryId] = true
		table.insert(categoryOrder, rawCategoryId)
	end
	if #categoryOrder == 0 then
		error("[RockAssetRegistry] ROCK_ASSETS.CATEGORY_ORDER must not be empty", 3)
	end

	return categoryOrder, rawCategories
end

local function getCategoryPath(categories: { [string]: any }, categoryId: string): { string }
	local definition = categories[categoryId]
	if type(definition) ~= "table" then
		error(`[RockAssetRegistry] Missing ROCK_ASSETS.CATEGORIES.{categoryId}`, 3)
	end
	local rawPath = definition.path
	if type(rawPath) ~= "table" then
		error(`[RockAssetRegistry] ROCK_ASSETS.CATEGORIES.{categoryId}.path must be an array`, 3)
	end

	local path: { string } = {}
	for index, rawSegment in rawPath do
		if type(index) ~= "number" or index ~= #path + 1 then
			error(`[RockAssetRegistry] ROCK_ASSETS.CATEGORIES.{categoryId}.path must be a contiguous array`, 3)
		end
		if type(rawSegment) ~= "string" or rawSegment == "" then
			error(`[RockAssetRegistry] ROCK_ASSETS.CATEGORIES.{categoryId}.path[{index}] must be a non-empty string`, 3)
		end
		table.insert(path, rawSegment)
	end
	if #path == 0 then
		error(`[RockAssetRegistry] ROCK_ASSETS.CATEGORIES.{categoryId}.path must not be empty`, 3)
	end

	return path
end

local function isAssetContainer(instance: Instance): boolean
	return instance:IsA("Folder") or instance:IsA("Model")
end

local function resolveCategoryContainer(assetsRoot: Instance, path: { string }): Instance?
	local current: Instance = assetsRoot
	for _, segment in path do
		local child = current:FindFirstChild(segment)
		if child == nil or not isAssetContainer(child) then
			return nil
		end
		current = child
	end
	return current
end

local function collectCandidates(container: Instance, candidates: { Candidate })
	for _, child in container:GetChildren() do
		if child:IsA("Model") or child:IsA("MeshPart") then
			table.insert(candidates, {
				asset = child,
				fullPath = child:GetFullName(),
			})
		else
			collectCandidates(child, candidates)
		end
	end
end

local function validateAsset(asset: RockAsset): (boolean, string?)
	local instances: { Instance } = { asset }
	for _, descendant in asset:GetDescendants() do
		table.insert(instances, descendant)
	end

	local hasMeshPart = false
	for _, instance in instances do
		if not instance.Archivable then
			return false, `{instance:GetFullName()} is not Archivable`
		end
		if instance:IsA("LuaSourceContainer") or instance:IsA("ProximityPrompt") or instance:IsA("ClickDetector") then
			return false, `{instance:GetFullName()} contains forbidden runtime behavior ({instance.ClassName})`
		end
		if instance:IsA("MeshPart") then
			hasMeshPart = true
		elseif instance:IsA("BasePart") and instance.Transparency < 1 then
			return false, `{instance:GetFullName()} is a visible non-MeshPart BasePart ({instance.ClassName})`
		end
	end

	if not hasMeshPart then
		return false, `{asset:GetFullName()} does not contain a MeshPart`
	end
	return true, nil
end

local function freezeRegistry(
	assetsByCategory: { [string]: { RockAsset } },
	categoryCounts: { [string]: number },
	assetCount: number,
	invalidAssetCount: number,
	categoryOrder: { string }
): Registry
	for _, assets in assetsByCategory do
		table.freeze(assets)
	end
	return table.freeze({
		assetsByCategory = table.freeze(assetsByCategory),
		assetCount = assetCount,
		invalidAssetCount = invalidAssetCount,
		categoryCounts = table.freeze(categoryCounts),
		sourceSignature = computeSourceSignature(categoryOrder, assetsByCategory),
	})
end

local function buildFromAssetsRoot(assetsRoot: Instance?, emitWarnings: boolean): Registry
	local categoryOrder, categories = getConfiguredCategories()
	local assetsByCategory: { [string]: { RockAsset } } = {}
	local categoryCounts: { [string]: number } = {}
	for _, categoryId in categoryOrder do
		assetsByCategory[categoryId] = {}
		categoryCounts[categoryId] = 0
	end

	if assetsRoot == nil or not assetsRoot:IsA("Folder") then
		warnIfEnabled(emitWarnings, "ServerStorage.Assets is missing or is not a Folder; no rock assets registered")
		return freezeRegistry(assetsByCategory, categoryCounts, 0, 0, categoryOrder)
	end

	local assetCount = 0
	local invalidAssetCount = 0
	for _, categoryId in categoryOrder do
		local path = getCategoryPath(categories, categoryId)
		local pathText = table.concat(path, "/")
		local categoryContainer = resolveCategoryContainer(assetsRoot, path)
		if categoryContainer == nil then
			warnIfEnabled(emitWarnings, `Rock category {categoryId} is missing at Assets/{pathText}`)
			continue
		end

		local candidates: { Candidate } = {}
		collectCandidates(categoryContainer, candidates)
		table.sort(candidates, function(a, b)
			if a.asset.Name == b.asset.Name then
				return a.fullPath < b.fullPath
			end
			return a.asset.Name < b.asset.Name
		end)

		if #candidates == 0 then
			warnIfEnabled(emitWarnings, `Rock category {categoryId} is empty at Assets/{pathText}`)
			continue
		end

		local categoryAssets = assetsByCategory[categoryId]
		local index = 1
		while index <= #candidates do
			local candidate = candidates[index]
			local duplicateEnd = index
			while duplicateEnd < #candidates and candidates[duplicateEnd + 1].asset.Name == candidate.asset.Name do
				duplicateEnd += 1
			end

			if duplicateEnd > index then
				local duplicatePaths: { string } = {}
				for duplicateIndex = index, duplicateEnd do
					table.insert(duplicatePaths, candidates[duplicateIndex].fullPath)
				end
				invalidAssetCount += duplicateEnd - index + 1
				warnIfEnabled(
					emitWarnings,
					`Rock category {categoryId} contains duplicate source name {candidate.asset.Name}; skipping all copies ({table.concat(
						duplicatePaths,
						", "
					)})`
				)
				index = duplicateEnd + 1
				continue
			end

			local valid, reason = validateAsset(candidate.asset)
			if valid then
				table.insert(categoryAssets, candidate.asset)
				assetCount += 1
			else
				invalidAssetCount += 1
				warnIfEnabled(
					emitWarnings,
					`Skipping invalid rock asset {candidate.fullPath} in category {categoryId}: {reason or "unknown validation failure"}`
				)
			end
			index += 1
		end

		categoryCounts[categoryId] = #categoryAssets
		if #categoryAssets == 0 then
			warnIfEnabled(emitWarnings, `Rock category {categoryId} has no valid assets at Assets/{pathText}`)
		end
	end

	return freezeRegistry(assetsByCategory, categoryCounts, assetCount, invalidAssetCount, categoryOrder)
end

function RockAssetRegistry.Build(): Registry
	return buildFromAssetsRoot(ServerStorage:FindFirstChild("Assets"), true)
end

function RockAssetRegistry.BuildFromAssetsRoot(assetsRoot: Instance, emitWarnings: boolean?): Registry
	return buildFromAssetsRoot(assetsRoot, emitWarnings ~= false)
end

return table.freeze(RockAssetRegistry)

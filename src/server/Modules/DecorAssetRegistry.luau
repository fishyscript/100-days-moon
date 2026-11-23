--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local DecorCatalog = require(ReplicatedStorage.Shared.Config.DecorCatalog)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldDecorationPublisher = require(script.Parent.WorldDecorationPublisher)

export type Registry = {
	templatesByName: { [string]: Model },
	templateCount: number,
}

local DecorAssetRegistry = {}

local ASSETS = GameConfig.MAP_GENERATION.ASSETS

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[DecorAssetRegistry] Missing required Folder {parent:GetFullName()}.{name}`, 3)
	elseif not child:IsA("Folder") then
		error(`[DecorAssetRegistry] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
	end
	return child
end

local function getFolderNameForFamily(familyId: string): string
	local folderName = (ASSETS.DECOR_FOLDER_BY_FAMILY :: any)[familyId]
	if type(folderName) ~= "string" or folderName == "" then
		error(`[DecorAssetRegistry] Physical decor family {familyId} has no configured asset folder`, 3)
	end
	return folderName
end

function DecorAssetRegistry.BuildForFamilies(familyIds: { string }): Registry
	local assetsRoot = expectFolder(ServerStorage, ASSETS.ROOT_FOLDER_NAME)
	local decorRoot = expectFolder(assetsRoot, ASSETS.DECOR_FOLDER_NAME)
	local templatesByName: { [string]: Model } = {}
	local templateCount = 0
	local claimedFamilies: { [string]: boolean } = {}
	local foldersByName: { [string]: Folder } = {}
	local expectedNamesByFolder: { [string]: { [string]: boolean } } = {}
	for _, familyId in familyIds do
		if claimedFamilies[familyId] then
			error(`[DecorAssetRegistry] Duplicate requested family {familyId}`, 2)
		end
		claimedFamilies[familyId] = true
		local family = (DecorCatalog.FAMILIES :: any)[familyId]
		if family == nil then
			error(`[DecorAssetRegistry] Unknown requested family {familyId}`, 2)
		elseif family.primitivePartBudget <= 0 then
			continue
		end
		local folderName = getFolderNameForFamily(familyId)
		local folder = foldersByName[folderName]
		if folder == nil then
			folder = expectFolder(decorRoot, folderName)
			foldersByName[folderName] = folder
			expectedNamesByFolder[folderName] = {}
		end
		local expectedNames = expectedNamesByFolder[folderName]
		for _, templateName in family.templateNames do
			if templatesByName[templateName] ~= nil then
				error(`[DecorAssetRegistry] Duplicate requested decor template name {templateName}`, 2)
			end
			expectedNames[templateName] = true
			local template = folder:FindFirstChild(templateName)
			if template == nil then
				error(`[DecorAssetRegistry] Missing required decor template {folder:GetFullName()}.{templateName}`, 2)
			elseif not template:IsA("Model") then
				error(`[DecorAssetRegistry] Expected {template:GetFullName()} to be a Model`, 2)
			end
			WorldDecorationPublisher.ValidateTemplate(
				template,
				templateName,
				familyId,
				DecorCatalog.GetTemplateCollisionClass(familyId),
				family.primitivePartBudget
			)
			templatesByName[templateName] = template
			templateCount += 1
		end
	end
	for folderName, folder in foldersByName do
		local expectedNames = expectedNamesByFolder[folderName]
		for _, child in folder:GetChildren() do
			if not child:IsA("Model") then
				error(`[DecorAssetRegistry] Unexpected non-Model {child:GetFullName()} in active decor library`, 2)
			elseif not expectedNames[child.Name] then
				error(`[DecorAssetRegistry] Unexpected decor template {child:GetFullName()}`, 2)
			end
		end
	end
	return {
		templatesByName = table.freeze(templatesByName),
		templateCount = templateCount,
	}
end

return table.freeze(DecorAssetRegistry)

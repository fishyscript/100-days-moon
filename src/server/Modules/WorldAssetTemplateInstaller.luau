--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DecorCatalog = require(ReplicatedStorage.Shared.Config.DecorCatalog)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local POICatalog = require(ReplicatedStorage.Shared.Config.POICatalog)
local DecorAssetRegistry = require(script.Parent.DecorAssetRegistry)
local POIAssetRegistry = require(script.Parent.POIAssetRegistry)
local POIContentValidator = require(script.Parent.POIContentValidator)
local PrimitiveWorldAssetFactory = require(script.Parent.PrimitiveWorldAssetFactory)

export type InstallReport = {
	installedNames: { string },
	skippedNames: { string },
	poiTemplateCount: number,
	decorTemplateCount: number,
}

local WorldAssetTemplateInstaller = {}

local ASSETS = GameConfig.MAP_GENERATION.ASSETS
local EDITABLE_TEMPLATE_ATTRIBUTE = "EditableWorldTemplate"
local GENERATED_BASELINE_ATTRIBUTE = "GeneratedBaseline"
local TEMPLATE_CONTRACT_VERSION_ATTRIBUTE = "TemplateContractVersion"
local TEMPLATE_CONTRACT_VERSION = 1

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[WorldAssetTemplateInstaller] Missing required Folder {parent:GetFullName()}.{name}`, 3)
	elseif not child:IsA("Folder") then
		error(`[WorldAssetTemplateInstaller] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
	end
	return child
end

local function getDecorFolderName(familyId: string): string
	local folderName = (ASSETS.DECOR_FOLDER_BY_FAMILY :: any)[familyId]
	if type(folderName) ~= "string" or folderName == "" then
		error(`[WorldAssetTemplateInstaller] No asset folder is configured for decor family {familyId}`, 3)
	end
	return folderName
end

local function markEditableBaseline(template: Model)
	template:SetAttribute(EDITABLE_TEMPLATE_ATTRIBUTE, true)
	template:SetAttribute(GENERATED_BASELINE_ATTRIBUTE, true)
	template:SetAttribute(TEMPLATE_CONTRACT_VERSION_ATTRIBUTE, TEMPLATE_CONTRACT_VERSION)
end

local function installIfMissing(
	template: Model,
	target: Folder,
	installed: { Model },
	installedNames: { string },
	skippedNames: { string }
)
	local existing = target:FindFirstChild(template.Name)
	if existing ~= nil then
		if not existing:IsA("Model") then
			template:Destroy()
			error(
				`[WorldAssetTemplateInstaller] Refusing to replace non-Model {existing:GetFullName()} with {template.Name}`,
				3
			)
		end
		table.insert(skippedNames, template.Name)
		template:Destroy()
		return
	end
	markEditableBaseline(template)
	template.Parent = target
	table.insert(installed, template)
	table.insert(installedNames, template.Name)
end

function WorldAssetTemplateInstaller.Validate(): (number, number)
	local poiRegistry = POIAssetRegistry.Build()
	POIContentValidator.ValidateRegistry(poiRegistry)
	local decorRegistry = DecorAssetRegistry.BuildForFamilies({ "IndustrialDebris" })
	local poiTemplateCount = 0
	for _, poiId in POICatalog.ORDER do
		poiTemplateCount += #(poiRegistry.assetsByPOIId[poiId] or {})
	end
	return poiTemplateCount, decorRegistry.templateCount
end

function WorldAssetTemplateInstaller.InstallMissing(): InstallReport
	if not RunService:IsStudio() or not RunService:IsEdit() then
		error("[WorldAssetTemplateInstaller] InstallMissing may run only in Studio Edit mode", 2)
	end

	local assetsRoot = expectFolder(ServerStorage, ASSETS.ROOT_FOLDER_NAME)
	local poiRoot = expectFolder(assetsRoot, ASSETS.POI_FOLDER_NAME)
	local decorRoot = expectFolder(assetsRoot, ASSETS.DECOR_FOLDER_NAME)
	local debrisFolderName = getDecorFolderName("IndustrialDebris")
	local debrisFolder = expectFolder(decorRoot, debrisFolderName)

	local installed: { Model } = {}
	local installedNames: { string } = {}
	local skippedNames: { string } = {}
	local ok, firstResult, secondResult = xpcall(function(): (number, number)
		for _, poiId in POICatalog.ORDER do
			-- A code-built placeholder stands in until its authored model is installed.
			if (POICatalog.DEFINITIONS :: any)[poiId].codeBuiltPlaceholder == true then
				continue
			end
			installIfMissing(
				PrimitiveWorldAssetFactory.CreatePOITemplate(poiId),
				poiRoot,
				installed,
				installedNames,
				skippedNames
			)
		end
		local familyId = "IndustrialDebris"
		local family = (DecorCatalog.FAMILIES :: any)[familyId]
		for _, templateName in family.templateNames do
			installIfMissing(
				PrimitiveWorldAssetFactory.CreateDecorTemplate(templateName),
				debrisFolder,
				installed,
				installedNames,
				skippedNames
			)
		end
		return WorldAssetTemplateInstaller.Validate()
	end, debug.traceback)
	if not ok then
		for _, template in installed do
			template:Destroy()
		end
		error(firstResult, 0)
	end

	table.sort(installedNames)
	table.sort(skippedNames)
	return {
		installedNames = installedNames,
		skippedNames = skippedNames,
		poiTemplateCount = firstResult :: number,
		decorTemplateCount = secondResult :: number,
	}
end

return table.freeze(WorldAssetTemplateInstaller)

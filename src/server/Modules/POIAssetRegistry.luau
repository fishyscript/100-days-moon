--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Types = require(script.Parent.MapGenerationTypes)

type POIAssetMetadata = Types.POIAssetMetadata

export type Registry = {
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	templatesByAssetName: { [string]: Model? },
}

local POIAssetRegistry = {}

local MAP = GameConfig.MAP_GENERATION
local POIS = GameConfig.POIS
local ASSETS = MAP.ASSETS

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[POIAssetRegistry] Missing required instance {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = expectChild(parent, name)
	if not child:IsA("Folder") then
		error(`[POIAssetRegistry] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
	end
	return child
end

local function expectPart(parent: Instance, name: string): BasePart
	local child = expectChild(parent, name)
	if not child:IsA("BasePart") then
		error(`[POIAssetRegistry] Expected {child:GetFullName()} to be a BasePart, got {child.ClassName}`, 3)
	end
	return child
end

local function validateMarker(part: BasePart)
	if
		not part.Anchored
		or part.Transparency < 1
		or part.CanCollide
		or part.CanTouch
		or part.CanQuery
		or part.CastShadow
	then
		error(
			`[POIAssetRegistry] Marker {part:GetFullName()} must be anchored, invisible, noninteractive, and shadowless`,
			3
		)
	end
end

local function collectSocketMetadata(
	root: BasePart,
	sockets: Folder
): ({ [string]: { string } }, { [string]: { [string]: CFrame } })
	local namesByFolder: { [string]: { string } } = {}
	local cframesByFolder: { [string]: { [string]: CFrame } } = {}
	for _, folderName in ASSETS.SOCKET_FOLDER_NAMES do
		local folder = expectFolder(sockets, folderName)
		local names: { string } = {}
		local cframes: { [string]: CFrame } = {}
		local claimedNames: { [string]: boolean } = {}
		for _, child in folder:GetChildren() do
			if not child:IsA("BasePart") then
				error(`[POIAssetRegistry] Socket folder {folder:GetFullName()} may contain only BaseParts`, 3)
			end
			if claimedNames[child.Name] then
				error(`[POIAssetRegistry] Duplicate socket name {child.Name} in {folder:GetFullName()}`, 3)
			end
			claimedNames[child.Name] = true
			validateMarker(child)
			table.insert(names, child.Name)
			cframes[child.Name] = root.CFrame:ToObjectSpace(child.CFrame)
		end
		table.sort(names)
		namesByFolder[folderName] = names
		cframesByFolder[folderName] = cframes
	end
	return namesByFolder, cframesByFolder
end

local function validateSocketBounds(
	model: Model,
	footprintSize: Vector2,
	socketCFrames: { [string]: { [string]: CFrame } }
)
	local half = footprintSize * 0.5
	local footprintRadius = footprintSize.Magnitude * 0.5
	local positionTolerance = ASSETS.POSITION_TOLERANCE_STUDS
	for folderName, cframes in socketCFrames do
		for socketName, localCFrame in cframes do
			local position = localCFrame.Position
			local horizontal = Vector2.new(position.X, position.Z)
			local outsideX = math.max(0, math.abs(position.X) - half.X)
			local outsideZ = math.max(0, math.abs(position.Z) - half.Y)
			local distanceOutsideFootprint = Vector2.new(outsideX, outsideZ).Magnitude
			local path = `{model:GetFullName()}.{ASSETS.SOCKETS_FOLDER_NAME}.{folderName}.{socketName}`
			if distanceOutsideFootprint > MAP.TERRAIN.POI_PAD_BLEND_STUDS + positionTolerance then
				error(`[POIAssetRegistry] Socket {path} lies outside the Footprint and its Terrain apron`, 3)
			end
			if horizontal.Magnitude > footprintRadius + positionTolerance then
				error(`[POIAssetRegistry] Socket {path} lies outside the POI placement radius`, 3)
			end
		end
	end
end

local function validateNoExecutableContent(model: Model)
	for _, descendant in model:GetDescendants() do
		if not descendant.Archivable then
			error(`[POIAssetRegistry] POI descendant must be Archivable: {descendant:GetFullName()}`, 3)
		end
		if
			descendant:IsA("LuaSourceContainer")
			or descendant:IsA("ProximityPrompt")
			or descendant:IsA("ClickDetector")
		then
			error(`[POIAssetRegistry] POI prefabs must not contain runtime behavior: {descendant:GetFullName()}`, 3)
		end
	end
end

local function validateModel(poiId: string, model: Model): POIAssetMetadata
	if not model.Archivable then
		error(`[POIAssetRegistry] {model:GetFullName()} must be Archivable`, 3)
	end
	if model:GetAttribute("PrefabSchemaVersion") ~= ASSETS.PREFAB_SCHEMA_VERSION then
		error(
			`[POIAssetRegistry] {model:GetFullName()}.PrefabSchemaVersion must equal {ASSETS.PREFAB_SCHEMA_VERSION}`,
			3
		)
	end
	if model:GetAttribute("POIId") ~= poiId then
		error(`[POIAssetRegistry] {model:GetFullName()}.POIId must equal {poiId}`, 3)
	end
	local rawVariantId = model:GetAttribute("VariantId")
	if type(rawVariantId) ~= "string" or rawVariantId == "" then
		error(`[POIAssetRegistry] {model:GetFullName()}.VariantId must be a non-empty string`, 3)
	end
	if string.match(rawVariantId, "^[%w][%w_-]*$") == nil then
		error(
			`[POIAssetRegistry] {model:GetFullName()}.VariantId may contain only letters, numbers, underscores, and hyphens`,
			3
		)
	end
	local expectedAssetName = `{poiId}_{rawVariantId}`
	if model.Name ~= expectedAssetName then
		error(`[POIAssetRegistry] {model:GetFullName()} must be named {expectedAssetName}`, 3)
	end
	local placementRoot = expectPart(model, ASSETS.PLACEMENT_ROOT_NAME)
	if model.PrimaryPart ~= placementRoot then
		error(`[POIAssetRegistry] {model:GetFullName()} must use PlacementRoot as PrimaryPart`, 3)
	end
	validateMarker(placementRoot)
	local footprint = expectPart(model, ASSETS.FOOTPRINT_NAME)
	validateMarker(footprint)
	if footprint.Size.X <= 0 or footprint.Size.Z <= 0 then
		error(`[POIAssetRegistry] {footprint:GetFullName()} must have positive horizontal bounds`, 3)
	end
	local relativeFootprint = placementRoot.CFrame:ToObjectSpace(footprint.CFrame)
	if
		math.abs(relativeFootprint.Position.X) > ASSETS.POSITION_TOLERANCE_STUDS
		or math.abs(relativeFootprint.Position.Z) > ASSETS.POSITION_TOLERANCE_STUDS
	then
		error(`[POIAssetRegistry] {footprint:GetFullName()} must be centered horizontally on PlacementRoot`, 3)
	end
	local minimumAxisDot = 1 - ASSETS.ORIENTATION_DOT_TOLERANCE
	if
		relativeFootprint.RightVector:Dot(Vector3.xAxis) < minimumAxisDot
		or relativeFootprint.UpVector:Dot(Vector3.yAxis) < minimumAxisDot
		or relativeFootprint.LookVector:Dot(-Vector3.zAxis) < minimumAxisDot
	then
		error(`[POIAssetRegistry] {footprint:GetFullName()} must be rotation-aligned with PlacementRoot`, 3)
	end
	local visuals = expectFolder(model, ASSETS.VISUALS_FOLDER_NAME)
	local collision = expectFolder(model, ASSETS.COLLISION_FOLDER_NAME)
	if visuals:FindFirstChildWhichIsA("BasePart", true) == nil then
		error(`[POIAssetRegistry] {visuals:GetFullName()} must contain visible geometry`, 3)
	end
	if collision:FindFirstChildWhichIsA("BasePart", true) == nil then
		error(`[POIAssetRegistry] {collision:GetFullName()} must contain collision geometry`, 3)
	end
	local sockets = expectFolder(model, ASSETS.SOCKETS_FOLDER_NAME)
	local socketNames, socketCFrames = collectSocketMetadata(placementRoot, sockets)
	validateNoExecutableContent(model)
	local footprintSize = Vector2.new(footprint.Size.X, footprint.Size.Z)
	validateSocketBounds(model, footprintSize, socketCFrames)
	return {
		poiId = poiId,
		variantId = rawVariantId,
		assetName = model.Name,
		footprintSize = footprintSize,
		footprintRadius = footprintSize.Magnitude * 0.5,
		socketNamesByFolder = socketNames,
		socketLocalCFramesByFolder = socketCFrames,
	}
end

function POIAssetRegistry.Build(): Registry
	local assetsRoot = expectFolder(ServerStorage, ASSETS.ROOT_FOLDER_NAME)
	local poiFolder = expectFolder(assetsRoot, ASSETS.POI_FOLDER_NAME)
	local decorFolder = expectFolder(assetsRoot, ASSETS.DECOR_FOLDER_NAME)
	for _, folderName in ASSETS.REQUIRED_DECOR_FOLDERS do
		expectFolder(decorFolder, folderName)
	end

	local definitions: { [string]: any } = POIS.DEFINITIONS
	local assetsByPOIId: { [string]: { POIAssetMetadata } } = {}
	local templatesByAssetName: { [string]: Model? } = {}
	local claimedAssetNames: { [string]: boolean } = {}
	local claimedModels: { [Model]: boolean } = {}
	for _, poiId in POIS.ORDER do
		local definition = definitions[poiId]
		if type(definition) ~= "table" or type(definition.assetPrefix) ~= "string" then
			error(`[POIAssetRegistry] Missing valid POIS.DEFINITIONS.{poiId}.assetPrefix`, 2)
		end
		local variants: { POIAssetMetadata } = {}
		local claimedVariantIds: { [string]: boolean } = {}
		for _, child in poiFolder:GetChildren() do
			if child:IsA("Model") and string.sub(child.Name, 1, #definition.assetPrefix) == definition.assetPrefix then
				local metadata = validateModel(poiId, child)
				if claimedVariantIds[metadata.variantId] then
					error(`[POIAssetRegistry] Duplicate VariantId {metadata.variantId} for POI {poiId}`, 2)
				end
				claimedVariantIds[metadata.variantId] = true
				if claimedAssetNames[metadata.assetName] then
					error(`[POIAssetRegistry] Duplicate POI asset name {metadata.assetName}`, 2)
				end
				claimedAssetNames[metadata.assetName] = true
				claimedModels[child] = true
				templatesByAssetName[metadata.assetName] = child
				table.insert(variants, metadata)
			end
		end
		table.sort(variants, function(a, b)
			return a.assetName < b.assetName
		end)
		assetsByPOIId[poiId] = variants
	end
	for _, child in poiFolder:GetChildren() do
		if not child:IsA("Model") or not claimedModels[child] then
			error(`[POIAssetRegistry] Unexpected instance in POI library: {child:GetFullName()}`, 2)
		end
	end
	return {
		assetsByPOIId = assetsByPOIId,
		templatesByAssetName = templatesByAssetName,
	}
end

function POIAssetRegistry.ValidateTemplate(poiId: string, model: Model): POIAssetMetadata
	if (POIS.DEFINITIONS :: any)[poiId] == nil then
		error(`[POIAssetRegistry] Unknown POI ID {poiId}`, 2)
	end
	return validateModel(poiId, model)
end

return table.freeze(POIAssetRegistry)

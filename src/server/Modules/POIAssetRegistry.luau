--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Types = require(script.Parent.MapGenerationTypes)
local CrashedProbeModelFactory = require(script.Parent.CrashedProbeModelFactory)
local POIPlaceholderModelFactory = require(script.Parent.POIPlaceholderModelFactory)

type POIAssetMetadata = Types.POIAssetMetadata

export type Registry = {
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	templatesByAssetName: { [string]: Model? },
}

local POIAssetRegistry = {}

local MAP = GameConfig.MAP_GENERATION
local POIS = GameConfig.POIS
local ASSETS = MAP.ASSETS
local PHASE_2 = GameConfig.EXPLORATION_PHASE_2
-- POI types with `codeBuiltPlaceholder` get this Model while no authored variant is installed.
local PLACEHOLDER_FACTORIES: { [string]: () -> Model } = {
	CrashedProbe = CrashedProbeModelFactory.Build,
	[PHASE_2.LAVA_TUBE.POI_ID] = function(): Model
		return POIPlaceholderModelFactory.Build(PHASE_2.LAVA_TUBE.POI_ID, PHASE_2.LAVA_TUBE.PLACEHOLDER)
	end,
	[PHASE_2.NEST.POI_ID] = function(): Model
		return POIPlaceholderModelFactory.Build(PHASE_2.NEST.POI_ID, PHASE_2.NEST.PLACEHOLDER)
	end,
}
local RESERVED_RUNTIME_ATTRIBUTES = {
	"WorldBandReady",
	"WorldOriginalTransparency",
	"WorldOriginalCanCollide",
	"WorldOriginalCanQuery",
}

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

local function validateDirectShell(model: Model)
	local expectedChildren = {
		[ASSETS.PLACEMENT_ROOT_NAME] = "BasePart",
		[ASSETS.FOOTPRINT_NAME] = "BasePart",
		[ASSETS.VISUALS_FOLDER_NAME] = "Folder",
		[ASSETS.COLLISION_FOLDER_NAME] = "Folder",
		[ASSETS.SOCKETS_FOLDER_NAME] = "Folder",
	}
	local claimedChildren: { [string]: boolean } = {}
	for _, child in model:GetChildren() do
		local expectedClass = expectedChildren[child.Name]
		if expectedClass == nil then
			error(`[POIAssetRegistry] Unexpected direct child in POI prefab: {child:GetFullName()}`, 3)
		end
		if not child:IsA(expectedClass) then
			error(`[POIAssetRegistry] Expected {child:GetFullName()} to be a {expectedClass}, got {child.ClassName}`, 3)
		end
		if claimedChildren[child.Name] then
			error(`[POIAssetRegistry] Duplicate direct child {child.Name} in {model:GetFullName()}`, 3)
		end
		claimedChildren[child.Name] = true
	end
end

local function validateNoReservedRuntimeState(model: Model)
	local instances: { Instance } = { model }
	for _, descendant in model:GetDescendants() do
		table.insert(instances, descendant)
	end
	for _, instance in instances do
		for _, attributeName in RESERVED_RUNTIME_ATTRIBUTES do
			if instance:GetAttribute(attributeName) ~= nil then
				error(
					`[POIAssetRegistry] Authored POI prefabs cannot define reserved runtime attribute {attributeName} on {instance:GetFullName()}`,
					3
				)
			end
		end
	end
end

local function collectMarkerFolder(root: BasePart, folder: Folder): ({ string }, { [string]: CFrame })
	local names: { string } = {}
	local cframes: { [string]: CFrame } = {}
	local claimedNames: { [string]: boolean } = {}
	for _, child in folder:GetChildren() do
		if not child:IsA("BasePart") then
			error(`[POIAssetRegistry] Socket folder {folder:GetFullName()} may contain only BaseParts`, 3)
		end
		if #child:GetChildren() > 0 then
			error(`[POIAssetRegistry] Socket marker {child:GetFullName()} must be a leaf BasePart`, 3)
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
	return names, cframes
end

local function collectSocketMetadata(
	root: BasePart,
	sockets: Folder
): ({ [string]: { string } }, { [string]: { [string]: CFrame } }, {
	[string]: { [string]: CFrame },
})
	local namesByFolder: { [string]: { string } } = {}
	local cframesByFolder: { [string]: { [string]: CFrame } } = {}
	local boundedCFramesByFolder: { [string]: { [string]: CFrame } } = {}
	local allowedFolderNames: { [string]: boolean } = {}
	for _, folderName in ASSETS.SOCKET_FOLDER_NAMES do
		allowedFolderNames[folderName] = true
		local folder = expectFolder(sockets, folderName)
		local names, cframes = collectMarkerFolder(root, folder)
		namesByFolder[folderName] = names
		cframesByFolder[folderName] = cframes
		boundedCFramesByFolder[folderName] = cframes
	end
	for _, folderName in ASSETS.OPTIONAL_SOCKET_FOLDER_NAMES do
		allowedFolderNames[folderName] = true
		local child = sockets:FindFirstChild(folderName)
		if child ~= nil then
			if not child:IsA("Folder") then
				error(`[POIAssetRegistry] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
			end
			local _, cframes = collectMarkerFolder(root, child)
			boundedCFramesByFolder[folderName] = cframes
		end
	end
	for _, child in sockets:GetChildren() do
		if not allowedFolderNames[child.Name] then
			error(`[POIAssetRegistry] Unexpected socket folder in POI prefab: {child:GetFullName()}`, 3)
		end
		if not child:IsA("Folder") then
			error(`[POIAssetRegistry] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
		end
	end
	local claimedFolders: { [string]: boolean } = {}
	for _, child in sockets:GetChildren() do
		if claimedFolders[child.Name] then
			error(`[POIAssetRegistry] Duplicate socket folder {child.Name} in {sockets:GetFullName()}`, 3)
		end
		claimedFolders[child.Name] = true
	end
	return namesByFolder, cframesByFolder, boundedCFramesByFolder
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

local function validateGeometryBounds(
	model: Model,
	root: BasePart,
	footprint: BasePart,
	footprintSize: Vector2,
	visuals: Folder,
	collision: Folder,
	sockets: Folder
)
	local half = footprintSize * 0.5
	local footprintRadius = footprintSize.Magnitude * 0.5
	local apron = MAP.TERRAIN.POI_PAD_BLEND_STUDS
	local tolerance = ASSETS.POSITION_TOLERANCE_STUDS
	local visualPartCount = 0
	local collisionPartCount = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local isVisual = descendant:IsDescendantOf(visuals)
			local isCollision = descendant:IsDescendantOf(collision)
			if isVisual then
				visualPartCount += 1
				if not descendant.Anchored or descendant.CanCollide or descendant.CanTouch or descendant.CanQuery then
					error(
						`[POIAssetRegistry] Visual part {descendant:GetFullName()} must be anchored and non-colliding, non-touching, and non-queryable`,
						3
					)
				end
			elseif isCollision then
				collisionPartCount += 1
				if
					not descendant.Anchored
					or descendant.Transparency < 1
					or not descendant.CanCollide
					or descendant.CanTouch
					or not descendant.CanQuery
					or descendant.CastShadow
				then
					error(
						`[POIAssetRegistry] Collision part {descendant:GetFullName()} must be anchored, invisible, collidable, queryable, non-touching, and shadowless`,
						3
					)
				end
			elseif descendant ~= root and descendant ~= footprint and not descendant:IsDescendantOf(sockets) then
				error(
					`[POIAssetRegistry] POI BasePart must be inside Visuals, Collision, or Sockets: {descendant:GetFullName()}`,
					3
				)
			end
			if isVisual or isCollision then
				local halfSize = descendant.Size * 0.5
				for _, xSign in { -1, 1 } do
					for _, ySign in { -1, 1 } do
						for _, zSign in { -1, 1 } do
							local worldCorner = descendant.CFrame:PointToWorldSpace(
								Vector3.new(halfSize.X * xSign, halfSize.Y * ySign, halfSize.Z * zSign)
							)
							local localCorner = root.CFrame:PointToObjectSpace(worldCorner)
							local horizontal = Vector2.new(localCorner.X, localCorner.Z)
							local outsideX = math.max(0, math.abs(localCorner.X) - half.X)
							local outsideZ = math.max(0, math.abs(localCorner.Z) - half.Y)
							if Vector2.new(outsideX, outsideZ).Magnitude > apron + tolerance then
								error(
									`[POIAssetRegistry] Geometry {descendant:GetFullName()} lies outside the Footprint and its Terrain apron`,
									3
								)
							end
							if horizontal.Magnitude > footprintRadius + apron + tolerance then
								error(
									`[POIAssetRegistry] Geometry {descendant:GetFullName()} lies outside the POI placement radius and Terrain apron`,
									3
								)
							end
						end
					end
				end
			end
		end
	end
	if visualPartCount == 0 then
		error(`[POIAssetRegistry] {visuals:GetFullName()} must contain visible geometry`, 3)
	end
	if collisionPartCount == 0 then
		error(`[POIAssetRegistry] {collision:GetFullName()} must contain collision geometry`, 3)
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
	validateDirectShell(model)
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
	local sockets = expectFolder(model, ASSETS.SOCKETS_FOLDER_NAME)
	local socketNames, socketCFrames, boundedSocketCFrames = collectSocketMetadata(placementRoot, sockets)
	validateNoExecutableContent(model)
	validateNoReservedRuntimeState(model)
	local footprintSize = Vector2.new(footprint.Size.X, footprint.Size.Z)
	validateSocketBounds(model, footprintSize, boundedSocketCFrames)
	validateGeometryBounds(model, placementRoot, footprint, footprintSize, visuals, collision, sockets)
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
		if #variants == 0 and definition.codeBuiltPlaceholder == true and definition.enabled == true then
			-- No authored model yet: build the placeholder and validate it like one.
			local factory = PLACEHOLDER_FACTORIES[poiId]
			if factory == nil then
				error(`[POIAssetRegistry] POI {poiId} asks for a code-built placeholder that has no factory`, 2)
			end
			local placeholder = factory()
			local metadata = validateModel(poiId, placeholder)
			if claimedAssetNames[metadata.assetName] then
				error(`[POIAssetRegistry] Duplicate POI asset name {metadata.assetName}`, 2)
			end
			claimedAssetNames[metadata.assetName] = true
			templatesByAssetName[metadata.assetName] = placeholder
			table.insert(variants, metadata)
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

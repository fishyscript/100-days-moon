--!strict

-- Builds a code-built POI placeholder Model from POIPlaceholderLayout, in the POI prefab contract
-- (docs/MAP_GENERATION.md, "POI prefab contract"). POIAssetRegistry uses it only while no
-- `<POIId>_*` Model is installed in ServerStorage.Assets.POIs; an installed model always wins. The
-- Model is never parented: the publisher clones it like any template. Used by the Lava Tube and
-- the Alien Nest (ExplorationPhase2Config); the Crashed Probe has CrashedProbeModelFactory.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local POIPlaceholderLayout = require(ReplicatedStorage.Shared.Modules.POIPlaceholderLayout)

local ASSETS = GameConfig.MAP_GENERATION.ASSETS
local MARKER_SIZE = Vector3.new(1, 1, 1)
-- Thin pieces cast no shadow; it only costs draw time on a phone.
local SHADOW_MINIMUM_HEIGHT_STUDS = 0.3

local POIPlaceholderModelFactory = {}

local function makeMarker(name: string, cframe: CFrame, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function makePart(
	placeholder: POIPlaceholderLayout.Placeholder,
	spec: POIPlaceholderLayout.PartSpec,
	parent: Instance,
	isCollider: boolean
): BasePart
	local part: BasePart
	if spec.shape == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		block.Shape = if spec.shape == "Cylinder"
			then Enum.PartType.Cylinder
			elseif spec.shape == "Ball" then Enum.PartType.Ball
			else Enum.PartType.Block
		part = block
	end
	part.Name = spec.name
	part.Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])
	part.CFrame = POIPlaceholderLayout.GetPartCFrame(spec)
	part.Anchored = true
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if isCollider then
		part.Transparency = 1
		part.CanCollide = true
		part.CanQuery = true
		part.CastShadow = false
	else
		local entry = placeholder.PALETTE[spec.palette]
		part.Color = Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3])
		part.Material = (Enum.Material :: any)[entry.material]
		part.CanCollide = false
		part.CanQuery = false
		part.CastShadow = math.min(spec.size[1], spec.size[2], spec.size[3]) >= SHADOW_MINIMUM_HEIGHT_STUDS
	end
	part.Parent = parent
	return part
end

local function makeFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

function POIPlaceholderModelFactory.Build(poiId: string, placeholder: POIPlaceholderLayout.Placeholder): Model
	local problems = POIPlaceholderLayout.Check(poiId, placeholder)
	if #problems > 0 then
		error(`[POIPlaceholderModelFactory] {poiId} placeholder layout is invalid: {table.concat(problems, "; ")}`, 2)
	end
	local model = Instance.new("Model")
	model.Name = POIPlaceholderLayout.GetAssetName(poiId, placeholder)
	model:SetAttribute("PrefabSchemaVersion", ASSETS.PREFAB_SCHEMA_VERSION)
	model:SetAttribute("POIId", poiId)
	model:SetAttribute("VariantId", placeholder.VARIANT_ID)
	local root = makeMarker(ASSETS.PLACEMENT_ROOT_NAME, CFrame.new(), MARKER_SIZE, model)
	model.PrimaryPart = root
	local footprintSize = POIPlaceholderLayout.GetFootprintSize(placeholder)
	makeMarker(ASSETS.FOOTPRINT_NAME, CFrame.new(0, 0.5, 0), Vector3.new(footprintSize.X, 1, footprintSize.Y), model)
	local visuals = makeFolder(ASSETS.VISUALS_FOLDER_NAME, model)
	for _, spec in placeholder.PARTS do
		makePart(placeholder, spec, visuals, false)
	end
	local collision = makeFolder(ASSETS.COLLISION_FOLDER_NAME, model)
	for _, spec in placeholder.COLLIDERS do
		makePart(placeholder, spec, collision, true)
	end
	local sockets = makeFolder(ASSETS.SOCKETS_FOLDER_NAME, model)
	local folderNames = table.clone(ASSETS.SOCKET_FOLDER_NAMES)
	for _, folderName in ASSETS.OPTIONAL_SOCKET_FOLDER_NAMES do
		if placeholder.SOCKETS[folderName] ~= nil then
			table.insert(folderNames, folderName)
		end
	end
	for _, folderName in folderNames do
		local folder = makeFolder(folderName, sockets)
		local list: { POIPlaceholderLayout.SocketSpec } = placeholder.SOCKETS[folderName] or {}
		for _, socket in list do
			makeMarker(
				socket.name,
				POIPlaceholderLayout.GetSocketCFrame(socket.position, socket.yawDegrees),
				MARKER_SIZE,
				folder
			)
		end
	end
	return model
end

return table.freeze(POIPlaceholderModelFactory)

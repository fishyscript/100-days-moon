--!strict
-- Installs the Alien Nest mound prefab (docs/assets/alien-nest.md) into the game dev place's Edit
-- DataModel through the Studio MCP. Run the generated copy
-- (tools/model-install/out/install_alien_nest.generated.luau from build_nest_install_spec.py)
-- after inserting the uploaded Open Cloud Model into Workspace as a Model named
-- spec.importModelName (one MeshPart, AN_Mound, with its SurfaceAppearance).
--
-- Builds ServerStorage.Assets.POIs.<spec.name> to the POI prefab contract
-- (src/server/Modules/POIAssetRegistry.luau; docs/MAP_GENERATION.md):
-- - `PlacementRoot` (PrimaryPart) and `Footprint` (30 x 1 x 30, centred 0.5 up): invisible,
--   anchored, non-interactive markers;
-- - `Visuals.Mound`: the MeshPart, scaled from Open Cloud's import scale to the Blender size,
--   anchored, non-colliding, non-touching, non-queryable, its SurfaceAppearance kept;
-- - `Collision`: invisible, anchored, colliding, queryable, non-touching cylinders and boxes;
-- - `Sockets`: the six required folders plus GameplaySockets, 1-stud leaf markers at
--   CFrame.new(position) * CFrame.Angles(0, yaw, 0).
-- The model is checked with POIAssetRegistry.ValidateTemplate before it is parented, so the
-- registry, which loads every `AlienNest_*` Model even with the phase 2 flags off, can't fail
-- on it. A same-named model is moved to ServerStorage.ModelBackups.<name>_Pre first.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

type Triple = { number }
type Collider = { name: string, shape: string, size: Triple, cframe: { number } }
type Socket = { name: string, position: Triple, yawDegrees: number }
type Spec = {
	placeId: number,
	poiId: string,
	variantId: string,
	name: string,
	importModelName: string,
	sourceFBX: string,
	folder: { string },
	brief: string,
	footprint: { number },
	mesh: { name: string, installName: string, bounds: { center: Triple, size: Triple } },
	colliders: { Collider },
	sockets: { [string]: { Socket } },
	specId: string,
}

local SIZE_LIMIT = 0.05
local SOCKET_FOLDERS =
	{ "Entrances", "EnemySpawns", "LootSpawns", "ConsumableSpawns", "AstronautSpawns", "OreRegions", "GameplaySockets" }
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec

assert(game.PlaceId == spec.placeId, "Dev place only")
assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")

local function vec(t: Triple): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local function folder(parent: Instance, name: string): Folder
	local found = parent:FindFirstChild(name)
	if found == nil then
		local made = Instance.new("Folder")
		made.Name = name
		made.Parent = parent
		return made
	end
	assert(found:IsA("Folder"), `{found:GetFullName()} must be a Folder`)
	return found
end

local function marker(name: string, cframe: CFrame, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Transparency, part.CastShadow = 1, false
	part.Parent = parent
	return part
end

local source = Workspace:FindFirstChild(spec.importModelName)
assert(source and source:IsA("Model"), `Insert the upload into Workspace as Model {spec.importModelName} first`)
local imported: MeshPart? = nil
for _, item in source:GetDescendants() do
	assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in the import")
	if item:IsA("MeshPart") then
		assert(imported == nil, "Expected exactly one MeshPart in the import")
		imported = item
	end
end
assert(imported and imported.Name == spec.mesh.name, `Expected the MeshPart {spec.mesh.name}`)

local model = Instance.new("Model")
model.Name = spec.name
model:SetAttribute("PrefabSchemaVersion", 1)
model:SetAttribute("POIId", spec.poiId)
model:SetAttribute("VariantId", spec.variantId)
local root = marker("PlacementRoot", CFrame.identity, Vector3.one, model)
model.PrimaryPart = root
marker("Footprint", CFrame.new(0, 0.5, 0), Vector3.new(spec.footprint[1], 1, spec.footprint[2]), model)

local visuals = folder(model, "Visuals")
local mound = (imported :: MeshPart):Clone()
for _, child in mound:GetChildren() do
	if not child:IsA("SurfaceAppearance") then
		child:Destroy()
	end
end
assert(mound:FindFirstChildOfClass("SurfaceAppearance"), "The mound lost its SurfaceAppearance; re-export with maps")
for key in mound:GetAttributes() do
	mound:SetAttribute(key, nil)
end
local wantSize = vec(spec.mesh.bounds.size)
mound.Size = wantSize -- Open Cloud imports at centimetre scale; the mesh scales with the part
mound.CFrame = CFrame.new(vec(spec.mesh.bounds.center))
mound.Name = spec.mesh.installName
mound.Anchored, mound.CanCollide, mound.CanTouch, mound.CanQuery = true, false, false, false
mound.CastShadow = true
mound.TextureID = ""
mound.Parent = visuals
local importRatio = imported.Size / imported.Size.X * wantSize.X
assert(
	(importRatio - wantSize).Magnitude < SIZE_LIMIT * 3,
	`Import proportions {imported.Size} don't match the Blender size {wantSize}; check axes`
)

local collision = folder(model, "Collision")
for _, collider in spec.colliders do
	local part = Instance.new("Part")
	part.Name = collider.name
	part.Shape = if collider.shape == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
	part.Size = vec(collider.size)
	local c = collider.cframe
	part.CFrame = CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, true, false, true
	part.Transparency, part.CastShadow = 1, false
	part.Material = Enum.Material.Slate
	part.Parent = collision
end

local sockets = folder(model, "Sockets")
for _, folderName in SOCKET_FOLDERS do
	local socketFolder = folder(sockets, folderName)
	local list: { Socket } = spec.sockets[folderName] or {}
	for _, socket in list do
		marker(
			socket.name,
			CFrame.new(vec(socket.position)) * CFrame.Angles(0, math.rad(socket.yawDegrees), 0),
			Vector3.one,
			socketFolder
		)
	end
end
model:SetAttribute("SourceFBX", spec.sourceFBX)
model:SetAttribute("SourceAssetId", source:GetAttribute("SourceAssetId"))
model:SetAttribute("NestSpecId", spec.specId)
model:SetAttribute("Brief", spec.brief)

-- The game's own prefab check, before anything in the place changes.
local server = ServerScriptService:FindFirstChild("Server")
local modules = server and server:FindFirstChild("Modules")
local registryModule = modules and modules:FindFirstChild("POIAssetRegistry")
assert(registryModule and registryModule:IsA("ModuleScript"), "POIAssetRegistry not found; is Rojo serving the game?")
local registry = (require :: any)(registryModule)
local metadata = registry.ValidateTemplate(spec.poiId, model)

ChangeHistoryService:SetWaypoint(`Before installing {spec.name}`)
local parent: Instance = ServerStorage
for _, name in spec.folder do
	parent = folder(parent, name)
end
local old = parent:FindFirstChild(spec.name)
if old then
	local backups = folder(folder(ServerStorage, "ModelBackups"), `{spec.name}_Pre`)
	local previous = backups:FindFirstChild(spec.name)
	if previous then
		previous:Destroy()
	end
	old.Parent = backups
end
model.Parent = parent
source:Destroy()
ChangeHistoryService:SetWaypoint(`Install {spec.name}`)

local socketCount = 0
for _, list in metadata.socketNamesByFolder do
	socketCount += #list
end
return string.format(
	"INSTALLED %s: mound %.2f x %.2f x %.2f studs, %d colliders, %d sockets in the required folders, footprint %d x %d; ValidateTemplate passed",
	model:GetFullName(),
	mound.Size.X,
	mound.Size.Y,
	mound.Size.Z,
	#spec.colliders,
	socketCount,
	metadata.footprintSize.X,
	metadata.footprintSize.Y
)

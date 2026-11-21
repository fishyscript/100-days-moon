--!strict
-- Installs the Lava Tube prefab (docs/assets/lava-tube.md) into the game dev place's Edit DataModel
-- through the Studio MCP. Run the generated copy (tools/model-install/out/install_lava_tube.generated.luau
-- from build_tube_install_spec.py) after inserting the uploaded Open Cloud Model into Workspace as a
-- Model named spec.importModelName (three MeshParts: LT_Shell and LT_Lining with their
-- SurfaceAppearances, and LT_VentGlow).
--
-- Builds ServerStorage.Assets.POIs.<spec.name> to the POI prefab contract
-- (src/server/Modules/POIAssetRegistry.luau; docs/MAP_GENERATION.md):
-- - `PlacementRoot` (PrimaryPart) and `Footprint` (26 x 1 x 64, centred 0.5 up): invisible,
--   anchored, non-interactive markers;
-- - `Visuals`: Shell, Lining (textured) and VentGlow (Neon cyan, no texture: LavaTubeVentController
--   dims it per player and loops the hiss on it), each scaled from Open Cloud's import scale to its
--   Blender size, anchored, non-colliding, non-touching, non-queryable;
-- - `Collision`: invisible, anchored, colliding, queryable, non-touching boxes;
-- - `Sockets`: the six required folders plus GameplaySockets, 1-stud leaf markers at
--   CFrame.new(position) * CFrame.Angles(0, yaw, 0).
-- The model is checked with POIAssetRegistry.ValidateTemplate before it is parented, so the
-- registry, which loads every `LavaTube_*` Model even with the phase 2 flags off, can't fail on it.
-- A same-named model is moved to ServerStorage.ModelBackups.<name>_Pre first.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

type Triple = { number }
type Collider = { name: string, shape: string, size: Triple, cframe: { number } }
type Socket = { name: string, position: Triple, yawDegrees: number }
type Mesh = { name: string, installName: string, role: string, bounds: { center: Triple, size: Triple } }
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
	meshes: { Mesh },
	ventRGB: Triple,
	colliders: { Collider },
	sockets: { [string]: { Socket } },
	specId: string,
}

local SIZE_LIMIT = 0.05
local FIDELITY_WAIT_SECONDS = 15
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
local imported: { [string]: MeshPart } = {}
for _, item in source:GetDescendants() do
	assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in the import")
	if item:IsA("MeshPart") then
		assert((imported[item.Name] :: MeshPart?) == nil, `Two MeshParts named {item.Name} in the import`)
		imported[item.Name] = item
	end
end
for _, mesh in spec.meshes do
	assert(imported[mesh.name], `Expected the MeshPart {mesh.name} in the import`)
end

local model = Instance.new("Model")
model.Name = spec.name
model:SetAttribute("PrefabSchemaVersion", 1)
model:SetAttribute("POIId", spec.poiId)
model:SetAttribute("VariantId", spec.variantId)
local root = marker("PlacementRoot", CFrame.identity, Vector3.one, model)
model.PrimaryPart = root
marker("Footprint", CFrame.new(0, 0.5, 0), Vector3.new(spec.footprint[1], 1, spec.footprint[2]), model)

local visuals = folder(model, "Visuals")
local built: { MeshPart } = {}
for _, mesh in spec.meshes do
	local original = imported[mesh.name]
	local part = original:Clone()
	for _, child in part:GetChildren() do
		if not child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	for key in part:GetAttributes() do
		part:SetAttribute(key, nil)
	end
	local wantSize = vec(mesh.bounds.size)
	local ratio = original.Size / original.Size.X * wantSize.X
	assert(
		(ratio - wantSize).Magnitude < SIZE_LIMIT * 3,
		`{mesh.name}: import proportions {original.Size} don't match the Blender size {wantSize}; check axes`
	)
	part.Size = wantSize -- Open Cloud imports at centimetre scale; the mesh scales with the part
	part.CFrame = CFrame.new(vec(mesh.bounds.center))
	part.Name = mesh.installName
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.TextureID = ""
	if mesh.role == "neon" then
		local appearance = part:FindFirstChildOfClass("SurfaceAppearance")
		if appearance then
			appearance:Destroy() -- Neon glows only without one
		end
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(spec.ventRGB[1], spec.ventRGB[2], spec.ventRGB[3])
		part.CastShadow = false
	else
		assert(
			part:FindFirstChildOfClass("SurfaceAppearance"),
			`{mesh.name} lost its SurfaceAppearance; re-export with maps`
		)
		part.CastShadow = true
	end
	part.Parent = visuals
	table.insert(built, part)
end

local collision = folder(model, "Collision")
for _, collider in spec.colliders do
	local part = Instance.new("Part")
	part.Name = collider.name
	part.Shape = Enum.PartType.Block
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
model:SetAttribute("TubeSpecId", spec.specId)
model:SetAttribute("Brief", spec.brief)

-- The game's own prefab check, before anything in the place changes.
local server = ServerScriptService:FindFirstChild("Server")
local modules = server and server:FindFirstChild("Modules")
local registryModule = modules and modules:FindFirstChild("POIAssetRegistry")
assert(registryModule and registryModule:IsA("ModuleScript"), "POIAssetRegistry not found; is Rojo serving the game?")
local registry = (require :: any)(registryModule)
local metadata = registry.ValidateTemplate(spec.poiId, model)

ChangeHistoryService:SetWaypoint(`Before installing {spec.name}`)
-- Staged first: the visuals never collide or get queried, and Studio applies CollisionFidelity a
-- frame or more after parenting (and drops a value set before it). Only once every part reads Box
-- does the old template move to the backups, so a failed wait leaves the old one in place.
local staging = Instance.new("Folder")
staging.Name = `_Staging_{spec.name}`
staging.Parent = ServerStorage
model.Parent = staging
task.wait()
for _, part in built do
	part.CollisionFidelity = Enum.CollisionFidelity.Box
end
local deadline = os.clock() + FIDELITY_WAIT_SECONDS
while true do
	local pending = 0
	for _, part in built do
		if part.CollisionFidelity ~= Enum.CollisionFidelity.Box then
			pending += 1
		end
	end
	if pending == 0 then
		break
	end
	if os.clock() >= deadline then
		staging:Destroy()
		error(`{pending} visual MeshParts never reached Box collision fidelity; nothing was changed`)
	end
	task.wait(0.1)
end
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
staging:Destroy()
source:Destroy()
ChangeHistoryService:SetWaypoint(`Install {spec.name}`)

local socketCount = 0
for _, list in metadata.socketNamesByFolder do
	socketCount += #list
end
local sizes = {}
for _, part in built do
	table.insert(sizes, string.format("%s %.1f x %.1f x %.1f", part.Name, part.Size.X, part.Size.Y, part.Size.Z))
end
return string.format(
	"INSTALLED %s: %s; CollisionFidelity Box; %d colliders, %d sockets in the required folders, footprint %d x %d; ValidateTemplate passed",
	model:GetFullName(),
	table.concat(sizes, ", "),
	#spec.colliders,
	socketCount,
	metadata.footprintSize.X,
	metadata.footprintSize.Y
)

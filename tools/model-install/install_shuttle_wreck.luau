--!strict
-- Installs the intro's falling shuttle wreck (docs/assets/intro-shuttle-wreck.md) into the game dev
-- place's Edit DataModel through the Studio MCP. Run the generated copy
-- (tools/model-install/out/install_shuttle_wreck.generated.luau from build_wreck_install_spec.py)
-- after inserting the uploaded Open Cloud Model into Workspace as a Model named
-- spec.importModelName (one MeshPart, ISW_Hull, with its SurfaceAppearance).
--
-- Builds ReplicatedStorage.<spec.folder>.<spec.name>, next to the intro's Shuttle_Selene12
-- (RUN_INTRO.TEMPLATE_PATH), sized for the sky shot's near stage like the fireball stand-in:
-- - `Hull` (PrimaryPart): the MeshPart, scaled from Open Cloud's import scale to its Blender size,
--   centred on the model's pivot, anchored, not colliding, touching or queryable, its
--   SurfaceAppearance kept;
-- - Attachments under `Hull`: `Trail` (the torn edge's centre: fire and smoke trail, glow light),
--   `EngineLeft` and `EngineRight` (the nozzles).
-- A same-named template is moved to ServerStorage.ModelBackups.<name>_Pre first.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

type Triple = { number }
type Spec = {
	placeId: number,
	name: string,
	importModelName: string,
	sourceFBX: string,
	folder: { string },
	brief: string,
	mesh: { name: string, installName: string, bounds: { center: Triple, size: Triple } },
	attachments: { { name: string, position: Triple } },
	pivot: { lookVector: Triple, upVector: Triple },
	specId: string,
}

local SIZE_LIMIT = 0.05
local PIVOT_LIMIT = 1e-3
local FIDELITY_WAIT_SECONDS = 15
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec

assert(game.PlaceId == spec.placeId, "Dev place only")
assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")

local function vec(t: Triple): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local function folder(parent: Instance, name: string): Instance
	local found = parent:FindFirstChild(name)
	if found == nil then
		local made = Instance.new("Folder")
		made.Name = name
		made.Parent = parent
		return made
	end
	return found
end

-- The intro places the wreck with PivotTo(stageFrame * ship.Rotation), so the model's pivot must be
-- the hull's own frame (spec.pivot) and each attachment must sit where the spec says in that frame.
-- An Open Cloud import can carry a rotated PivotOffset from the FBX's Z-up frame.
local function pivotProblem(model: Model, hull: MeshPart): string?
	local pivot = model:GetPivot()
	if (pivot.LookVector - vec(spec.pivot.lookVector)).Magnitude > PIVOT_LIMIT then
		return `pivot LookVector {pivot.LookVector}, want {vec(spec.pivot.lookVector)}`
	end
	if (pivot.UpVector - vec(spec.pivot.upVector)).Magnitude > PIVOT_LIMIT then
		return `pivot UpVector {pivot.UpVector}, want {vec(spec.pivot.upVector)}`
	end
	for _, point in spec.attachments do
		local attachment = hull:FindFirstChild(point.name)
		if attachment == nil or not attachment:IsA("Attachment") then
			return `missing attachment {point.name}`
		end
		local inPivot = pivot:PointToObjectSpace(attachment.WorldPosition)
		if (inPivot - vec(point.position)).Magnitude > PIVOT_LIMIT then
			return `{point.name} at {inPivot} in pivot space, want {vec(point.position)}`
		end
	end
	return nil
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
local original = imported :: MeshPart

local model = Instance.new("Model")
model.Name = spec.name
local hull = original:Clone()
for _, child in hull:GetChildren() do
	if not child:IsA("SurfaceAppearance") then
		child:Destroy()
	end
end
assert(hull:FindFirstChildOfClass("SurfaceAppearance"), "The hull lost its SurfaceAppearance; re-export with maps")
for key in hull:GetAttributes() do
	hull:SetAttribute(key, nil)
end
local wantSize = vec(spec.mesh.bounds.size)
local ratio = original.Size / original.Size.X * wantSize.X
assert(
	(ratio - wantSize).Magnitude < SIZE_LIMIT * 3,
	`Import proportions {original.Size} don't match the Blender size {wantSize}; check axes`
)
hull.Size = wantSize -- Open Cloud imports at centimetre scale; the mesh scales with the part
hull.CFrame = CFrame.new(vec(spec.mesh.bounds.center))
hull.Name = spec.mesh.installName
hull.Anchored, hull.CanCollide, hull.CanTouch, hull.CanQuery = true, false, false, false
hull.CastShadow = true
hull.TextureID = ""
hull.PivotOffset = CFrame.identity -- the intro pivots the wreck about the hull's centre
hull.Parent = model
model.PrimaryPart = hull
for _, point in spec.attachments do
	local attachment = Instance.new("Attachment")
	attachment.Name = point.name
	attachment.Position = vec(point.position)
	attachment.Parent = hull
end
model:SetAttribute("SourceFBX", spec.sourceFBX)
model:SetAttribute("SourceAssetId", source:GetAttribute("SourceAssetId"))
model:SetAttribute("WreckSpecId", spec.specId)
model:SetAttribute("Brief", spec.brief)

ChangeHistoryService:SetWaypoint(`Before installing {spec.name}`)
-- Staged in ServerStorage first: the hull never collides or gets queried, and Studio applies
-- CollisionFidelity a frame or more after parenting (and drops a value set before it). Only once it
-- reads Box does the old template move to the backups, so a failed wait leaves the old one in place.
local staging = Instance.new("Folder")
staging.Name = `_Staging_{spec.name}`
staging.Parent = ServerStorage
model.Parent = staging
task.wait()
hull.CollisionFidelity = Enum.CollisionFidelity.Box
local deadline = os.clock() + FIDELITY_WAIT_SECONDS
while hull.CollisionFidelity ~= Enum.CollisionFidelity.Box do
	if os.clock() >= deadline then
		staging:Destroy()
		error("The hull never reached Box collision fidelity; nothing was changed")
	end
	task.wait(0.1)
end
-- Set again and re-read after the fidelity change, so nothing Studio did meanwhile can leave the
-- import's rotated pivot in place.
hull.PivotOffset = CFrame.identity
task.wait()
local stagedProblem = pivotProblem(model, hull)
if stagedProblem then
	staging:Destroy()
	error(`The wreck's pivot is wrong ({stagedProblem}); nothing was changed`)
end
local parent: Instance = ReplicatedStorage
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
task.wait()
local installedProblem = pivotProblem(model, hull)
if installedProblem then
	error(`Installed, but the pivot changed after the swap ({installedProblem}); the old template is in ModelBackups`)
end

return string.format(
	"INSTALLED %s: Hull %.2f x %.2f x %.2f studs, CollisionFidelity Box, pivot faces -Z, %d attachments",
	model:GetFullName(),
	hull.Size.X,
	hull.Size.Y,
	hull.Size.Z,
	#spec.attachments
)

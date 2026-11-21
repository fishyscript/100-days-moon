--!strict
-- Installs a creature-rig-1 body (the Burrower) into the game dev place's Edit DataModel through
-- the Studio MCP. Run the generated copy (tools/model-install/out/install_<body>.generated.luau
-- from build_creature_export.py) after inserting the uploaded Open Cloud Model into Workspace as a
-- Model named spec.importModelName (one MeshPart per Blender object, names kept, each with the
-- import's SurfaceAppearance).
--
-- Builds ServerStorage.<spec.folder>.<spec.name> to the contract in spec.brief ("Roblox contract"):
-- - `HumanoidRootPart`: invisible, unanchored, non-colliding Part on the ground under the body
--   (spec.rootPart); PrimaryPart.
-- - one MeshPart per rig part, renamed from its mesh (BUR_Torso -> Torso), scaled from Open Cloud's
--   import scale and placed so each part's centre matches the Blender bounds (the residual is
--   checked); unanchored, massless, non-colliding, queryable; its SurfaceAppearance kept.
-- - one Motor6D per rig joint, named after it, under Part0, with C0/C1 at the pivot and no rotation
--   (joint frames are world-aligned at rest, as the clips assume).
-- - a Humanoid (R15 rig type, HipHeight spec.hipHeight, no neck rule, joints kept on death) with an
--   Animator.
-- A same-named template is moved to ServerStorage.ModelBackups.<name>_Pre first.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

type Triple = { number }
type Bounds = { center: Triple, size: Triple }
type PartSpec = { name: string, mesh: string, triangles: number, bounds: Bounds }
type JointSpec = { name: string, part0: string, part1: string, position: Triple }
type Spec = {
	placeId: number,
	rigSchema: string,
	name: string,
	body: string,
	importModelName: string,
	sourceFBX: string,
	folder: { string },
	brief: string,
	hipHeight: number,
	rootPart: { name: string, center: Triple, size: Triple },
	parts: { PartSpec },
	joints: { JointSpec },
	maps: { string },
	bounds: Bounds,
	specId: string,
}

local FIT_LIMIT = 0.05
local JOINT_LIMIT = 1e-3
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

local function readMap(appearance: SurfaceAppearance, property: string): string
	local ok, value = pcall(function(): any
		return (appearance :: any)[property]
	end)
	return if ok and typeof(value) == "string" then value else ""
end

local source = Workspace:FindFirstChild(spec.importModelName)
assert(source and source:IsA("Model"), `Insert the upload into Workspace as Model {spec.importModelName} first`)
local copy = source:Clone()
local imported: { [string]: MeshPart } = {}
local count = 0
for _, item in copy:GetDescendants() do
	assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in the import")
	if item:IsA("MeshPart") then
		assert(not imported[item.Name], `Duplicate imported part {item.Name}`)
		imported[item.Name] = item
		count += 1
	end
end
assert(count == #spec.parts, `Expected {#spec.parts} MeshParts, found {count}; keep names, don't merge`)

-- Uniform scale from the summed extents, then the translation that best matches the part centres.
local function summed(v: Vector3): number
	return v.X + v.Y + v.Z
end
copy:ScaleTo(copy:GetScale() * summed(vec(spec.bounds.size)) / summed(copy:GetExtentsSize()))
local offset = Vector3.zero
for _, part in spec.parts do
	local mesh = imported[part.mesh]
	assert(mesh, `Missing imported part {part.mesh}`)
	offset += vec(part.bounds.center) - mesh.Position
end
offset /= #spec.parts
local worst = 0
for _, part in spec.parts do
	worst = math.max(worst, (imported[part.mesh].Position + offset - vec(part.bounds.center)).Magnitude)
end
assert(worst <= FIT_LIMIT, `Fit residual {worst} > {FIT_LIMIT} studs; check axes, scale and names`)

local model = Instance.new("Model")
model.Name = spec.name
local root = Instance.new("Part")
root.Name = spec.rootPart.name
root.Size = vec(spec.rootPart.size)
root.CFrame = CFrame.new(vec(spec.rootPart.center))
root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch = false, false, true, true
root.Transparency, root.CastShadow, root.Massless = 1, false, false
root.Parent = model
model.PrimaryPart = root

local bodies: { [string]: BasePart } = { [spec.rootPart.name] = root }
local colorMaps: { [string]: number } = {}
for _, partSpec in spec.parts do
	local mesh = imported[partSpec.mesh]
	local part = mesh:Clone()
	local appearance: SurfaceAppearance? = nil
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceAppearance") and appearance == nil then
			appearance = child
		else
			child:Destroy()
		end
	end
	assert(appearance, `{partSpec.mesh} has no SurfaceAppearance; was the FBX exported with its maps?`)
	local colorMap = readMap(appearance, "ColorMap")
	colorMaps[colorMap] = (colorMaps[colorMap] or 0) + 1
	for key in part:GetAttributes() do
		part:SetAttribute(key, nil)
	end
	part.Name = partSpec.name
	part.CFrame = mesh.CFrame + offset
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = false, false, true, true
	part.Massless, part.CastShadow = true, true
	part.TextureID = ""
	part.Parent = model
	bodies[partSpec.name] = part
end

for _, joint in spec.joints do
	local part0, part1 = bodies[joint.part0], bodies[joint.part1]
	assert(part0 and part1, `Joint {joint.name}: missing {joint.part0} or {joint.part1}`)
	local pivot = CFrame.new(vec(joint.position))
	local motor = Instance.new("Motor6D")
	motor.Name = joint.name
	motor.Part0, motor.Part1 = part0, part1
	motor.C0 = part0.CFrame:ToObjectSpace(pivot)
	motor.C1 = part1.CFrame:ToObjectSpace(pivot)
	motor.Parent = part0
end

local humanoid = Instance.new("Humanoid")
humanoid.RigType = Enum.HumanoidRigType.R15
humanoid.HipHeight = spec.hipHeight
humanoid.RequiresNeck = false
humanoid.BreakJointsOnDeath = false
humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
humanoid.NameDisplayDistance = 0
humanoid.HealthDisplayDistance = 0
humanoid.Parent = model
local animator = Instance.new("Animator")
animator.Parent = humanoid

model:SetAttribute("SourceFBX", spec.sourceFBX)
model:SetAttribute("SourceAssetId", source:GetAttribute("SourceAssetId"))
model:SetAttribute("RigSchema", spec.rigSchema)
model:SetAttribute("FrontAxis", "-Z")
model:SetAttribute("CreatureSpecId", spec.specId)
model:SetAttribute("Brief", spec.brief)

-- Check the joints before touching the place: both sides of every motor meet at its pivot.
for _, joint in spec.joints do
	local motor = (bodies[joint.part0] :: BasePart):FindFirstChild(joint.name) :: Motor6D
	local world0 = (motor.Part0 :: BasePart).CFrame * motor.C0
	local world1 = (motor.Part1 :: BasePart).CFrame * motor.C1
	assert((world0.Position - vec(joint.position)).Magnitude < JOINT_LIMIT, `{joint.name} C0 misplaced`)
	assert((world1.Position - vec(joint.position)).Magnitude < JOINT_LIMIT, `{joint.name} C1 misplaced`)
	assert(
		world0.Rotation:FuzzyEq(CFrame.identity) and world1.Rotation:FuzzyEq(CFrame.identity),
		`{joint.name} frame turned`
	)
end
local rootBottom = root.Position.Y - root.Size.Y / 2
assert(math.abs(rootBottom) < 1e-3, `Root part bottom at {rootBottom}, expected the ground (0)`)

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
task.wait()
for _, item in model:GetDescendants() do
	if item:IsA("MeshPart") then
		item.CollisionFidelity = Enum.CollisionFidelity.Hull -- queries only; set after parenting, or it is dropped
	end
end
source:Destroy()
copy:Destroy()
ChangeHistoryService:SetWaypoint(`Install {spec.name}`)

local distinct = {}
for map, uses in colorMaps do
	table.insert(distinct, `{map} x{uses}`)
end
local extents = model:GetExtentsSize()
return string.format(
	"INSTALLED %s: %d parts, %d Motor6Ds, %.2f x %.2f x %.2f studs, fit residual %.4f, ColorMap %s",
	model:GetFullName(),
	#spec.parts,
	#spec.joints,
	extents.X,
	extents.Y,
	extents.Z,
	worst,
	table.concat(distinct, ", ")
)

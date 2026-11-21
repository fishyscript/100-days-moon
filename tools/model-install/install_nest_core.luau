--!strict
-- Installs a Nest Core stage (docs/assets/nest-core.md) into the game dev place's Edit DataModel
-- through the Studio MCP. Run the generated copy for the stage
-- (tools/model-install/out/install_nest_core[_stage<N>].generated.luau from
-- build_core_install_spec.py) after inserting the uploaded Open Cloud Model into Workspace as a
-- Model named spec.importModelName (one MeshPart per part, each with a SurfaceAppearance).
--
-- spec.kind "stage" (a damage stage) builds ServerStorage.Assets.Enemies.NestCoreStages.Stage<N>
-- instead: a swap source with an invisible anchored `Pivot` part (PrimaryPart) where stage 1's
-- pivot falls on this stage (spec.pivotOffset: same height, cage centres lined up) and the
-- parts anchored where they sit, with no Humanoid or root. A stage's
-- `Head` (role "shell") keeps its cracked texture, so the glow fades with damage; `Heart` (where
-- present) is Neon in spec.heartRGB.
--
-- spec.kind "enemy" (stage 1) builds ServerStorage.Assets.Enemies.NestCore, mirroring EnemyFactory's code stand-in
-- (buildBallPlaceholder), which EnemyFactory stops building once this template exists:
-- - `HumanoidRootPart`: invisible 1-stud Part at the orb's centre, CanCollide, CanQuery and
--   CanTouch false, unanchored (EnemySystem anchors an inert enemy's root); PrimaryPart, so the
--   pivot is the orb's centre and NestSystem's CFrame.new(core.Position) puts it on the socket;
-- - `Head`: the crystal, Neon in the glow colour (its SurfaceAppearance removed: Neon glows only
--   without one); the main body, so the health bar sits on top;
-- - `Cage`: the chitin cage with its SurfaceAppearance;
-- - both welded to the root (WeldConstraints under it), unanchored, massless, CanCollide false,
--   CanQuery true (hits land), CanTouch false;
-- - a Humanoid (R15) with an Animator.
-- Parts are scaled from Open Cloud's import scale and placed so each part's centre matches the
-- Blender bounds (the residual is checked). A same-named template is moved to
-- ServerStorage.ModelBackups.<name>_Pre (enemy) or NestCoreStages_<name>_Pre (stage) first.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

type Triple = { number }
type Bounds = { center: Triple, size: Triple }
type PartSpec = { name: string, installName: string, role: string, triangles: number, bounds: Bounds }
type Spec = {
	placeId: number,
	kind: string,
	name: string,
	importModelName: string,
	sourceFBX: string,
	folder: { string },
	brief: string,
	stage: number,
	glowRGB: Triple,
	heartRGB: Triple,
	parts: { PartSpec },
	bounds: Bounds,
	pivotOffset: Triple,
	specId: string,
}

local FIT_LIMIT = 0.05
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
assert(count == #spec.parts, `Expected {#spec.parts} MeshParts, found {count}`)

local function summed(v: Vector3): number
	return v.X + v.Y + v.Z
end
copy:ScaleTo(copy:GetScale() * summed(vec(spec.bounds.size)) / summed(copy:GetExtentsSize()))
local offset = Vector3.zero
for _, part in spec.parts do
	assert(imported[part.name], `Missing imported part {part.name}`)
	offset += vec(part.bounds.center) - imported[part.name].Position
end
offset /= #spec.parts
local worst = 0
for _, part in spec.parts do
	worst = math.max(worst, (imported[part.name].Position + offset - vec(part.bounds.center)).Magnitude)
end
assert(worst <= FIT_LIMIT, `Fit residual {worst} > {FIT_LIMIT} studs; check axes, scale and names`)

local isEnemy = spec.kind == "enemy"
assert(isEnemy or spec.kind == "stage", `Unknown kind {spec.kind}`)
local model = Instance.new("Model")
model.Name = spec.name
-- The enemy's root at the orb's centre (the Blender pivot), or a stage's pivot marker where stage 1's
-- pivot falls on it.
local root = Instance.new("Part")
root.Name = if isEnemy then "HumanoidRootPart" else "Pivot"
root.Size = Vector3.one
root.CFrame = CFrame.new(vec(spec.pivotOffset))
root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch = not isEnemy, false, false, false
root.Transparency, root.CastShadow = 1, false
root.Parent = model
model.PrimaryPart = root

local glow = Color3.fromRGB(spec.glowRGB[1], spec.glowRGB[2], spec.glowRGB[3])
local heartColour = Color3.fromRGB(spec.heartRGB[1], spec.heartRGB[2], spec.heartRGB[3])
for _, partSpec in spec.parts do
	local part = imported[partSpec.name]:Clone()
	for _, child in part:GetChildren() do
		local keep = child:IsA("SurfaceAppearance") and (partSpec.role == "cage" or partSpec.role == "shell")
		if not keep then
			child:Destroy()
		end
	end
	for key in part:GetAttributes() do
		part:SetAttribute(key, nil)
	end
	part.Name = partSpec.installName
	part.CFrame = imported[partSpec.name].CFrame + offset
	-- a stage's parts are swap sources: anchored where they sit; code welds its clones to the root
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = not isEnemy, false, true, false
	part.Massless = true
	part.TextureID = ""
	if partSpec.role == "crystal" or partSpec.role == "heart" then
		part.Material = Enum.Material.Neon
		part.Color = if partSpec.role == "crystal" then glow else heartColour
		part.CastShadow = false
	else
		assert(part:FindFirstChildOfClass("SurfaceAppearance"), `{partSpec.name} lost its SurfaceAppearance`)
		part.CastShadow = true
	end
	part.Parent = model
	if isEnemy then
		local weld = Instance.new("WeldConstraint")
		weld.Name = `{part.Name}Weld`
		weld.Part0, weld.Part1 = root, part
		weld.Parent = root
	end
end

if isEnemy then
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.Parent = model
	local animator = Instance.new("Animator")
	animator.Parent = humanoid
end

model:SetAttribute("SourceFBX", spec.sourceFBX)
model:SetAttribute("SourceAssetId", source:GetAttribute("SourceAssetId"))
model:SetAttribute("CoreStage", spec.stage)
model:SetAttribute("CoreSpecId", spec.specId)
model:SetAttribute("Brief", spec.brief)

local head = model:FindFirstChild("Head") :: BasePart
assert(head, "Missing Head")
if isEnemy then
	assert(math.min(head.Size.X, head.Size.Y, head.Size.Z) > 4, "The crystal must be wider than 4 studs")
end
assert((model:GetPivot().Position - vec(spec.pivotOffset)).Magnitude < 1e-4, "The pivot is misplaced")

ChangeHistoryService:SetWaypoint(`Before installing {spec.name}`)
local parent: Instance = ServerStorage
for _, name in spec.folder do
	parent = folder(parent, name)
end
local old = parent:FindFirstChild(spec.name)
if old then
	local backupName = if isEnemy then `{spec.name}_Pre` else `NestCoreStages_{spec.name}_Pre`
	local backups = folder(folder(ServerStorage, "ModelBackups"), backupName)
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
		item.CollisionFidelity = Enum.CollisionFidelity.Hull -- queries only; set after parenting
	end
end
source:Destroy()
copy:Destroy()
ChangeHistoryService:SetWaypoint(`Install {spec.name}`)

local extents = model:GetExtentsSize()
return string.format(
	"INSTALLED %s (%s): %d parts, %.2f x %.2f x %.2f studs, Head %.2f x %.2f x %.2f, fit residual %.4f",
	model:GetFullName(),
	spec.kind,
	#spec.parts,
	extents.X,
	extents.Y,
	extents.Z,
	head.Size.X,
	head.Size.Y,
	head.Size.Z,
	worst
)

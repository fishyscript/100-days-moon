--!strict
-- Installs the Signal Beacon mast (docs/assets/signal-beacon.md section 1) into the game dev place's
-- Edit DataModel through the Studio MCP. Run the generated copy
-- (tools/model-install/out/install_signal_beacon.generated.luau from
-- build_beacon_install_spec.py), after inserting the uploaded Open Cloud Model into Workspace as a
-- Model named `SignalBeacon` (one MeshPart per Blender object, names kept).
--
-- Builds ServerStorage.Assets.Props.SignalBeacon to the template contract:
-- - `Root`: invisible, non-colliding, anchored Part at the base centre; PrimaryPart.
-- - the art MeshParts, scaled from Open Cloud's import scale and placed so each part's centre
--   matches the Blender bounds (yaw 0; the residual is checked), palette coloured, anchored and
--   non-colliding, Box collision fidelity;
--   - `Charge_1`..`Charge_6` with `ChargeIndex`, shipped unlit (Charcoal, SmoothPlastic);
--   - `TopLight`, unlit, with a PointLight `BeaconLight` (Enabled false);
--   - dish parts with `AnimGroup = "Dish"`;
-- - `Collision`: invisible colliding boxes;
-- - Attachments under Root: PromptAnchor, HealthAnchor, BeamOrigin and DishPivot (identity
--   rotation, so local Y is up).
-- A same-named template is moved to ServerStorage.ModelBackups.SignalBeacon_Pre first.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

type Triple = { number }
type ObjectSpec = {
	name: string,
	installName: string,
	colorRGB: Triple,
	material: string,
	bounds: { center: Triple, size: Triple },
	chargeIndex: number?,
	topLight: boolean?,
	animGroup: string?,
}
type Spec = {
	placeId: number,
	name: string,
	importModelName: string,
	sourceFBX: string,
	specId: string,
	objects: { ObjectSpec },
	bounds: { center: Triple, size: Triple },
	collision: { { name: string, center: Triple, size: Triple, yawDegrees: number, pitchDegrees: number } },
	attachments: { [string]: Triple },
	topLight: { name: string, range: number, colorRGB: Triple },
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
assert(count == #spec.objects, `Expected {#spec.objects} MeshParts, found {count}`)

-- Uniform scale from the summed extents, then the translation that best matches the part centres.
local function sortedSum(v: Vector3): number
	return v.X + v.Y + v.Z
end
copy:ScaleTo(copy:GetScale() * sortedSum(vec(spec.bounds.size)) / sortedSum(copy:GetExtentsSize()))
local offset = Vector3.zero
for _, object in spec.objects do
	local part = imported[object.name]
	assert(part, `Missing imported part {object.name}`)
	offset += vec(object.bounds.center) - part.Position
end
offset /= #spec.objects
local worst = 0
for _, object in spec.objects do
	worst = math.max(worst, (imported[object.name].Position + offset - vec(object.bounds.center)).Magnitude)
end
assert(worst <= FIT_LIMIT, `Fit residual {worst} > {FIT_LIMIT} studs; check axes, scale and names`)

local model = Instance.new("Model")
model.Name = spec.name
local root = Instance.new("Part")
root.Name = "Root"
root.Size = Vector3.one
root.CFrame = CFrame.identity
root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch = true, false, false, false
root.Transparency, root.CastShadow = 1, false
root.Parent = model
model.PrimaryPart = root

for _, object in spec.objects do
	local part = imported[object.name]:Clone()
	part:ClearAllChildren()
	part.Name = object.installName
	part.CFrame = imported[object.name].CFrame + offset
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.TextureID = ""
	part.Material = (Enum.Material :: any)[object.material]
	part.Color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
	part.CastShadow = true
	part.RenderFidelity = Enum.RenderFidelity.Automatic
	if object.chargeIndex then
		part:SetAttribute("ChargeIndex", object.chargeIndex)
	end
	if object.animGroup then
		part:SetAttribute("AnimGroup", object.animGroup)
	end
	if object.topLight then
		local light = Instance.new("PointLight")
		light.Name = spec.topLight.name
		light.Enabled = false
		light.Range = spec.topLight.range
		light.Color = Color3.fromRGB(spec.topLight.colorRGB[1], spec.topLight.colorRGB[2], spec.topLight.colorRGB[3])
		light.Shadows = false
		light.Parent = part
	end
	part.Parent = model
end

local collision = Instance.new("Folder")
collision.Name = "Collision"
collision.Parent = model
for _, box in spec.collision do
	local part = Instance.new("Part")
	part.Name = box.name
	part.Size = vec(box.size)
	part.CFrame = CFrame.new(vec(box.center))
		* CFrame.Angles(0, math.rad(box.yawDegrees), 0)
		* CFrame.Angles(math.rad(box.pitchDegrees), 0, 0)
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, true, true, false
	part.Transparency, part.CastShadow = 1, false
	part.Parent = collision
end

for name, position in spec.attachments do
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = CFrame.new(vec(position))
	attachment.Parent = root
end

model:SetAttribute("SourceFBX", spec.sourceFBX)
model:SetAttribute("SourceAssetId", source:GetAttribute("SourceAssetId"))
model:SetAttribute("BeaconSpecId", spec.specId)
model:SetAttribute("Brief", "docs/assets/signal-beacon.md")

ChangeHistoryService:SetWaypoint("Before installing SignalBeacon")
local props = folder(folder(ServerStorage, "Assets"), "Props")
local old = props:FindFirstChild(spec.name)
if old then
	local backups = folder(folder(ServerStorage, "ModelBackups"), "SignalBeacon_Pre")
	local previous = backups:FindFirstChild(spec.name)
	if previous then
		previous:Destroy()
	end
	old.Parent = backups
end
model.Parent = props
task.wait()
for _, item in model:GetDescendants() do
	if item:IsA("MeshPart") then
		item.CollisionFidelity = Enum.CollisionFidelity.Box -- set after parenting, or it is dropped
	end
end
source:Destroy()
copy:Destroy()
ChangeHistoryService:SetWaypoint("Install SignalBeacon")
local extents = model:GetExtentsSize()
return string.format(
	"INSTALLED %s: %d parts + %d colliders, %.2f x %.2f x %.2f studs, fit residual %.4f",
	model:GetFullName(),
	#spec.objects,
	#spec.collision,
	extents.X,
	extents.Y,
	extents.Z,
	worst
)

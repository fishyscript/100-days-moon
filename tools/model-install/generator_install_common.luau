--!strict
-- Build-time include. Not a runnable command by itself.
type Triple = { number }
type Bounds = { center: Triple, size: Triple, min: Triple, max: Triple }
type PivotSpec = { position: Triple, right: Triple, up: Triple, look: Triple }
type ObjectSpec = { name: string, triangles: number, material: string, colorRGB: Triple, bounds: Bounds }
type GroupSpec = { name: string, members: { { name: string, role: string } }, pivot: PivotSpec, motion: string }
type LevelSpec = {
	level: number,
	templateName: string,
	importModelName: string,
	sourceFBX: string,
	levelSpecId: string,
	objects: { ObjectSpec },
	groups: { GroupSpec },
	triangles: number,
	bounds: Bounds,
	light: { part: string, position: Triple },
}
type Spec = {
	schemaVersion: number,
	placeId: number,
	specId: string,
	levels: { LevelSpec },
	missingLevels: { { level: number, reason: string } },
	contract: {
		templateNames: { string },
		assetsFolder: string,
		libraryFolder: string,
		rootName: string,
		visualAnchorName: string,
		shieldOriginName: string,
		reactiveAttribute: string,
	},
}
type LevelReport = {
	name: string,
	parts: number,
	trianglesFromSpec: number?,
	boundsStuds: Triple,
	orientationResidual: number?,
	orientationRMS: number?,
	mirrorResidual: number?,
	yawDegrees: number?,
	animatableGroups: number,
	animationGroupNames: { string },
	warnings: { string },
}

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local INSTALLER = "ShieldGenerators_2026_10_20_v3"
local BACKUP_NAME = "ShieldGenerators_Pre2026_10_20"
local OWNER_ATTRIBUTE = "GeneratorInstaller"
local ROOT_SIZE = 0.1
local FIT_LIMIT = 0.05
local AXIS_EPSILON = 0.0001

local function vec(values: Triple): Vector3
	assert(#values == 3, "Invalid vector")
	for _, value in values do
		assert(value == value and math.abs(value) < math.huge, "Non-finite vector")
	end
	return Vector3.new(values[1], values[2], values[3])
end

local function xyz(value: Vector3): Triple
	return { value.X, value.Y, value.Z }
end

local function pivotCF(pivot: PivotSpec): CFrame
	local right, up, back = vec(pivot.right), vec(pivot.up), -vec(pivot.look)
	assert(
		math.abs(right.Magnitude - 1) < AXIS_EPSILON and math.abs(up.Magnitude - 1) < AXIS_EPSILON,
		"Invalid pivot axes"
	)
	assert((right:Cross(up) - back).Magnitude < AXIS_EPSILON, "Pivot is not right-handed")
	return CFrame.fromMatrix(vec(pivot.position), right, up, back)
end

local function cfClose(a: CFrame, b: CFrame): boolean
	return (a.Position - b.Position).Magnitude < AXIS_EPSILON
		and (a.RightVector - b.RightVector).Magnitude < AXIS_EPSILON
		and (a.UpVector - b.UpVector).Magnitude < AXIS_EPSILON
end

local function owned(instance: Instance): boolean
	return instance:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER
end

local function uniqueChild(parent: Instance, name: string): Instance?
	local result: Instance? = nil
	for _, child in parent:GetChildren() do
		if child.Name == name then
			assert(result == nil, `Duplicate child {parent:GetFullName()}.{name}`)
			result = child
		end
	end
	return result
end

local function requiredModel(parent: Instance, name: string): Model
	local found = uniqueChild(parent, name)
	assert(found and found:IsA("Model"), `Expected Model {parent:GetFullName()}.{name}`)
	return found
end

local function requiredPart(parent: Instance, name: string): BasePart
	local found = uniqueChild(parent, name)
	assert(found and found:IsA("BasePart"), `Expected BasePart {parent:GetFullName()}.{name}`)
	return found
end

local function libraryFor(spec: Spec): Folder
	local assets = uniqueChild(ServerStorage, spec.contract.assetsFolder)
	assert(assets and assets:IsA("Folder"), "Missing ServerStorage assets Folder")
	local library = uniqueChild(assets, spec.contract.libraryFolder)
	assert(library and library:IsA("Folder"), "Missing generator template Folder")
	return library
end

local function backupFor(): Folder?
	local parent = uniqueChild(ServerStorage, "ModelBackups")
	if parent == nil then
		return nil
	end
	assert(parent:IsA("Folder"), "ModelBackups must be a Folder")
	local backup = uniqueChild(parent, BACKUP_NAME)
	if backup == nil then
		return nil
	end
	assert(backup:IsA("Folder"), "Backup must be a Folder")
	return backup
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play first")
	assert(spec.schemaVersion == 3 and #spec.contract.templateNames == 5, "Wrong install spec")
	local seen: { [number]: boolean } = {}
	for _, level in spec.levels do
		assert(not seen[level.level], "Duplicate spec level")
		assert(spec.contract.templateNames[level.level] == level.templateName, "Spec name/level mismatch")
		assert(#level.objects > 0, "Empty object spec")
		seen[level.level] = true
	end
end

local function checkLibraryChildren(library: Folder, spec: Spec): ()
	assert(
		#library:GetChildren() == #spec.contract.templateNames,
		"HighFidelityPipeline must have EXACTLY five children"
	)
	for _, name in spec.contract.templateNames do
		requiredModel(library, name)
	end
end

local function partsByName(model: Model, rootName: string): { [string]: BasePart }
	local result: { [string]: BasePart } = {}
	for _, item in model:GetDescendants() do
		assert(not item:IsA("BaseScript") and not item:IsA("ModuleScript"), `Script forbidden: {item:GetFullName()}`)
		if item:IsA("BasePart") and item.Name ~= rootName then
			local existing: BasePart? = result[item.Name]
			assert(existing == nil, `Duplicate part name {item.Name}`)
			result[item.Name] = item
		end
	end
	return result
end

-- AABB of the part's oriented Size box in a supplied reference frame.
-- Uses geometry bounds, never GetPivot() (hinges need not be at the centre).
local function partBounds(part: BasePart, frame: CFrame): (Vector3, Vector3)
	local cf = frame:ToObjectSpace(part.CFrame)
	local half = part.Size * 0.5
	local r, u, b = cf.RightVector, cf.UpVector, -cf.LookVector
	local extent = Vector3.new(
		math.abs(r.X) * half.X + math.abs(u.X) * half.Y + math.abs(b.X) * half.Z,
		math.abs(r.Y) * half.X + math.abs(u.Y) * half.Y + math.abs(b.Y) * half.Z,
		math.abs(r.Z) * half.X + math.abs(u.Z) * half.Y + math.abs(b.Z) * half.Z
	)
	return cf.Position, extent * 2
end

local function artBounds(parts: { [string]: BasePart }, frame: CFrame): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in parts do
		local center, size = partBounds(part, frame)
		low = low:Min(center - size * 0.5)
		high = high:Max(center + size * 0.5)
	end
	return (low + high) * 0.5, high - low
end

local function validateTemplate(model: Model, spec: Spec, level: LevelSpec?): LevelReport
	assert(model.Archivable, `{model.Name}: not Archivable`)
	local root = requiredPart(model, spec.contract.rootName)
	assert(model.PrimaryPart == root, `{model.Name}: wrong PrimaryPart`)
	assert(cfClose(root.PivotOffset, CFrame.identity), `{model.Name}: root PivotOffset must be identity`)
	assert((root.Size - Vector3.one * ROOT_SIZE).Magnitude < AXIS_EPSILON, `{model.Name}: root must be 0.1 studs`)
	local partCount = 0
	for _, item in model:GetDescendants() do
		assert(not item:IsA("BaseScript") and not item:IsA("ModuleScript"), `Script forbidden: {item:GetFullName()}`)
		if item:IsA("BasePart") then
			assert(item.Anchored, `Unanchored: {item:GetFullName()}`)
			partCount += 1
		end
	end
	local parts = partsByName(model, spec.contract.rootName)
	assert(partCount > 1, `{model.Name}: no visual parts`)
	local _, size = artBounds(parts, root.CFrame)
	local report: LevelReport = {
		name = model.Name,
		parts = partCount,
		boundsStuds = xyz(size),
		animatableGroups = 0,
		animationGroupNames = {},
		warnings = {},
	}
	if not owned(model) then
		table.insert(report.warnings, "Retained original template; new-art spec not applied")
		return report
	end
	assert(level ~= nil, `{model.Name}: installed template has no level metadata; regenerate spec`)
	local mode = model:GetAttribute("InstallMode")
	assert(mode == "import" or mode == "standin", "Invalid InstallMode")
	assert(
		model:GetAttribute("StudioSetupVersion") == 3 and model:GetAttribute("FrontAxis") == "-Z",
		"Wrong setup convention"
	)
	assert(
		model:GetAttribute("AssetName") == level.templateName and model:GetAttribute("UpgradeLevel") == level.level,
		"Wrong template metadata"
	)
	assert(
		model:GetAttribute("SourceFBX") == level.sourceFBX and model:GetAttribute("BlenderSourceOfTruth") == true,
		"Wrong source metadata"
	)
	assert(typeof(model:GetAttribute("InstalledAt")) == "number", "Missing install timestamp")
	assert(
		model:GetAttribute("InstallLevelSpecId") == level.levelSpecId,
		"Level spec changed since install; reimport/reinstall that level"
	)
	assert(partCount == #level.objects + 1, "Wrong visual part count")
	assert(
		root.Transparency == 1 and not root.CanCollide and not root.CanQuery and not root.CanTouch,
		"Invalid root flags"
	)
	for _, object in level.objects do
		local part = parts[object.name]
		assert(part, `Missing {object.name}`)
		assert(part.Parent == model, `Unexpected nested art {object.name}`)
		assert(
			not part.CanCollide and not part.CanQuery and not part.CanTouch and part.CastShadow,
			`Wrong visual flags: {part.Name}`
		)
		assert(part.Material.Name == object.material and part.MaterialVariant == "", `Wrong material: {part.Name}`)
		local color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		assert(
			math.abs(part.Color.R - color.R) + math.abs(part.Color.G - color.G) + math.abs(part.Color.B - color.B)
				< AXIS_EPSILON,
			`Wrong color: {part.Name}`
		)
		assert(
			part:GetAttribute(spec.contract.reactiveAttribute) == (object.material == "Neon"),
			`Wrong reactive flag: {part.Name}`
		)
		if mode == "standin" then
			assert(part:IsA("Part") and part:GetAttribute("StandIn") == true, "Invalid stand-in")
		else
			assert(part:IsA("MeshPart") and part:GetAttribute("StandIn") ~= true, "Invalid imported part")
			assert(part.MeshId ~= "", `No persistent MeshId on {part.Name}`)
		end
		local center, actualSize = partBounds(part, root.CFrame)
		assert((center - vec(object.bounds.center)).Magnitude <= FIT_LIMIT, `Centre mismatch: {part.Name}`)
		local sizeError = (actualSize - vec(object.bounds.size)).Magnitude
		if mode == "standin" then
			assert(sizeError <= FIT_LIMIT, `Size mismatch: {part.Name}`)
		elseif sizeError > FIT_LIMIT then
			-- Rotating a local bounding box can overestimate the vertex AABB
			-- in mesh-report.json, especially for tilted circular meshes.
			table.insert(
				report.warnings,
				`Bounds envelope differs from Blender vertex bounds: {part.Name}, delta={sizeError} studs (verify)`
			)
		end
	end
	for _, group in level.groups do
		local target = root.CFrame * pivotCF(group.pivot)
		for _, member in group.members do
			local part = parts[member.name]
			assert(part, `Missing animation member {member.name}`)
			assert(
				part:GetAttribute("AnimGroup") == group.name and part:GetAttribute("AnimRole") == member.role,
				"Wrong animation group/role"
			)
			assert(part:GetAttribute("AnimMotion") == group.motion, "Wrong motion metadata")
			local pivot = uniqueChild(part, "AnimPivot")
			assert(pivot and pivot:IsA("Attachment"), `Missing AnimPivot: {part.Name}`)
			assert(cfClose(part:GetPivot(), target) and cfClose(pivot.WorldCFrame, target), `Wrong pivot: {part.Name}`)
		end
	end
	local lightCount = 0
	for _, item in model:GetDescendants() do
		if item:IsA("Light") then
			lightCount += 1
			assert(item:IsA("PointLight") and item.Enabled and item.Brightness > 0 and item.Range > 0, "Invalid light")
			assert(item:IsDescendantOf(parts[level.light.part]), "Light on wrong part")
			local parent = item.Parent
			assert(parent and parent:IsA("Attachment"), "Light position Attachment missing")
			assert(
				(parent.WorldPosition - root.CFrame:PointToWorldSpace(vec(level.light.position))).Magnitude
					< AXIS_EPSILON,
				"Wrong light centre"
			)
		end
	end
	assert(lightCount == 1, "Expected exactly one PointLight")
	report.trianglesFromSpec = level.triangles
	report.animatableGroups = #level.groups
	for _, group in level.groups do
		table.insert(report.animationGroupNames, group.name)
	end
	report.orientationResidual = model:GetAttribute("OrientationResidual") :: number?
	report.orientationRMS = model:GetAttribute("OrientationRMS") :: number?
	report.mirrorResidual = model:GetAttribute("MirrorResidual") :: number?
	report.yawDegrees = model:GetAttribute("OrientationYawDegrees") :: number?
	table.insert(
		report.warnings,
		"Triangle count is Blender metadata; native mesh topology/appearance require Studio inspection (verify)"
	)
	if mode == "standin" then
		table.insert(report.warnings, "STANDIN: box geometry only; never art approval")
	end
	return report
end

local function levelFor(spec: Spec, name: string): LevelSpec?
	for _, level in spec.levels do
		if level.templateName == name then
			return level
		end
	end
	return nil
end

local function _validateLibrary(library: Folder, spec: Spec): { LevelReport }
	checkLibraryChildren(library, spec)
	local reports: { LevelReport } = {}
	for _, name in spec.contract.templateNames do
		table.insert(reports, validateTemplate(requiredModel(library, name), spec, levelFor(spec, name)))
	end
	return reports
end

local function _anchorFor(spec: Spec, legacy: Model): CFrame
	local root = requiredPart(legacy, "Root")
	local gameMap = legacy.Parent
	assert(gameMap, "Legacy generator has no parent")
	local anchor = uniqueChild(gameMap, spec.contract.visualAnchorName)
	if anchor then
		assert(anchor:IsA("BasePart"), "Existing visual anchor is not a BasePart")
		return anchor.CFrame
	end
	-- ShieldGenerator.configureGeneratorAnchors: legacy Root.CFrame, no bottom/half-size offset.
	return root.CFrame
end

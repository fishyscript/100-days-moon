--!strict
-- Edit this constant in the template, then regenerate. No Script instances are created.
local MODE: "import" | "standin" = "import"
local AMBIGUITY_EPSILON = 0.00001
local MIN_PART_SIZE = 0.001
local LIGHT_CONFIG = {
	Color = Color3.fromRGB(91, 242, 250),
	BaseBrightness = 1,
	BrightnessPerLevel = 0.25,
	BaseRange = 12,
	RangePerLevel = 2,
	Shadows = false,
}

-- __INSTALL_COMMON__

-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)

type Fit = { rotation: CFrame, translation: Vector3, yaw: number, rms: number, maximum: number, mirrored: boolean }
type Staged = { level: LevelSpec, model: Model, old: Model, source: Model? }
type Move = { item: Instance, parent: Instance?, name: string }

local function fitImport(parts: { [string]: BasePart }, level: LevelSpec): (Fit, Fit)
	local candidates: { Fit } = {}
	for _, mirror in { false, true } do
		for quarter = 0, 3 do
			local rotation = CFrame.Angles(0, quarter * math.pi * 0.5, 0)
			local translation = Vector3.zero
			for _, object in level.objects do
				local point = parts[object.name].CFrame.Position
				if mirror then
					point = Vector3.new(-point.X, point.Y, point.Z)
				end
				translation += vec(object.bounds.center) - rotation:VectorToWorldSpace(point)
			end
			translation /= #level.objects
			local squared, maximum = 0, 0
			for _, object in level.objects do
				local point = parts[object.name].CFrame.Position
				if mirror then
					point = Vector3.new(-point.X, point.Y, point.Z)
				end
				local errorMagnitude = (rotation:VectorToWorldSpace(point) + translation - vec(object.bounds.center)).Magnitude
				squared += errorMagnitude * errorMagnitude
				maximum = math.max(maximum, errorMagnitude)
			end
			table.insert(candidates, {
				rotation = rotation,
				translation = translation,
				yaw = quarter * 90,
				rms = math.sqrt(squared / #level.objects),
				maximum = maximum,
				mirrored = mirror,
			})
		end
	end
	table.sort(candidates, function(a: Fit, b: Fit): boolean
		return a.rms < b.rms
	end)
	local best = candidates[1]
	local mirrorBest: Fit? = nil
	for _, candidate in candidates do
		if candidate.mirrored then
			mirrorBest = candidate
			break
		end
	end
	assert(mirrorBest, "No mirror candidate")
	print(
		`MK{level.level}: best yaw={best.yaw}, mirrored={best.mirrored}, RMS={best.rms}, max={best.maximum}; mirror RMS={mirrorBest.rms}`
	)
	assert(
		not best.mirrored,
		"Mirrored import detected; reimport with correct axes. Mesh reflection cannot be repaired with CFrame."
	)
	assert(
		best.maximum <= FIT_LIMIT,
		`MK{level.level}: orientation residual {best.maximum} > {FIT_LIMIT} studs; check units/axes/names`
	)
	assert(
		candidates[2].rms - best.rms > AMBIGUITY_EPSILON,
		"Ambiguous orientation/mirror fit; named centres do not distinguish the candidates"
	)
	return best, mirrorBest
end

local function configurePart(part: BasePart, object: ObjectSpec): ()
	part.Name = object.name
	part.Archivable = true
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.CastShadow = true
	local material: Enum.Material? = nil
	for _, candidate in Enum.Material:GetEnumItems() do
		if candidate.Name == object.material then
			material = candidate :: Enum.Material
			break
		end
	end
	assert(material, `Unknown Roblox material {object.material}`)
	part.Material = material
	part.MaterialVariant = ""
	part.Color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
	part.Transparency, part.Reflectance = 0, 0
	part:SetAttribute(spec.contract.reactiveAttribute, object.material == "Neon")
	part:SetAttribute("StandIn", if MODE == "standin" then true else nil)
	part.PivotOffset = CFrame.identity
end

local function buildModel(level: LevelSpec, source: Model?, model: Model): ()
	model.Name = level.templateName
	model.Archivable = true
	local imported: { [string]: BasePart } = {}
	local transform = CFrame.identity
	local residual, rms, mirrorResidual, yaw = 0, 0, 0, 0
	if source then
		imported = partsByName(source, spec.contract.rootName)
		local count = 0
		for name, part in imported do
			assert(part:IsA("MeshPart") and part.Archivable, `Expected Archivable MeshPart: {name}`)
			assert(part.MeshId ~= "", `MeshId missing: {name}; use the native importer`)
			count += 1
		end
		assert(count == #level.objects, `MK{level.level}: wrong part count; do not merge meshes`)
		for _, object in level.objects do
			assert(imported[object.name], `MK{level.level}: missing exact object name {object.name}`)
		end
		for _, descendant in source:GetDescendants() do
			assert(
				not descendant:IsA("BasePart") or descendant.Name ~= spec.contract.rootName,
				"Unexpected imported GeneratorRoot"
			)
		end
		local fit, mirror = fitImport(imported, level)
		transform = CFrame.new(fit.translation) * fit.rotation
		residual, rms, mirrorResidual, yaw = fit.maximum, fit.rms, mirror.rms, fit.yaw
	end
	local root = Instance.new("Part")
	root.Name = spec.contract.rootName
	root.Size = Vector3.one * ROOT_SIZE
	root.CFrame, root.PivotOffset = CFrame.identity, CFrame.identity
	root.Transparency, root.CastShadow = 1, false
	root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch = true, false, false, false
	root.Parent = model
	model.PrimaryPart = root
	local parts: { [string]: BasePart } = {}
	for _, object in level.objects do
		local part: BasePart
		if source then
			local original = imported[object.name]
			part = original:Clone()
			-- Keep mesh geometry, discard imported textures, joints, nested art and effects.
			-- Every named mesh is cloned separately and flattened into the template.
			part:ClearAllChildren()
			assert(part:IsA("MeshPart"), "Clone is not MeshPart")
			part.TextureID = ""
			part.CFrame = transform * original.CFrame
		else
			part = Instance.new("Part")
			local size = vec(object.bounds.size)
			assert(math.min(size.X, size.Y, size.Z) >= MIN_PART_SIZE, `Standin too thin: {object.name}`)
			part.Size = size
			part.CFrame = CFrame.new(vec(object.bounds.center))
		end
		part.Parent = model
		configurePart(part, object)
		parts[object.name] = part
	end
	for _, group in level.groups do
		local pivot = pivotCF(group.pivot)
		for _, member in group.members do
			local part = parts[member.name]
			part:SetAttribute("AnimRole", member.role)
			part:SetAttribute("AnimGroup", group.name)
			part:SetAttribute("AnimMotion", group.motion)
			part.PivotOffset = part.CFrame:ToObjectSpace(pivot)
			local attachment = Instance.new("Attachment")
			attachment.Name, attachment.CFrame = "AnimPivot", part.PivotOffset
			attachment.Parent = part
		end
	end
	local core = parts[level.light.part]
	local lightPosition = Instance.new("Attachment")
	lightPosition.Name = "CoreLightPosition"
	lightPosition.CFrame = core.CFrame:ToObjectSpace(CFrame.new(vec(level.light.position)))
	lightPosition.Parent = core
	local light = Instance.new("PointLight")
	light.Name, light.Color = "GeneratorCoreLight", LIGHT_CONFIG.Color
	light.Brightness = LIGHT_CONFIG.BaseBrightness + (level.level - 1) * LIGHT_CONFIG.BrightnessPerLevel
	light.Range = LIGHT_CONFIG.BaseRange + (level.level - 1) * LIGHT_CONFIG.RangePerLevel
	light.Shadows, light.Enabled = LIGHT_CONFIG.Shadows, true
	light.Parent = lightPosition
	model:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
	model:SetAttribute("AssetName", level.templateName)
	model:SetAttribute("UpgradeLevel", level.level)
	model:SetAttribute("SourceFBX", level.sourceFBX)
	model:SetAttribute("BlenderSourceOfTruth", true)
	model:SetAttribute("FrontAxis", "-Z")
	model:SetAttribute("StudioSetupVersion", 3)
	model:SetAttribute("InstallMode", MODE)
	model:SetAttribute("InstalledAt", os.time())
	model:SetAttribute("InstallSpecId", spec.specId)
	model:SetAttribute("InstallLevelSpecId", level.levelSpecId)
	model:SetAttribute("OrientationResidual", residual)
	model:SetAttribute("OrientationRMS", rms)
	model:SetAttribute("MirrorResidual", mirrorResidual)
	model:SetAttribute("OrientationYawDegrees", yaw)
	validateTemplate(model, spec, level)
end

local library = libraryFor(spec)
checkLibraryChildren(library, spec)
local backup = backupFor()
if backup then
	assert(owned(backup), "Existing backup belongs to another tool; refusing to overwrite")
end
local staged: { Staged } = {}
local skipped: { string } = {}
for _, missing in spec.missingLevels do
	table.insert(skipped, `MK{missing.level}: metadata unavailable; old template retained ({missing.reason})`)
end
local gameMap = uniqueChild(Workspace, "GameMap")
assert(gameMap, "Workspace.GameMap missing")
local legacy = requiredModel(gameMap, "Generator")
local legacyRoot = requiredPart(legacy, "Root")
local protected: { Instance } = { legacyRoot }
for _, name in { "FuelIntake", "Collision", "CoreLightAnchor" } do
	local item = uniqueChild(legacy, name)
	assert(item, `Legacy {name} missing`)
	table.insert(protected, item)
end
local rootBefore = legacyRoot.CFrame
local oldVisual = requiredModel(legacy, "Visual")
local newVisual: Model? = nil
local visualTarget = _anchorFor(spec, legacy)

local function checkBackupSlot(old: Model, name: string): ()
	local saved = if backup then uniqueChild(backup, name) else nil
	if saved then
		assert(
			saved:IsA("Model") and not owned(saved) and owned(old),
			`Backup {name} already exists but current model is not our installation`
		)
	else
		assert(not owned(old), `Original backup missing for installed {name}; refusing to erase recovery history`)
	end
end

-- Preflight/staging is detached: a failed import cannot alter originals or consume imports.
local built, buildError = pcall(function(): boolean
	for _, level in spec.levels do
		local source: Model? = nil
		if MODE == "import" then
			local item = uniqueChild(Workspace, level.importModelName)
			if not item then
				table.insert(skipped, `MK{level.level}: native import missing; old template retained`)
				continue
			end
			assert(item:IsA("Model"), `Expected Workspace.{level.importModelName} Model`)
			source = item
		end
		local old = requiredModel(library, level.templateName)
		checkBackupSlot(old, level.templateName)
		local model = Instance.new("Model")
		table.insert(staged, { level = level, model = model, old = old, source = source })
		buildModel(level, source, model)
		if level.level == 1 then
			checkBackupSlot(oldVisual, "GameMapGeneratorVisual")
			newVisual = model:Clone()
			local visual = newVisual :: Model
			visual.Name = "Visual"
			visual:PivotTo(visualTarget)
			local root = requiredPart(visual, spec.contract.rootName)
			assert(cfClose(root.CFrame, visualTarget), "Preview origin failed to align")
			visual.PrimaryPart = nil
			root:Destroy()
			visual.WorldPivot = visualTarget
		end
		task.wait()
	end
	-- Validate the final prospective set, including untouched levels.
	for _, name in spec.contract.templateNames do
		local candidate = requiredModel(library, name)
		for _, entry in staged do
			if entry.level.templateName == name then
				candidate = entry.model
			end
		end
		validateTemplate(candidate, spec, levelFor(spec, name))
	end
	return true
end)
if not built then
	for _, entry in staged do
		entry.model:Destroy()
	end
	if newVisual then
		newVisual:Destroy()
	end
	error(`Preflight failed; place unchanged: {tostring(buildError)}`, 0)
end
if #staged == 0 then
	local report = { status = "NO CHANGES", skipped = skipped, levels = _validateLibrary(library, spec) }
	print(HttpService:JSONEncode(report))
	return report
end

local moves: { Move } = {}
local created: { Instance } = {}
local discarded: { Instance } = {}
local function move(item: Instance, parent: Instance?, name: string): ()
	table.insert(moves, { item = item, parent = item.Parent, name = item.Name })
	item.Name, item.Parent = name, parent
end

local reports: { LevelReport } = {}
-- No yields while originals are outside the library. Roll back all recorded moves on failure.
local committed, commitError = pcall(function(): boolean
	if backup == nil then
		local parent = uniqueChild(ServerStorage, "ModelBackups")
		if parent == nil then
			local folder = Instance.new("Folder")
			folder.Name = "ModelBackups"
			table.insert(created, folder)
			folder.Parent = ServerStorage
			parent = folder
		end
		assert(parent and parent:IsA("Folder"), "ModelBackups must be Folder")
		local folder = Instance.new("Folder")
		folder.Name = BACKUP_NAME
		folder:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
		table.insert(created, folder)
		folder.Parent = parent
		backup = folder
	end
	local destination = backup :: Folder
	for _, entry in staged do
		if owned(entry.old) then
			move(entry.old, nil, entry.old.Name)
			table.insert(discarded, entry.old)
		else
			assert(uniqueChild(destination, entry.old.Name) == nil, "Backup collision during commit")
			move(entry.old, destination, entry.old.Name)
		end
		move(entry.model, library, entry.level.templateName)
	end
	if newVisual then
		if owned(oldVisual) then
			move(oldVisual, nil, oldVisual.Name)
			table.insert(discarded, oldVisual)
		else
			assert(uniqueChild(destination, "GameMapGeneratorVisual") == nil, "Visual backup collision")
			move(oldVisual, destination, "GameMapGeneratorVisual")
		end
		move(newVisual, legacy, "Visual")
	end
	reports = _validateLibrary(library, spec)
	assert(cfClose(legacyRoot.CFrame, rootBefore), "Legacy root moved")
	for _, item in protected do
		assert(item.Parent == legacy, `Protected legacy child changed: {item.Name}`)
	end
	return true
end)
if not committed then
	for index = #moves, 1, -1 do
		local entry = moves[index]
		entry.item.Name, entry.item.Parent = entry.name, entry.parent
	end
	for _, entry in staged do
		entry.model:Destroy()
	end
	if newVisual then
		newVisual:Destroy()
	end
	for index = #created, 1, -1 do
		created[index]:Destroy()
	end
	error(`Install rolled back: {tostring(commitError)}`, 0)
end
for _, item in discarded do
	item:Destroy()
end
for _, entry in staged do
	if entry.source then
		entry.source:Destroy()
	end
end
local result = {
	status = "INSTALLED",
	mode = MODE,
	replacedLevels = #staged,
	backup = (backup :: Folder):GetFullName(),
	skipped = skipped,
	levels = reports,
	warnings = {
		"Save/reopen persistence, visual appearance, power gating and mobile playtest still require Studio verification (verify).",
	},
}
print(HttpService:JSONEncode(result))
return result

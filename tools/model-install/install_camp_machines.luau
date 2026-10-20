--!strict
-- Change MODE here, then rebuild. No scripts are inserted into the place.
local MODE: "import" | "standin" = "import"
local MIN_PART_SIZE = 0.001
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local area, map = areaFor(spec)
local camera = cameraFor(spec, map)
local generatorRoot = requiredPart(requiredModel(map, "Generator"), "Root")
local backup = backupFor()
local staging = Instance.new("Folder")
staging.Name = "DetachedCampStaging"
type Staged = {
	machine: MachineSpec, model: Model, old: Model, source: Model?, frame: CFrame,
	record: Folder, fresh: boolean, prompts: { PromptMove }, oldBox: BoxReport,
}
local staged: { Staged } = {}
local skipped: { string } = {}

local function newMarker(parent: Instance, name: string, position: Triple, size: Triple, collision: boolean): Part
	local part = Instance.new("Part")
	part.Name, part.Size, part.CFrame = name, vec(size), CFrame.new(vec(position))
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, collision, collision, false
	part.Transparency, part.CastShadow = 1, false
	part.Parent = parent
	return part
end

local function addReference(parent: Instance, name: string, value: Instance): ()
	local item = Instance.new("ObjectValue")
	item.Name, item.Value, item.Parent = name, value, parent
end

local function addFrame(parent: Instance, name: string, value: CFrame): ()
	local item = Instance.new("CFrameValue")
	item.Name, item.Value, item.Parent = name, value, parent
end

local function buildModel(machine: MachineSpec, source: Model?, model: Model): ()
	local imported: { [string]: BasePart } = {}
	local transform = CFrame.identity
	if source then
		-- Scale only a detached clone: failed staging leaves native imports untouched.
		assert(source.Archivable, "Import model must be Archivable")
		for _, item in source:GetDescendants() do
			assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in import")
			assert(item.Archivable, `Non-Archivable import descendant {item.Name}`)
		end
		local copy = source:Clone()
		copy.Parent = staging
		local count = 0
		for _, item in copy:GetDescendants() do
			if item:IsA("BasePart") then
				assert(item:IsA("MeshPart") and item.MeshId ~= "" and not imported[item.Name], "Expected uniquely named uploaded MeshParts")
				imported[item.Name] = item
				count += 1
			end
		end
		assert(count == #machine.objects, "Wrong imported object count; preserve object names, do not merge")
		for _, object in machine.objects do assert(imported[object.name], `Missing imported object {object.name}`) end
		normalizeImportScale(copy, machine.bounds.size, machine.importModelName)
		local fit = fitImport(imported, machine.objects, machine.importModelName)
		transform = CFrame.new(fit.translation) * fit.rotation
	end
	model.Name = machine.name
	local root = newMarker(model, "Root", machine.root, { ROOT_SIZE, ROOT_SIZE, ROOT_SIZE }, false)
	root.PivotOffset = CFrame.new(-vec(machine.root))
	model.PrimaryPart = root
	local parts: { [string]: BasePart } = {}
	local hopper: Folder? = nil
	if machine.kind == "grinder" then
		hopper = Instance.new("Folder")
		hopper.Name, hopper.Parent = spec.contract.grinder.hopper, model
	end
	for _, object in machine.objects do
		local part: BasePart
		if source then
			part = imported[object.name]:Clone()
			part:ClearAllChildren()
			assert(part:IsA("MeshPart"), "Expected MeshPart clone")
			part.TextureID = ""
			part.CFrame = transform * imported[object.name].CFrame
		else
			part = Instance.new("Part")
			part.Size = vec(object.bounds.size)
			assert(math.min(part.Size.X, part.Size.Y, part.Size.Z) >= MIN_PART_SIZE, "Stand-in too thin")
			part.CFrame = CFrame.new(vec(object.bounds.center))
		end
		for key in part:GetAttributes() do part:SetAttribute(key, nil) end
		part.Name, part.Archivable = object.name, true
		part.PivotOffset = CFrame.identity
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
		part.CastShadow, part.Transparency, part.Reflectance = true, 0, 0
		part.MaterialVariant = ""
		local material: Enum.Material? = nil
		for _, value in Enum.Material:GetEnumItems() do
			if value.Name == object.material then material = value :: Enum.Material end
		end
		assert(material, `Unknown material {object.material}`)
		part.Material = material
		part.Color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		part:SetAttribute("StandIn", if MODE == "standin" then true else nil)
		part.Parent = if hopper and object.name == machine.requiredArt then hopper else model
		parts[object.name] = part
	end
	local arm = spec.contract.arm
	for _, group in machine.groups do
		for _, name in group.members do
			local part = parts[name]
			part:SetAttribute(arm.GROUP_ATTRIBUTE, group.name)
			part:SetAttribute(arm.PARENT_ATTRIBUTE, group.parent)
			part:SetAttribute(arm.KIND_ATTRIBUTE, group.kind)
			part:SetAttribute(arm.AXIS_ATTRIBUTE, vec(group.axis))
			part:SetAttribute(arm.CRAFT_VALUE_ATTRIBUTE, group.craft)
			part:SetAttribute(arm.MIN_ATTRIBUTE, group.min)
			part:SetAttribute(arm.MAX_ATTRIBUTE, group.max)
			part.PivotOffset = part.CFrame:ToObjectSpace(pivotCF(group.pivot))
			local pivot = Instance.new("Attachment")
			pivot.Name, pivot.CFrame, pivot.Parent = arm.PIVOT_ATTACHMENT_NAME, part.PivotOffset, part
		end
	end
	for name, box in machine.boxes do newMarker(model, name, box.center, box.size, false) end
	local collision = Instance.new("Folder")
	collision.Name = if machine.kind == "fabricator" then spec.contract.collision else spec.contract.grinder.collision
	collision.Parent = model
	for _, box in machine.collisions do newMarker(collision, box.name, box.center, box.size, true) end
	local host: BasePart = root
	if machine.kind == "fabricator" then
		host = newMarker(model, spec.contract.console, machine.prompt, { ROOT_SIZE, ROOT_SIZE, ROOT_SIZE }, false)
	end
	local attachment = Instance.new("Attachment")
	attachment.Name, attachment.CFrame = "MachinePrompt", host.CFrame:ToObjectSpace(CFrame.new(vec(machine.prompt)))
	attachment.Parent = host
	model:SetAttribute("AssetName", machine.name)
	model:SetAttribute("SourceFBX", machine.sourceFBX)
	model:SetAttribute("BlenderSourceOfTruth", true)
	model:SetAttribute("FrontAxis", "-Z")
	model:SetAttribute("StudioSetupVersion", 3)
	model:SetAttribute("InstallMode", MODE)
	model:SetAttribute("InstalledAt", os.time())
	model:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
end

local built, buildError = pcall(function(): ()
	for _, machine in spec.machines do
		local old = requiredModel(area, machine.name)
		local source: Model? = nil
		if MODE == "import" then
			local item = uniqueChild(Workspace, machine.importModelName)
			if not item then
				table.insert(skipped, `{machine.name}: native import missing; current model retained`)
				continue
			end
			assert(item:IsA("Model"), "Native import must be a Model")
			source = item
		end
		local saved = if backup then uniqueChild(backup, machine.name) else nil
		local frame: CFrame
		local record: Folder
		local prompts: { PromptMove } = {}
		if saved then
			local recovery = recoveryFor(backup :: Folder, machine, old)
			frame, record, prompts = recovery.frame, recovery.record, recovery.prompts
			if machine.kind == "fabricator" then assert(recovery.camera == camera, "Camera identity changed") end
		else
			assert(not owned(old), "Original backup missing; refusing to erase recovery history")
			frame = footprint(old)
			record = Instance.new("Folder")
			record.Name, record.Parent = machine.name, staging
			record:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
			addReference(record, "Original", old)
			addFrame(record, "Placement", frame)
			local promptRecords = Instance.new("Folder")
			promptRecords.Name, promptRecords.Parent = "Prompts", record
			for index, prompt in promptsIn(old) do
				local parent = prompt.Parent
				assert(parent, "Detached prompt")
				table.insert(prompts, { prompt = prompt, parent = parent })
				local entry = Instance.new("Folder")
				entry.Name, entry.Parent = tostring(index), promptRecords
				addReference(entry, "Prompt", prompt)
				addReference(entry, "Parent", parent)
			end
			if machine.kind == "fabricator" then
				assert(camera:GetAttribute(CAMERA_ATTRIBUTE) == nil, "Unowned camera recovery attribute already present")
				addReference(record, "Camera", camera)
				addFrame(record, "CameraBefore", camera.CFrame)
			end
		end
		if machine.kind == "fabricator" then
			local console = uniqueChild(old, spec.contract.console)
			assert(console and #prompts == 1 and prompts[1].prompt:IsDescendantOf(console),
				"Fabricator requires exactly one existing prompt under Console; resolve ambiguity before installation")
		end
		local model = Instance.new("Model")
		model.Parent = staging
		buildModel(machine, source, model)
		model:PivotTo(frame)
		validateMachine(model, spec, machine)
		checkReserve(model, generatorRoot.Position, spec.contract.reserveRadius)
		if machine.camera then
			local probe = camera:Clone()
			probe.Parent = staging
			probe.CFrame = frame * pivotCF(machine.camera)
			local container = Instance.new("Model")
			container.Parent = staging
			probe.Parent = container
			checkReserve(container, generatorRoot.Position, spec.contract.reserveRadius)
			container:Destroy()
		end
		table.insert(staged, { machine = machine, model = model, old = old, source = source, frame = frame,
			record = record, fresh = saved == nil, prompts = prompts, oldBox = boxReport(old) })
	end
end)
if not built then
	staging:Destroy()
	error(`Preflight failed; originals and imports unchanged: {tostring(buildError)}`, 0)
end
if #staged == 0 then
	staging:Destroy()
	return { status = "NO CHANGES", skipped = skipped }
end

local journal: { Undo } = {}
local created: { Instance } = {}
local reports: { MachineReport } = {}
local function folder(parent: Instance, name: string): Folder
	local result = Instance.new("Folder")
	result.Name = name
	table.insert(created, result)
	result.Parent = parent
	return result
end
-- No yield during commit. Original instances and prompt identities survive restoration.
local committed, commitError = pcall(function(): ()
	if not backup then
		local parent = uniqueChild(ServerStorage, "ModelBackups")
		if not parent then parent = folder(ServerStorage, "ModelBackups") end
		assert(parent:IsA("Folder"), "ModelBackups must be Folder")
		backup = folder(parent, BACKUP_NAME)
		backup:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
	end
	local destination = backup :: Folder
	local records = uniqueChild(destination, "Records")
	if not records then records = folder(destination, "Records") end
	assert(records:IsA("Folder"), "Recovery Records must be Folder")
	for _, entry in staged do
		if entry.fresh then
			assert(not uniqueChild(destination, entry.machine.name) and not uniqueChild(records, entry.machine.name), "Recovery slot occupied")
			move(journal, entry.record, records)
			move(journal, entry.old, destination)
		else
			move(journal, entry.old, staging)
		end
		move(journal, entry.model, area)
		local attachment = promptAttachment(entry.model, spec, entry.machine)
		for _, prompt in entry.prompts do move(journal, prompt.prompt, attachment) end
		if entry.machine.camera then
			setCamera(journal, camera, entry.frame * pivotCF(entry.machine.camera), savedFrame(entry.record, "CameraBefore"))
		end
		table.insert(reports, validateMachine(entry.model, spec, entry.machine))
		recoveryFor(destination, entry.machine, entry.model)
		assert(requiredModel(area, entry.machine.name) == entry.model, "Installation identity mismatch")
	end
end)
if not committed then
	rollback(journal)
	for index = #created, 1, -1 do created[index]:Destroy() end
	staging:Destroy()
	error(`Install rolled back: {tostring(commitError)}`, 0)
end
for _, entry in staged do
	print(HttpService:JSONEncode({ name = entry.machine.name, oldBoundingBox = entry.oldBox, newBoundingBox = boxReport(entry.model) }))
	if entry.source then entry.source:Destroy() end
end
staging:Destroy()
local result = { status = "INSTALLED", mode = MODE, machines = reports, skipped = skipped,
	warnings = { "Save/reopen, native import axes, crafting, animation, intake and device acceptance remain (verify)." } }
print(HttpService:JSONEncode(result))
return result

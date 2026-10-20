--!strict
-- Build-time include; generated commands are the runnable entry points.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local INSTALLER = "CampMachines_2026_10_20_v3"
local OWNER_ATTRIBUTE = "CampMachineInstaller"
local BACKUP_NAME = "CampMachines_Pre2026_10_20"
local CAMERA_ATTRIBUTE = "CampMachineOriginalCFrame"
local ROOT_SIZE = 0.1
local FIT_LIMIT = 0.05
-- __MODEL_COMMON__

type GroupSpec = {
	name: string, parent: string, kind: string, axis: Triple,
	craft: number, min: number, max: number, pivot: PivotSpec, members: { string },
}
type MachineSpec = {
	name: string, kind: string, importModelName: string, sourceFBX: string, machineSpecId: string,
	objects: { ObjectSpec }, groups: { GroupSpec }, bounds: Bounds, triangles: number,
	requiredArt: string, boxes: { [string]: Bounds }, collisions: { Bounds & { name: string } },
	root: Triple, prompt: Triple, camera: PivotSpec?, warnings: { string },
}
type Spec = {
	schemaVersion: number, placeId: number, specId: string, machines: { MachineSpec },
	contract: {
		map: string, area: string, fabricator: string, console: string, collision: string,
		buildPlate: string, cameras: string, cameraMarker: string, legacyCameraMarker: string,
		playerMarker: string, hover: string, reserveRadius: number,
		grinder: { model: string, hitbox: string, collision: string, hopper: string, floor: string, sound: string },
		arm: { [string]: string },
	},
}
type BoxReport = { frame: { number }, size: Triple }
type MachineReport = {
	name: string, boundingBox: BoxReport, artBounds: Triple,
	parts: number, groups: number, trianglesFromSpec: number, warnings: { string },
}
type PromptMove = { prompt: ProximityPrompt, parent: Instance }
type Recovery = {
	record: Folder, saved: Model, frame: CFrame, prompts: { PromptMove },
	camera: BasePart?, cameraFrame: CFrame?,
}

local function owned(item: Instance): boolean
	return item:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")
	assert(spec.schemaVersion == 3 and #spec.machines == 2, "Wrong camp spec")
	assert(spec.machines[1].name == spec.contract.fabricator and spec.machines[1].kind == "fabricator", "Wrong fabricator")
	assert(spec.machines[2].name == spec.contract.grinder.model and spec.machines[2].kind == "grinder", "Wrong grinder")
end

local function areaFor(spec: Spec): (Instance, Instance)
	local map = uniqueChild(Workspace, spec.contract.map)
	assert(map, "Missing GameMap")
	local area = uniqueChild(map, spec.contract.area)
	assert(area and area:IsA("Folder"), "Missing CraftArea Folder")
	return area, map
end

local function cameraFor(spec: Spec, map: Instance): BasePart
	local cameras = uniqueChild(map, spec.contract.cameras)
	assert(cameras, "Missing Cams")
	return requiredPart(cameras, spec.contract.cameraMarker)
end

local function backupFor(): Folder?
	local parent = uniqueChild(ServerStorage, "ModelBackups")
	if not parent then return nil end
	assert(parent:IsA("Folder"), "ModelBackups must be Folder")
	local backup = uniqueChild(parent, BACKUP_NAME)
	if not backup then return nil end
	assert(backup:IsA("Folder") and owned(backup), "Foreign camp backup; refusing changes")
	return backup
end

local function reference(parent: Instance, name: string): Instance
	local value = uniqueChild(parent, name)
	assert(value and value:IsA("ObjectValue") and value.Value, `Missing recovery reference {name}`)
	return value.Value
end

local function savedFrame(parent: Instance, name: string): CFrame
	local value = uniqueChild(parent, name)
	assert(value and value:IsA("CFrameValue"), `Missing recovery frame {name}`)
	return value.Value
end

local function promptsIn(model: Instance): { ProximityPrompt }
	local prompts: { ProximityPrompt } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("ProximityPrompt") then table.insert(prompts, item) end
	end
	return prompts
end

local function recoveryFor(backup: Folder, machine: MachineSpec, current: Model): Recovery
	local saved = requiredModel(backup, machine.name)
	assert(not owned(saved) and owned(current), "Backup/current ownership conflict")
	local records = uniqueChild(backup, "Records")
	assert(records and records:IsA("Folder"), "Missing recovery records")
	local record = uniqueChild(records, machine.name)
	assert(record and record:IsA("Folder") and owned(record), "Missing owned recovery record")
	assert(reference(record, "Original") == saved, "Original identity changed")
	local promptRecords = uniqueChild(record, "Prompts")
	assert(promptRecords and promptRecords:IsA("Folder"), "Missing prompt records")
	local moves: { PromptMove } = {}
	local seen: { [Instance]: boolean } = {}
	for _, entry in promptRecords:GetChildren() do
		assert(entry:IsA("Folder"), "Invalid prompt record")
		local prompt, parent = reference(entry, "Prompt"), reference(entry, "Parent")
		assert(prompt:IsA("ProximityPrompt") and prompt:IsDescendantOf(current), "Original prompt missing from installation")
		assert(parent == saved or parent:IsDescendantOf(saved), "Original prompt parent missing from backup")
		assert(not seen[prompt], "Duplicate prompt recovery reference")
		seen[prompt] = true
		table.insert(moves, { prompt = prompt, parent = parent })
	end
	assert(#promptsIn(current) == #moves, "Unrecorded prompts in installation; refusing to discard")
	local camera: BasePart? = nil
	local cameraFrame: CFrame? = nil
	if machine.kind == "fabricator" then
		local item = reference(record, "Camera")
		assert(item:IsA("BasePart"), "Invalid camera reference")
		camera, cameraFrame = item, savedFrame(record, "CameraBefore")
		local attribute = item:GetAttribute(CAMERA_ATTRIBUTE)
		assert(typeof(attribute) == "CFrame" and cfClose(attribute, cameraFrame), "Camera recovery attribute changed")
	end
	return { record = record, saved = saved, frame = savedFrame(record, "Placement"),
		prompts = moves, camera = camera, cameraFrame = cameraFrame }
end

local function originFrame(model: Model, machine: MachineSpec): CFrame
	return requiredPart(model, "Root").CFrame * CFrame.new(-vec(machine.root))
end

local function boxReport(model: Model): BoxReport
	local frame, size = model:GetBoundingBox()
	return { frame = { frame:GetComponents() }, size = xyz(size) }
end

local function footprint(old: Model): CFrame
	assert(old:GetAttribute("FrontAxis") == "-Z", `Missing FrontAxis=-Z on {old.Name}`)
	local frame, size = old:GetBoundingBox()
	local pivot = old:GetPivot()
	assert((pivot.UpVector - Vector3.yAxis).Magnitude < AXIS_EPSILON, "Old model must be upright")
	assert((frame.UpVector - Vector3.yAxis).Magnitude < AXIS_EPSILON, "Old bounding box must be upright")
	local position = Vector3.new(frame.Position.X, frame.Position.Y - size.Y * 0.5, frame.Position.Z)
	return CFrame.new(position) * pivot.Rotation
end

local function checkReserve(model: Model, center: Vector3, radius: number): ()
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			assert(item.Anchored, `Unanchored {item:GetFullName()}`)
			local position, size = partBounds(item, CFrame.identity)
			local delta = Vector3.new(position.X - center.X, 0, position.Z - center.Z)
			local extent = Vector3.new(size.X, 0, size.Z) * 0.5
			assert(delta.Magnitude + extent.Magnitude <= radius + 0.00001,
				`{item.Name}: outside {radius}-stud camp reserve`)
		end
	end
end

local function artParts(model: Model, machine: MachineSpec): { [string]: BasePart }
	local parts: { [string]: BasePart } = {}
	for _, object in machine.objects do
		local found: BasePart? = nil
		for _, item in model:GetDescendants() do
			if item.Name == object.name then
				assert(item:IsA("BasePart") and not found, `Missing/duplicate art {object.name}`)
				found = item
			end
		end
		assert(found, `Missing art {object.name}`)
		parts[object.name] = found
	end
	return parts
end

local function promptAttachment(model: Model, spec: Spec, machine: MachineSpec): Attachment
	local host = if machine.kind == "fabricator" then requiredPart(model, spec.contract.console) else requiredPart(model, "Root")
	local attachment = uniqueChild(host, "MachinePrompt")
	assert(attachment and attachment:IsA("Attachment"), "Missing prompt Attachment")
	return attachment
end

local function validateMachine(model: Model, spec: Spec, machine: MachineSpec): MachineReport
	assert(owned(model) and model.Archivable, "Not an owned Archivable installation")
	local frame = originFrame(model, machine)
	local root = requiredPart(model, "Root")
	assert(model.PrimaryPart == root and cfClose(model:GetPivot(), frame), "Wrong root/pivot")
	local mode = model:GetAttribute("InstallMode")
	assert(mode == "import" or mode == "standin", "Invalid mode")
	assert(model:GetAttribute("AssetName") == machine.name and model:GetAttribute("SourceFBX") == machine.sourceFBX, "Wrong source")
	assert(model:GetAttribute("BlenderSourceOfTruth") == true and model:GetAttribute("StudioSetupVersion") == 3
		and model:GetAttribute("FrontAxis") == "-Z" and typeof(model:GetAttribute("InstalledAt")) == "number", "Wrong metadata")
	assert(#(function(): { string }
		local names: { string } = {}
		for name in model:GetAttributes() do table.insert(names, name) end
		return names
	end)() == 8, "Unexpected model attributes")
	local allowed: { [Instance]: boolean } = {}
	local function marker(part: BasePart, target: CFrame, size: Vector3, collides: boolean): ()
		allowed[part] = true
		assert(cfClose(part.CFrame, target) and (part.Size - size).Magnitude < AXIS_EPSILON, `Wrong marker {part.Name}`)
		assert(part.Transparency == 1 and part.CanCollide == collides and part.CanQuery == collides
			and not part.CanTouch, `Wrong marker flags {part.Name}`)
	end
	marker(root, frame * CFrame.new(vec(machine.root)), Vector3.one * ROOT_SIZE, false)
	for name, box in machine.boxes do
		marker(requiredPart(model, name), frame * CFrame.new(vec(box.center)), vec(box.size), false)
	end
	local collisionName = if machine.kind == "fabricator" then spec.contract.collision else spec.contract.grinder.collision
	local collision = uniqueChild(model, collisionName)
	assert(collision and collision:IsA("Folder") and #collision:GetChildren() == #machine.collisions, "Wrong Collision container")
	for _, box in machine.collisions do
		marker(requiredPart(collision, box.name), frame * CFrame.new(vec(box.center)), vec(box.size), true)
	end
	if machine.kind == "fabricator" then
		marker(requiredPart(model, spec.contract.console), frame * CFrame.new(vec(machine.prompt)), Vector3.one * ROOT_SIZE, false)
	end
	local attachment = promptAttachment(model, spec, machine)
	assert((attachment.WorldPosition - frame:PointToWorldSpace(vec(machine.prompt))).Magnitude < AXIS_EPSILON, "Prompt misplaced")
	local parts = artParts(model, machine)
	local warnings = table.clone(machine.warnings)
	for _, object in machine.objects do
		local part = parts[object.name]
		allowed[part] = true
		local parent: Instance = model
		if machine.kind == "grinder" and object.name == machine.requiredArt then
			local hopper = uniqueChild(model, spec.contract.grinder.hopper)
			assert(hopper and hopper:IsA("Folder"), "Missing Hopper")
			parent = hopper
			assert(cfClose(part.CFrame.Rotation, frame.Rotation), "Hopper local -Z must face model front; re-export baked axes")
		elseif machine.kind == "fabricator" and object.name == machine.requiredArt then
			assert(cfClose(part.CFrame.Rotation, frame.Rotation), "Build plate axes must match model; re-export baked axes")
		end
		assert(part.Parent == parent and not part.CanCollide and not part.CanQuery and not part.CanTouch, "Wrong art hierarchy/flags")
		assert(part:GetAttribute("GeneratorPowerReactive") == nil, "Generator-only power attribute on camp art")
		assert(part.Material.Name == object.material and part.MaterialVariant == "", `Wrong material {part.Name}`)
		local color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		assert(math.abs(part.Color.R-color.R)+math.abs(part.Color.G-color.G)+math.abs(part.Color.B-color.B) < AXIS_EPSILON, "Wrong palette color")
		if mode == "standin" then
			assert(part:IsA("Part") and part:GetAttribute("StandIn") == true, "Wrong stand-in")
		else
			assert(part:IsA("MeshPart") and part.MeshId ~= "" and part.TextureID == "", "Invalid persistent mesh")
		end
		local center, size = partBounds(part, frame)
		assert((center-vec(object.bounds.center)).Magnitude <= FIT_LIMIT, `Art centre mismatch {part.Name}`)
		if (size-vec(object.bounds.size)).Magnitude > FIT_LIMIT then
			assert(mode == "import", `Stand-in size mismatch {part.Name}`)
			table.insert(warnings, `Imported Size-box envelope differs from vertex bounds: {part.Name} (verify)`)
		end
	end
	local arm = spec.contract.arm
	for _, group in machine.groups do
		for _, name in group.members do
			local part = parts[name]
			assert(part:GetAttribute(arm.GROUP_ATTRIBUTE) == group.name and part:GetAttribute(arm.PARENT_ATTRIBUTE) == group.parent
				and part:GetAttribute(arm.KIND_ATTRIBUTE) == group.kind, "Wrong rig strings")
			local axis = part:GetAttribute(arm.AXIS_ATTRIBUTE)
			assert(typeof(axis) == "Vector3" and (axis-vec(group.axis)).Magnitude < AXIS_EPSILON, "Wrong local rig axis")
			assert(part:GetAttribute(arm.CRAFT_VALUE_ATTRIBUTE) == group.craft
				and part:GetAttribute(arm.MIN_ATTRIBUTE) == group.min and part:GetAttribute(arm.MAX_ATTRIBUTE) == group.max, "Wrong rig values")
			local pivot = uniqueChild(part, arm.PIVOT_ATTACHMENT_NAME)
			assert(pivot and pivot:IsA("Attachment") and cfClose(pivot.WorldCFrame, frame * pivotCF(group.pivot))
				and cfClose(part:GetPivot(), pivot.WorldCFrame), "Wrong AnimPivot")
		end
	end
	local count = 0
	for _, item in model:GetDescendants() do
		assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in installed models")
		if item:IsA("BasePart") then
			assert(allowed[item] and item.Anchored, `Unexpected/unanchored part {item.Name}`)
			count += 1
		end
	end
	local _, size = artBounds(parts, frame)
	return { name = machine.name, boundingBox = boxReport(model), artBounds = xyz(size),
		parts = count, groups = #machine.groups, trianglesFromSpec = machine.triangles, warnings = warnings }
end

-- A shared journal for install and restore, including camera properties/attributes.
type Undo = () -> ()
local function move(journal: { Undo }, item: Instance, parent: Instance?): ()
	local before = item.Parent
	table.insert(journal, function(): () item.Parent = before end)
	item.Parent = parent
end

local function setCamera(journal: { Undo }, camera: BasePart, frame: CFrame, attribute: CFrame?): ()
	local before, oldAttribute = camera.CFrame, camera:GetAttribute(CAMERA_ATTRIBUTE)
	table.insert(journal, function(): ()
		camera.CFrame = before
		camera:SetAttribute(CAMERA_ATTRIBUTE, oldAttribute)
	end)
	camera:SetAttribute(CAMERA_ATTRIBUTE, attribute)
	camera.CFrame = frame
end

local function rollback(journal: { Undo }): ()
	for index = #journal, 1, -1 do journal[index]() end
end

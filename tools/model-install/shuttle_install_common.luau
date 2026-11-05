--!strict
-- Build-time include for the Selene 12 installer; generated commands are the runnable entry points.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local INSTALLER = "Shuttle_2026_10_31_v1"
local OWNER_ATTRIBUTE = "ShuttleInstaller"
local ROOT_SIZE = 0.1
local FIT_LIMIT = 0.05
-- __MODEL_COMMON__

type ShuttleObject = ObjectSpec & { part: string }
type ShuttleAttachment = { name: string, position: Triple, direction: Triple? }
type ShuttleSpec = {
	name: string,
	importModelName: string,
	sourceFBX: string,
	fbxExists: boolean,
	objects: { ShuttleObject },
	bounds: Bounds,
	triangles: number,
	hinge: Triple,
	attachments: { ShuttleAttachment },
	shuttleSpecId: string,
}
type Spec = {
	schemaVersion: number,
	placeId: number,
	specId: string,
	shuttle: ShuttleSpec,
	contract: { templatePath: { string }, templateName: string, partAttribute: string, rootName: string },
}
type ShuttleReport = { name: string, parts: number, attachments: number, mode: string }

local function owned(item: Instance): boolean
	return item:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")
	assert(spec.schemaVersion == 1 and spec.shuttle.name == spec.contract.templateName, "Wrong shuttle spec")
end

local function sharedFolder(): Instance
	local shared = uniqueChild(ReplicatedStorage, "Shared")
	assert(shared, "Missing ReplicatedStorage.Shared")
	return shared
end

-- Walks the template path, and creates what's missing only if `created` is given.
local function templateFolder(spec: Spec, created: { Instance }?): Instance?
	local current: Instance = sharedFolder()
	for _, name in spec.contract.templatePath do
		local nextFolder = uniqueChild(current, name)
		if not nextFolder then
			if not created then
				return nil
			end
			local made = Instance.new("Folder")
			made.Name = name
			table.insert(created, made)
			made.Parent = current
			nextFolder = made
		end
		assert(nextFolder and nextFolder:IsA("Folder"), `{name} must be a Folder`)
		current = nextFolder
	end
	return current
end

local function materialFor(name: string): Enum.Material
	for _, value in Enum.Material:GetEnumItems() do
		if value.Name == name then
			return value :: Enum.Material
		end
	end
	error(`Unknown material {name}`)
end

local function validateShuttle(model: Model, spec: Spec): ShuttleReport
	local shuttle, contract = spec.shuttle, spec.contract
	assert(owned(model) and model.Archivable and model.Name == shuttle.name, "Not an owned Archivable installation")
	local mode = model:GetAttribute("InstallMode")
	assert(mode == "import" or mode == "standin", "Invalid mode")
	local root = requiredPart(model, contract.rootName)
	assert(model.PrimaryPart == root and root.Transparency == 1, "Wrong Root")
	assert(root.Position.Magnitude < FIT_LIMIT, "Root must sit at the origin")
	for _, item in shuttle.attachments do
		local attachment = uniqueChild(root, item.name)
		assert(attachment and attachment:IsA("Attachment"), `Missing attachment {item.name}`)
		assert((attachment.WorldPosition - vec(item.position)).Magnitude < FIT_LIMIT, `{item.name} misplaced`)
	end
	local count = 0
	for _, item in model:GetDescendants() do
		assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in the template")
		if item:IsA("BasePart") then
			count += 1
			assert(item.Anchored, `Unanchored {item.Name}`)
			assert(not item.CanCollide and not item.CanQuery and not item.CanTouch, `Interactive part {item.Name}`)
		end
	end
	assert(count == #shuttle.objects + 1, `Wrong part count {count}`)
	for _, object in shuttle.objects do
		local part = requiredPart(model, object.name)
		assert(part:GetAttribute(contract.partAttribute) == object.part, `Wrong part group on {object.name}`)
		assert(part.Material == materialFor(object.material), `Wrong material on {object.name}`)
		assert(
			(part.Position - vec(object.bounds.center)).Magnitude < FIT_LIMIT,
			`{object.name} is out of place by {(part.Position - vec(object.bounds.center)).Magnitude}`
		)
	end
	return { name = shuttle.name, parts = count, attachments = #shuttle.attachments, mode = mode :: string }
end

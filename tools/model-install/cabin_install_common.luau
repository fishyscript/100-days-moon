--!strict
-- Build-time include for the Selene 12 cabin installer; generated commands are the runnable entry points.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local INSTALLER = "Cabin_2026_11_05_v1"
local OWNER_ATTRIBUTE = "CabinInstaller"
local ROOT_SIZE = 0.1
local FIT_LIMIT = 0.05
local DIRECTION_LIMIT = 0.001
local VALUE_LIMIT = 0.001
local SIZE_WARNING = 0.1
-- __MODEL_COMMON__

type CabinObject = ObjectSpec & { part: string, castShadow: boolean, transparency: number }
type CabinAttachment = { name: string, position: Triple, direction: Triple? }
type CabinSpec = {
	name: string,
	importModelName: string,
	sourceFBX: string,
	fbxExists: boolean,
	objects: { CabinObject },
	bounds: Bounds,
	triangles: number,
	attachments: { CabinAttachment },
	cabinSpecId: string,
}
type Contract = {
	templatePath: { string },
	templateName: string,
	windowPart: string,
	glassTransparency: number,
	lightAttachments: { string },
	rootName: string,
	partAttribute: string,
}
type Spec = { schemaVersion: number, placeId: number, specId: string, cabin: CabinSpec, contract: Contract }
type CabinReport = { name: string, parts: number, attachments: number, mode: string, warnings: { string } }
type CabinFit = { rotation: CFrame, translation: Vector3, yaw: number, rms: number, maximum: number }

local function owned(item: Instance): boolean
	return item:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")
	assert(spec.schemaVersion == 1 and spec.cabin.name == spec.contract.templateName, "Wrong cabin spec")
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

local function sameColor(color: Color3, rgb: Triple): boolean
	return math.round(color.R * 255) == rgb[1]
		and math.round(color.G * 255) == rgb[2]
		and math.round(color.B * 255) == rgb[3]
end

-- Every merged cabin mesh is centred on X = 0, so a mirrored candidate fits exactly as well as the
-- true one and the shared fitImport refuses it as ambiguous. Only proper yaws are tried here; a
-- mirrored upload couldn't be repaired with a CFrame anyway, and this is the shuttle's upload path.
local function fitCabin(parts: { [string]: BasePart }, objects: { CabinObject }, label: string): CabinFit
	local candidates: { CabinFit } = {}
	for quarter = 0, 3 do
		local rotation = CFrame.Angles(0, quarter * math.pi * 0.5, 0)
		local translation = Vector3.zero
		for _, object in objects do
			translation += vec(object.bounds.center) - rotation:VectorToWorldSpace(parts[object.name].Position)
		end
		translation /= #objects
		local squared, maximum = 0, 0
		for _, object in objects do
			local point = rotation:VectorToWorldSpace(parts[object.name].Position) + translation
			local miss = (point - vec(object.bounds.center)).Magnitude
			squared += miss * miss
			maximum = math.max(maximum, miss)
		end
		table.insert(candidates, {
			rotation = rotation,
			translation = translation,
			yaw = quarter * 90,
			rms = math.sqrt(squared / #objects),
			maximum = maximum,
		})
	end
	table.sort(candidates, function(a: CabinFit, b: CabinFit): boolean
		return a.rms < b.rms
	end)
	local best = candidates[1]
	print(`{label}: best yaw={best.yaw}, RMS={best.rms}, max={best.maximum}; next RMS={candidates[2].rms}`)
	assert(
		best.maximum <= FIT_LIMIT,
		`{label}: orientation residual {best.maximum} > {FIT_LIMIT} studs; check units/axes/names`
	)
	assert(candidates[2].rms - best.rms > AMBIGUITY_EPSILON, "Ambiguous yaw fit; named centres do not distinguish it")
	return best
end

local function validateCabin(model: Model, spec: Spec): CabinReport
	local cabin, contract = spec.cabin, spec.contract
	assert(owned(model) and model.Archivable and model.Name == cabin.name, "Not an owned Archivable installation")
	local mode = model:GetAttribute("InstallMode")
	assert(mode == "import" or mode == "standin", "Invalid mode")
	local root = requiredPart(model, contract.rootName)
	assert(model.PrimaryPart == root and root.Transparency == 1 and not root.CastShadow, "Wrong Root")
	assert(cfClose(root.CFrame, CFrame.identity), "Root must sit unrotated at the origin")
	assert(cfClose(root.PivotOffset, CFrame.identity), "Root's pivot must be untouched (Edit Pivot moves the room)")
	assert(#root:GetChildren() == #cabin.attachments, `Root must hold exactly the {#cabin.attachments} markers`)
	for _, item in cabin.attachments do
		local attachment = uniqueChild(root, item.name)
		assert(attachment and attachment:IsA("Attachment"), `Missing attachment {item.name}`)
		assert((attachment.WorldPosition - vec(item.position)).Magnitude < FIT_LIMIT, `{item.name} misplaced`)
		local direction = item.direction
		if direction then
			local miss = (attachment.WorldCFrame.LookVector - vec(direction)).Magnitude
			assert(miss < DIRECTION_LIMIT, `{item.name} faces the wrong way`)
		end
	end
	for _, name in contract.lightAttachments do
		assert(uniqueChild(root, name), `Missing light marker {name} from RUN_INTRO.CABIN.MODEL_LIGHTS`)
	end
	assert(#model:GetChildren() == #cabin.objects + 1, "The template holds only Root and the cabin parts")
	local count = 0
	for _, item in model:GetDescendants() do
		assert(item.Archivable, `{item:GetFullName()} is not Archivable, so the client clone would drop it`)
		assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in the template")
		assert(not item:IsA("Light"), "Lights come from RUN_INTRO.CABIN.MODEL_LIGHTS, not the template")
		if item:IsA("BasePart") then
			count += 1
			assert(item.Anchored, `Unanchored {item.Name}`)
			assert(not item.CanCollide and not item.CanQuery and not item.CanTouch, `Interactive part {item.Name}`)
		end
	end
	assert(count == #cabin.objects + 1, `Wrong part count {count}`)
	local warnings: { string } = {}
	for _, object in cabin.objects do
		local part = requiredPart(model, object.name)
		assert(#part:GetChildren() == 0, `{object.name} must have no children`)
		if mode == "import" then
			assert(part:IsA("MeshPart") and part.MeshId ~= "", `{object.name} must be an uploaded MeshPart`)
		else
			assert(part:GetAttribute("StandIn") == true, `{object.name} must be a stand-in`)
		end
		assert(part:GetAttribute(contract.partAttribute) == object.part, `Wrong part group on {object.name}`)
		assert(part.Material == materialFor(object.material), `Wrong material on {object.name}`)
		assert(sameColor(part.Color, object.colorRGB), `Wrong colour on {object.name}`)
		assert(part.CastShadow == object.castShadow, `Wrong CastShadow on {object.name}`)
		assert(math.abs(part.Transparency - object.transparency) < VALUE_LIMIT, `Wrong transparency on {object.name}`)
		local offset = (part.Position - vec(object.bounds.center)).Magnitude
		assert(offset < FIT_LIMIT, `{object.name} is out of place by {offset}`)
		local sizeMiss = (part.Size - vec(object.bounds.size)):Abs()
		local worst = math.max(sizeMiss.X, sizeMiss.Y, sizeMiss.Z)
		if worst > SIZE_WARNING then
			table.insert(warnings, `{object.name} size differs from its Blender bounds by {worst} studs (verify)`)
		end
	end
	local window = requiredPart(model, contract.windowPart)
	assert(window:GetAttribute(contract.partAttribute) == "Window", "The window part must be the Window group")
	assert(
		window.Material == Enum.Material.Glass
			and math.abs(window.Transparency - contract.glassTransparency) < VALUE_LIMIT
			and not window.CastShadow,
		"Window glass must be unshadowed Glass at CABIN.GLASS_TRANSPARENCY"
	)
	return {
		name = cabin.name,
		parts = count,
		attachments = #cabin.attachments,
		mode = mode :: string,
		warnings = warnings,
	}
end

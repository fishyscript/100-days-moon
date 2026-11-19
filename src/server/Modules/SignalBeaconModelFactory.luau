--!strict

-- The Signal Beacon's mast model (docs/assets/signal-beacon.md). An installed, valid
-- ServerStorage.Assets.Props.SignalBeacon always wins; otherwise this builds the code-built
-- placeholder from SignalBeaconConfig.PLACEHOLDER, which follows the same contract. Both are
-- checked with SignalBeaconRules.CheckModelSummary. Attachments are found anywhere in the model:
-- the installed mast keeps them under Root, the placeholder in its parts. Models returned here are
-- never parented; SignalBeaconSystem clones and places them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SignalBeaconConfig = require(ReplicatedStorage.Shared.Config.SignalBeaconConfig)
local SignalBeaconRules = require(ReplicatedStorage.Shared.Modules.SignalBeaconRules)

type PartSpec = SignalBeaconConfig.PartSpec

local CONFIG = GameConfig.BEACON
local MODEL = CONFIG.MODEL
local PLACEHOLDER = CONFIG.PLACEHOLDER
local FORBIDDEN_CLASSES = { "LuaSourceContainer", "ProximityPrompt", "Sound", "GuiBase" }

local SignalBeaconModelFactory = {}

local function toVector(values: { number }): Vector3
	return Vector3.new(values[1], values[2], values[3])
end

local function getPartCFrame(spec: PartSpec): CFrame
	local rotation: { number } = spec.rotation or { 0, 0, 0 }
	return CFrame.new(toVector(spec.position))
		* CFrame.fromEulerAnglesYXZ(math.rad(rotation[1]), math.rad(rotation[2]), math.rad(rotation[3]))
end

local function makePart(spec: PartSpec, parent: Instance, isCollider: boolean): BasePart
	local part = Instance.new("Part")
	part.Shape = if spec.shape == "Cylinder"
		then Enum.PartType.Cylinder
		elseif spec.shape == "Ball" then Enum.PartType.Ball
		else Enum.PartType.Block
	part.Name = spec.name
	part.Size = toVector(spec.size)
	part.CFrame = getPartCFrame(spec)
	part.Anchored = true
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if isCollider then
		part.Transparency = 1
		part.CanCollide = true
		part.CanQuery = true
		part.CastShadow = false
	else
		local entry = PLACEHOLDER.PALETTE[spec.palette]
		part.Color = Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3])
		part.Material = (Enum.Material :: any)[entry.material]
		part.CanCollide = false
		part.CanQuery = false
		part.CastShadow = math.min(spec.size[1], spec.size[2], spec.size[3]) >= PLACEHOLDER.SHADOW_MINIMUM_STUDS
	end
	local attributes = spec.attributes
	if attributes ~= nil then
		for name, value in attributes do
			part:SetAttribute(name, value)
		end
	end
	if spec.light == true then
		local light = Instance.new("PointLight")
		light.Name = MODEL.LIGHT_NAME
		light.Enabled = false
		light.Range = MODEL.LIGHT_RANGE_STUDS
		light.Color = CONFIG.PRESENTATION.LIT_COLOR
		light.Shadows = false
		light.Parent = part
	end
	part.Parent = parent
	return part
end

local function makeFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- The code-built mast, in the template contract.
function SignalBeaconModelFactory.Build(): Model
	local problems = SignalBeaconRules.CheckPlaceholder(PLACEHOLDER, MODEL)
	if #problems > 0 then
		error(`[SignalBeaconModelFactory] Placeholder is invalid: {table.concat(problems, "; ")}`, 2)
	end
	local model = Instance.new("Model")
	model.Name = MODEL.TEMPLATE_NAME
	local root = Instance.new("Part")
	root.Name = MODEL.ROOT_NAME
	root.Size = Vector3.new(1, 1, 1)
	root.CFrame = CFrame.new()
	root.Anchored = true
	root.Transparency = 1
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root
	local visuals = makeFolder(MODEL.VISUALS_FOLDER_NAME, model)
	local partsByName: { [string]: BasePart } = {}
	for _, spec in PLACEHOLDER.PARTS do
		partsByName[spec.name] = makePart(spec, visuals, false)
	end
	local collision = makeFolder(MODEL.COLLISION_FOLDER_NAME, model)
	for _, spec in PLACEHOLDER.COLLIDERS do
		makePart(spec, collision, true)
	end
	for _, spec in PLACEHOLDER.ATTACHMENTS do
		local part = partsByName[spec.part]
		local attachment = Instance.new("Attachment")
		attachment.Name = spec.name
		attachment.CFrame = part.CFrame:ToObjectSpace(CFrame.new(toVector(spec.position)))
		attachment.Parent = part
	end
	return model
end

local function isForbidden(instance: Instance): string?
	for _, className in FORBIDDEN_CLASSES do
		if instance:IsA(className) then
			return instance.ClassName
		end
	end
	return nil
end

-- What the contract checks need to know about `model`.
function SignalBeaconModelFactory.Summarize(model: Instance): SignalBeaconRules.ModelSummary
	local summary: SignalBeaconRules.ModelSummary = {
		isArchivableModel = model:IsA("Model") and model.Archivable,
		rootName = nil,
		rootIsPart = false,
		collisionParts = 0,
		chargeIndices = {},
		topLight = false,
		beaconLight = false,
		dishParts = 0,
		dishPivot = false,
		attachments = {},
		forbidden = nil,
		partCount = 0,
		height = 0,
	}
	if model:IsA("Model") then
		local primary = model.PrimaryPart
		if primary ~= nil and primary:IsDescendantOf(model) then
			summary.rootName = primary.Name
			summary.rootIsPart = true
		end
	end
	local collision = model:FindFirstChild(MODEL.COLLISION_FOLDER_NAME)
	if collision ~= nil and collision:IsA("Folder") then
		for _, descendant in collision:GetDescendants() do
			if descendant:IsA("BasePart") then
				summary.collisionParts += 1
			end
		end
	end
	for _, descendant in model:GetDescendants() do
		summary.forbidden = summary.forbidden or isForbidden(descendant)
		if descendant:IsA("BasePart") then
			summary.partCount += 1
			local chargeIndex = descendant:GetAttribute(MODEL.CHARGE_INDEX_ATTRIBUTE)
			if type(chargeIndex) == "number" and descendant.Name == `{MODEL.CHARGE_PREFIX}{chargeIndex}` then
				summary.chargeIndices[chargeIndex] = (summary.chargeIndices[chargeIndex] or 0) + 1
			end
			if descendant:GetAttribute(MODEL.ANIM_GROUP_ATTRIBUTE) == MODEL.DISH_GROUP_NAME then
				summary.dishParts += 1
			end
			if descendant.Name == MODEL.TOP_LIGHT_NAME then
				summary.topLight = true
				local light = descendant:FindFirstChild(MODEL.LIGHT_NAME)
				summary.beaconLight = light ~= nil and light:IsA("PointLight")
			end
		elseif descendant:IsA("Attachment") then
			if descendant.Name == MODEL.DISH_PIVOT_NAME then
				summary.dishPivot = true
			else
				summary.attachments[descendant.Name] = true
			end
		end
	end
	return summary
end

-- The installed template when it exists and is valid; otherwise nil and why.
function SignalBeaconModelFactory.FindTemplate(): (Model?, string)
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild(MODEL.TEMPLATE_FOLDER_NAME) else nil
	local template = if folder then folder:FindFirstChild(MODEL.TEMPLATE_NAME) else nil
	if template == nil then
		return nil, `no ServerStorage.Assets.{MODEL.TEMPLATE_FOLDER_NAME}.{MODEL.TEMPLATE_NAME}`
	end
	local problems = SignalBeaconRules.CheckModelSummary(SignalBeaconModelFactory.Summarize(template), MODEL)
	if #problems > 0 or not template:IsA("Model") then
		return nil, `{template:GetFullName()} is invalid: {table.concat(problems, "; ")}`
	end
	return template, "Installed"
end

return table.freeze(SignalBeaconModelFactory)

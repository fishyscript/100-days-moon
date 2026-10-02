--!strict

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")

type RigParts = {
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	upperTorso: BasePart,
}

local ASSETS_FOLDER_NAME = "Assets"
local TEMPLATE_NAME = "RescueAstronautTemplate"

local BODY_WHITE = Color3.fromRGB(224, 228, 232)
local BODY_GRAY = Color3.fromRGB(142, 150, 160)
local VISOR_COLOR = Color3.fromRGB(124, 196, 224)
local BACKPACK_COLOR = Color3.fromRGB(112, 120, 130)

local AstronautFactory = {}

local function expectBasePart(model: Model, name: string): BasePart
	local instance = model:FindFirstChild(name)
	if instance == nil or not instance:IsA("BasePart") then
		error(`[AstronautFactory] {model:GetFullName()} must contain an R15 {name} BasePart`, 3)
	end
	return instance
end

local function validateRig(model: Model): RigParts
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		error(`[AstronautFactory] {model:GetFullName()} must contain a Humanoid`, 3)
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		error(`[AstronautFactory] {model:GetFullName()} must use an R15 Humanoid`, 3)
	end

	return {
		humanoid = humanoid,
		root = expectBasePart(model, "HumanoidRootPart"),
		head = expectBasePart(model, "Head"),
		upperTorso = expectBasePart(model, "UpperTorso"),
	}
end

local function removeScripts(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Script") or descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") then
			descendant:Destroy()
		end
	end
end

local function ensureAnimator(humanoid: Humanoid)
	if humanoid:FindFirstChildOfClass("Animator") == nil then
		local animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
end

local function configureHumanoid(humanoid: Humanoid)
	humanoid.AutoRotate = true
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayDistance = 0
	humanoid.NameDisplayDistance = 0
	humanoid.PlatformStand = false
	humanoid.RequiresNeck = false
	humanoid.Sit = false
	ensureAnimator(humanoid)
end

local function configureClonePhysics(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function createWeldedPart(
	model: Model,
	name: string,
	target: BasePart,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	shape: Enum.PartType
): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = target.CFrame * offset
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Shape = shape
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = transparency < 0.5
	part.Massless = true
	part.Parent = model

	local weld = Instance.new("WeldConstraint")
	weld.Name = `{name}Weld`
	weld.Part0 = target
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function applyPlaceholderAppearance(model: Model, rig: RigParts)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= rig.root then
			descendant.Color = if descendant.Name == "UpperTorso" or descendant.Name == "LowerTorso"
				then BODY_GRAY
				else BODY_WHITE
			descendant.Material = Enum.Material.SmoothPlastic
		end
	end

	createWeldedPart(
		model,
		"HelmetVisor",
		rig.head,
		Vector3.new(2.25, 2.25, 2.25),
		CFrame.identity,
		VISOR_COLOR,
		Enum.Material.Glass,
		0.55,
		Enum.PartType.Ball
	)
	createWeldedPart(
		model,
		"LifeSupportBackpack",
		rig.upperTorso,
		Vector3.new(1.4, 1.6, 0.65),
		CFrame.new(0, 0, 0.8),
		BACKPACK_COLOR,
		Enum.Material.SmoothPlastic,
		0,
		Enum.PartType.Block
	)
end

local function getAssetsFolder(): Folder
	local existing = ServerStorage:FindFirstChild(ASSETS_FOLDER_NAME)
	if existing ~= nil then
		if not existing:IsA("Folder") then
			error(`[AstronautFactory] ServerStorage.{ASSETS_FOLDER_NAME} must be a Folder`, 3)
		end
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = ASSETS_FOLDER_NAME
	folder.Parent = ServerStorage
	return folder
end

local function createPlaceholderTemplate(): Model
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = BODY_WHITE
	description.LeftArmColor = BODY_WHITE
	description.LeftLegColor = BODY_WHITE
	description.RightArmColor = BODY_WHITE
	description.RightLegColor = BODY_WHITE
	description.TorsoColor = BODY_GRAY

	local succeeded, result = pcall(function()
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	description:Destroy()
	if not succeeded then
		error(`[AstronautFactory] Failed to generate the placeholder R15 rig: {tostring(result)}`, 3)
	end

	local model = result :: Model
	removeScripts(model)
	local rig = validateRig(model)
	configureHumanoid(rig.humanoid)
	applyPlaceholderAppearance(model, rig)
	model.Name = TEMPLATE_NAME
	model.PrimaryPart = rig.root
	model.Archivable = true
	return model
end

function AstronautFactory.EnsureTemplate(): Model
	local starterCharacter = StarterPlayer:FindFirstChild("StarterCharacter")
	if starterCharacter and starterCharacter:IsA("Model") then
		validateRig(starterCharacter)
		return starterCharacter
	end
	local assets = getAssetsFolder()
	local existing = assets:FindFirstChild(TEMPLATE_NAME)
	if existing ~= nil then
		if not existing:IsA("Model") then
			error(`[AstronautFactory] ServerStorage.Assets.{TEMPLATE_NAME} must be a Model`, 2)
		end
		validateRig(existing)
		existing.Archivable = true
		return existing
	end

	local template = createPlaceholderTemplate()
	template.Parent = assets
	return template
end

function AstronautFactory.PrepareClone(template: Model, astronautId: string, variant: string): Model
	if astronautId == "" then
		error("[AstronautFactory] astronautId must not be empty", 2)
	end
	if variant == "" then
		error("[AstronautFactory] variant must not be empty", 2)
	end
	validateRig(template)
	if not template.Archivable then
		error(`[AstronautFactory] {template:GetFullName()} must be Archivable`, 2)
	end

	local clone = template:Clone()
	clone.Parent = nil
	removeScripts(clone)
	local rig = validateRig(clone)
	configureHumanoid(rig.humanoid)
	configureClonePhysics(clone)
	clone.Name = `RescueAstronaut_{astronautId}`
	clone.PrimaryPart = rig.root
	clone:SetAttribute("AstronautId", astronautId)
	clone:SetAttribute("AstronautVariant", variant)
	return clone
end

return table.freeze(AstronautFactory)

--!strict

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ItemModelFactory = require(script.Parent.ItemModelFactory)

export type EnemyRig = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	animator: Animator,
	equippedWeapon: Instance?,
	muzzle: Attachment?,
}

type AuthoredPartEquipment = {
	kind: "AuthoredPart",
	handleName: string,
	limbName: string,
}

type ToolEquipment = {
	kind: "Tool",
	itemType: string,
}

-- A creature with no weapon (the Burrower bites).
type NoEquipment = {
	kind: "None",
}

type EnemyDefinition = {
	displayName: string,
	templateName: string,
	maxHealth: number,
	walkSpeed: number,
	attackMode: "Melee" | "Projectile",
	equipment: AuthoredPartEquipment | ToolEquipment | NoEquipment,
	-- Built in code when the template isn't installed yet (see buildPlaceholder).
	codePlaceholder: boolean?,
	-- The code placeholder is a single glowing ball instead of the crawler body (the Nest's core).
	placeholderBall: { diameter: number, color: Color3 }?,
	-- A uniform scale and a glow colour, so one template can serve a second enemy type.
	modelScale: number?,
	coreTintColor: Color3?,
	-- Replaces the template's Humanoid.HipHeight (after modelScale).
	hipHeight: number?,
}

local CONFIG = GameConfig.ENEMIES
local ENEMY_TAG = CONFIG.TAG_NAME
local LIVE_COLLISION_GROUP = CONFIG.LIVE_COLLISION_GROUP_NAME
local MUZZLE_ATTACHMENT_NAME = GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME
local warnedKeys: { [string]: boolean } = {}

local EnemyFactory = {}

local function warnOnce(key: string, message: string)
	if warnedKeys[key] then
		return
	end
	warnedKeys[key] = true
	warn(`[EnemyFactory] {message}`)
end

local function hasValidEquipment(definition: any): boolean
	local equipment = definition.equipment
	if type(equipment) ~= "table" then
		return false
	elseif equipment.kind == "AuthoredPart" then
		return type(equipment.handleName) == "string"
			and equipment.handleName ~= ""
			and type(equipment.limbName) == "string"
			and equipment.limbName ~= ""
	elseif equipment.kind == "Tool" then
		return type(equipment.itemType) == "string" and equipment.itemType ~= ""
	elseif equipment.kind == "None" then
		return definition.attackMode == "Melee"
	end
	return false
end

local function getDefinition(enemyType: string): EnemyDefinition?
	local definition = (CONFIG :: any)[enemyType]
	if
		type(definition) ~= "table"
		or type(definition.displayName) ~= "string"
		or type(definition.templateName) ~= "string"
		or type(definition.maxHealth) ~= "number"
		or type(definition.walkSpeed) ~= "number"
		or (definition.attackMode ~= "Melee" and definition.attackMode ~= "Projectile")
		or not hasValidEquipment(definition)
		or (definition.attackMode == "Melee" and definition.equipment.kind ~= "AuthoredPart" and definition.equipment.kind ~= "None")
		or (definition.modelScale ~= nil and (type(definition.modelScale) ~= "number" or definition.modelScale ~= definition.modelScale or definition.modelScale <= 0 or definition.modelScale == math.huge))
		or (definition.coreTintColor ~= nil and typeof(definition.coreTintColor) ~= "Color3")
		or (
			definition.placeholderBall ~= nil
			and (
				type(definition.placeholderBall) ~= "table"
				or type(definition.placeholderBall.diameter) ~= "number"
				or definition.placeholderBall.diameter ~= definition.placeholderBall.diameter
				or definition.placeholderBall.diameter <= 0
				or definition.placeholderBall.diameter == math.huge
				or typeof(definition.placeholderBall.color) ~= "Color3"
			)
		)
	then
		return nil
	end
	return definition :: any
end

-- A stand-in for a creature whose rig isn't installed yet (ENEMIES.<type>.codePlaceholder): a low
-- box body on a ground-level root, with the Root and Neck joints the real rig also has, so every
-- code path that needs a Humanoid model runs before the art lands (docs/assets/burrower.md).
local placeholderTemplates: { [string]: Model } = {}

-- A placeholder that is one glowing ball (ENEMIES.<type>.placeholderBall: the Nest's core): a small
-- hidden root at its centre and the ball as its Head, so the health bar sits on top of it. Hits land
-- on the ball (CanQuery); it never collides.
local function buildBallPlaceholder(definition: EnemyDefinition, ball: { diameter: number, color: Color3 }): Model
	local model = Instance.new("Model")
	model.Name = definition.templateName
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.one
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new()
	root.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.one * ball.diameter
	head.Color = ball.color
	head.Material = Enum.Material.Neon
	head.CanCollide = false
	head.CanTouch = false
	head.CFrame = CFrame.new()
	head.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = head
	weld.Parent = root
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("CodePlaceholder", true)
	return model
end

local function buildPlaceholder(definition: EnemyDefinition): Model
	local cached: Model? = placeholderTemplates[definition.templateName]
	if cached ~= nil then
		return cached
	end
	local ball = definition.placeholderBall
	if ball ~= nil then
		local model = buildBallPlaceholder(definition, ball)
		placeholderTemplates[definition.templateName] = model
		return model
	end
	local model = Instance.new("Model")
	model.Name = definition.templateName
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(4, 2, 7)
	root.Transparency = 1
	root.CanCollide = false
	root.CFrame = CFrame.new(0, 1.1, 0)
	root.Parent = model
	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(4.5, 2.2, 7.5)
	torso.Color = Color3.fromRGB(104, 92, 78)
	torso.Material = Enum.Material.Slate
	-- Hits still land (CanQuery); only collisions are off, so the long body can't snag on a slope
	-- or shove a player.
	torso.CanCollide = false
	torso.CFrame = CFrame.new(0, 1.2, 0)
	torso.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(2.6, 1.6, 2.2)
	head.Color = Color3.fromRGB(88, 76, 64)
	head.Material = Enum.Material.Slate
	head.CanCollide = false
	head.CFrame = CFrame.new(0, 1.5, -4.85)
	head.Parent = model
	local rootJoint = Instance.new("Motor6D")
	rootJoint.Name = "Root"
	rootJoint.Part0 = root
	rootJoint.Part1 = torso
	rootJoint.C0 = CFrame.new(0, 0.1, 0)
	rootJoint.Parent = root
	local neck = Instance.new("Motor6D")
	neck.Name = "Neck"
	neck.Part0 = torso
	neck.Part1 = head
	neck.C0 = CFrame.new(0, 0.3, -3.75)
	neck.C1 = CFrame.new(0, 0, 1.1)
	neck.Parent = torso
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 0.1
	humanoid.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("CodePlaceholder", true)
	placeholderTemplates[definition.templateName] = model
	return model
end

local function getTemplate(definition: EnemyDefinition): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local enemies = if assets then assets:FindFirstChild(CONFIG.TEMPLATE_FOLDER_NAME) else nil
	local template = if enemies then enemies:FindFirstChild(definition.templateName) else nil
	if (template == nil or not template:IsA("Model")) and definition.codePlaceholder == true then
		warnOnce(
			definition.templateName,
			`ServerStorage.Assets.{CONFIG.TEMPLATE_FOLDER_NAME}.{definition.templateName} is not installed; using a code placeholder`
		)
		return buildPlaceholder(definition)
	end
	if template == nil or not template:IsA("Model") then
		warnOnce(
			definition.templateName,
			`Missing ServerStorage.Assets.{CONFIG.TEMPLATE_FOLDER_NAME}.{definition.templateName}`
		)
		return nil
	end
	if not template.Archivable then
		warnOnce(definition.templateName, `{template:GetFullName()} must be Archivable`)
		return nil
	end
	for _, descendant in template:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			warnOnce(definition.templateName, `{template:GetFullName()} cannot contain scripts`)
			return nil
		end
	end
	return template
end

local function ensureAnimator(humanoid: Humanoid): Animator
	local existing = humanoid:FindFirstChildOfClass("Animator")
	if existing then
		return existing
	end
	local animator = Instance.new("Animator")
	animator.Parent = humanoid
	return animator
end

local function getRuntimeFolder(): Folder
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime == nil then
		local folder = Instance.new("Folder")
		folder.Name = "Runtime"
		folder.Parent = Workspace
		runtime = folder
	end
	if not runtime:IsA("Folder") then
		error(`[EnemyFactory] Workspace.Runtime must be a Folder, got {runtime.ClassName}`, 2)
	end

	local enemies = runtime:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME)
	if enemies == nil then
		local folder = Instance.new("Folder")
		folder.Name = CONFIG.RUNTIME_FOLDER_NAME
		folder.Parent = runtime
		enemies = folder
	end
	if not enemies:IsA("Folder") then
		error(`[EnemyFactory] {enemies:GetFullName()} must be a Folder, got {enemies.ClassName}`, 2)
	end
	return enemies
end

local function findSingleMuzzle(handle: BasePart): (Attachment?, string?)
	local muzzle: Attachment? = nil
	for _, descendant in handle:GetDescendants() do
		if descendant:IsA("Attachment") and descendant.Name == MUZZLE_ATTACHMENT_NAME then
			if muzzle ~= nil then
				return nil, `{handle.Name} must contain exactly one Attachment named {MUZZLE_ATTACHMENT_NAME}`
			end
			muzzle = descendant
		end
	end
	if muzzle == nil then
		return nil, `{handle.Name} must contain exactly one Attachment named {MUZZLE_ATTACHMENT_NAME}`
	end
	return muzzle, nil
end

local function configureAuthoredPart(
	model: Model,
	equipment: AuthoredPartEquipment,
	needsMuzzle: boolean
): (BasePart?, Attachment?, string?)
	local handle = model:FindFirstChild(equipment.handleName, true)
	local limb = model:FindFirstChild(equipment.limbName)
	if handle == nil or not handle:IsA("BasePart") then
		return nil, nil, `must contain a BasePart named {equipment.handleName}`
	elseif limb == nil or not limb:IsA("BasePart") then
		return nil, nil, `must contain a direct BasePart named {equipment.limbName}`
	end
	local muzzle: Attachment? = nil
	if needsMuzzle then
		-- A ranged body grows its cannon from a limb; the bolt leaves this attachment.
		local found, muzzleError = findSingleMuzzle(handle)
		if found == nil then
			return nil, nil, muzzleError
		end
		muzzle = found
	end

	for _, descendant in handle:GetDescendants() do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			descendant:Destroy()
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("WeldConstraint") and (descendant.Part0 == handle or descendant.Part1 == handle) then
			descendant:Destroy()
		end
	end

	handle.Anchored = false
	handle.CanCollide = false
	handle.CanTouch = false
	handle.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Name = if equipment.handleName == "SwordHandle" then "SwordWeld" else "EquipmentWeld"
	weld.Part0 = limb
	weld.Part1 = handle
	weld.Parent = handle
	return handle, muzzle, nil
end

local function findSingleUsableMuzzle(tool: Tool): (Attachment?, string?)
	local muzzle: Attachment? = nil
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("Attachment") and descendant.Name == MUZZLE_ATTACHMENT_NAME then
			if muzzle ~= nil then
				return nil, `must contain exactly one Attachment named {MUZZLE_ATTACHMENT_NAME}`
			end
			muzzle = descendant
		end
	end
	if muzzle == nil then
		return nil, `must contain exactly one Attachment named {MUZZLE_ATTACHMENT_NAME}`
	end

	local parent = muzzle.Parent
	if parent == tool then
		local handle = tool:FindFirstChild("Handle")
		if handle == nil or not handle:IsA("BasePart") then
			return nil, `{MUZZLE_ATTACHMENT_NAME} requires a direct BasePart named Handle`
		end
	elseif parent == nil or (not parent:IsA("BasePart") and not parent:IsA("Bone")) then
		return nil, `{MUZZLE_ATTACHMENT_NAME} must be parented to the Tool, a BasePart, or a Bone`
	end
	return muzzle, nil
end

local function configureTool(model: Model, humanoid: Humanoid, equipment: ToolEquipment): (Tool?, Attachment?, string?)
	local rightArm = model:FindFirstChild("Right Arm")
	if rightArm == nil or not rightArm:IsA("BasePart") then
		return nil, nil, "must contain a direct BasePart named Right Arm"
	end

	local tool = ItemModelFactory.CreateTool(equipment.itemType)
	local handle = tool:FindFirstChild("Handle")
	if handle == nil or not handle:IsA("BasePart") then
		tool:Destroy()
		return nil, nil, `{equipment.itemType} must contain a direct BasePart named Handle`
	end
	local muzzle, muzzleError = findSingleUsableMuzzle(tool)
	if muzzle == nil then
		tool:Destroy()
		return nil, nil, `{equipment.itemType} {muzzleError or "has an invalid muzzle"}`
	end

	tool.Parent = model
	humanoid:EquipTool(tool)
	if tool.Parent ~= model then
		tool:Destroy()
		return nil, nil, `failed to equip {equipment.itemType}`
	end
	local rightGrip = rightArm:FindFirstChild("RightGrip")
	if
		rightGrip == nil
		or not rightGrip:IsA("JointInstance")
		or rightGrip.Part0 ~= rightArm
		or rightGrip.Part1 ~= handle
	then
		tool:Destroy()
		return nil, nil, `failed to attach {equipment.itemType} to Right Arm`
	end
	return tool, muzzle, nil
end

local function configureEquipment(
	model: Model,
	humanoid: Humanoid,
	definition: EnemyDefinition
): (Instance?, Attachment?, string?)
	local equipment = definition.equipment
	if equipment.kind == "AuthoredPart" then
		return configureAuthoredPart(model, equipment, definition.attackMode == "Projectile")
	elseif equipment.kind == "None" then
		return nil, nil, nil
	end
	return configureTool(model, humanoid, equipment)
end

-- ScaleTo resizes the parts, joints and attachments. HipHeight is scaled here only when the engine
-- left it alone, so the rig stands on the ground either way.
local function applyModelScale(model: Model, humanoid: Humanoid, scale: number)
	local hipHeight = humanoid.HipHeight
	model:ScaleTo(model:GetScale() * scale)
	if not humanoid.AutomaticScalingEnabled and humanoid.HipHeight == hipHeight then
		humanoid.HipHeight = hipHeight * scale
	end
end

-- The alien rigs' eyes and cores are their Neon parts (docs/assets/aliens.md).
local function applyCoreTint(model: Model, color: Color3)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Material == Enum.Material.Neon then
			descendant.Color = color
		end
	end
end

local function configurePhysics(model: Model)
	for _, descendant in model:GetDescendants() do
		if not descendant:IsA("BasePart") then
			continue
		end
		descendant.CollisionGroup = LIVE_COLLISION_GROUP
		local canSetOwnership = descendant:CanSetNetworkOwnership()
		if canSetOwnership then
			descendant:SetNetworkOwner(nil)
		end
	end
end

function EnemyFactory.GetTemplatePivot(enemyType: string): CFrame?
	local definition = getDefinition(enemyType)
	local template = if definition then getTemplate(definition) else nil
	return if template then template:GetPivot() else nil
end

function EnemyFactory.Create(enemyType: string, enemyId: string, spawnCFrame: CFrame?): EnemyRig?
	local definition = getDefinition(enemyType)
	if definition == nil then
		warnOnce(enemyType, `Unknown enemy type {enemyType}`)
		return nil
	end
	local template = getTemplate(definition)
	if template == nil then
		return nil
	end

	local clone = template:Clone()
	clone.Name = `{enemyType}_{enemyId}`
	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	local root = clone:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") then
		clone:Destroy()
		warnOnce(enemyType, `{template:GetFullName()} must contain a Humanoid and HumanoidRootPart`)
		return nil
	end

	clone.PrimaryPart = root
	local modelScale = definition.modelScale
	if modelScale ~= nil and modelScale ~= 1 then
		applyModelScale(clone, humanoid, modelScale)
	end
	local coreTintColor = definition.coreTintColor
	if coreTintColor ~= nil then
		applyCoreTint(clone, coreTintColor)
	end
	local hipHeight = definition.hipHeight
	if hipHeight ~= nil then
		humanoid.HipHeight = hipHeight
	end
	humanoid.MaxHealth = definition.maxHealth
	humanoid.Health = definition.maxHealth
	humanoid.WalkSpeed = definition.walkSpeed
	humanoid.AutoRotate = true
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0

	clone:SetAttribute("EnemyId", enemyId)
	clone:SetAttribute("EnemyType", enemyType)
	clone:SetAttribute("EnemyDisplayName", definition.displayName)
	clone:SetAttribute("EnemyDead", false)
	clone:SetAttribute("EnemyState", "Idle")
	clone:SetAttribute("TargetUserId", 0)
	clone:SetAttribute("MaxHealth", definition.maxHealth)
	clone:SetAttribute("Health", definition.maxHealth)

	clone:PivotTo(spawnCFrame or template:GetPivot())
	clone.Parent = getRuntimeFolder()
	local equippedWeapon, muzzle, equipmentError = configureEquipment(clone, humanoid, definition)
	if equippedWeapon == nil and definition.equipment.kind ~= "None" then
		clone:Destroy()
		warnOnce(enemyType, `{template:GetFullName()} {equipmentError or "has invalid equipment"}`)
		return nil
	end
	configurePhysics(clone)
	CollectionService:AddTag(clone, ENEMY_TAG)

	return {
		model = clone,
		humanoid = humanoid,
		root = root,
		animator = ensureAnimator(humanoid),
		equippedWeapon = equippedWeapon,
		muzzle = muzzle,
	}
end

function EnemyFactory.InitCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(LIVE_COLLISION_GROUP)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(CONFIG.CORPSE_COLLISION_GROUP_NAME)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(CONFIG.PLAYER_COLLISION_GROUP_NAME)
	end)
	PhysicsService:CollisionGroupSetCollidable(LIVE_COLLISION_GROUP, LIVE_COLLISION_GROUP, false)
	PhysicsService:CollisionGroupSetCollidable(LIVE_COLLISION_GROUP, CONFIG.CORPSE_COLLISION_GROUP_NAME, false)
	PhysicsService:CollisionGroupSetCollidable(
		CONFIG.CORPSE_COLLISION_GROUP_NAME,
		CONFIG.CORPSE_COLLISION_GROUP_NAME,
		false
	)
	PhysicsService:CollisionGroupSetCollidable(LIVE_COLLISION_GROUP, CONFIG.PLAYER_COLLISION_GROUP_NAME, true)
	PhysicsService:CollisionGroupSetCollidable(LIVE_COLLISION_GROUP, "Default", true)
	PhysicsService:CollisionGroupSetCollidable(
		CONFIG.CORPSE_COLLISION_GROUP_NAME,
		CONFIG.PLAYER_COLLISION_GROUP_NAME,
		false
	)
	PhysicsService:CollisionGroupSetCollidable(CONFIG.CORPSE_COLLISION_GROUP_NAME, "Default", true)
end

return table.freeze(EnemyFactory)

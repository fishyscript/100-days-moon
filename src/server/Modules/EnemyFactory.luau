--!strict

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type EnemyRig = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	animator: Animator,
}

type EnemyDefinition = {
	displayName: string,
	templateName: string,
	maxHealth: number,
	walkSpeed: number,
}

local CONFIG = GameConfig.ENEMIES
local ENEMY_TAG = CONFIG.TAG_NAME
local LIVE_COLLISION_GROUP = CONFIG.LIVE_COLLISION_GROUP_NAME
local warnedKeys: { [string]: boolean } = {}

local EnemyFactory = {}

local function warnOnce(key: string, message: string)
	if warnedKeys[key] then
		return
	end
	warnedKeys[key] = true
	warn(`[EnemyFactory] {message}`)
end

local function getDefinition(enemyType: string): EnemyDefinition?
	local definition = (CONFIG :: any)[enemyType]
	if
		type(definition) ~= "table"
		or type(definition.displayName) ~= "string"
		or type(definition.templateName) ~= "string"
		or type(definition.maxHealth) ~= "number"
		or type(definition.walkSpeed) ~= "number"
	then
		return nil
	end
	return definition :: any
end

local function getTemplate(definition: EnemyDefinition): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local enemies = if assets then assets:FindFirstChild(CONFIG.TEMPLATE_FOLDER_NAME) else nil
	local template = if enemies then enemies:FindFirstChild(definition.templateName) else nil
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

local function configureSword(model: Model): boolean
	local sword = model:FindFirstChild("SwordHandle", true)
	local rightArm = model:FindFirstChild("Right Arm")
	if sword == nil or not sword:IsA("BasePart") or rightArm == nil or not rightArm:IsA("BasePart") then
		return false
	end

	for _, descendant in sword:GetDescendants() do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			descendant:Destroy()
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("WeldConstraint") and (descendant.Part0 == sword or descendant.Part1 == sword) then
			descendant:Destroy()
		end
	end

	sword.Anchored = false
	sword.CanCollide = false
	sword.CanTouch = false
	sword.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Name = "SwordWeld"
	weld.Part0 = rightArm
	weld.Part1 = sword
	weld.Parent = sword
	return true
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
	if not configureSword(clone) then
		clone:Destroy()
		warnOnce(enemyType, `{template:GetFullName()} must contain SwordHandle and Right Arm parts`)
		return nil
	end

	clone.PrimaryPart = root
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
	configurePhysics(clone)
	CollectionService:AddTag(clone, ENEMY_TAG)

	return {
		model = clone,
		humanoid = humanoid,
		root = root,
		animator = ensureAnimator(humanoid),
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

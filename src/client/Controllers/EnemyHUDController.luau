--!strict

-- Tracks which enemy the local player is fighting: aim, focus, accepted melee hits,
-- then the nearest enemy targeting them. The old EnemyTargetPanel was deleted with the
-- old HUD; a new target panel will read chooseTarget (docs/specs/new-game-hud.md).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local CONFIG = GameConfig.ENEMIES
local HUD_CONFIG = CONFIG.HUD
local localPlayer = Players.LocalPlayer

local enemies: { [Model]: boolean } = {}
local aimTarget: Model? = nil
local focusedTarget: Model? = nil
local focusedUntil = -math.huge
local acceptedMeleeTarget: Model? = nil
local acceptedMeleeUntil = -math.huge

local EnemyHUDController = {
	Priority = 25,
}

local function getRoot(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getLocalRoot(): BasePart?
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function isValidEnemy(model: Model?): boolean
	if
		model == nil
		or enemies[model] ~= true
		or not model:IsDescendantOf(Workspace)
		or model:GetAttribute("EnemyDead") == true
	then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function chooseThreatTarget(): Model?
	local localRoot = getLocalRoot()
	if localRoot == nil then
		return nil
	end
	local nearest: Model? = nil
	local nearestDistance = HUD_CONFIG.MAX_THREAT_DISTANCE_STUDS
	for model in enemies do
		if model:GetAttribute("TargetUserId") ~= localPlayer.UserId or not isValidEnemy(model) then
			continue
		end
		local root = getRoot(model)
		if root then
			local distance = (root.Position - localRoot.Position).Magnitude
			if distance <= nearestDistance then
				nearest = model
				nearestDistance = distance
			end
		end
	end
	return nearest
end

local function chooseTarget(): Model?
	if os.clock() <= acceptedMeleeUntil and isValidEnemy(acceptedMeleeTarget) then
		return acceptedMeleeTarget
	end
	if isValidEnemy(aimTarget) then
		return aimTarget
	end
	if os.clock() <= focusedUntil and isValidEnemy(focusedTarget) then
		return focusedTarget
	end
	return chooseThreatTarget()
end

function EnemyHUDController.SetAimTarget(target: Model?)
	aimTarget = if isValidEnemy(target) then target else nil
end

local function diagnosticHealth(target: Model?): string
	local humanoid = if target then target:FindFirstChildOfClass("Humanoid") else nil
	return if humanoid then string.format("%.2f/%.2f", humanoid.Health, humanoid.MaxHealth) else "na"
end

local function diagnosticName(target: Model?): string
	return if target then string.format("%q", target.Name) else "nil"
end

function EnemyHUDController.Focus(target: Model?, holdSeconds: number?, acceptedMelee: boolean?): ()
	local valid = isValidEnemy(target)
	if valid then
		focusedTarget = target
		focusedUntil = os.clock() + (holdSeconds or HUD_CONFIG.FOCUS_HOLD_SECONDS)
		if acceptedMelee then
			acceptedMeleeTarget = target
			acceptedMeleeUntil = focusedUntil
		end
	end
	if
		acceptedMelee
		and RunService:IsStudio()
		and Workspace:GetAttribute(GameConfig.MELEE.DIAGNOSTICS_ATTRIBUTE_NAME) == true
	then
		local selected = chooseTarget()
		print(
			string.format(
				"[MeleeDiag] H event=Focus aim=%s aimHealth=%s focus=%s focusHealth=%s selected=%s selectedHealth=%s",
				diagnosticName(aimTarget),
				diagnosticHealth(aimTarget),
				diagnosticName(target),
				diagnosticHealth(target),
				diagnosticName(selected),
				diagnosticHealth(selected)
			)
		)
	end
end

function EnemyHUDController.Init()
	for _, instance in CollectionService:GetTagged(CONFIG.TAG_NAME) do
		if instance:IsA("Model") then
			enemies[instance] = true
		end
	end
	CollectionService:GetInstanceAddedSignal(CONFIG.TAG_NAME):Connect(function(instance)
		if instance:IsA("Model") then
			enemies[instance] = true
		end
	end)
	CollectionService:GetInstanceRemovedSignal(CONFIG.TAG_NAME):Connect(function(instance)
		if instance:IsA("Model") then
			enemies[instance] = nil
			if aimTarget == instance then
				aimTarget = nil
			end
		end
	end)
end

return EnemyHUDController

--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RangedAimAssistRules = require(ReplicatedStorage.Shared.Modules.RangedAimAssistRules)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)

type WeaponDefinition = RangedWeaponCatalog.WeaponDefinition
type Candidate = RangedAimAssistRules.Candidate

local CONFIG = GameConfig.RANGED_WEAPONS.TOUCH_AIM_ASSIST
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME
local localPlayer = Players.LocalPlayer

local RangedAimAssist = {}

local trackedEnemies: { [Model]: boolean } = {}
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = false

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function validateConfig()
	if
		type(CONFIG.ENABLED) ~= "boolean"
		or not isFiniteNumber(CONFIG.SCREEN_RADIUS_PIXELS)
		or CONFIG.SCREEN_RADIUS_PIXELS <= 0
		or not isFiniteNumber(CONFIG.MAX_DISTANCE_STUDS)
		or CONFIG.MAX_DISTANCE_STUDS <= 0
	then
		error("[RangedAimAssist] Touch aim-assist configuration is invalid", 2)
	end
end

local function resolveLivingEnemy(instance: Instance?): Model?
	local current = instance
	while current and current ~= Workspace do
		if current:IsA("Model") and trackedEnemies[current] == true then
			if current:GetAttribute("EnemyDead") == true or not current:IsDescendantOf(Workspace) then
				return nil
			end
			local humanoid = current:FindFirstChildOfClass("Humanoid")
			return if humanoid and humanoid.Health > 0 then current else nil
		end
		current = current.Parent
	end
	return nil
end

local function getAimPart(enemy: Model): BasePart?
	local root = enemy:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	local torso = enemy:FindFirstChild("UpperTorso") or enemy:FindFirstChild("Torso")
	return if torso and torso:IsA("BasePart") then torso else enemy.PrimaryPart
end

local function isVisibleFrom(origin: Vector3, enemy: Model, aimPosition: Vector3): boolean
	local offset = aimPosition - origin
	if offset.Magnitude <= 1e-4 then
		return false
	end
	local result = Workspace:Raycast(origin, offset, raycastParams)
	return result ~= nil and (result.Instance == enemy or result.Instance:IsDescendantOf(enemy))
end

local function getStableId(enemy: Model): string
	local enemyId = enemy:GetAttribute("EnemyId")
	return if type(enemyId) == "string" then enemyId else enemy:GetFullName()
end

local function getAssistedAimPosition(camera: Camera, viewportPosition: Vector2, rayOrigin: Vector3): Vector3?
	local character = localPlayer.Character
	local localRoot = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if localRoot == nil or not localRoot:IsA("BasePart") then
		return nil
	end

	local candidates: { Candidate } = {}
	for enemy in trackedEnemies do
		if resolveLivingEnemy(enemy) == nil then
			continue
		end
		local aimPart = getAimPart(enemy)
		if aimPart == nil then
			continue
		end
		local worldDistance = (aimPart.Position - localRoot.Position).Magnitude
		if worldDistance > CONFIG.MAX_DISTANCE_STUDS then
			continue
		end
		local viewportPoint, onScreen = camera:WorldToViewportPoint(aimPart.Position)
		if not onScreen or viewportPoint.Z <= 0 then
			continue
		end
		local screenDistance = (Vector2.new(viewportPoint.X, viewportPoint.Y) - viewportPosition).Magnitude
		if screenDistance > CONFIG.SCREEN_RADIUS_PIXELS then
			continue
		end
		if not isVisibleFrom(rayOrigin, enemy, aimPart.Position) then
			continue
		end
		table.insert(candidates, {
			target = enemy,
			aimPosition = aimPart.Position,
			screenDistancePixels = screenDistance,
			worldDistanceStuds = worldDistance,
			stableId = getStableId(enemy),
		})
	end

	local selected = RangedAimAssistRules.SelectBest(candidates, CONFIG.SCREEN_RADIUS_PIXELS, CONFIG.MAX_DISTANCE_STUDS)
	return if selected then selected.aimPosition else nil
end

function RangedAimAssist.ResolveAimPosition(
	definition: WeaponDefinition,
	viewportPosition: Vector2,
	touchPreferred: boolean
): Vector3?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local ray = camera:ViewportPointToRay(viewportPosition.X, viewportPosition.Y)
	local character = localPlayer.Character
	raycastParams.FilterDescendantsInstances = if character then { character } else {}
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local cameraOffset = if root and root:IsA("BasePart") then (ray.Origin - root.Position).Magnitude else 0
	local rayDistance = definition.detonationDistanceStuds + cameraOffset
	local result = Workspace:Raycast(ray.Origin, ray.Direction * rayDistance, raycastParams)
	local directPosition = if result then result.Position else ray.Origin + ray.Direction * rayDistance

	-- A valid target under the crosshair always wins. Assistance only runs after
	-- the ordinary ray misses a living enemy, and only for touch input.
	if resolveLivingEnemy(if result then result.Instance else nil) ~= nil then
		return directPosition
	end
	if not CONFIG.ENABLED or not touchPreferred then
		return directPosition
	end
	return getAssistedAimPosition(camera, viewportPosition, ray.Origin) or directPosition
end

function RangedAimAssist.Init()
	validateConfig()
	for _, instance in CollectionService:GetTagged(ENEMY_TAG) do
		if instance:IsA("Model") then
			trackedEnemies[instance] = true
		end
	end
	CollectionService:GetInstanceAddedSignal(ENEMY_TAG):Connect(function(instance)
		if instance:IsA("Model") then
			trackedEnemies[instance] = true
		end
	end)
	CollectionService:GetInstanceRemovedSignal(ENEMY_TAG):Connect(function(instance)
		if instance:IsA("Model") then
			trackedEnemies[instance] = nil
		end
	end)
end

return table.freeze(RangedAimAssist)

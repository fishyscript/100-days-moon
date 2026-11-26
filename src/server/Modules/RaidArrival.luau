--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local OpeningRaidRules = require(ReplicatedStorage.Shared.Modules.OpeningRaidRules)
local RaidCutsceneShotRules = require(ReplicatedStorage.Shared.Modules.RaidCutsceneShotRules)
local RaidLandingRules = require(ReplicatedStorage.Shared.Modules.RaidLandingRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local EnemySystem = require(script.Parent.Parent.Systems.EnemySystem)
local ShieldGenerator = require(script.Parent.Parent.Systems.ShieldGenerator)

export type DeploymentResult = {
	models: { Model },
	failedCount: number,
	cancelled: boolean,
}

export type DeploymentRequest = {
	enemies: { [string]: number },
	directionSeed: number,
	shieldLevel: number,
	sourceId: string,
	singleDirection: boolean?,
	openingRaid: boolean?,
	-- Alien health and damage multiplier (infinite runs past day 100); 1 when absent.
	statMultiplier: number?,
	firstDropAt: number?,
	firstDropFacing: Vector3?,
	firstSpawnAt: number?,
	beforeFirstSpawn: (() -> ())?,
	onDirectionFirstEnemySpawned: ((number, number, Vector3) -> ())?,
}

type EnemyGroup = { string }

local RaidArrival = {}

local CONFIG = GameConfig.RAIDS
local OPENING_COMBAT = CONFIG.FIRST_CONTACT.COMBAT
local ATTRIBUTES = CONFIG.ATTRIBUTES
local initialized = false
local spawnMarkers: { BasePart } = {}
local shieldCenter = Vector3.zero
local dropRevision = 0
local markerGroundOffsets: { [BasePart]: number } = {}
local spawnGroupFolder: Folder? = nil
local playerPositions: { Vector3 } = {}
local spawnBodyOverlapParams = OverlapParams.new()
spawnBodyOverlapParams.FilterType = Enum.RaycastFilterType.Exclude
spawnBodyOverlapParams.RespectCanCollide = true
local spawnGroundRaycastParams = RaycastParams.new()
spawnGroundRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
spawnGroundRaycastParams.IgnoreWater = true
spawnGroundRaycastParams.RespectCanCollide = true

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getDropLeadSeconds(): number
	return if isStudioFastMode()
		then CONFIG.STUDIO_FAST_MODE.LANDING_DROP_LEAD_SECONDS
		else CONFIG.LANDING.DROP_LEAD_SECONDS
end

local function getGroupIntervalSeconds(): number
	return if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE.GROUP_INTERVAL_SECONDS else CONFIG.GROUP_INTERVAL_SECONDS
end

local function getGroupMemberIntervalSeconds(): number
	return if isStudioFastMode()
		then CONFIG.STUDIO_FAST_MODE.GROUP_MEMBER_INTERVAL_SECONDS
		else CONFIG.GROUP_MEMBER_INTERVAL_SECONDS
end

local function waitForDuration(durationSeconds: number, isCancelled: () -> boolean): boolean
	local deadline = os.clock() + math.max(0, durationSeconds)
	while os.clock() < deadline do
		if isCancelled() then
			return false
		end
		task.wait(math.min(CONFIG.STATE_POLL_INTERVAL_SECONDS, math.max(0, deadline - os.clock())))
	end
	return not isCancelled()
end

local function waitForServerTime(deadline: number, isCancelled: () -> boolean): boolean
	while Workspace:GetServerTimeNow() < deadline do
		if isCancelled() then
			return false
		end
		task.wait(math.min(CONFIG.STATE_POLL_INTERVAL_SECONDS, math.max(0, deadline - Workspace:GetServerTimeNow())))
	end
	return not isCancelled()
end

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[RaidArrival] Missing required instance {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = expectChild(parent, name)
	if not child:IsA("Folder") then
		error(`[RaidArrival] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
	end
	return child
end

local function getSpawnCenterDistanceForLevel(shieldLevel: number): number
	return WorldGeometry.GetRaidSpawnCenterDistance(shieldLevel)
end

local function refreshSpawnGroundRaycastFilter()
	local excludedInstances: { Instance } = {}
	table.clear(playerPositions)
	if spawnGroupFolder ~= nil then
		table.insert(excludedInstances, spawnGroupFolder)
	end
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime ~= nil then
		table.insert(excludedInstances, runtime)
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character ~= nil then
			table.insert(excludedInstances, character)
			local root = character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				table.insert(playerPositions, root.Position)
			end
		end
	end
	spawnGroundRaycastParams.FilterDescendantsInstances = excludedInstances
	-- The body box stands on the ground; the flat ground plates must not count as blockers.
	spawnBodyOverlapParams.FilterDescendantsInstances =
		GroundQuery.AppendGroundExclusion(table.clone(excludedInstances))
end

local function raycastGround(position: Vector3): RaycastResult?
	return Workspace:Raycast(
		position + Vector3.yAxis * CONFIG.SPAWN_GROUND_RAY_HEIGHT_STUDS,
		-Vector3.yAxis * CONFIG.SPAWN_GROUND_RAY_DEPTH_STUDS,
		spawnGroundRaycastParams
	)
end

local function resolveSpawnMarkers(): { BasePart }
	local gameMap = expectChild(Workspace, CONFIG.GAME_MAP_NAME)
	local spawnRoot = expectFolder(gameMap, CONFIG.SPAWN_ROOT_FOLDER_NAME)
	local spawnGroup = expectFolder(spawnRoot, CONFIG.SPAWN_GROUP_NAME)
	local markers: { BasePart } = {}
	spawnGroupFolder = spawnGroup
	refreshSpawnGroundRaycastFilter()

	for _, child in spawnGroup:GetChildren() do
		if not child:IsA("BasePart") then
			error(
				`[RaidArrival] Every direct child of {spawnGroup:GetFullName()} must be a BasePart; found {child.ClassName} {child.Name}`,
				3
			)
		end
		if not child.Anchored then
			error(`[RaidArrival] Spawn marker {child:GetFullName()} must be anchored`, 3)
		end
		if child.CanCollide then
			error(`[RaidArrival] Spawn marker {child:GetFullName()} must have CanCollide disabled`, 3)
		end
		if child.Transparency ~= 1 then
			error(`[RaidArrival] Spawn marker {child:GetFullName()} must have Transparency set to 1`, 3)
		end
		table.insert(markers, child)
	end

	if #markers ~= CONFIG.REQUIRED_SPAWN_MARKER_COUNT then
		error(
			`[RaidArrival] Expected exactly {CONFIG.REQUIRED_SPAWN_MARKER_COUNT} direct spawn markers under {spawnGroup:GetFullName()}, found {#markers}`,
			3
		)
	end

	shieldCenter = ShieldGenerator.GetShieldCenter()
	table.clear(markerGroundOffsets)
	for _, marker in markers do
		local markerOffset = marker.Position - shieldCenter
		local horizontalOffset = Vector3.new(markerOffset.X, 0, markerOffset.Z)
		if horizontalOffset.Magnitude <= 1e-4 then
			error(
				`[RaidArrival] Spawn marker {marker:GetFullName()} must define a horizontal direction away from the shield center`,
				3
			)
		end
		local groundResult = raycastGround(marker.Position)
		if groundResult == nil or groundResult.Normal.Y < CONFIG.SPAWN_MIN_GROUND_NORMAL_Y then
			error(
				`[RaidArrival] Spawn marker {marker:GetFullName()} must be above sufficiently flat navigable ground`,
				3
			)
		end
		markerGroundOffsets[marker] = marker.Position.Y - groundResult.Position.Y
	end

	table.sort(markers, function(a, b)
		local aOffset = a.Position - shieldCenter
		local bOffset = b.Position - shieldCenter
		local aAngle = math.atan2(aOffset.Z, aOffset.X)
		local bAngle = math.atan2(bOffset.Z, bOffset.X)
		if aAngle == bAngle then
			return a.Name < b.Name
		end
		return aAngle < bAngle
	end)

	return markers
end

local function buildGroupSizes(enemyCount: number): { number }
	if enemyCount <= 0 then
		return {}
	end
	local groupCount = math.ceil(enemyCount / CONFIG.MAX_GROUP_SIZE)
	local baseSize = math.floor(enemyCount / groupCount)
	local largerGroupCount = enemyCount % groupCount
	local sizes: { number } = {}
	for groupIndex = 1, groupCount do
		table.insert(sizes, baseSize + (if groupIndex <= largerGroupCount then 1 else 0))
	end
	return sizes
end

local function selectDirections(directionSeed: number, groupCount: number, singleDirection: boolean?): { BasePart }
	local directionCount = if singleDirection
		then 1
		else math.clamp(groupCount, CONFIG.MIN_ATTACK_DIRECTIONS, CONFIG.MAX_ATTACK_DIRECTIONS)
	local primaryIndex = (directionSeed - 1) % #spawnMarkers + 1
	local primary = spawnMarkers[primaryIndex]
	local directions = { primary }
	if directionCount == 2 then
		local oppositeOffset = math.floor(#spawnMarkers / 2)
		local oppositeIndex = (primaryIndex - 1 + oppositeOffset) % #spawnMarkers + 1
		local opposite = spawnMarkers[oppositeIndex]
		if opposite == primary then
			error("[RaidArrival] Could not resolve a distinct opposite raid direction", 3)
		end
		table.insert(directions, opposite)
	end
	return directions
end

local function getSpawnCenter(marker: BasePart, shieldLevel: number, openingRaid: boolean?): Vector3
	local markerOffset = marker.Position - shieldCenter
	local horizontalDirection = Vector3.new(markerOffset.X, 0, markerOffset.Z)
	if horizontalDirection.Magnitude <= 1e-4 then
		error(`[RaidArrival] Spawn marker {marker:GetFullName()} does not define a horizontal direction`, 2)
	end
	local centerDistance =
		OpeningRaidRules.GetSpawnCenterDistance(getSpawnCenterDistanceForLevel(shieldLevel), openingRaid)
	local projected = shieldCenter + horizontalDirection.Unit * centerDistance
	return Vector3.new(projected.X, shieldCenter.Y, projected.Z)
end

local function getHorizontalDistance(first: Vector3, second: Vector3): number
	local offset = first - second
	return Vector2.new(offset.X, offset.Z).Magnitude
end

local function getNearestSpawnDistance(position: Vector3, usedPositions: { Vector3 }): number
	local nearestDistance = math.huge
	for _, usedPosition in usedPositions do
		nearestDistance = math.min(nearestDistance, getHorizontalDistance(position, usedPosition))
	end
	return nearestDistance
end

local function sampleGroundPosition(
	spawnCenter: Vector3,
	groundOffset: number,
	random: Random,
	openingRaid: boolean?
): Vector3?
	local horizontalOffset = OpeningRaidRules.GetSpawnOffset(random, openingRaid)
	local samplePosition = spawnCenter + horizontalOffset
	local groundResult = raycastGround(samplePosition)
	if groundResult == nil or groundResult.Normal.Y < CONFIG.SPAWN_MIN_GROUND_NORMAL_Y then
		return nil
	end

	local position = Vector3.new(samplePosition.X, groundResult.Position.Y + groundOffset, samplePosition.Z)
	if openingRaid then
		return if OpeningRaidRules.IsPositionAllowed(position, shieldCenter, playerPositions) then position else nil
	end
	local minimumSpawnDistance = ShieldGenerator.GetShieldRadius() + CONFIG.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS
	if (position - shieldCenter).Magnitude < minimumSpawnDistance then
		return nil
	end
	return position
end

local function getRandomSpawnCFrame(
	marker: BasePart,
	spawnCenter: Vector3,
	usedPositions: { Vector3 },
	random: Random,
	enemyType: string,
	openingRaid: boolean?
): CFrame?
	local groundOffset = markerGroundOffsets[marker]
	if groundOffset == nil then
		error(`[RaidArrival] Missing ground offset for spawn marker {marker:GetFullName()}`, 2)
	end
	local attempts = if openingRaid then OPENING_COMBAT.SPAWN_SAMPLE_ATTEMPTS else CONFIG.SPAWN_OFFSET_SAMPLE_ATTEMPTS
	for _ = 1, attempts do
		local candidate = sampleGroundPosition(spawnCenter, groundOffset, random, openingRaid)
		if candidate == nil then
			continue
		end
		local separation = getNearestSpawnDistance(candidate, usedPositions)
		if separation >= CONFIG.SPAWN_MIN_SEPARATION_STUDS then
			if openingRaid then
				local definition = (GameConfig.ENEMIES :: any)[enemyType]
				local bodySize =
					Vector3.new(definition.agentRadius * 2, definition.agentHeight, definition.agentRadius * 2)
				local bodyCenter = candidate
					+ Vector3.yAxis
						* (definition.agentHeight / 2 - groundOffset + OPENING_COMBAT.SPAWN_BODY_GROUND_CLEARANCE_STUDS)
				if #Workspace:GetPartBoundsInBox(CFrame.new(bodyCenter), bodySize, spawnBodyOverlapParams) > 0 then
					continue
				end
			end
			table.insert(usedPositions, candidate)
			local flatShieldTarget = Vector3.new(shieldCenter.X, candidate.Y, shieldCenter.Z)
			return if (flatShieldTarget - candidate).Magnitude > 1e-4
				then CFrame.lookAt(candidate, flatShieldTarget)
				else marker.CFrame
		end
	end

	return nil
end

local function publishDrop(position: Vector3, dropAt: number, facing: Vector3?): ()
	Workspace:SetAttribute(ATTRIBUTES.DROP_POSITION, position)
	Workspace:SetAttribute(ATTRIBUTES.DROP_AT, dropAt)
	Workspace:SetAttribute(ATTRIBUTES.DROP_INTENSITY, CONFIG.DROP_INTENSITY)
	Workspace:SetAttribute(ATTRIBUTES.DROP_KIND, CONFIG.LANDING.KIND_LANDING)
	Workspace:SetAttribute(ATTRIBUTES.DROP_FACING, facing or RaidLandingRules.GetFacing(position, shieldCenter))
	dropRevision += 1
	Workspace:SetAttribute(ATTRIBUTES.DROP_REVISION, dropRevision)
end

local function deployGroup(
	group: EnemyGroup,
	marker: BasePart,
	requestedShieldLevel: number,
	sourceId: string,
	openingRaid: boolean?,
	statMultiplier: number?,
	usedPositions: { Vector3 },
	random: Random,
	isCancelled: () -> boolean,
	models: { Model },
	onEnemySpawned: (Vector3) -> (),
	cueDrop: (Vector3) -> number,
	firstSpawnAt: number?,
	beforeFirstSpawn: (() -> ())?
): boolean
	if isCancelled() then
		return false
	end

	local effectiveShieldLevel = math.max(requestedShieldLevel, ShieldGenerator.GetLevel())
	local spawnCenter = getSpawnCenter(marker, effectiveShieldLevel, openingRaid)

	local function cueStableSpawnCenter(): boolean
		while true do
			refreshSpawnGroundRaycastFilter()
			spawnCenter = getSpawnCenter(marker, effectiveShieldLevel, openingRaid)
			local centerGround = raycastGround(spawnCenter)
			local dropPosition = if centerGround ~= nil then centerGround.Position else spawnCenter
			local dropAt = cueDrop(dropPosition)
			if not waitForServerTime(dropAt, isCancelled) or isCancelled() then
				return false
			end

			local latestShieldLevel = math.max(requestedShieldLevel, ShieldGenerator.GetLevel())
			if latestShieldLevel <= effectiveShieldLevel then
				return true
			end
			effectiveShieldLevel = latestShieldLevel
		end
	end

	if not cueStableSpawnCenter() then
		return false
	end

	if firstSpawnAt ~= nil and not waitForServerTime(firstSpawnAt, isCancelled) then
		return false
	end
	if isCancelled() then
		return false
	end
	if beforeFirstSpawn ~= nil then
		beforeFirstSpawn()
	end

	for memberIndex, enemyType in group do
		if isCancelled() then
			return false
		end
		local latestShieldLevel = math.max(requestedShieldLevel, ShieldGenerator.GetLevel())
		if latestShieldLevel > effectiveShieldLevel then
			effectiveShieldLevel = latestShieldLevel
			if not cueStableSpawnCenter() then
				return false
			end
		end
		refreshSpawnGroundRaycastFilter()
		local model: Model? = nil
		local spawnCFrame = getRandomSpawnCFrame(marker, spawnCenter, usedPositions, random, enemyType, openingRaid)
		if spawnCFrame == nil then
			warn(`[RaidArrival] Could not find separated navigable ground near {marker:GetFullName()} for {enemyType}`)
		else
			local succeeded, spawnError = xpcall(function()
				model = EnemySystem.Spawn(enemyType, spawnCFrame, {
					forceShieldTarget = true,
					sourceId = sourceId,
					openingRaid = openingRaid,
					statMultiplier = statMultiplier,
				})
			end, debug.traceback)
			if not succeeded then
				warn(`[RaidArrival] Failed to deploy {enemyType} at {marker:GetFullName()}:\n{spawnError}`)
			elseif model == nil then
				warn(`[RaidArrival] Failed to deploy {enemyType} at {marker:GetFullName()}`)
			else
				table.insert(models, model :: Model)
				onEnemySpawned((model :: Model):GetPivot().Position)
			end
		end

		if memberIndex < #group and not waitForDuration(getGroupMemberIntervalSeconds(), isCancelled) then
			return false
		end
	end
	return true
end

function RaidArrival.GetEstimatedDeploymentSeconds(count: number): number
	if count <= 0 then
		return 0
	end
	local duration = 0
	local groupSizes = buildGroupSizes(count)
	for groupIndex, groupSize in groupSizes do
		duration += getDropLeadSeconds() + math.max(0, groupSize - 1) * getGroupMemberIntervalSeconds()
		if groupIndex < #groupSizes then
			duration += getGroupIntervalSeconds()
		end
	end
	return duration
end

function RaidArrival.ClearDropPresentation()
	Workspace:SetAttribute(ATTRIBUTES.DROP_POSITION, Vector3.zero)
	Workspace:SetAttribute(ATTRIBUTES.DROP_AT, 0)
	Workspace:SetAttribute(ATTRIBUTES.DROP_INTENSITY, 0)
	Workspace:SetAttribute(ATTRIBUTES.DROP_KIND, CONFIG.LANDING.KIND_GROUP)
	Workspace:SetAttribute(ATTRIBUTES.DROP_FACING, Vector3.zero)
	dropRevision += 1
	Workspace:SetAttribute(ATTRIBUTES.DROP_REVISION, dropRevision)
end

function RaidArrival.GetDirectionPlan(
	directionSeed: number,
	enemyCount: number,
	shieldLevel: number,
	singleDirection: boolean?,
	openingRaid: boolean?
): { Vector3 }
	if not initialized then
		error("[RaidArrival] Init must be called before GetDirectionPlan", 2)
	end
	if not isFinite(directionSeed) or directionSeed < 1 or directionSeed % 1 ~= 0 then
		error("[RaidArrival] Direction-plan seed must be a positive integer", 2)
	end
	if
		not isFinite(enemyCount)
		or enemyCount < 1
		or enemyCount > CONFIG.GLOBAL_LIVING_ENEMY_CAP
		or enemyCount % 1 ~= 0
	then
		error(`[RaidArrival] Direction-plan enemy count must be between 1 and {CONFIG.GLOBAL_LIVING_ENEMY_CAP}`, 2)
	end
	if not isFinite(shieldLevel) or shieldLevel < 1 or shieldLevel % 1 ~= 0 then
		error("[RaidArrival] Direction-plan shield level must be a positive integer", 2)
	end
	getSpawnCenterDistanceForLevel(shieldLevel)

	refreshSpawnGroundRaycastFilter()
	local plan: { Vector3 } = {}
	for _, marker in selectDirections(directionSeed, #buildGroupSizes(enemyCount), singleDirection) do
		local spawnCenter = getSpawnCenter(marker, shieldLevel, openingRaid)
		local groundResult = raycastGround(spawnCenter)
		table.insert(plan, if groundResult ~= nil then groundResult.Position else spawnCenter)
	end
	return plan
end

function RaidArrival.GetFirstDropPlan(
	directionSeed: number,
	shieldLevel: number,
	singleDirection: boolean?,
	openingRaid: boolean?
): (Vector3, Vector3)
	local level = math.max(shieldLevel, ShieldGenerator.GetLevel())
	local position = RaidArrival.GetDirectionPlan(directionSeed, 1, level, singleDirection, openingRaid)[1]
	return position, RaidLandingRules.GetFacing(position, shieldCenter)
end

-- Returns the camera pose, its aim point, and the flat facing the landing should use so
-- the effect faces this camera. Tries both sides of the camp axis, then raises the camera,
-- until nothing blocks the view of the landing; falls back to the first candidate.
function RaidArrival.GetLandingShot(position: Vector3, towardShield: Vector3): (CFrame, Vector3, Vector3)
	local config = CONFIG.PRESENTATION.CUTSCENE.LANDING_SHOT
	refreshSpawnGroundRaycastFilter()
	local fallbackPose: CFrame? = nil
	local fallbackTarget: Vector3? = nil
	local fallbackDirection: Vector3? = nil
	for raise = 0, config.LINE_OF_SIGHT_MAX_RAISE_STUDS, config.LINE_OF_SIGHT_RAISE_STEP_STUDS do
		for _, side in { 1, -1 } do
			local direction = RaidCutsceneShotRules.GetShotDirection(towardShield, side, config)
			local ground = raycastGround(position + direction * config.CAMERA_BACK_STUDS)
			local pose, target = RaidCutsceneShotRules.Build(
				position,
				direction,
				if ground then ground.Position.Y else position.Y,
				config,
				raise
			)
			if fallbackPose == nil then
				fallbackPose, fallbackTarget, fallbackDirection = pose, target, direction
			end
			if Workspace:Raycast(pose.Position, target - pose.Position, spawnGroundRaycastParams) == nil then
				return pose, target, direction
			end
		end
	end
	return fallbackPose :: CFrame, fallbackTarget :: Vector3, fallbackDirection :: Vector3
end

function RaidArrival.Deploy(request: DeploymentRequest, isCancelled: () -> boolean): DeploymentResult
	if not initialized then
		error("[RaidArrival] Init must be called before Deploy", 2)
	end
	if type(request) ~= "table" or type((request :: any).enemies) ~= "table" then
		error("[RaidArrival] Deployment request must contain an enemies dictionary", 2)
	end
	if not isFinite(request.directionSeed) or request.directionSeed < 1 or request.directionSeed % 1 ~= 0 then
		error("[RaidArrival] Deployment directionSeed must be a positive integer", 2)
	end
	if not isFinite(request.shieldLevel) or request.shieldLevel < 1 or request.shieldLevel % 1 ~= 0 then
		error("[RaidArrival] Deployment shieldLevel must be a positive integer", 2)
	end
	if type(request.sourceId) ~= "string" or request.sourceId == "" then
		error("[RaidArrival] Deployment sourceId must be a non-empty string", 2)
	end
	if request.openingRaid ~= nil and type(request.openingRaid) ~= "boolean" then
		error("[RaidArrival] openingRaid must be a boolean when provided", 2)
	end
	if request.onDirectionFirstEnemySpawned ~= nil and type(request.onDirectionFirstEnemySpawned) ~= "function" then
		error("[RaidArrival] onDirectionFirstEnemySpawned must be a function when provided", 2)
	end
	if request.firstDropAt ~= nil and not isFinite(request.firstDropAt) then
		error("[RaidArrival] firstDropAt must be finite", 2)
	end
	if request.firstDropFacing ~= nil and not RaidLandingRules.IsValidFacing(request.firstDropFacing) then
		error("[RaidArrival] firstDropFacing must be a flat unit Vector3", 2)
	end
	if
		request.firstSpawnAt ~= nil
		and (
			not isFinite(request.firstSpawnAt)
			or (request.firstDropAt ~= nil and request.firstSpawnAt < request.firstDropAt)
		)
	then
		error("[RaidArrival] firstSpawnAt must be finite and follow the first drop", 2)
	end
	if
		request.beforeFirstSpawn ~= nil
		and (type(request.beforeFirstSpawn) ~= "function" or request.firstSpawnAt == nil)
	then
		error("[RaidArrival] beforeFirstSpawn requires a function and a firstSpawnAt deadline", 2)
	end
	getSpawnCenterDistanceForLevel(request.shieldLevel)

	local enemyTypes: { string } = {}
	local flattenedEnemies: { string } = {}
	local requestedCount = 0
	for enemyType, count in request.enemies do
		if type(enemyType) ~= "string" or enemyType == "" then
			error("[RaidArrival] Every deployment enemy type must be a non-empty string", 2)
		end
		if not EnemySystem.IsKnownType(enemyType) then
			error(`[RaidArrival] Deployment contains unknown enemy type {enemyType}`, 2)
		end
		if not isFinite(count) or count < 1 or count % 1 ~= 0 then
			error(`[RaidArrival] Deployment count for {enemyType} must be a positive integer`, 2)
		end
		requestedCount += count
		table.insert(enemyTypes, enemyType)
	end
	if requestedCount < 1 or requestedCount > CONFIG.GLOBAL_LIVING_ENEMY_CAP then
		error(`[RaidArrival] A deployment must request between 1 and {CONFIG.GLOBAL_LIVING_ENEMY_CAP} enemies`, 2)
	end
	table.sort(enemyTypes)

	for _, enemyType in enemyTypes do
		for _ = 1, request.enemies[enemyType] do
			table.insert(flattenedEnemies, enemyType)
		end
	end

	local groups: { EnemyGroup } = {}
	local flattenedIndex = 1
	for _, groupSize in buildGroupSizes(requestedCount) do
		local group: EnemyGroup = {}
		for _ = 1, groupSize do
			local enemyType = flattenedEnemies[flattenedIndex]
			if enemyType == nil then
				error("[RaidArrival] Group construction did not consume the requested enemies exactly", 2)
			end
			table.insert(group, enemyType)
			flattenedIndex += 1
		end
		table.insert(groups, group)
	end
	if flattenedIndex ~= requestedCount + 1 then
		error("[RaidArrival] Group construction did not consume the requested enemies exactly", 2)
	end

	local directions = selectDirections(request.directionSeed, #groups, request.singleDirection)
	local models: { Model } = {}
	local usedPositions: { Vector3 } = {}
	local random = Random.new()
	local reportedDirections: { [number]: boolean } = {}
	local function reportDirectionFirstEnemy(directionIndex: number, enemyPosition: Vector3)
		if reportedDirections[directionIndex] then
			return
		end
		reportedDirections[directionIndex] = true
		local callback = request.onDirectionFirstEnemySpawned
		if callback ~= nil then
			local succeeded, callbackError =
				xpcall(callback, debug.traceback, directionIndex, #directions, enemyPosition)
			if not succeeded then
				warn(`[RaidArrival] Direction first-enemy presentation callback failed:\n{callbackError}`)
			end
		end
	end
	local firstDropPublished = false
	for groupIndex, group in groups do
		local directionIndex = (groupIndex - 1) % #directions + 1
		local direction = directions[directionIndex]
		if
			not deployGroup(
				group,
				direction,
				request.shieldLevel,
				request.sourceId,
				request.openingRaid,
				request.statMultiplier,
				usedPositions,
				random,
				isCancelled,
				models,
				function(enemyPosition: Vector3)
					reportDirectionFirstEnemy(directionIndex, enemyPosition)
				end,
				function(dropPosition: Vector3): number
					local isFirstDrop = groupIndex == 1 and not firstDropPublished
					local dropAt = if isFirstDrop and request.firstDropAt ~= nil
						then request.firstDropAt
						else Workspace:GetServerTimeNow() + getDropLeadSeconds()
					firstDropPublished = true
					publishDrop(dropPosition, dropAt, if isFirstDrop then request.firstDropFacing else nil)
					return dropAt
				end,
				if groupIndex == 1 then request.firstSpawnAt else nil,
				if groupIndex == 1 then request.beforeFirstSpawn else nil
			)
		then
			break
		end
		if groupIndex < #groups and not waitForDuration(getGroupIntervalSeconds(), isCancelled) then
			break
		end
	end

	RaidArrival.ClearDropPresentation()
	return {
		models = models,
		failedCount = requestedCount - #models,
		cancelled = isCancelled(),
	}
end

local function validateSpawnDistanceConfig()
	if not isFinite(CONFIG.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS) or CONFIG.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS < 0 then
		error("[RaidArrival] Raid spawn-center extra clearance must be a finite non-negative number", 2)
	end
	for level = 1, #GameConfig.GENERATOR.LEVELS do
		local centerDistance = getSpawnCenterDistanceForLevel(level)
		if not isFinite(centerDistance) or centerDistance <= 0 then
			error(`[RaidArrival] Derived spawn-center distance for shield level {level} is invalid`, 2)
		end
	end
end

function RaidArrival.Init()
	if initialized then
		return
	end
	if
		not isFinite(CONFIG.DROP_LEAD_SECONDS)
		or CONFIG.DROP_LEAD_SECONDS < 0
		or not isFinite(CONFIG.LANDING.DROP_LEAD_SECONDS)
		or CONFIG.LANDING.DROP_LEAD_SECONDS <= 0
		or not isFinite(CONFIG.GROUP_INTERVAL_SECONDS)
		or CONFIG.GROUP_INTERVAL_SECONDS < 0
		or not isFinite(CONFIG.GROUP_MEMBER_INTERVAL_SECONDS)
		or CONFIG.GROUP_MEMBER_INTERVAL_SECONDS < 0
		or not isFinite(CONFIG.STATE_POLL_INTERVAL_SECONDS)
		or CONFIG.STATE_POLL_INTERVAL_SECONDS <= 0
	then
		error("[RaidArrival] Raid deployment timing values are invalid", 2)
	end
	if
		type(ATTRIBUTES.DROP_KIND) ~= "string"
		or ATTRIBUTES.DROP_KIND == ""
		or type(ATTRIBUTES.DROP_FACING) ~= "string"
		or ATTRIBUTES.DROP_FACING == ""
		or ATTRIBUTES.DROP_KIND == ATTRIBUTES.DROP_FACING
		or type(CONFIG.LANDING.KIND_LANDING) ~= "string"
		or CONFIG.LANDING.KIND_LANDING == ""
		or type(CONFIG.LANDING.KIND_GROUP) ~= "string"
		or CONFIG.LANDING.KIND_GROUP == ""
		or CONFIG.LANDING.KIND_LANDING == CONFIG.LANDING.KIND_GROUP
	then
		error("[RaidArrival] Raid landing attributes and kinds are invalid", 2)
	end
	if
		not isFinite(CONFIG.MIN_ATTACK_DIRECTIONS)
		or CONFIG.MIN_ATTACK_DIRECTIONS ~= 1
		or not isFinite(CONFIG.MAX_ATTACK_DIRECTIONS)
		or CONFIG.MAX_ATTACK_DIRECTIONS ~= 2
		or not isFinite(CONFIG.MAX_GROUP_SIZE)
		or CONFIG.MAX_GROUP_SIZE < 1
		or CONFIG.MAX_GROUP_SIZE % 1 ~= 0
		or not isFinite(CONFIG.SPAWN_OFFSET_MIN_RADIUS_STUDS)
		or CONFIG.SPAWN_OFFSET_MIN_RADIUS_STUDS < 0
		or not isFinite(CONFIG.SPAWN_OFFSET_MAX_RADIUS_STUDS)
		or CONFIG.SPAWN_OFFSET_MAX_RADIUS_STUDS <= CONFIG.SPAWN_OFFSET_MIN_RADIUS_STUDS
		or not isFinite(CONFIG.SPAWN_MIN_SEPARATION_STUDS)
		or CONFIG.SPAWN_MIN_SEPARATION_STUDS <= 0
		or not isFinite(CONFIG.SPAWN_OFFSET_SAMPLE_ATTEMPTS)
		or CONFIG.SPAWN_OFFSET_SAMPLE_ATTEMPTS < 1
		or CONFIG.SPAWN_OFFSET_SAMPLE_ATTEMPTS % 1 ~= 0
		or not isFinite(CONFIG.SPAWN_GROUND_RAY_HEIGHT_STUDS)
		or CONFIG.SPAWN_GROUND_RAY_HEIGHT_STUDS <= 0
		or not isFinite(CONFIG.SPAWN_GROUND_RAY_DEPTH_STUDS)
		or CONFIG.SPAWN_GROUND_RAY_DEPTH_STUDS <= CONFIG.SPAWN_GROUND_RAY_HEIGHT_STUDS
		or not isFinite(CONFIG.SPAWN_MIN_GROUND_NORMAL_Y)
		or CONFIG.SPAWN_MIN_GROUND_NORMAL_Y < 0
		or CONFIG.SPAWN_MIN_GROUND_NORMAL_Y > 1
		or not isFinite(CONFIG.REQUIRED_SPAWN_MARKER_COUNT)
		or CONFIG.REQUIRED_SPAWN_MARKER_COUNT < 2
		or CONFIG.REQUIRED_SPAWN_MARKER_COUNT % 1 ~= 0
		or CONFIG.MAX_ATTACK_DIRECTIONS > CONFIG.REQUIRED_SPAWN_MARKER_COUNT
		or not isFinite(CONFIG.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS)
		or CONFIG.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS < 0
		or not isFinite(CONFIG.DROP_INTENSITY)
		or CONFIG.DROP_INTENSITY < 0
	then
		error("[RaidArrival] Raid spawn-marker configuration is invalid", 2)
	end
	validateSpawnDistanceConfig()
	if isStudioFastMode() then
		if
			not isFinite(CONFIG.STUDIO_FAST_MODE.DROP_LEAD_SECONDS)
			or CONFIG.STUDIO_FAST_MODE.DROP_LEAD_SECONDS < 0
			or not isFinite(CONFIG.STUDIO_FAST_MODE.LANDING_DROP_LEAD_SECONDS)
			or CONFIG.STUDIO_FAST_MODE.LANDING_DROP_LEAD_SECONDS <= 0
			or not isFinite(CONFIG.STUDIO_FAST_MODE.GROUP_INTERVAL_SECONDS)
			or CONFIG.STUDIO_FAST_MODE.GROUP_INTERVAL_SECONDS < 0
			or not isFinite(CONFIG.STUDIO_FAST_MODE.GROUP_MEMBER_INTERVAL_SECONDS)
			or CONFIG.STUDIO_FAST_MODE.GROUP_MEMBER_INTERVAL_SECONDS < 0
		then
			error("[RaidArrival] Studio raid deployment timing values are invalid", 2)
		end
	end

	spawnMarkers = resolveSpawnMarkers()
	dropRevision = 0
	Workspace:SetAttribute(ATTRIBUTES.DROP_POSITION, Vector3.zero)
	Workspace:SetAttribute(ATTRIBUTES.DROP_AT, 0)
	Workspace:SetAttribute(ATTRIBUTES.DROP_INTENSITY, 0)
	Workspace:SetAttribute(ATTRIBUTES.DROP_KIND, CONFIG.LANDING.KIND_GROUP)
	Workspace:SetAttribute(ATTRIBUTES.DROP_FACING, Vector3.zero)
	Workspace:SetAttribute(ATTRIBUTES.DROP_REVISION, dropRevision)
	initialized = true
end

return table.freeze(RaidArrival)

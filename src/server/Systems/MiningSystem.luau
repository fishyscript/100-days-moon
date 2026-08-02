--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OreSpawner = require(script.Parent.OreSpawner)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type MiningRequest = {
	sequence: number,
	target: Instance?,
	hitPosition: Vector3,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

type ValidatedTarget = {
	node: Model,
	position: Vector3,
	normal: Vector3,
}

local ORE_NODE_TAG = "OreNode"

local MiningSystem = {
	Priority = 65,
}

local Packets = Network.Packets
local MiningImpactKind = Network.MiningImpactKind
local MiningRejectReason = Network.MiningRejectReason
local scheduledSwingAt: { [Player]: number } = {}
local requestWindows: { [Player]: RequestWindow } = {}
local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.IgnoreWater = false

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function requirePositiveNumber(value: number, label: string)
	if not isFiniteNumber(value) or value <= 0 then
		error(`[MiningSystem] {label} must be a positive finite number`, 2)
	end
end

local function requireNonnegativeNumber(value: number, label: string)
	if not isFiniteNumber(value) or value < 0 then
		error(`[MiningSystem] {label} must be a nonnegative finite number`, 2)
	end
end

local function validateConfig()
	requirePositiveNumber(GameConfig.MINING.PICKAXE_DAMAGE, "GameConfig.MINING.PICKAXE_DAMAGE")
	requirePositiveNumber(GameConfig.MINING.SWING_COOLDOWN_SECONDS, "GameConfig.MINING.SWING_COOLDOWN_SECONDS")
	requireNonnegativeNumber(
		GameConfig.MINING.SERVER_COOLDOWN_GRACE_SECONDS,
		"GameConfig.MINING.SERVER_COOLDOWN_GRACE_SECONDS"
	)
	requirePositiveNumber(GameConfig.MINING.REQUEST_WINDOW_SECONDS, "GameConfig.MINING.REQUEST_WINDOW_SECONDS")
	requirePositiveNumber(GameConfig.MINING.MAX_REQUESTS_PER_SECOND, "GameConfig.MINING.MAX_REQUESTS_PER_SECOND")
	requirePositiveNumber(GameConfig.MINING.REACH, "GameConfig.MINING.REACH")
	requireNonnegativeNumber(
		GameConfig.MINING.SERVER_RAYCAST_PADDING_STUDS,
		"GameConfig.MINING.SERVER_RAYCAST_PADDING_STUDS"
	)
	requirePositiveNumber(GameConfig.MINING.HIT_CONE_DEGREES, "GameConfig.MINING.HIT_CONE_DEGREES")
	if GameConfig.MINING.SERVER_COOLDOWN_GRACE_SECONDS >= GameConfig.MINING.SWING_COOLDOWN_SECONDS then
		error("[MiningSystem] Server cooldown grace must be less than the swing cooldown", 2)
	end
	if GameConfig.MINING.MAX_REQUESTS_PER_SECOND % 1 ~= 0 then
		error("[MiningSystem] Mining request limit must be an integer", 2)
	end
	if GameConfig.MINING.HIT_CONE_DEGREES > 360 then
		error("[MiningSystem] Mining hit cone cannot exceed 360 degrees", 2)
	end
end

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function resolveNode(target: Instance?): Model?
	local current: Instance? = target
	while current and current ~= Workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, ORE_NODE_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function isInSwingCone(root: BasePart, targetPosition: Vector3): boolean
	local offset = targetPosition - root.Position
	local horizontalOffset = Vector3.new(offset.X, 0, offset.Z)
	if horizontalOffset.Magnitude == 0 then
		return true
	end

	local look = root.CFrame.LookVector
	local horizontalLook = Vector3.new(look.X, 0, look.Z)
	if horizontalLook.Magnitude == 0 then
		return true
	end

	local halfAngle = math.rad(GameConfig.MINING.HIT_CONE_DEGREES / 2)
	return horizontalLook.Unit:Dot(horizontalOffset.Unit) >= math.cos(halfAngle)
end

local function validateRequestedTarget(
	player: Player,
	target: Instance?,
	claimedHitPosition: Vector3
): (ValidatedTarget?, number)
	local root = getRootPart(player)
	local character = player.Character
	if root == nil or character == nil or not isFiniteVector3(claimedHitPosition) then
		return nil, MiningRejectReason.InvalidTarget
	end

	local node = resolveNode(target)
	if node == nil or not node:IsDescendantOf(Workspace) or not OreSpawner.IsNodeTarget(node) then
		return nil, MiningRejectReason.InvalidTarget
	end
	local targetRadius = OreSpawner.GetTargetRadius(node)
	if targetRadius == nil or not isFiniteNumber(targetRadius) or targetRadius <= 0 then
		return nil, MiningRejectReason.InvalidTarget
	end

	local head = character:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else root.Position
	local claimedDirection = claimedHitPosition - origin
	local claimedDistance = claimedDirection.Magnitude
	if not isFiniteNumber(claimedDistance) or claimedDistance <= 0 then
		return nil, MiningRejectReason.InvalidTarget
	end

	local maximumRayDistance = GameConfig.MINING.REACH
		+ targetRadius
		+ (origin - root.Position).Magnitude
		+ GameConfig.MINING.SERVER_RAYCAST_PADDING_STUDS
	local rayDistance = math.min(claimedDistance + GameConfig.MINING.SERVER_RAYCAST_PADDING_STUDS, maximumRayDistance)
	lineOfSightParams.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(origin, claimedDirection.Unit * rayDistance, lineOfSightParams)
	if result == nil or not result.Instance:IsDescendantOf(node) then
		-- The client camera is offset from the head. A center retry keeps that parallax
		-- from rejecting a visible edge hit while preserving authoritative LOS and reach.
		local targetPosition = OreSpawner.GetTargetPosition(node)
		if targetPosition == nil then
			return nil, MiningRejectReason.InvalidTarget
		end
		local centerDirection = targetPosition - origin
		if not isFiniteVector3(centerDirection) or centerDirection.Magnitude <= 0 then
			return nil, MiningRejectReason.InvalidTarget
		end
		local centerRayDistance =
			math.min(centerDirection.Magnitude + GameConfig.MINING.SERVER_RAYCAST_PADDING_STUDS, maximumRayDistance)
		result = Workspace:Raycast(origin, centerDirection.Unit * centerRayDistance, lineOfSightParams)
		if result == nil or not result.Instance:IsDescendantOf(node) then
			return nil, MiningRejectReason.Obstructed
		end
	end

	local surfaceDistance = (result.Position - root.Position).Magnitude
	if not isFiniteNumber(surfaceDistance) or surfaceDistance > GameConfig.MINING.REACH then
		return nil, MiningRejectReason.TooFar
	end
	if not isInSwingCone(root, result.Position) then
		return nil, MiningRejectReason.OutsideCone
	end

	return {
		node = node,
		position = result.Position,
		normal = result.Normal,
	}, MiningRejectReason.None
end

local function allowRequest(player: Player): boolean
	local now = os.clock()
	local window = requestWindows[player]
	if window == nil or now - window.startedAt >= GameConfig.MINING.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = {
			startedAt = now,
			count = 1,
		}
		return true
	end
	if window.count >= GameConfig.MINING.MAX_REQUESTS_PER_SECOND then
		return false
	end
	window.count += 1
	return true
end

local function reserveSwing(player: Player): boolean
	local now = os.clock()
	local previousScheduledAt = scheduledSwingAt[player] or -math.huge
	local nextScheduledAt = previousScheduledAt + GameConfig.MINING.SWING_COOLDOWN_SECONDS
	if now < nextScheduledAt - GameConfig.MINING.SERVER_COOLDOWN_GRACE_SECONDS then
		return false
	end

	-- Early packets borrow from the next interval instead of increasing sustained mining speed.
	scheduledSwingAt[player] = math.max(now, nextScheduledAt)
	return true
end

local function sendRejectedFeedback(player: Player, sequence: number, reason: number)
	if player.Parent ~= Players then
		return
	end
	Packets.MiningFeedback.sendTo({
		sequence = sequence,
		accepted = false,
		reason = reason,
		kind = MiningImpactKind.None,
		target = nil,
		position = Vector3.zero,
		normal = Vector3.yAxis,
		healthRatio = 0,
		oreType = "",
	}, player)
end

local function getImpactKind(result: OreSpawner.DamageResult): number?
	if result.hitSize == nil then
		return nil
	elseif result.stageBroken then
		return if result.destroyed then MiningImpactKind.NodeBreak else MiningImpactKind.StageBreak
	end
	return MiningImpactKind.NodeHit
end

local function sendAcceptedFeedback(
	player: Player,
	sequence: number,
	validatedTarget: ValidatedTarget,
	result: OreSpawner.DamageResult
)
	local kind = getImpactKind(result)
	local material = result.material
	local healthRatio = result.healthRatio
	if kind == nil or material == nil or healthRatio == nil then
		warn("[MiningSystem] OreSpawner returned incomplete impact data")
		return
	end

	local networkTarget: Instance? = result.replacementTarget
	local clampedHealthRatio = math.clamp(healthRatio, 0, 1)
	local payload = {
		kind = kind,
		target = networkTarget,
		position = validatedTarget.position,
		normal = validatedTarget.normal,
		healthRatio = clampedHealthRatio,
		oreType = material,
	}
	Packets.MiningFeedback.sendTo({
		sequence = sequence,
		accepted = true,
		reason = MiningRejectReason.None,
		kind = payload.kind,
		target = payload.target,
		position = payload.position,
		normal = payload.normal,
		healthRatio = payload.healthRatio,
		oreType = payload.oreType,
	}, player)
	Packets.MiningImpact.sendToAllExcept({
		kind = payload.kind,
		target = payload.target,
		position = payload.position,
		normal = payload.normal,
		healthRatio = payload.healthRatio,
		oreType = payload.oreType,
	}, player)
end

local function spawnDrops(result: OreSpawner.DamageResult, player: Player)
	local rewards = result.rewards
	local dropPosition = result.dropPosition
	if rewards == nil or #rewards == 0 then
		return
	end
	if dropPosition == nil then
		warn("[MiningSystem] OreSpawner returned incomplete drop data")
		return
	end

	local totalCount = 0
	for _, reward in rewards do
		totalCount += reward.count
	end
	local emittedCount = 0
	for _, reward in rewards do
		for rewardIndex = 1, reward.count do
			emittedCount += 1
			local angle = (emittedCount - 1) / totalCount * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.MINING.DROP_SCATTER_RADIUS
			local itemPosition = dropPosition + offset + Vector3.yAxis * GameConfig.MINING.DROP_HEIGHT
			if WorldItemSystem.SpawnItem(reward.itemType, itemPosition, player) == nil then
				warn(`[MiningSystem] Could not spawn {reward.itemType} reward {rewardIndex} of {reward.count}`)
			end
		end
	end
end

local function handleMiningRequest(player: Player, request: MiningRequest)
	if player.Parent ~= Players or not allowRequest(player) then
		return
	end
	if not RunState.CanPlayerAct(player) then
		sendRejectedFeedback(player, request.sequence, MiningRejectReason.InvalidState)
		return
	end
	if LoadoutSystem.GetEquippedItemType(player) ~= "Pickaxe" then
		sendRejectedFeedback(player, request.sequence, MiningRejectReason.NotEquipped)
		return
	end
	if WorldItemSystem.GetDraggedItem(player) ~= nil then
		sendRejectedFeedback(player, request.sequence, MiningRejectReason.Busy)
		return
	end
	if not reserveSwing(player) then
		sendRejectedFeedback(player, request.sequence, MiningRejectReason.Cooldown)
		return
	end

	local validatedTarget, rejectReason = validateRequestedTarget(player, request.target, request.hitPosition)
	if validatedTarget == nil then
		sendRejectedFeedback(player, request.sequence, rejectReason)
		return
	end
	local requiredRewardCapacity =
		OreSpawner.GetRequiredRewardCapacity(validatedTarget.node, GameConfig.MINING.PICKAXE_DAMAGE)
	if requiredRewardCapacity == nil then
		sendRejectedFeedback(player, request.sequence, MiningRejectReason.InvalidTarget)
		return
	elseif requiredRewardCapacity > 0 and not WorldItemSystem.HasSpawnCapacity(requiredRewardCapacity) then
		sendRejectedFeedback(player, request.sequence, MiningRejectReason.Capacity)
		return
	end

	local result =
		OreSpawner.TryDamage(validatedTarget.node, GameConfig.MINING.PICKAXE_DAMAGE, validatedTarget.position)
	if not result.applied then
		sendRejectedFeedback(player, request.sequence, MiningRejectReason.InvalidTarget)
		return
	end

	spawnDrops(result, player)
	sendAcceptedFeedback(player, request.sequence, validatedTarget, result)
end

function MiningSystem.Init()
	validateConfig()
	Packets.MiningRequest.listen(function(request: MiningRequest, player: Player?)
		if player ~= nil then
			handleMiningRequest(player, request)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		scheduledSwingAt[player] = nil
		requestWindows[player] = nil
	end)
end

return MiningSystem

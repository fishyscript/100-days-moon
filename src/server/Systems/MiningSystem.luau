--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local ToolSwingCooldown = require(script.Parent.Parent.Modules.ToolSwingCooldown)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local OutcropSystem = require(script.Parent.OutcropSystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OreSpawner = require(script.Parent.OreSpawner)
local OpeningCoalSystem = require(script.Parent.OpeningCoalSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RunState = require(script.Parent.RunState)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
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

type DamageResult = OreSpawner.DamageResult

local ORE_NODE_TAG = "OreNode"

local MiningSystem = {
	Priority = 65,
}

local Packets = Network.Packets
local MiningImpactKind = Network.MiningImpactKind
local MiningRejectReason = Network.MiningRejectReason
local requestWindows: { [Player]: RequestWindow } = {}
local hitAcceptedCallbacks: { (Player, string) -> () } = {}
-- Fired when a hit mines a node out: player, NodeId, ore type.
local nodeDepletedCallbacks: { (Player, string, string) -> () } = {}
-- Fired for every accepted hit on a node: player, NodeId (the Burrower ambush).
local nodeHitCallbacks: { (Player, string) -> () } = {}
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

local function isNodeTarget(node: Model): boolean
	return OutcropSystem.IsNodeTarget(node) or OreSpawner.IsNodeTarget(node)
end

local function getTargetRadius(node: Model): number?
	if OutcropSystem.IsNodeTarget(node) then
		return OutcropSystem.GetTargetRadius(node)
	end
	return OreSpawner.GetTargetRadius(node)
end

local function getTargetPosition(node: Model): Vector3?
	if OutcropSystem.IsNodeTarget(node) then
		return OutcropSystem.GetTargetPosition(node)
	end
	return OreSpawner.GetTargetPosition(node)
end

local function getRequiredRewardCapacity(node: Model, damage: number): number?
	if OutcropSystem.IsNodeTarget(node) then
		return OutcropSystem.GetRequiredRewardCapacity(node, damage)
	end
	return OreSpawner.GetRequiredRewardCapacity(node, damage)
end

local function tryDamage(node: Model, damage: number, impactPosition: Vector3, player: Player): DamageResult
	if OutcropSystem.IsNodeTarget(node) then
		return OutcropSystem.TryDamage(node, damage, player)
	end
	return OreSpawner.TryDamage(node, damage, impactPosition)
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

local function resolveTargetNode(target: Instance?): (Model?, number?)
	local node = resolveNode(target)
	if node == nil or not node:IsDescendantOf(Workspace) or not isNodeTarget(node) then
		return nil, nil
	end
	local targetRadius = getTargetRadius(node)
	if targetRadius == nil or not isFiniteNumber(targetRadius) or targetRadius <= 0 then
		return nil, nil
	end
	return node, targetRadius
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

	local node, targetRadius = resolveTargetNode(target)
	if node == nil or targetRadius == nil then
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
		local targetPosition = getTargetPosition(node)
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

local function sendRejectedFeedback(player: Player, sequence: number, reason: number)
	if player.Parent ~= Players then
		return
	end
	Packets.MiningFeedback.sendTo({
		sequence = sequence,
		accepted = false,
		reason = reason,
		kind = MiningImpactKind.None,
		nodeId = "",
		target = nil,
		position = Vector3.zero,
		normal = Vector3.yAxis,
		healthRatio = 0,
		oreType = "",
	}, player)
end

local function getImpactKind(result: DamageResult): number?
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
	result: DamageResult
)
	local kind = getImpactKind(result)
	local material = result.material
	local healthRatio = result.healthRatio
	local nodeId = result.nodeId
	if kind == nil or material == nil or healthRatio == nil or nodeId == nil or nodeId == "" then
		warn("[MiningSystem] OreSpawner returned incomplete impact data")
		return
	end

	local networkTarget: Instance? = result.replacementTarget
	local clampedHealthRatio = math.clamp(healthRatio, 0, 1)
	local payload = {
		kind = kind,
		nodeId = nodeId,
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
		nodeId = payload.nodeId,
		target = payload.target,
		position = payload.position,
		normal = payload.normal,
		healthRatio = payload.healthRatio,
		oreType = payload.oreType,
	}, player)
	Packets.MiningImpact.sendToAllExcept({
		kind = payload.kind,
		nodeId = payload.nodeId,
		target = payload.target,
		position = payload.position,
		normal = payload.normal,
		healthRatio = payload.healthRatio,
		oreType = payload.oreType,
	}, player)
end

local function spawnDrops(result: DamageResult, player: Player, requiredCoal: boolean): number
	local rewards = result.rewards
	local dropPosition = result.dropPosition
	if rewards == nil or #rewards == 0 then
		return 0
	end
	if dropPosition == nil then
		warn("[MiningSystem] OreSpawner returned incomplete drop data")
		return 0
	end

	local totalCount = 0
	for _, reward in rewards do
		totalCount += reward.count
	end
	local emittedCount = 0
	local createdCount = 0
	for _, reward in rewards do
		for rewardIndex = 1, reward.count do
			emittedCount += 1
			local angle = (emittedCount - 1) / totalCount * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.MINING.DROP_SCATTER_RADIUS
			local itemPosition = dropPosition + offset + Vector3.yAxis * GameConfig.MINING.DROP_HEIGHT
			local item = if requiredCoal
					and result.nodeId
					and result.hitSize
				then OpeningCoalSystem.SpawnDrop(
					result.nodeId,
					result.hitSize,
					emittedCount,
					reward.itemType,
					itemPosition,
					player
				)
				else WorldItemSystem.SpawnItem(reward.itemType, itemPosition, player)
			if item == nil then
				warn(`[MiningSystem] Could not spawn {reward.itemType} reward {rewardIndex} of {reward.count}`)
			else
				item:SetAttribute("SourceOreNodeId", result.nodeId)
				createdCount += 1
			end
		end
	end
	return createdCount
end

local function reserveMiningSwing(player: Player): (UpgradeCatalog.PickaxeStats?, number)
	if not RunState.CanPlayerAct(player) then
		return nil, MiningRejectReason.InvalidState
	end
	local equippedItemType = LoadoutSystem.GetEquippedItemType(player)
	local pickaxeStats = if equippedItemType ~= nil then UpgradeCatalog.GetPickaxeStats(equippedItemType) else nil
	if pickaxeStats == nil then
		return nil, MiningRejectReason.NotEquipped
	end
	if WorldItemSystem.GetDraggedItem(player) ~= nil then
		return nil, MiningRejectReason.Busy
	end
	if
		not ToolSwingCooldown.Reserve(
			player,
			pickaxeStats.swingCooldownSeconds,
			GameConfig.MINING.SERVER_COOLDOWN_GRACE_SECONDS
		)
	then
		return nil, MiningRejectReason.Cooldown
	end
	return pickaxeStats, MiningRejectReason.None
end

local function applyAcceptedHit(
	player: Player,
	sequence: number,
	validatedTarget: ValidatedTarget,
	pickaxeStats: UpgradeCatalog.PickaxeStats
): (DamageResult?, number)
	local miningDamage = pickaxeStats.damage * ClassState.GetModifier(player, "miningDamageMultiplier")
	local requiredCoal = validatedTarget.node:GetAttribute("OpeningRequiredCoal") == true
	local requiredRewardCapacity = getRequiredRewardCapacity(validatedTarget.node, miningDamage)
	if requiredRewardCapacity == nil then
		return nil, MiningRejectReason.InvalidTarget
	elseif
		requiredRewardCapacity > 0
		and not requiredCoal
		and not WorldItemSystem.HasSpawnCapacity(requiredRewardCapacity)
	then
		return nil, MiningRejectReason.Capacity
	end

	local result = tryDamage(validatedTarget.node, miningDamage, validatedTarget.position, player)
	if not result.applied then
		return nil, MiningRejectReason.InvalidTarget
	end

	local createdDropCount = spawnDrops(result, player, requiredCoal)
	if createdDropCount > 0 then
		OnboardingAnalyticsSystem.RecordMilestone(player, "FirstOreDrop")
	end
	if result.stageBroken and createdDropCount > 0 then
		TutorialProgressSystem.RecordAction(player, "BreakOreStage", {
			currentSize = result.currentSize,
			destroyed = result.destroyed,
			hitSize = result.hitSize,
			nodeId = result.nodeId,
			stageBroken = true,
		})
	end
	sendAcceptedFeedback(player, sequence, validatedTarget, result)
	local hitNodeId = result.nodeId
	if hitNodeId ~= nil then
		for _, callback in nodeHitCallbacks do
			local succeeded, message = xpcall(function()
				callback(player, hitNodeId)
			end, debug.traceback)
			if not succeeded then
				warn(`[MiningSystem] Node-hit callback failed:\n{message}`)
			end
		end
	end
	local oreType = result.material
	if oreType ~= nil then
		for _, callback in hitAcceptedCallbacks do
			local succeeded, message = xpcall(function()
				callback(player, oreType)
			end, debug.traceback)
			if not succeeded then
				warn(`[MiningSystem] Hit-accepted callback failed:\n{message}`)
			end
		end
		local nodeId = result.nodeId
		if result.destroyed and nodeId ~= nil then
			for _, callback in nodeDepletedCallbacks do
				local succeeded, message = xpcall(function()
					callback(player, nodeId, oreType)
				end, debug.traceback)
				if not succeeded then
					warn(`[MiningSystem] Node-depleted callback failed:\n{message}`)
				end
			end
		end
	end
	return result, MiningRejectReason.None
end

local function handleMiningRequest(player: Player, request: MiningRequest): ()
	if player.Parent ~= Players or not allowRequest(player) then
		return
	end
	local pickaxeStats, swingReason = reserveMiningSwing(player)
	if pickaxeStats == nil then
		sendRejectedFeedback(player, request.sequence, swingReason)
		return
	end
	-- Reserve before validating aim: rejected targets still consume the shared swing.
	local validatedTarget, rejectReason = validateRequestedTarget(player, request.target, request.hitPosition)
	if validatedTarget == nil then
		sendRejectedFeedback(player, request.sequence, rejectReason)
		return
	end
	local result, hitReason = applyAcceptedHit(player, request.sequence, validatedTarget, pickaxeStats)
	if result == nil then
		sendRejectedFeedback(player, request.sequence, hitReason)
	end
end

local function rejectReasonName(reason: number): string
	for name, value in MiningRejectReason do
		if value == reason and type(name) == "string" then
			return name
		end
	end
	return tostring(reason)
end

-- Fires after every accepted hit with the node's ore type.
function MiningSystem.OnHitAccepted(callback: (Player, string) -> ())
	table.insert(hitAcceptedCallbacks, callback)
end

-- Fires after a hit that mines a node out (its last stage breaks), with the miner, the node's
-- NodeId and its ore type. MeteorShowerSystem logs MeteorNodeMined from it.
function MiningSystem.OnNodeDepleted(callback: (Player, string, string) -> ())
	table.insert(nodeDepletedCallbacks, callback)
end

-- Fires after every accepted hit on a node, with the miner and the node's NodeId, before the
-- hit-accepted and node-depleted callbacks. BurrowerSystem triggers occupied rocks from it.
-- Callbacks must not yield.
function MiningSystem.OnNodeHit(callback: (Player, string) -> ())
	table.insert(nodeHitCallbacks, callback)
end

function MiningSystem.StudioMineNode(player: Player, target: Instance): (boolean, string, Model?)
	if not RunService:IsStudio() or Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) ~= true then
		return false, "Gate:StudioFastModeOff", nil
	end
	if player.Parent ~= Players then
		return false, "InvalidState", nil
	end
	local pickaxeStats, swingReason = reserveMiningSwing(player)
	if pickaxeStats == nil then
		return false, rejectReasonName(swingReason), nil
	end
	local node = resolveTargetNode(target)
	local root = getRootPart(player)
	local position = if node then getTargetPosition(node) else nil
	if node == nil or root == nil or position == nil or not isFiniteVector3(position) then
		return false, "InvalidTarget", nil
	end
	local offset = root.Position - position
	local horizontal = Vector3.new(offset.X, 0, offset.Z)
	local result, hitReason = applyAcceptedHit(player, 0, {
		node = node,
		position = position,
		normal = if horizontal.Magnitude > 0 then horizontal.Unit else Vector3.yAxis,
	}, pickaxeStats)
	return result ~= nil, rejectReasonName(hitReason), if result then result.replacementTarget else nil
end

function MiningSystem.Init()
	validateConfig()
	Packets.MiningRequest.listen(function(request: MiningRequest, player: Player?)
		if player ~= nil then
			handleMiningRequest(player, request)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		requestWindows[player] = nil
	end)
end

return MiningSystem

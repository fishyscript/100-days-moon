--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local EnemySystem = require(script.Parent.EnemySystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type MeleeRequest = {
	sequence: number,
	target: Instance,
	hitPosition: Vector3,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

type ValidatedTarget = {
	model: Model,
	position: Vector3,
}

local CONFIG = GameConfig.MELEE
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME
local Packets = Network.Packets
local RejectReason = Network.MeleeRejectReason
local scheduledSwingAt: { [Player]: number } = {}
local requestWindows: { [Player]: RequestWindow } = {}

local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.IgnoreWater = false

local MeleeSystem = {
	Priority = 86,
}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function requirePositive(value: number, label: string)
	if not isFiniteNumber(value) or value <= 0 then
		error(`[MeleeSystem] {label} must be a positive finite number`, 2)
	end
end

local function validateConfig()
	local positiveValues: { [string]: number } = {
		DAMAGE = CONFIG.DAMAGE,
		REACH = CONFIG.REACH,
		HIT_CONE_DEGREES = CONFIG.HIT_CONE_DEGREES,
		SWING_COOLDOWN_SECONDS = CONFIG.SWING_COOLDOWN_SECONDS,
		SERVER_RAYCAST_PADDING_STUDS = CONFIG.SERVER_RAYCAST_PADDING_STUDS,
		REQUEST_WINDOW_SECONDS = CONFIG.REQUEST_WINDOW_SECONDS,
		MAX_REQUESTS_PER_SECOND = CONFIG.MAX_REQUESTS_PER_SECOND,
	}
	for label, value in positiveValues do
		requirePositive(value, `GameConfig.MELEE.{label}`)
	end
	if
		CONFIG.SERVER_COOLDOWN_GRACE_SECONDS < 0
		or CONFIG.SERVER_COOLDOWN_GRACE_SECONDS >= CONFIG.SWING_COOLDOWN_SECONDS
	then
		error("[MeleeSystem] Server cooldown grace is invalid", 2)
	end
	if CONFIG.HIT_CONE_DEGREES > 360 then
		error("[MeleeSystem] Hit cone cannot exceed 360 degrees", 2)
	end
end

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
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
	local halfAngle = math.rad(CONFIG.HIT_CONE_DEGREES / 2)
	return horizontalLook.Unit:Dot(horizontalOffset.Unit) >= math.cos(halfAngle)
end

local function validateTarget(player: Player, target: Instance, claimedHitPosition: Vector3): (ValidatedTarget?, number)
	local character = player.Character
	local root = getRootPart(player)
	local model = EnemySystem.ResolveEnemy(target)
	if
		character == nil
		or root == nil
		or model == nil
		or not EnemySystem.IsAlive(model)
		or not isFiniteVector3(claimedHitPosition)
	then
		return nil, RejectReason.InvalidTarget
	end

	local head = character:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else root.Position
	local direction = claimedHitPosition - origin
	if direction.Magnitude <= 0 then
		return nil, RejectReason.InvalidTarget
	end
	local maximumRayDistance = CONFIG.REACH + CONFIG.SERVER_RAYCAST_PADDING_STUDS + (origin - root.Position).Magnitude
	lineOfSightParams.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(
		origin,
		direction.Unit * math.min(direction.Magnitude + CONFIG.SERVER_RAYCAST_PADDING_STUDS, maximumRayDistance),
		lineOfSightParams
	)
	if result == nil or not result.Instance:IsDescendantOf(model) then
		local centerDirection = model:GetPivot().Position - origin
		if centerDirection.Magnitude <= 0 then
			return nil, RejectReason.InvalidTarget
		end
		result = Workspace:Raycast(
			origin,
			centerDirection.Unit
				* math.min(centerDirection.Magnitude + CONFIG.SERVER_RAYCAST_PADDING_STUDS, maximumRayDistance),
			lineOfSightParams
		)
		if result == nil or not result.Instance:IsDescendantOf(model) then
			return nil, RejectReason.Obstructed
		end
	end

	if (result.Position - root.Position).Magnitude > CONFIG.REACH then
		return nil, RejectReason.TooFar
	end
	if not isInSwingCone(root, result.Position) then
		return nil, RejectReason.OutsideCone
	end
	return {
		model = model,
		position = result.Position,
	}, RejectReason.None
end

local function chooseClosestTarget(player: Player, requestedTarget: ValidatedTarget): ValidatedTarget
	local root = getRootPart(player)
	if root == nil then
		return requestedTarget
	end
	local closest = requestedTarget
	local closestDistance = (requestedTarget.position - root.Position).Magnitude
	for _, candidate in CollectionService:GetTagged(ENEMY_TAG) do
		if not candidate:IsA("Model") or candidate == requestedTarget.model then
			continue
		end
		local validated = select(1, validateTarget(player, candidate, candidate:GetPivot().Position))
		if validated then
			local distance = (validated.position - root.Position).Magnitude
			if distance < closestDistance then
				closest = validated
				closestDistance = distance
			end
		end
	end
	return closest
end

local function allowRequest(player: Player): boolean
	local now = os.clock()
	local window = requestWindows[player]
	if window == nil or now - window.startedAt >= CONFIG.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = {
			startedAt = now,
			count = 1,
		}
		return true
	end
	if window.count >= CONFIG.MAX_REQUESTS_PER_SECOND then
		return false
	end
	window.count += 1
	return true
end

local function reserveSwing(player: Player): boolean
	local now = os.clock()
	local previousScheduledAt = scheduledSwingAt[player] or -math.huge
	local nextScheduledAt = previousScheduledAt + CONFIG.SWING_COOLDOWN_SECONDS
	if now < nextScheduledAt - CONFIG.SERVER_COOLDOWN_GRACE_SECONDS then
		return false
	end
	scheduledSwingAt[player] = math.max(now, nextScheduledAt)
	return true
end

local function sendFeedback(
	player: Player,
	sequence: number,
	accepted: boolean,
	reason: number,
	target: Model?,
	healthRatio: number,
	killed: boolean
)
	if player.Parent ~= Players then
		return
	end
	Packets.MeleeFeedback.sendTo({
		sequence = sequence,
		accepted = accepted,
		reason = reason,
		target = target,
		healthRatio = healthRatio,
		killed = killed,
	}, player)
end

local function reject(player: Player, request: MeleeRequest, reason: number)
	sendFeedback(player, request.sequence, false, reason, nil, 0, false)
end

local function handleRequest(player: Player, request: MeleeRequest)
	if player.Parent ~= Players or not allowRequest(player) then
		return
	end
	if not RunState.CanPlayerAct(player) then
		reject(player, request, RejectReason.InvalidState)
		return
	end
	if LoadoutSystem.GetEquippedItemType(player) ~= "SpaceKnife" then
		reject(player, request, RejectReason.NotEquipped)
		return
	end
	if WorldItemSystem.GetDraggedItem(player) ~= nil then
		reject(player, request, RejectReason.Busy)
		return
	end
	if not reserveSwing(player) then
		reject(player, request, RejectReason.Cooldown)
		return
	end

	local validated, reason = validateTarget(player, request.target, request.hitPosition)
	if validated == nil then
		reject(player, request, reason)
		return
	end
	validated = chooseClosestTarget(player, validated)
	local result = EnemySystem.Damage(validated.model, CONFIG.DAMAGE, player)
	if not result.applied then
		reject(player, request, RejectReason.InvalidTarget)
		return
	end
	sendFeedback(player, request.sequence, true, RejectReason.None, validated.model, result.healthRatio, result.killed)
end

function MeleeSystem.Init()
	validateConfig()
	Packets.MeleeRequest.listen(function(request: MeleeRequest, player: Player?)
		if player then
			handleRequest(player, request)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		scheduledSwingAt[player] = nil
		requestWindows[player] = nil
	end)
end

return MeleeSystem

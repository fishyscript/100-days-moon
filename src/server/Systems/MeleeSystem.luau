--!strict

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local ToolSwingCooldown = require(script.Parent.Parent.Modules.ToolSwingCooldown)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local MeleeWeaponRules = require(ReplicatedStorage.Shared.Modules.MeleeWeaponRules)
local MeleeHitRules = require(ReplicatedStorage.Shared.Modules.MeleeHitRules)
local EnemySystem = require(script.Parent.EnemySystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RunState = require(script.Parent.RunState)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type RequestDiagnostic = {
	weapon: string,
	distance: number?,
	angle: number?,
	actual: Model?,
	retargeted: boolean,
	before: number?,
	after: number?,
	headRay: MeleeHitRules.SurfaceDiagnostic?,
}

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
		PICKAXE_DAMAGE = CONFIG.PICKAXE.DAMAGE,
		PICKAXE_COOLDOWN = CONFIG.PICKAXE.SWING_COOLDOWN_SECONDS,
		PICKAXE_REACH = CONFIG.PICKAXE.REACH,
		PICKAXE_HIT_CONE_DEGREES = CONFIG.PICKAXE.HIT_CONE_DEGREES,
		REACH = CONFIG.REACH,
		HIT_CONE_DEGREES = CONFIG.HIT_CONE_DEGREES,
		SWING_COOLDOWN_SECONDS = CONFIG.SWING_COOLDOWN_SECONDS,
		SERVER_RAYCAST_PADDING_STUDS = CONFIG.SERVER_RAYCAST_PADDING_STUDS,
		INSIDE_TARGET_BOX_PADDING_STUDS = CONFIG.INSIDE_TARGET_BOX_PADDING_STUDS,
		REQUEST_WINDOW_SECONDS = CONFIG.REQUEST_WINDOW_SECONDS,
		MAX_REQUESTS_PER_SECOND = CONFIG.MAX_REQUESTS_PER_SECOND,
	}
	for label, value in positiveValues do
		requirePositive(value, `GameConfig.MELEE.{label}`)
	end
	if CONFIG.HIT_CONE_DEGREES > 360 or CONFIG.PICKAXE.HIT_CONE_DEGREES > 360 then
		error("[MeleeSystem] Hit cone cannot exceed 360 degrees", 2)
	end
	if
		not isFiniteNumber(CONFIG.SERVER_REACH_TOLERANCE_STUDS)
		or CONFIG.SERVER_REACH_TOLERANCE_STUDS < 0
		or CONFIG.SERVER_REACH_TOLERANCE_STUDS >= math.min(CONFIG.REACH, CONFIG.PICKAXE.REACH)
		or not isFiniteNumber(CONFIG.SERVER_CONE_TOLERANCE_DEGREES)
		or CONFIG.SERVER_CONE_TOLERANCE_DEGREES < 0
		or CONFIG.SERVER_CONE_TOLERANCE_DEGREES
			>= math.min(CONFIG.HIT_CONE_DEGREES, CONFIG.PICKAXE.HIT_CONE_DEGREES)
	then
		error("[MeleeSystem] Server geometry tolerance is invalid", 2)
	end
	if
		CONFIG.SERVER_COOLDOWN_GRACE_SECONDS < 0
		or CONFIG.SERVER_COOLDOWN_GRACE_SECONDS >= CONFIG.SWING_COOLDOWN_SECONDS
		or CONFIG.SERVER_COOLDOWN_GRACE_SECONDS >= CONFIG.PICKAXE.SWING_COOLDOWN_SECONDS
	then
		error("[MeleeSystem] Server cooldown grace is invalid", 2)
	end
end

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function recordSurface(diag: RequestDiagnostic, root: BasePart, surface: Vector3): ()
	local offset = surface - root.Position
	local horizontal = Vector3.new(offset.X, 0, offset.Z)
	local look = root.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	diag.distance = offset.Magnitude
	diag.angle = if horizontal.Magnitude > 0 and look.Magnitude > 0
		then math.deg(math.acos(math.clamp(look.Unit:Dot(horizontal.Unit), -1, 1)))
		else 0
end

local function diagnosticName(instance: Instance?): string
	return if instance then string.format("%q", instance.Name) else "nil"
end

local function diagnosticOtherEnemy(hit: Instance?, target: Model): boolean
	local current = hit
	while current do
		if current:IsA("Model") and CollectionService:HasTag(current, ENEMY_TAG) then
			return current ~= target
		end
		current = current.Parent
	end
	return false
end

local function logRequest(diag: RequestDiagnostic, player: Player, request: MeleeRequest, result: string): ()
	local headRay = diag.headRay
	print(string.format(
		"[MeleeDiag] S event=Request player=%q weapon=%s seq=%d requested=%s result=%s distance=%s angle=%s retargeted=%s actual=%s before=%s after=%s headTarget=%s headClaimHit=%s headClaimOtherEnemy=%s headPivotHit=%s headPivotOtherEnemy=%s headOriginInsideBox=%s headBoxFallback=%s",
		player.Name,
		diag.weapon,
		request.sequence,
		-- ByteNet delivers nil for an instance the server cannot resolve.
		if typeof(request.target) == "Instance" then string.format("%q", request.target.Name) else "nil",
		result,
		if diag.distance then string.format("%.2f", diag.distance) else "na",
		if diag.angle then string.format("%.2f", diag.angle) else "na",
		tostring(diag.retargeted),
		if diag.actual then string.format("%q", diag.actual.Name) else "nil",
		if diag.before then string.format("%.2f", diag.before) else "na",
		if diag.after then string.format("%.2f", diag.after) else "na",
		if headRay then diagnosticName(headRay.target) else "na",
		if headRay then diagnosticName(headRay.claimHit) else "na",
		if headRay then tostring(diagnosticOtherEnemy(headRay.claimHit, headRay.target)) else "na",
		if headRay then diagnosticName(headRay.pivotHit) else "na",
		if headRay then tostring(diagnosticOtherEnemy(headRay.pivotHit, headRay.target)) else "na",
		if headRay and headRay.originInsideBox ~= nil then tostring(headRay.originInsideBox) else "na",
		if headRay and headRay.boxFallback ~= nil then tostring(headRay.boxFallback) else "na"
	))
end

local function reasonName(reason: number): string
	for name, code in RejectReason do
		if code == reason then
			return name
		end
	end
	return "Unknown"
end

local function validateTarget(
	player: Player,
	target: Instance,
	claimedHitPosition: Vector3,
	diag: RequestDiagnostic?
): (ValidatedTarget?, number)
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
	local itemType = LoadoutSystem.GetEquippedItemType(player)
	local aimConfig = if itemType ~= nil and CONFIG.PICKAXE.ITEM_TYPES[itemType] then CONFIG.PICKAXE else CONFIG
	-- Only the server gets this fixed allowance for movement between impact and arrival.
	-- Resolve the enemy surface (or bounds when the head overlaps); the claimed point grants no reach.
	local reach = aimConfig.REACH + CONFIG.SERVER_REACH_TOLERANCE_STUDS
	local coneDegrees = math.min(360, aimConfig.HIT_CONE_DEGREES + CONFIG.SERVER_CONE_TOLERANCE_DEGREES)
	lineOfSightParams.FilterDescendantsInstances = { character }
	local headRay: MeleeHitRules.SurfaceDiagnostic? = nil
	if diag then
		headRay = { target = model }
		diag.headRay = headRay
	end
	local surface = MeleeHitRules.ResolveTargetSurface(
		Workspace,
		model,
		root.Position,
		origin,
		claimedHitPosition,
		reach,
		CONFIG.SERVER_RAYCAST_PADDING_STUDS,
		lineOfSightParams,
		CONFIG.INSIDE_TARGET_BOX_PADDING_STUDS,
		headRay
	)
	if surface == nil then
		return nil, RejectReason.Obstructed
	end
	if diag then
		recordSurface(diag, root, surface)
	end
	local geometryRejection =
		MeleeHitRules.GetGeometryRejection(root.Position, root.CFrame.LookVector, surface, reach, coneDegrees)
	if geometryRejection == "TooFar" then
		return nil, RejectReason.TooFar
	elseif geometryRejection == "OutsideCone" then
		return nil, RejectReason.OutsideCone
	elseif geometryRejection ~= "None" then
		return nil, RejectReason.InvalidTarget
	end
	return {
		model = model,
		position = surface,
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

local function reject(player: Player, request: MeleeRequest, reason: number, diag: RequestDiagnostic?): ()
	if diag then
		logRequest(diag, player, request, reasonName(reason))
	end
	sendFeedback(player, request.sequence, false, reason, nil, 0, false)
end

local function validateActionState(player: Player, diag: RequestDiagnostic?): number
	if not RunState.CanPlayerAct(player, "Combat") then
		return RejectReason.InvalidState
	end
	local equipped = LoadoutSystem.GetEquippedItemType(player)
	if diag then
		diag.weapon = equipped or "nil"
	end
	if MeleeWeaponRules.GetProfile(equipped, CONFIG) == nil then
		return RejectReason.NotEquipped
	end
	if WorldItemSystem.GetDraggedItem(player) ~= nil then
		return RejectReason.Busy
	end
	return RejectReason.None
end

local function handleRequest(player: Player, request: MeleeRequest): ()
	local diag: RequestDiagnostic? = nil
	if RunService:IsStudio() and Workspace:GetAttribute(CONFIG.DIAGNOSTICS_ATTRIBUTE_NAME) == true then
		-- Observe the replicated server equipment attribute for pre-validation exits.
		-- Existing loadout reads below replace it when authoritative validation runs.
		local equipped = player:GetAttribute("EquippedItemType")
		diag = { weapon = if type(equipped) == "string" then equipped else "nil", retargeted = false }
	end
	if player.Parent ~= Players then
		if diag then
			logRequest(diag, player, request, "PlayerLeft")
		end
		return
	end
	if not allowRequest(player) then
		if diag then
			logRequest(diag, player, request, "RateLimited")
		end
		return
	end
	local actionReason = validateActionState(player, diag)
	if actionReason ~= RejectReason.None then
		reject(player, request, actionReason, diag)
		return
	end
	local itemType = LoadoutSystem.GetEquippedItemType(player)
	local profile = MeleeWeaponRules.GetProfile(itemType, CONFIG)
	if diag then
		diag.weapon = itemType or "nil"
	end
	if profile == nil then
		reject(player, request, RejectReason.NotEquipped, diag)
		return
	end
	if not ToolSwingCooldown.Reserve(player, profile.SWING_COOLDOWN_SECONDS, CONFIG.SERVER_COOLDOWN_GRACE_SECONDS) then
		reject(player, request, RejectReason.Cooldown, diag)
		return
	end

	local validated, reason = validateTarget(player, request.target, request.hitPosition, diag)
	if validated == nil then
		reject(player, request, reason, diag)
		return
	end
	local requestedModel = validated.model
	validated = chooseClosestTarget(player, validated)
	if diag then
		diag.actual = validated.model
		diag.retargeted = validated.model ~= requestedModel
		local root = getRootPart(player)
		if root then
			recordSurface(diag, root, validated.position)
		end
	end
	local humanoid = validated.model:FindFirstChildOfClass("Humanoid")
	local previousHealth = if humanoid then humanoid.Health else 0
	local result = EnemySystem.Damage(
		validated.model,
		profile.DAMAGE * ClassState.GetModifier(player, "meleeDamageMultiplier"),
		player
	)
	if diag then
		diag.before = previousHealth
		diag.after = if humanoid then humanoid.Health else 0
	end
	if not result.applied then
		reject(player, request, RejectReason.InvalidTarget, diag)
		return
	end
	TutorialProgressSystem.RecordAcceptedAction(player, "HitEnemy", {
		weaponId = itemType,
	})
	local damageApplied = if humanoid then math.max(0, previousHealth - humanoid.Health) else 0
	local sourceAttribute = validated.model:GetAttribute(GameConfig.RAIDS.PRESENTATION.ENEMY_SOURCE_ATTRIBUTE_NAME)
	local sourceId = if typeof(sourceAttribute) == "string" then sourceAttribute else nil
	OnboardingAnalyticsSystem.RecordCombatAction(player, "Hit", damageApplied, sourceId)
	if result.killed then
		OnboardingAnalyticsSystem.RecordCombatAction(player, "Kill", nil, sourceId)
	end
	if diag then
		logRequest(diag, player, request, "Accepted")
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
		requestWindows[player] = nil
	end)
end

return MeleeSystem

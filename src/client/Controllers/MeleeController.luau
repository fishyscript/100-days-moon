--!strict

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CombatFeedbackConfig = require(ReplicatedStorage.Shared.Config.CombatFeedbackConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local MeleeWeaponRules = require(ReplicatedStorage.Shared.Modules.MeleeWeaponRules)
local MeleeHitRules = require(ReplicatedStorage.Shared.Modules.MeleeHitRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CameraModeController = require(script.Parent.CameraModeController)
local EnemyHUDController = require(script.Parent.EnemyHUDController)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)
local InteractionController = require(script.Parent.InteractionController)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

type AcquisitionDiagnostic = {
	stage: string,
	reason: string,
	distance: number?,
	angle: number?,
	assisted: boolean,
	headRay: MeleeHitRules.SurfaceDiagnostic?,
}

type MeleeAim = {
	target: Model,
	position: Vector3,
}

type MeleeFeedbackData = {
	sequence: number,
	accepted: boolean,
	reason: number,
	target: Instance?,
	healthRatio: number,
	killed: boolean,
}

type PendingStrikeFeedback = {
	track: AnimationTrack?,
	swingRevision: number,
	hitPosition: Vector3,
	pickaxe: boolean,
}

local CONFIG = GameConfig.MELEE
local FEEDBACK = CONFIG.FEEDBACK
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME
local SWING_BUTTON_NAME = "SwingButton"
local PRIMARY_ACTION_SOURCE = "Melee"
local SEQUENCE_MODULUS = 65536
local TARGET_UPDATE_INTERVAL = 1 / CONFIG.TARGET_UPDATE_HZ
local VECTOR_EPSILON = 1e-4
local HIT_CONFIRM = CombatFeedbackConfig.HIT_CONFIRM
local KILL_CONFIRM_OPTIONS: SoundCues.PlayOptions = table.freeze({ pitch = HIT_CONFIRM.KILL_PITCH })
local PICKAXE_HIT_OPTIONS: SoundCues.PlayOptions = table.freeze({ pitch = HIT_CONFIRM.PICKAXE_HIT_PITCH })

local localPlayer = Players.LocalPlayer
local Packets = Network.Packets
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = false

local currentAim: MeleeAim? = nil
local cachedAnimator: Animator? = nil
local cachedTrack: AnimationTrack? = nil
local activeTrack: AnimationTrack? = nil
local activePresentationTool: Tool? = nil
local lastSwingAt = -math.huge
local swingRevision = 0
local requestSequence = 0
local pendingFeedback: { [number]: PendingStrikeFeedback } = {}
local targetElapsed = 0
local warnedAnimationFallback = false
local swingButton: GuiButton? = nil
-- Hold to attack, like hold to mine: while the attack input is held, the knife swings again as
-- soon as its cooldown allows and an enemy is in reach (release list item 6, 2026-11-05).
local attackHeld = false
local touchAttackInput: InputObject? = nil
local touchAttackConnection: RBXScriptConnection? = nil
local holdWakeRevision = 0
local hitStopRevision = 0
local hapticEffect: HapticEffect? = nil

local swingAnimation = Instance.new("Animation")
swingAnimation.Name = "SpaceKnifeSwing"
swingAnimation.AnimationId = assert(
	PlayerAnimationConfig.Resolve("SpaceKnifeSwing"),
	"[MeleeController] SpaceKnifeSwing must resolve to an animation ID"
)

local MeleeController = {
	Priority = 31,
}

local function diagnosticsEnabled(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(CONFIG.DIAGNOSTICS_ATTRIBUTE_NAME) == true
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

local function reasonName(reason: number): string
	for name, code in Network.MeleeRejectReason do
		if code == reason and type(name) == "string" then
			return name
		end
	end
	return "Unknown"
end

local function newDiagnostic(): AcquisitionDiagnostic?
	if not diagnosticsEnabled() then
		return nil
	end
	return { stage = "Camera", reason = "NoEnemyHit", assisted = false }
end

local function recordGeometry(
	diag: AcquisitionDiagnostic,
	stage: string,
	reason: string,
	root: BasePart,
	point: Vector3
): ()
	local offset = point - root.Position
	local horizontal = Vector3.new(offset.X, 0, offset.Z)
	local look = root.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	diag.stage = stage
	diag.reason = reason
	diag.distance = offset.Magnitude
	diag.angle = if horizontal.Magnitude > 0 and look.Magnitude > 0
		then math.deg(math.acos(math.clamp(look.Unit:Dot(horizontal.Unit), -1, 1)))
		else 0
end

local function logAcquisition(
	diag: AcquisitionDiagnostic,
	event: string,
	weapon: string,
	sequence: number?,
	revision: number,
	aim: MeleeAim?,
	resolution: string,
	result: string
): ()
	local headRay = diag.headRay
	print(
		string.format(
			"[MeleeDiag] C event=%s weapon=%s seq=%s rev=%d aim=%s target=%s stage=%s reason=%s distance=%s angle=%s assisted=%s resolution=%s result=%s headTarget=%s headClaimHit=%s headClaimOtherEnemy=%s headPivotHit=%s headPivotOtherEnemy=%s headOriginInsideBox=%s headBoxFallback=%s",
			event,
			weapon,
			if sequence then tostring(sequence) else "pending",
			revision,
			tostring(aim ~= nil),
			diagnosticName(if aim then aim.target else nil),
			diag.stage,
			diag.reason,
			if diag.distance then string.format("%.2f", diag.distance) else "na",
			if diag.angle then string.format("%.2f", diag.angle) else "na",
			tostring(diag.assisted),
			resolution,
			result,
			if headRay then diagnosticName(headRay.target) else "na",
			if headRay then diagnosticName(headRay.claimHit) else "na",
			if headRay then tostring(diagnosticOtherEnemy(headRay.claimHit, headRay.target)) else "na",
			if headRay then diagnosticName(headRay.pivotHit) else "na",
			if headRay then tostring(diagnosticOtherEnemy(headRay.pivotHit, headRay.target)) else "na",
			if headRay and headRay.originInsideBox ~= nil then tostring(headRay.originInsideBox) else "na",
			if headRay and headRay.boxFallback ~= nil then tostring(headRay.boxFallback) else "na"
		)
	)
end

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function validateFeedbackConfig()
	if
		not isFiniteNumber(FEEDBACK.HIT_STOP_SECONDS)
		or FEEDBACK.HIT_STOP_SECONDS < 0
		or not isFiniteNumber(FEEDBACK.CAMERA_IMPACT_STRENGTH)
		or FEEDBACK.CAMERA_IMPACT_STRENGTH <= 0
		or not isFiniteNumber(FEEDBACK.CAMERA_KILL_IMPACT_STRENGTH)
		or FEEDBACK.CAMERA_KILL_IMPACT_STRENGTH < FEEDBACK.CAMERA_IMPACT_STRENGTH
		or not isFiniteNumber(FEEDBACK.CAMERA_TOUCH_MULTIPLIER)
		or FEEDBACK.CAMERA_TOUCH_MULTIPLIER <= 0
		or not isFiniteNumber(FEEDBACK.HAPTIC_RADIUS_STUDS)
		or FEEDBACK.HAPTIC_RADIUS_STUDS <= 0
		or not isFiniteNumber(FEEDBACK.RETICLE_HIT_SCALE)
		or FEEDBACK.RETICLE_HIT_SCALE < 1
		or not isFiniteNumber(FEEDBACK.RETICLE_KILL_SCALE)
		or FEEDBACK.RETICLE_KILL_SCALE < FEEDBACK.RETICLE_HIT_SCALE
		or not isFiniteNumber(FEEDBACK.TRAIL_DURATION_SECONDS)
		or FEEDBACK.TRAIL_DURATION_SECONDS <= 0
		or not isFiniteNumber(FEEDBACK.RETICLE_READY_TRANSPARENCY)
		or FEEDBACK.RETICLE_READY_TRANSPARENCY < 0
		or FEEDBACK.RETICLE_READY_TRANSPARENCY > 1
		or not isFiniteNumber(FEEDBACK.RETICLE_BLOCKED_TRANSPARENCY)
		or FEEDBACK.RETICLE_BLOCKED_TRANSPARENCY < 0
		or FEEDBACK.RETICLE_BLOCKED_TRANSPARENCY > 1
		or not isFiniteNumber(FEEDBACK.RETICLE_TARGET_MAX_DISTANCE_STUDS)
		or FEEDBACK.RETICLE_TARGET_MAX_DISTANCE_STUDS <= CONFIG.REACH
		or not isFiniteNumber(FEEDBACK.RETICLE_TARGET_DESKTOP_RADIUS_PIXELS)
		or FEEDBACK.RETICLE_TARGET_DESKTOP_RADIUS_PIXELS <= 0
		or not isFiniteNumber(FEEDBACK.RETICLE_TARGET_TOUCH_RADIUS_PIXELS)
		or FEEDBACK.RETICLE_TARGET_TOUCH_RADIUS_PIXELS < FEEDBACK.RETICLE_TARGET_DESKTOP_RADIUS_PIXELS
		or typeof(FEEDBACK.RETICLE_HIT_COLOR) ~= "Color3"
		or typeof(FEEDBACK.RETICLE_KILL_COLOR) ~= "Color3"
		or typeof(FEEDBACK.RETICLE_READY_COLOR) ~= "Color3"
		or typeof(FEEDBACK.RETICLE_BLOCKED_COLOR) ~= "Color3"
	then
		error("[MeleeController] GameConfig.MELEE.FEEDBACK is invalid", 2)
	end
	if
		not isFiniteNumber(CONFIG.SWING_COOLDOWN_SECONDS)
		or CONFIG.SWING_COOLDOWN_SECONDS <= 0
		or not isFiniteNumber(CONFIG.PENDING_RESPONSE_TIMEOUT_SECONDS)
		or CONFIG.PENDING_RESPONSE_TIMEOUT_SECONDS <= 0
		or not isFiniteNumber(CONFIG.ANIMATION_PLAYBACK_SPEED)
		or CONFIG.ANIMATION_PLAYBACK_SPEED <= 0
		or not isFiniteNumber(CONFIG.ANIMATION_HIT_FALLBACK_SECONDS)
		or CONFIG.ANIMATION_HIT_FALLBACK_SECONDS <= 0
		or CONFIG.ANIMATION_HIT_FALLBACK_SECONDS >= CONFIG.SWING_COOLDOWN_SECONDS
		or type(CONFIG.ANIMATION_MARKER) ~= "string"
		or CONFIG.ANIMATION_MARKER == ""
	then
		error("[MeleeController] GameConfig.MELEE swing configuration is invalid", 2)
	end
end

local function findTaggedAncestor(instance: Instance, tagName: string): Instance?
	local current: Instance? = instance
	while current and current ~= Workspace do
		if CollectionService:HasTag(current, tagName) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function getRootPart(): BasePart?
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function getEquippedTool(): Tool?
	local character = localPlayer.Character
	if character == nil then
		return nil
	end
	for _, child in character:GetChildren() do
		if
			child:IsA("Tool")
			and MeleeWeaponRules.GetProfile(child:GetAttribute("ItemType") :: string?, CONFIG) ~= nil
		then
			return child
		end
	end
	return nil
end

local trailConnection: RBXScriptConnection? = nil

local function observeToolTrail(instance: Instance): ()
	if not instance:IsA("Trail") or instance.Name ~= FEEDBACK.TRAIL_NAME then
		return
	end
	local tool = instance:FindFirstAncestorOfClass("Tool")
	if tool and MeleeWeaponRules.GetProfile(tool:GetAttribute("ItemType") :: string?, CONFIG) ~= nil then
		GraphicsQuality.SuppressInPerformanceMode(instance)
	end
end

local function observeCharacterTrails(character: Model): ()
	if trailConnection then
		trailConnection:Disconnect()
	end
	trailConnection = character.DescendantAdded:Connect(observeToolTrail)
	for _, instance in character:GetDescendants() do
		observeToolTrail(instance)
	end
end

local function setToolTrail(tool: Tool?, enabled: boolean): ()
	if tool == nil then
		return
	end
	local trail = tool:FindFirstChild(FEEDBACK.TRAIL_NAME, true)
	if trail and trail:IsA("Trail") then
		GraphicsQuality.SuppressInPerformanceMode(trail)
		GraphicsQuality.SetEnabled(trail, enabled)
	end
end

local function playToolSound(tool: Tool?, soundName: string)
	if tool == nil then
		return
	end
	local sound = tool:FindFirstChild(soundName, true)
	if sound and sound:IsA("Sound") then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
	end
end

local function playMeleeSwingSound()
	local audio = GameConfig.AUDIO.COMBAT
	local folder = SoundService:FindFirstChild(audio.FOLDER_NAME)
	local sound = if folder then folder:FindFirstChild(audio.MELEE_SWING_SOUND_NAME) else nil
	if sound and sound:IsA("Sound") then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
	end
end

local function getAimViewportPosition(): Vector2
	local visorPosition = HelmetVisorHUDController.GetAimViewportPosition()
	if visorPosition then
		return visorPosition
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local camera = Workspace.CurrentCamera
		if camera then
			return camera.ViewportSize / 2
		end
	end
	local topLeftInset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - topLeftInset
end

local function refreshRaycastFilter()
	local character = localPlayer.Character
	raycastParams.FilterDescendantsInstances = if character then { character } else {}
end

local function raycastFromViewport(viewportPosition: Vector2, distance: number): RaycastResult?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if camera == nil or root == nil then
		return nil
	end
	local ray = camera:ViewportPointToRay(viewportPosition.X, viewportPosition.Y)
	local rayLength = (ray.Origin - root.Position).Magnitude + distance
	return Workspace:Raycast(ray.Origin, ray.Direction * rayLength, raycastParams)
end

local function isActionAvailable(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME) ~= true
		and MeleeWeaponRules.GetProfile(localPlayer:GetAttribute("EquippedItemType") :: string?, CONFIG) ~= nil
		and not InteractionController.IsDraggingWorldItem()
end

local function getAimConfig()
	local itemType = localPlayer:GetAttribute("EquippedItemType")
	return if type(itemType) == "string" and CONFIG.PICKAXE.ITEM_TYPES[itemType] then CONFIG.PICKAXE else CONFIG
end

local function aimFromResult(result: RaycastResult?, diag: AcquisitionDiagnostic?): MeleeAim?
	if result == nil then
		return nil
	end
	local target = findTaggedAncestor(result.Instance, ENEMY_TAG)
	local root = getRootPart()
	if
		target == nil
		or not target:IsA("Model")
		or root == nil
		or not target:IsDescendantOf(Workspace)
		or target:GetAttribute("EnemyDead") == true
	then
		return nil
	end
	local humanoid = target:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	local aimConfig = getAimConfig()
	local cameraReason = MeleeHitRules.GetGeometryRejection(
		root.Position,
		root.CFrame.LookVector,
		result.Position,
		aimConfig.REACH,
		aimConfig.HIT_CONE_DEGREES
	)
	if diag then
		diag.headRay = nil
		recordGeometry(diag, "CameraSurface", cameraReason, root, result.Position)
	end
	if cameraReason ~= "None" then
		return nil
	end
	local character = localPlayer.Character
	local head = if character then character:FindFirstChild("Head") else nil
	local origin = if head and head:IsA("BasePart") then head.Position else root.Position
	-- Camera visibility alone can see around cover. Match the server's head-origin
	-- ray after the cheap geometry check; these extra rays run only for in-reach candidates.
	local headRay: MeleeHitRules.SurfaceDiagnostic? = nil
	if diag then
		headRay = { target = target }
		diag.headRay = headRay
	end
	local surface = MeleeHitRules.ResolveTargetSurface(
		Workspace,
		target,
		root.Position,
		origin,
		result.Position,
		aimConfig.REACH,
		CONFIG.SERVER_RAYCAST_PADDING_STUDS,
		raycastParams,
		CONFIG.INSIDE_TARGET_BOX_PADDING_STUDS,
		headRay
	)
	if surface == nil then
		if diag then
			diag.stage = "HeadRay"
			diag.reason = "NoSurface"
			diag.distance = nil
			diag.angle = nil
		end
		return nil
	end
	local headReason = MeleeHitRules.GetGeometryRejection(
		root.Position,
		root.CFrame.LookVector,
		surface,
		aimConfig.REACH,
		aimConfig.HIT_CONE_DEGREES
	)
	if diag then
		recordGeometry(diag, "HeadSurface", headReason, root, surface)
	end
	if headReason ~= "None" then
		return nil
	end
	return {
		target = target,
		position = surface,
	}
end

local function getAimAssistRadius(): number
	local aimConfig = getAimConfig()
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then aimConfig.AIM_ASSIST_TOUCH_RADIUS_PIXELS
		else aimConfig.AIM_ASSIST_DESKTOP_RADIUS_PIXELS
end

local function getAssistedAim(viewportPosition: Vector2): MeleeAim?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if camera == nil or root == nil then
		return nil
	end
	local bestAim: MeleeAim? = nil
	local bestWorldDistance = math.huge
	local maximumScreenDistance = getAimAssistRadius()
	for _, candidate in CollectionService:GetTagged(ENEMY_TAG) do
		if
			not candidate:IsA("Model")
			or not candidate:IsDescendantOf(Workspace)
			or candidate:GetAttribute("EnemyDead") == true
		then
			continue
		end
		local center = candidate:GetPivot().Position
		local worldDistance = (center - root.Position).Magnitude
		local projectedPoint, onScreen = camera:WorldToViewportPoint(center)
		local screenDistance = (Vector2.new(projectedPoint.X, projectedPoint.Y) - viewportPosition).Magnitude
		if not onScreen or screenDistance > maximumScreenDistance or worldDistance >= bestWorldDistance then
			continue
		end
		-- The server measures reach to the struck surface, not the model pivot. Raycast first so
		-- large enemies become ready at the same visible distance that the server accepts.
		local direction = center - camera.CFrame.Position
		if direction.Magnitude <= VECTOR_EPSILON then
			continue
		end
		local result = Workspace:Raycast(
			camera.CFrame.Position,
			direction.Unit * (direction.Magnitude + CONFIG.SERVER_RAYCAST_PADDING_STUDS),
			raycastParams
		)
		local aim = aimFromResult(result)
		if aim and aim.target == candidate then
			bestAim = aim
			bestWorldDistance = worldDistance
		end
	end
	return bestAim
end

local function getReticleTargetRadius(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then FEEDBACK.RETICLE_TARGET_TOUCH_RADIUS_PIXELS
		else FEEDBACK.RETICLE_TARGET_DESKTOP_RADIUS_PIXELS
end

local function getReticleCandidate(viewportPosition: Vector2): Model?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if camera == nil or root == nil then
		return nil
	end
	local bestCandidate: Model? = nil
	local bestScreenDistance = getReticleTargetRadius()
	local bestWorldDistance = math.huge
	for _, candidate in CollectionService:GetTagged(ENEMY_TAG) do
		if
			not candidate:IsA("Model")
			or not candidate:IsDescendantOf(Workspace)
			or candidate:GetAttribute("EnemyDead") == true
		then
			continue
		end
		local humanoid = candidate:FindFirstChildOfClass("Humanoid")
		if humanoid == nil or humanoid.Health <= 0 then
			continue
		end
		local center = candidate:GetPivot().Position
		local worldDistance = (center - root.Position).Magnitude
		if worldDistance > FEEDBACK.RETICLE_TARGET_MAX_DISTANCE_STUDS then
			continue
		end
		local projectedPoint, onScreen = camera:WorldToViewportPoint(center)
		local screenDistance = (Vector2.new(projectedPoint.X, projectedPoint.Y) - viewportPosition).Magnitude
		if
			not onScreen
			or screenDistance > bestScreenDistance
			or (screenDistance == bestScreenDistance and worldDistance >= bestWorldDistance)
		then
			continue
		end
		bestCandidate = candidate
		bestScreenDistance = screenDistance
		bestWorldDistance = worldDistance
	end
	return bestCandidate
end

local function getAimState(diag: AcquisitionDiagnostic?): (MeleeAim?, boolean)
	local viewportPosition = getAimViewportPosition()
	local aim = aimFromResult(raycastFromViewport(viewportPosition, getAimConfig().REACH), diag)
	if aim == nil then
		aim = getAssistedAim(viewportPosition)
		if diag then
			diag.assisted = aim ~= nil
		end
	end
	return aim, aim ~= nil or getReticleCandidate(viewportPosition) ~= nil
end

local function refreshLockedAim(lockedAim: MeleeAim, diag: AcquisitionDiagnostic?): MeleeAim?
	local camera = Workspace.CurrentCamera
	if camera == nil or not lockedAim.target:IsDescendantOf(Workspace) then
		return nil
	end
	local direction = lockedAim.target:GetPivot().Position - camera.CFrame.Position
	if direction.Magnitude <= VECTOR_EPSILON then
		return nil
	end
	local result = Workspace:Raycast(
		camera.CFrame.Position,
		direction.Unit * (direction.Magnitude + CONFIG.SERVER_RAYCAST_PADDING_STUDS),
		raycastParams
	)
	local refreshed = aimFromResult(result, diag)
	return if refreshed and refreshed.target == lockedAim.target then refreshed else nil
end

local function setCurrentAim(aim: MeleeAim?, combatActive: boolean, candidate: boolean)
	currentAim = aim
	EnemyHUDController.SetAimTarget(if aim then aim.target else nil)
	HelmetVisorHUDController.SetCombatTargetState(combatActive, candidate, aim ~= nil)
end

local function refreshCurrentAim()
	local available = isActionAvailable()
	if
		not available
		or (localPlayer:GetAttribute("EquippedItemType") ~= "SpaceKnife" and InteractionController.HasMiningTarget())
	then
		setCurrentAim(nil, false, false)
		return
	end
	local aim, candidate = getAimState()
	setCurrentAim(aim, localPlayer:GetAttribute("EquippedItemType") == "SpaceKnife" or candidate, candidate)
end

local function getSwingTrack(): AnimationTrack?
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if animator == nil then
		return nil
	end
	if cachedAnimator == animator and cachedTrack then
		return cachedTrack
	end
	local succeeded, result = pcall(function(): AnimationTrack
		return animator:LoadAnimation(swingAnimation)
	end)
	if not succeeded then
		return nil
	end
	local track = result
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	cachedAnimator = animator
	cachedTrack = track
	return track
end

local function nextRequestSequence(): number
	requestSequence = (requestSequence + 1) % SEQUENCE_MODULUS
	return requestSequence
end

local function trackPendingFeedback(
	sequence: number,
	track: AnimationTrack?,
	revision: number,
	hitPosition: Vector3,
	pickaxe: boolean
)
	local entry: PendingStrikeFeedback = {
		track = track,
		swingRevision = revision,
		hitPosition = hitPosition,
		pickaxe = pickaxe,
	}
	pendingFeedback[sequence] = entry
	task.delay(CONFIG.PENDING_RESPONSE_TIMEOUT_SECONDS, function()
		if pendingFeedback[sequence] == entry then
			pendingFeedback[sequence] = nil
		end
	end)
end

local function preparePickaxeStrike(): (() -> ())?
	local itemType = localPlayer:GetAttribute("EquippedItemType")
	if not isActionAvailable() or type(itemType) ~= "string" or CONFIG.PICKAXE.ITEM_TYPES[itemType] ~= true then
		return nil
	end
	local diag = newDiagnostic()
	local aim = getAimState(diag)
	if diag then
		logAcquisition(diag, "Start", itemType, nil, swingRevision, aim, "Initial", "PREPARE")
	end
	if aim == nil then
		return nil
	end
	local revision = swingRevision
	return function()
		local impactDiag = newDiagnostic()
		if
			revision ~= swingRevision
			or not isActionAvailable()
			or localPlayer:GetAttribute("EquippedItemType") ~= itemType
		then
			if impactDiag then
				logAcquisition(impactDiag, "Impact", itemType, nil, revision, nil, "Cancelled", "NOT_SENT")
			end
			return
		end
		-- Reacquire at impact if the original enemy moved away during the pickaxe windup.
		local refreshed = refreshLockedAim(aim, impactDiag)
		local locked = refreshed ~= nil
		if refreshed == nil then
			if impactDiag then
				impactDiag = { stage = "Camera", reason = "NoEnemyHit", assisted = false }
			end
			refreshed = getAimState(impactDiag)
		end
		if refreshed == nil then
			if impactDiag then
				logAcquisition(impactDiag, "Impact", itemType, nil, revision, nil, "Failed", "NOT_SENT")
			end
			return
		end
		local sequence = nextRequestSequence()
		if impactDiag then
			logAcquisition(
				impactDiag,
				"Impact",
				itemType,
				sequence,
				revision,
				refreshed,
				if locked then "Locked" else "Reacquired",
				"SENT"
			)
		end
		EnemyHUDController.Focus(refreshed.target)
		trackPendingFeedback(sequence, nil, revision, refreshed.position, true)
		Packets.MeleeRequest.send({ sequence = sequence, target = refreshed.target, hitPosition = refreshed.position })
	end
end

local function startSwing(allowMiss: boolean): boolean
	if not isActionAvailable() or localPlayer:GetAttribute("EquippedItemType") ~= "SpaceKnife" then
		return false
	end
	local diag = newDiagnostic()
	local aim, candidate = getAimState(diag)
	setCurrentAim(aim, true, candidate)
	if aim == nil and not allowMiss then
		return false
	end
	local now = os.clock()
	if now - lastSwingAt < CONFIG.SWING_COOLDOWN_SECONDS then
		return false
	end

	lastSwingAt = now
	swingRevision += 1
	local revision = swingRevision
	local sequence = nextRequestSequence()
	if diag then
		logAcquisition(diag, "Start", "SpaceKnife", sequence, revision, aim, "Initial", "START")
	end
	if aim then
		EnemyHUDController.Focus(aim.target)
	end
	local presentationTool = getEquippedTool()
	activePresentationTool = presentationTool
	playMeleeSwingSound()
	setToolTrail(presentationTool, true)
	task.delay(FEEDBACK.TRAIL_DURATION_SECONDS, function()
		if swingRevision == revision then
			setToolTrail(presentationTool, false)
		end
	end)

	local hitSent = false
	local markerConnection: RBXScriptConnection? = nil
	local swingTrack = getSwingTrack()
	local function disconnectMarker()
		if markerConnection then
			markerConnection:Disconnect()
			markerConnection = nil
		end
	end
	local function sendHit()
		if hitSent or revision ~= swingRevision then
			disconnectMarker()
			return
		end
		hitSent = true
		disconnectMarker()
		local impactDiag = newDiagnostic()
		local refreshed = if aim then refreshLockedAim(aim, impactDiag) else nil
		local locked = refreshed ~= nil
		if refreshed == nil then
			if impactDiag then
				impactDiag = { stage = "Camera", reason = "NoEnemyHit", assisted = false }
			end
			refreshed = getAimState(impactDiag)
		end
		if impactDiag then
			logAcquisition(
				impactDiag,
				"Impact",
				"SpaceKnife",
				sequence,
				revision,
				refreshed,
				if locked then "Locked" elseif refreshed then "Reacquired" else "Failed",
				if refreshed then "SENT" else "NOT_SENT"
			)
		end
		if refreshed then
			EnemyHUDController.Focus(refreshed.target)
			trackPendingFeedback(sequence, swingTrack, revision, refreshed.position, false)
			Packets.MeleeRequest.send({
				sequence = sequence,
				target = refreshed.target,
				hitPosition = refreshed.position,
			})
		else
			playToolSound(presentationTool, FEEDBACK.WHIFF_SOUND_NAME)
			HelmetVisorHUDController.PulseCombatRejected()
		end
	end

	activeTrack = swingTrack
	if swingTrack then
		markerConnection = swingTrack:GetMarkerReachedSignal(CONFIG.ANIMATION_MARKER):Connect(sendHit)
		pcall(function()
			swingTrack:Play(CONFIG.ANIMATION_FADE_SECONDS, 1, CONFIG.ANIMATION_PLAYBACK_SPEED)
		end)
	end
	task.delay(CONFIG.ANIMATION_HIT_FALLBACK_SECONDS, function()
		if hitSent or revision ~= swingRevision then
			disconnectMarker()
			return
		end
		-- Give the animation event from this frame one scheduler turn before declaring
		-- the authored marker missing and falling back to configured timing.
		task.wait()
		if hitSent or revision ~= swingRevision then
			disconnectMarker()
			return
		end
		if not warnedAnimationFallback then
			warnedAnimationFallback = true
			warn(
				`[MeleeController] SpaceKnifeSwing marker "{CONFIG.ANIMATION_MARKER}" did not fire; using configured hit fallback`
			)
		end
		sendHit()
	end)
	return true
end

local function stopAttackHold(): ()
	attackHeld = false
	touchAttackInput = nil
	holdWakeRevision += 1
	local connection = touchAttackConnection
	if connection then
		connection:Disconnect()
		touchAttackConnection = nil
	end
end

local function isAttackHeld(): boolean
	return attackHeld or touchAttackInput ~= nil
end

-- Wakes once at the end of the cooldown; the target refresh in Start resumes a hold that had
-- no enemy in reach when it woke.
local function scheduleHoldSwing(): ()
	if not isAttackHeld() then
		return
	end
	holdWakeRevision += 1
	local revision = holdWakeRevision
	local repeatAt = lastSwingAt + CONFIG.SWING_COOLDOWN_SECONDS + CONFIG.HOLD_REPEAT_SLACK_SECONDS
	task.delay(math.max(0, repeatAt - os.clock()), function()
		if revision ~= holdWakeRevision or not isAttackHeld() then
			return
		end
		if startSwing(false) then
			scheduleHoldSwing()
		end
	end)
end

local function beginAttackHold(): ()
	startSwing(true)
	scheduleHoldSwing()
end

local function setButtonText(button: GuiButton, text: string)
	if button:IsA("TextButton") then
		button.Text = text
		return
	end
	local label = button:FindFirstChildWhichIsA("TextLabel", true)
	if label then
		label.Text = text
	end
end

local function ensureSwingButton(): GuiButton
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUD = playerGui:WaitForChild(GameConfig.CRAFTING.GAME_HUD_NAME)
	local controls = gameHUD:WaitForChild(GameConfig.CRAFTING.OUTPUT_CONTROLS_CONTAINER_NAME)
	assert(controls:IsA("Frame"), `[MeleeController] {controls:GetFullName()} must be a Frame`)
	local existing = controls:FindFirstChild(SWING_BUTTON_NAME)
	local button: GuiButton
	if existing and existing:IsA("GuiButton") then
		button = existing
	else
		if existing then
			existing:Destroy()
		end
		local template = controls:FindFirstChild("MineButton") or controls:FindFirstChild("DropLastButton")
		assert(template and template:IsA("GuiButton"), "[MeleeController] DragControls needs a button template")
		button = template:Clone()
		button.Name = SWING_BUTTON_NAME
		button:SetAttribute("MissionControlPressBound", nil)
		button:SetAttribute("MiningInputBound", nil)
		button.AutoButtonColor = false
		button.Visible = false
		button.Parent = controls
	end
	setButtonText(button, CONFIG.MOBILE_BUTTON_TEXT)
	button.Selectable = false
	button.Activated:Connect(function()
		if button.Active then
			startSwing(true)
		end
	end)
	VisualSystem.BindPressFeedback(button)
	return button
end

local function updateButton()
	local button = swingButton
	if button == nil then
		return
	end
	local shouldShow = UserInputService.TouchEnabled and isActionAvailable()
	local ready = shouldShow and currentAim ~= nil
	button.Visible = false
	button.Active = false
	local label = if localPlayer:GetAttribute("EquippedItemType") == "SpaceKnife"
		then CONFIG.MOBILE_BUTTON_TEXT
		else CONFIG.PICKAXE.MOBILE_BUTTON_TEXT
	InteractionController.SetPrimaryToolAction(PRIMARY_ACTION_SOURCE, label, shouldShow, ready)
end

local function resetState()
	stopAttackHold()
	swingRevision += 1
	hitStopRevision += 1
	setToolTrail(activePresentationTool or getEquippedTool(), false)
	activePresentationTool = nil
	local track = activeTrack
	activeTrack = nil
	if track and track.IsPlaying then
		pcall(function()
			track:Stop(CONFIG.ANIMATION_FADE_SECONDS)
		end)
	end
	table.clear(pendingFeedback)
	setCurrentAim(nil, false, false)
	updateButton()
end

local function updateAvailability()
	if not isActionAvailable() then
		resetState()
		return
	end
	refreshCurrentAim()
	updateButton()
end

local function playHitStop(track: AnimationTrack?, expectedSwingRevision: number)
	if
		track == nil
		or not track.IsPlaying
		or activeTrack ~= track
		or swingRevision ~= expectedSwingRevision
		or FEEDBACK.HIT_STOP_SECONDS <= 0
		or localPlayer:GetAttribute("ReducedHudMotion") == true
	then
		return
	end
	hitStopRevision += 1
	local revision = hitStopRevision
	track:AdjustSpeed(0)
	task.delay(FEEDBACK.HIT_STOP_SECONDS, function()
		if hitStopRevision == revision and activeTrack == track and track.IsPlaying then
			track:AdjustSpeed(CONFIG.ANIMATION_PLAYBACK_SPEED)
		end
	end)
end

local function playHitHaptic(target: Model)
	local effect = hapticEffect
	if effect == nil then
		return
	end
	effect.Position = target:GetPivot().Position
	effect.Radius = FEEDBACK.HAPTIC_RADIUS_STUDS
	pcall(function()
		effect:Play()
	end)
end

local function onFeedback(data: MeleeFeedbackData): ()
	if diagnosticsEnabled() then
		print(
			string.format(
				"[MeleeDiag] C event=Feedback seq=%d result=%s target=%s healthRatio=%.2f",
				data.sequence,
				if data.accepted then "Accepted" else reasonName(data.reason),
				diagnosticName(data.target),
				data.healthRatio
			)
		)
	end
	local pending = pendingFeedback[data.sequence]
	if pending == nil then
		return
	end
	pendingFeedback[data.sequence] = nil
	if not data.accepted then
		playToolSound(getEquippedTool(), FEEDBACK.WHIFF_SOUND_NAME)
		HelmetVisorHUDController.PulseCombatRejected()
		return
	end
	playHitStop(pending.track, pending.swingRevision)
	-- The enemy's own hurt or death cry comes from EnemyPresentationController.
	SoundCues.playAt("alien_hit", pending.hitPosition, if pending.pickaxe then PICKAXE_HIT_OPTIONS else nil)
	SoundCues.play("hit_confirm", if data.killed then KILL_CONFIRM_OPTIONS else nil)
	HelmetVisorHUDController.PulseCombatConfirmed(data.killed)
	CameraModeController.AddCombatImpact(
		if data.killed then FEEDBACK.CAMERA_KILL_IMPACT_STRENGTH else FEEDBACK.CAMERA_IMPACT_STRENGTH
	)
	local target = data.target
	if target and target:IsA("Model") then
		EnemyHUDController.Focus(target, nil, true)
		playHitHaptic(target)
	end
end

function MeleeController.Init()
	validateFeedbackConfig()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ swingAnimation })
		end)
	end)
	refreshRaycastFilter()
	local effect = Instance.new("HapticEffect")
	effect.Name = "CombatHit"
	effect.Type = Enum.HapticEffectType.GameplayCollision
	effect.Looped = false
	effect.Radius = FEEDBACK.HAPTIC_RADIUS_STUDS
	effect.Parent = Workspace
	hapticEffect = effect
	swingButton = ensureSwingButton()
	Packets.MeleeFeedback.listen(onFeedback)
	InteractionController.SetPickaxeStrikeResolver(preparePickaxeStrike)
	InteractionController.OnDragStateChanged(updateAvailability)
	InteractionController.OnPrimaryToolTap(function()
		if not isActionAvailable() or InteractionController.IsPrimaryWorldItemTargeted() then
			return
		end
		startSwing(true)
	end)
	InteractionController.AddPrimaryToolHoldHandler(function(input: InputObject): boolean
		if
			not isActionAvailable()
			or localPlayer:GetAttribute("EquippedItemType") ~= "SpaceKnife"
			or InteractionController.IsPrimaryWorldItemTargeted()
		then
			return false
		end
		stopAttackHold()
		touchAttackInput = input
		touchAttackConnection = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if
				input.UserInputState == Enum.UserInputState.End
				or input.UserInputState == Enum.UserInputState.Cancel
			then
				if touchAttackInput == input then
					stopAttackHold()
				end
			end
		end)
		beginAttackHold()
		return true
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
		local primaryAttack = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.KeyCode == Enum.KeyCode.ButtonR2
		if
			gameProcessedEvent
			or not primaryAttack
			or (input.UserInputType == Enum.UserInputType.MouseButton1 and UserInputService.PreferredInput == Enum.PreferredInput.Touch)
			or not isActionAvailable()
			or InteractionController.IsPrimaryWorldItemTargeted()
		then
			return
		end
		attackHeld = localPlayer:GetAttribute("EquippedItemType") == "SpaceKnife"
		beginAttackHold()
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			attackHeld
			and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2)
		then
			attackHeld = false
			holdWakeRevision += 1
		end
	end)
	GuiService.MenuOpened:Connect(stopAttackHold)
	-- A controller unplugged mid-R2 may never send InputEnded.
	UserInputService.GamepadDisconnected:Connect(stopAttackHold)
	UserInputService.TextBoxFocused:Connect(stopAttackHold)
	UserInputService.WindowFocusReleased:Connect(resetState)
	localPlayer:GetAttributeChangedSignal("EquippedItemType"):Connect(function()
		resetState()
		updateAvailability()
	end)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME):Connect(updateAvailability)
	localPlayer
		:GetAttributeChangedSignal(GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME)
		:Connect(function()
			resetState()
			updateAvailability()
		end)
	Workspace:GetAttributeChangedSignal("RunState"):Connect(updateAvailability)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateAvailability)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateAvailability)
	localPlayer.CharacterAdded:Connect(function(character: Model): ()
		observeCharacterTrails(character)
		resetState()
		cachedAnimator = nil
		cachedTrack = nil
		task.defer(function()
			refreshRaycastFilter()
			updateAvailability()
		end)
	end)
	localPlayer.CharacterRemoving:Connect(function(): ()
		resetState()
		if trailConnection then
			trailConnection:Disconnect()
			trailConnection = nil
		end
	end)
	if localPlayer.Character then
		observeCharacterTrails(localPlayer.Character)
	end
	task.defer(updateAvailability)
end

function MeleeController.Start()
	RunService.RenderStepped:Connect(function(deltaTime)
		targetElapsed += deltaTime
		if targetElapsed >= TARGET_UPDATE_INTERVAL then
			targetElapsed %= TARGET_UPDATE_INTERVAL
			refreshCurrentAim()
			updateButton()
			if touchAttackInput ~= nil and InteractionController.IsPrimaryToolButtonBlocked() then
				stopAttackHold()
			end
			-- A held attack resumes as soon as an enemy comes into reach after its cooldown.
			if
				isAttackHeld()
				and currentAim ~= nil
				and os.clock() - lastSwingAt >= CONFIG.SWING_COOLDOWN_SECONDS + CONFIG.HOLD_REPEAT_SLACK_SECONDS
			then
				if startSwing(false) then
					scheduleHoldSwing()
				end
			end
		end
	end)
end

return MeleeController

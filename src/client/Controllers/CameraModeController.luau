--!strict

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local MOTION_CONFIG = GameConfig.CAMERA.MOTION
local NECK_COVER_CONFIG = GameConfig.CAMERA.NECK_COVER
local CURSOR_TOGGLE_CONFIG = GameConfig.CAMERA.CURSOR_TOGGLE
local MINING_PRESENTATION = GameConfig.MINING.PRESENTATION
local MELEE_FEEDBACK = GameConfig.MELEE.FEEDBACK

local PRE_RENDER_STEP_NAME = "CameraModeControllerPrepareFirstPerson"
local RENDER_STEP_NAME = "CameraModeControllerFirstPersonMotion"
local TOGGLE_ACTION_NAME = "ToggleCursorLock"
local TAU = math.pi * 2
local TURN_MAX_INPUT_RADIANS_PER_SECOND = math.rad(MOTION_CONFIG.TURN_MAX_INPUT_DEGREES_PER_SECOND)
local TURN_MAX_YAW_RADIANS = math.rad(MOTION_CONFIG.TURN_MAX_YAW_DEGREES)
local TURN_MAX_PITCH_RADIANS = math.rad(MOTION_CONFIG.TURN_MAX_PITCH_DEGREES)
local TURN_ROLL_RADIANS = math.rad(MOTION_CONFIG.TURN_ROLL_DEGREES)
local STRAFE_ROLL_RADIANS = math.rad(MOTION_CONFIG.STRAFE_ROLL_DEGREES)
local BOB_ROLL_RADIANS = math.rad(MOTION_CONFIG.BOB_ROLL_DEGREES)
local BREATH_PITCH_RADIANS = math.rad(MOTION_CONFIG.BREATH_PITCH_DEGREES)
local LANDING_PITCH_RADIANS = math.rad(MOTION_CONFIG.LANDING_MAX_PITCH_DEGREES)
local MINING_KICK_PITCH_RADIANS = math.rad(MINING_PRESENTATION.CAMERA_KICK_PITCH_DEGREES)
local MINING_SHAKE_PITCH_RADIANS = math.rad(MINING_PRESENTATION.CAMERA_SHAKE_PITCH_DEGREES)
local MINING_SHAKE_YAW_RADIANS = math.rad(MINING_PRESENTATION.CAMERA_SHAKE_YAW_DEGREES)
local MINING_SHAKE_ROLL_RADIANS = math.rad(MINING_PRESENTATION.CAMERA_SHAKE_ROLL_DEGREES)
local MINING_SHAKE_PHASE_STEP = math.pi * (3 - math.sqrt(5))
local CURSOR_UNLOCKED_COLOR = Color3.fromRGB(31, 85, 111)
local CURSOR_LOCKED_COLOR = Color3.fromRGB(13, 27, 38)
local ACCENT_COLOR = Color3.fromRGB(93, 222, 255)
local INACTIVE_STROKE_COLOR = Color3.fromRGB(75, 103, 119)

local localPlayer = Players.LocalPlayer

local CameraModeController = {
	Priority = 65,
}

local appliedFirstPerson = false
local cursorUnlocked = false
local modeRevision = 0
local characterBindRevision = 0
local currentCharacter: Model? = nil
local currentHumanoid: Humanoid? = nil
local currentRootPart: BasePart? = nil
local neckCoverPart: Part? = nil
local offsetNeckJoint: Motor6D? = nil
local savedNeckC0: CFrame? = nil
local descendantAddedConnection: RBXScriptConnection? = nil
local descendantRemovingConnection: RBXScriptConnection? = nil
local renderStepBound = false
local managedParts: { [BasePart]: number } = {}
local offsetHumanoid: Humanoid? = nil
local savedCameraOffset: Vector3? = nil
local fieldOfViewCamera: Camera? = nil
local savedFieldOfView: number? = nil
local toggleButton: TextButton? = nil
local toggleStroke: UIStroke? = nil
local modeGui: ScreenGui? = nil
local motionCamera: Camera? = nil
local previousBaseCameraCFrame: CFrame? = nil
local turnPitch = 0
local turnYaw = 0
local movementBlend = 0
local sprintBlend = 0
local strafeRoll = 0
local bobPhase = 0
local breathPhase = 0
local maximumAirborneDownSpeed = 0
local wasGrounded: boolean? = nil
local landingElapsed = MOTION_CONFIG.LANDING_DURATION_SECONDS
local landingStrength = 0
local miningImpactElapsed = MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS
local miningImpactStrength = 0
local miningImpactPhase = 0
local currentFirstPersonFieldOfView = GameConfig.CAMERA.FIRST_PERSON_FIELD_OF_VIEW
local sprinting = false
local touchPreferred = false
local oxygenRatio = 1
local savedMouseIconEnabled = UserInputService.MouseIconEnabled
local customCursorVisible = false
local externalCameraActive = false

local function validateFirstPersonBodyConfig()
	if
		GameConfig.CAMERA.FIRST_PERSON_HEAD_FORWARD_OFFSET_STUDS < 0
		or GameConfig.CAMERA.FIRST_PERSON_HEAD_DOWN_OFFSET_STUDS < 0
	then
		error("[CameraModeController] First-person head offsets cannot be negative", 2)
	end
	if not NECK_COVER_CONFIG.ENABLED then
		return
	end
	if
		NECK_COVER_CONFIG.NAME == ""
		or NECK_COVER_CONFIG.DIAMETER_STUDS <= 0
		or NECK_COVER_CONFIG.THICKNESS_STUDS <= 0
		or NECK_COVER_CONFIG.TOP_INSET_STUDS < 0
		or NECK_COVER_CONFIG.VISIBLE_TRANSPARENCY < 0
		or NECK_COVER_CONFIG.VISIBLE_TRANSPARENCY > 1
	then
		error("[CameraModeController] First-person neck cover configuration is invalid", 2)
	end
end

local function isSpectating(): boolean
	return localPlayer:GetAttribute("RunParticipant") == true and localPlayer:GetAttribute("IsAlive") ~= true
end

local function lerpNumber(a: number, b: number, alpha: number): number
	return a + (b - a) * alpha
end

local function smoothNumber(current: number, target: number, response: number, deltaTime: number): number
	return lerpNumber(current, target, 1 - math.exp(-response * deltaTime))
end

local function getCameraPitchYaw(cameraCFrame: CFrame): (number, number)
	local lookVector = cameraCFrame.LookVector
	local pitch = math.asin(math.clamp(lookVector.Y, -1, 1))
	local yaw = math.atan2(-lookVector.X, -lookVector.Z)
	return pitch, yaw
end

local function wrapAngle(angle: number): number
	return (angle + math.pi) % TAU - math.pi
end

local function restoreUnmodifiedCamera()
	local camera = motionCamera
	local baseCameraCFrame = previousBaseCameraCFrame
	if camera and baseCameraCFrame then
		camera.CFrame = baseCameraCFrame
	end
end

local function resetFirstPersonMotion()
	motionCamera = nil
	previousBaseCameraCFrame = nil
	turnPitch = 0
	turnYaw = 0
	movementBlend = 0
	sprintBlend = 0
	strafeRoll = 0
	bobPhase = 0
	breathPhase = 0
	maximumAirborneDownSpeed = 0
	wasGrounded = nil
	landingElapsed = MOTION_CONFIG.LANDING_DURATION_SECONDS
	landingStrength = 0
	miningImpactElapsed = MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS
	miningImpactStrength = 0
	miningImpactPhase = 0
	currentFirstPersonFieldOfView = GameConfig.CAMERA.FIRST_PERSON_FIELD_OF_VIEW
end

local function updatePlayerMotionInputs()
	sprinting = localPlayer:GetAttribute("IsSprinting") == true
	touchPreferred = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local oxygen = localPlayer:GetAttribute("Oxygen")
	oxygenRatio = if type(oxygen) == "number" then math.clamp(oxygen / GameConfig.OXYGEN.MAX, 0, 1) else 1
end

local function isHiddenFirstPersonPart(part: BasePart): boolean
	if part.Name == "HumanoidRootPart" then
		return true
	end

	local character = currentCharacter
	if not character then
		return false
	end

	local head = character:FindFirstChild("Head")
	if head and (part == head or part:IsDescendantOf(head)) then
		return true
	end

	local ancestor = part.Parent
	while ancestor and ancestor ~= character do
		if ancestor:IsA("Accessory") then
			return true
		end
		ancestor = ancestor.Parent
	end

	return false
end

local function addManagedPart(instance: Instance)
	if instance:IsA("BasePart") then
		local targetTransparency = if isHiddenFirstPersonPart(instance) then 1 else 0
		managedParts[instance] = targetTransparency
		if appliedFirstPerson then
			instance.LocalTransparencyModifier = targetTransparency
		else
			instance.LocalTransparencyModifier = 0
		end
	end
end

local function restoreManagedTransparency()
	for part in managedParts do
		if part.Parent and part.LocalTransparencyModifier ~= 0 then
			part.LocalTransparencyModifier = 0
		end
	end
end

local function applyManagedTransparency()
	for part, targetTransparency in managedParts do
		if part.Parent and part.LocalTransparencyModifier ~= targetTransparency then
			part.LocalTransparencyModifier = targetTransparency
		end
	end
end

local function setNeckCoverVisible(visible: boolean)
	local cover = neckCoverPart
	if cover and cover.Parent then
		cover.Transparency = if visible then NECK_COVER_CONFIG.VISIBLE_TRANSPARENCY else 1
	end
end

local function destroyNeckCover()
	local cover = neckCoverPart
	neckCoverPart = nil
	if cover then
		managedParts[cover] = nil
		cover:Destroy()
	end
end

local function createNeckCover(character: Model)
	destroyNeckCover()
	if not NECK_COVER_CONFIG.ENABLED then
		return
	end

	local upperTorso = character:FindFirstChild("UpperTorso")
	if not upperTorso or not upperTorso:IsA("BasePart") then
		warn("[CameraModeController] Cannot create the first-person neck cover without an R15 UpperTorso")
		return
	end

	local cover = Instance.new("Part")
	cover.Name = NECK_COVER_CONFIG.NAME
	cover.Shape = Enum.PartType.Cylinder
	cover.Size = Vector3.new(
		NECK_COVER_CONFIG.THICKNESS_STUDS,
		NECK_COVER_CONFIG.DIAMETER_STUDS,
		NECK_COVER_CONFIG.DIAMETER_STUDS
	)
	cover.CFrame = upperTorso.CFrame
		* CFrame.new(
			0,
			upperTorso.Size.Y * 0.5 - NECK_COVER_CONFIG.TOP_INSET_STUDS,
			NECK_COVER_CONFIG.FORWARD_OFFSET_STUDS
		)
		* CFrame.Angles(0, 0, math.pi * 0.5)
	cover.Color = if NECK_COVER_CONFIG.USE_TORSO_APPEARANCE then upperTorso.Color else NECK_COVER_CONFIG.FALLBACK_COLOR
	cover.Material = if NECK_COVER_CONFIG.USE_TORSO_APPEARANCE
		then upperTorso.Material
		else NECK_COVER_CONFIG.FALLBACK_MATERIAL
	cover.MaterialVariant = if NECK_COVER_CONFIG.USE_TORSO_APPEARANCE then upperTorso.MaterialVariant else ""
	cover.Reflectance = if NECK_COVER_CONFIG.USE_TORSO_APPEARANCE then upperTorso.Reflectance else 0
	cover.Transparency = 1
	cover.Anchored = false
	cover.CanCollide = false
	cover.CanQuery = false
	cover.CanTouch = false
	cover.CastShadow = false
	cover.Massless = true
	cover.Archivable = false
	cover.Parent = character

	local weld = Instance.new("WeldConstraint")
	weld.Name = "FirstPersonNeckCoverWeld"
	weld.Part0 = upperTorso
	weld.Part1 = cover
	weld.Parent = cover
	neckCoverPart = cover
end

local function findNeckJoint(character: Model): Motor6D?
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil
	end

	for _, descendant in character:GetDescendants() do
		if
			descendant:IsA("Motor6D")
			and descendant.Name == "Neck"
			and descendant.Part0
			and descendant.Part1 == head
		then
			return descendant
		end
	end
	return nil
end

local function restoreHeadOffset()
	local neck = offsetNeckJoint
	local baseC0 = savedNeckC0
	offsetNeckJoint = nil
	savedNeckC0 = nil
	if neck and baseC0 and neck.Parent then
		neck.C0 = baseC0
	end
end

local function setHeadOffsetEnabled(enabled: boolean)
	if
		not enabled
		or (
			GameConfig.CAMERA.FIRST_PERSON_HEAD_FORWARD_OFFSET_STUDS <= 0
			and GameConfig.CAMERA.FIRST_PERSON_HEAD_DOWN_OFFSET_STUDS <= 0
		)
	then
		restoreHeadOffset()
		return
	end

	local character = currentCharacter
	if not character then
		return
	end
	local neck = findNeckJoint(character)
	if not neck then
		return
	end
	if neck ~= offsetNeckJoint then
		restoreHeadOffset()
		offsetNeckJoint = neck
		savedNeckC0 = neck.C0
	end

	local baseC0 = savedNeckC0
	if baseC0 then
		-- Pre-multiplication keeps the offset in UpperTorso space regardless of authored neck rotation.
		neck.C0 = CFrame.new(
			0,
			-GameConfig.CAMERA.FIRST_PERSON_HEAD_DOWN_OFFSET_STUDS,
			-GameConfig.CAMERA.FIRST_PERSON_HEAD_FORWARD_OFFSET_STUDS
		) * baseC0
	end
end

local function isPointerPreferred(): boolean
	return UserInputService.MouseEnabled and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

local function isGameplayCursorReleased(): boolean
	return (appliedFirstPerson or externalCameraActive)
		and cursorUnlocked
		and isPointerPreferred()
		and not GuiService.MenuIsOpen
end

local function applyCursorState()
	local menuOpen = GuiService.MenuIsOpen
	local gameplayCursorReleased = isGameplayCursorReleased()
	local cameraInteractionActive = appliedFirstPerson or externalCameraActive
	local shouldUnlock = cameraInteractionActive
		and UserInputService.MouseEnabled
		and (menuOpen or gameplayCursorReleased)
	if cameraInteractionActive and UserInputService.MouseEnabled then
		UserInputService.MouseBehavior = if shouldUnlock
			then Enum.MouseBehavior.Default
			else Enum.MouseBehavior.LockCenter
		if menuOpen then
			UserInputService.MouseIconEnabled = true
		elseif customCursorVisible then
			UserInputService.MouseIconEnabled = false
		else
			UserInputService.MouseIconEnabled = if gameplayCursorReleased then true else savedMouseIconEnabled
		end
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = savedMouseIconEnabled
	end

	local button = toggleButton
	if button then
		button.Modal = shouldUnlock
	end
end

local function prepareFirstPersonCamera()
	if externalCameraActive then
		return
	end
	local camera = Workspace.CurrentCamera
	local baseCameraCFrame = previousBaseCameraCFrame
	if appliedFirstPerson and camera and camera == motionCamera and baseCameraCFrame then
		camera.CFrame = baseCameraCFrame
	end
end

local function updateFirstPersonRender(deltaTime: number)
	applyManagedTransparency()
	applyCursorState()
	if not appliedFirstPerson or externalCameraActive then
		return
	end

	local camera = Workspace.CurrentCamera
	local humanoid = currentHumanoid
	local rootPart = currentRootPart
	if not camera or not humanoid or humanoid.Health <= 0 or not rootPart or not rootPart.Parent then
		return
	end

	local baseCameraCFrame = camera.CFrame
	if deltaTime <= 0 or deltaTime > MOTION_CONFIG.HITCH_RESET_SECONDS or motionCamera ~= camera then
		if motionCamera ~= camera then
			restoreUnmodifiedCamera()
		end
		resetFirstPersonMotion()
		motionCamera = camera
		previousBaseCameraCFrame = baseCameraCFrame
		camera.FieldOfView = GameConfig.CAMERA.FIRST_PERSON_FIELD_OF_VIEW
		return
	end

	local frameDelta = deltaTime
	local motionIntensity = if touchPreferred then MOTION_CONFIG.TOUCH_INTENSITY_MULTIPLIER else 1
	local deltaPitch = 0
	local deltaYaw = 0
	local previousCameraCFrame = previousBaseCameraCFrame
	if previousCameraCFrame then
		local previousPitch, previousYaw = getCameraPitchYaw(previousCameraCFrame)
		local currentPitch, currentYaw = getCameraPitchYaw(baseCameraCFrame)
		deltaPitch = currentPitch - previousPitch
		deltaYaw = wrapAngle(currentYaw - previousYaw)
	end
	previousBaseCameraCFrame = baseCameraCFrame

	local inverseDelta = 1 / math.max(frameDelta, 1 / 240)
	local pitchVelocity =
		math.clamp(deltaPitch * inverseDelta, -TURN_MAX_INPUT_RADIANS_PER_SECOND, TURN_MAX_INPUT_RADIANS_PER_SECOND)
	local yawVelocity =
		math.clamp(deltaYaw * inverseDelta, -TURN_MAX_INPUT_RADIANS_PER_SECOND, TURN_MAX_INPUT_RADIANS_PER_SECOND)
	local targetTurnPitch = math.clamp(
		pitchVelocity * MOTION_CONFIG.TURN_LEAD_SECONDS * motionIntensity,
		-TURN_MAX_PITCH_RADIANS * motionIntensity,
		TURN_MAX_PITCH_RADIANS * motionIntensity
	)
	local targetTurnYaw = math.clamp(
		yawVelocity * MOTION_CONFIG.TURN_LEAD_SECONDS * motionIntensity,
		-TURN_MAX_YAW_RADIANS * motionIntensity,
		TURN_MAX_YAW_RADIANS * motionIntensity
	)
	local isTurning = math.abs(deltaPitch) + math.abs(deltaYaw) > 0.0001
	local turnResponse = if isTurning then MOTION_CONFIG.TURN_RESPONSE else MOTION_CONFIG.TURN_RETURN_RESPONSE
	turnPitch = smoothNumber(turnPitch, targetTurnPitch, turnResponse, frameDelta)
	turnYaw = smoothNumber(turnYaw, targetTurnYaw, turnResponse, frameDelta)

	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	local moveDirection = humanoid.MoveDirection
	local moveMagnitude = math.clamp(moveDirection.Magnitude, 0, 1)
	local targetMovementBlend = if grounded then moveMagnitude else 0
	movementBlend = smoothNumber(movementBlend, targetMovementBlend, MOTION_CONFIG.MOVEMENT_RESPONSE, frameDelta)
	local targetSprintBlend = if sprinting and targetMovementBlend > 0.05 then 1 else 0
	sprintBlend = smoothNumber(sprintBlend, targetSprintBlend, MOTION_CONFIG.MOVEMENT_RESPONSE, frameDelta)

	local targetStrafeRoll = moveDirection:Dot(baseCameraCFrame.RightVector)
		* STRAFE_ROLL_RADIANS
		* movementBlend
		* motionIntensity
	strafeRoll = smoothNumber(strafeRoll, targetStrafeRoll, MOTION_CONFIG.STRAFE_RESPONSE, frameDelta)

	local verticalVelocity = rootPart.AssemblyLinearVelocity.Y
	if grounded then
		if wasGrounded == false then
			local landingRange = MOTION_CONFIG.LANDING_MAX_SPEED - MOTION_CONFIG.LANDING_MIN_SPEED
			local impactStrength = if landingRange > 0
				then math.clamp((maximumAirborneDownSpeed - MOTION_CONFIG.LANDING_MIN_SPEED) / landingRange, 0, 1)
				else 0
			if impactStrength > 0 then
				landingStrength = math.max(landingStrength, impactStrength)
				landingElapsed = 0
			end
		end
		maximumAirborneDownSpeed = 0
	else
		maximumAirborneDownSpeed = math.max(maximumAirborneDownSpeed, -verticalVelocity)
	end
	wasGrounded = grounded

	local bobFrequency =
		lerpNumber(MOTION_CONFIG.WALK_BOB_FREQUENCY_HZ, MOTION_CONFIG.SPRINT_BOB_FREQUENCY_HZ, sprintBlend)
	bobPhase = (bobPhase + frameDelta * TAU * bobFrequency) % TAU
	local bobIntensity = movementBlend
		* lerpNumber(1, MOTION_CONFIG.SPRINT_BOB_MULTIPLIER, sprintBlend)
		* motionIntensity
	local bobX = math.sin(bobPhase) * MOTION_CONFIG.BOB_HORIZONTAL_STUDS * bobIntensity
	local bobY = math.sin(bobPhase * 2) * MOTION_CONFIG.BOB_VERTICAL_STUDS * bobIntensity
	local bobRoll = math.sin(bobPhase) * BOB_ROLL_RADIANS * bobIntensity

	local lowOxygenIntensity = if MOTION_CONFIG.LOW_OXYGEN_THRESHOLD_RATIO > 0
		then 1 - math.clamp(oxygenRatio / MOTION_CONFIG.LOW_OXYGEN_THRESHOLD_RATIO, 0, 1)
		else 0
	local breathIntensity = lerpNumber(1, MOTION_CONFIG.SPRINT_BREATH_MULTIPLIER, sprintBlend)
		* lerpNumber(1, MOTION_CONFIG.LOW_OXYGEN_BREATH_MULTIPLIER, lowOxygenIntensity)
		* motionIntensity
	local breathRateMultiplier = lerpNumber(1, MOTION_CONFIG.SPRINT_BREATH_RATE_MULTIPLIER, sprintBlend)
		* lerpNumber(1, MOTION_CONFIG.LOW_OXYGEN_RATE_MULTIPLIER, lowOxygenIntensity)
	breathPhase = (breathPhase + frameDelta * TAU * MOTION_CONFIG.BREATH_FREQUENCY_HZ * breathRateMultiplier) % TAU
	local breathY = math.sin(breathPhase) * MOTION_CONFIG.BREATH_VERTICAL_STUDS * breathIntensity
	local breathPitch = math.cos(breathPhase) * BREATH_PITCH_RADIANS * breathIntensity

	local landingY = 0
	local landingPitch = 0
	if landingElapsed < MOTION_CONFIG.LANDING_DURATION_SECONDS then
		landingElapsed = math.min(landingElapsed + frameDelta, MOTION_CONFIG.LANDING_DURATION_SECONDS)
		local landingWave = math.sin(landingElapsed * TAU * MOTION_CONFIG.LANDING_FREQUENCY_HZ)
		local landingEnvelope = math.exp(-MOTION_CONFIG.LANDING_DAMPING * landingElapsed)
		local landingAmount = landingWave * landingEnvelope * landingStrength * motionIntensity
		landingY = -landingAmount * MOTION_CONFIG.LANDING_MAX_VERTICAL_STUDS
		landingPitch = -landingAmount * LANDING_PITCH_RADIANS
	end

	local miningKickY = 0
	local miningKickPitch = 0
	local miningShakeX = 0
	local miningShakeY = 0
	local miningShakeZ = 0
	local miningShakePitch = 0
	local miningShakeYaw = 0
	local miningShakeRoll = 0
	if miningImpactElapsed < MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS then
		miningImpactElapsed =
			math.min(miningImpactElapsed + frameDelta, MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS)
		local progress = miningImpactElapsed / MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS
		local envelope = (1 - progress) * math.exp(-MINING_PRESENTATION.CAMERA_KICK_RESPONSE * miningImpactElapsed)
		local miningAmount = envelope * miningImpactStrength * motionIntensity
		miningKickY = -MINING_PRESENTATION.CAMERA_KICK_VERTICAL_STUDS * miningAmount
		miningKickPitch = -MINING_KICK_PITCH_RADIANS * miningAmount

		local shakePhase = miningImpactPhase + miningImpactElapsed * TAU * MINING_PRESENTATION.CAMERA_SHAKE_FREQUENCY_HZ
		local secondaryShakePhase = shakePhase * MINING_PRESENTATION.CAMERA_SHAKE_SECONDARY_FREQUENCY_MULTIPLIER
		miningShakeX = math.sin(shakePhase) * MINING_PRESENTATION.CAMERA_SHAKE_HORIZONTAL_STUDS * miningAmount
		miningShakeY = math.sin(secondaryShakePhase + TAU / 3)
			* MINING_PRESENTATION.CAMERA_SHAKE_VERTICAL_STUDS
			* miningAmount
		miningShakeZ = math.sin(shakePhase + TAU * 2 / 3) * MINING_PRESENTATION.CAMERA_SHAKE_DEPTH_STUDS * miningAmount
		miningShakePitch = math.sin(secondaryShakePhase + TAU / 4) * MINING_SHAKE_PITCH_RADIANS * miningAmount
		miningShakeYaw = math.sin(shakePhase + TAU / 2) * MINING_SHAKE_YAW_RADIANS * miningAmount
		miningShakeRoll = math.sin(secondaryShakePhase + TAU * 3 / 4) * MINING_SHAKE_ROLL_RADIANS * miningAmount
		if progress >= 1 then
			miningImpactStrength = 0
		end
	end

	local turnRoll = if TURN_MAX_YAW_RADIANS > 0
		then -math.clamp(turnYaw / TURN_MAX_YAW_RADIANS, -1, 1) * TURN_ROLL_RADIANS
		else 0
	local totalPitch = turnPitch + breathPitch + landingPitch + miningKickPitch + miningShakePitch
	local totalYaw = turnYaw + miningShakeYaw
	local totalRoll = turnRoll + strafeRoll + bobRoll + miningShakeRoll
	camera.CFrame = baseCameraCFrame
		* CFrame.new(bobX + miningShakeX, bobY + breathY + landingY + miningKickY + miningShakeY, miningShakeZ)
		* CFrame.Angles(totalPitch, totalYaw, totalRoll)

	local targetFieldOfView = GameConfig.CAMERA.FIRST_PERSON_FIELD_OF_VIEW
		+ MOTION_CONFIG.SPRINT_FIELD_OF_VIEW_BONUS * sprintBlend * motionIntensity
	currentFirstPersonFieldOfView =
		smoothNumber(currentFirstPersonFieldOfView, targetFieldOfView, MOTION_CONFIG.FIELD_OF_VIEW_RESPONSE, frameDelta)
	camera.FieldOfView = currentFirstPersonFieldOfView
end

local function bindFirstPersonRenderStep()
	if renderStepBound then
		return
	end
	renderStepBound = true
	-- Remove the previous visual offset before Roblox samples the next input frame,
	-- then compose it again afterward so the motion never feeds back into itself.
	RunService:BindToRenderStep(PRE_RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value - 1, prepareFirstPersonCamera)
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 2, updateFirstPersonRender)
end

local function unbindFirstPersonRenderStep()
	if not renderStepBound then
		return
	end
	renderStepBound = false
	RunService:UnbindFromRenderStep(PRE_RENDER_STEP_NAME)
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
end

local function applyFirstPersonOffset()
	local humanoid = currentHumanoid
	if not humanoid then
		return
	end

	if offsetHumanoid ~= humanoid then
		if offsetHumanoid and savedCameraOffset then
			offsetHumanoid.CameraOffset = savedCameraOffset
		end
		offsetHumanoid = humanoid
		savedCameraOffset = humanoid.CameraOffset
	end
	-- Roblox follows the HumanoidRootPart rather than the animated Head, so mirror the local neck shift
	-- in CameraOffset to keep the first-person viewpoint inside the locally repositioned head.
	humanoid.CameraOffset = GameConfig.CAMERA.FIRST_PERSON_CAMERA_OFFSET
		+ Vector3.new(
			0,
			-GameConfig.CAMERA.FIRST_PERSON_HEAD_DOWN_OFFSET_STUDS,
			-GameConfig.CAMERA.FIRST_PERSON_HEAD_FORWARD_OFFSET_STUDS
		)
end

local function restoreCameraOffset()
	if offsetHumanoid and savedCameraOffset then
		offsetHumanoid.CameraOffset = savedCameraOffset
	end
	offsetHumanoid = nil
	savedCameraOffset = nil
end

local function applyFirstPersonFieldOfView()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if fieldOfViewCamera ~= camera then
		if fieldOfViewCamera and savedFieldOfView then
			fieldOfViewCamera.FieldOfView = savedFieldOfView
		end
		fieldOfViewCamera = camera
		savedFieldOfView = camera.FieldOfView
	end
	camera.FieldOfView = GameConfig.CAMERA.FIRST_PERSON_FIELD_OF_VIEW
end

local function restoreFieldOfView()
	if fieldOfViewCamera and savedFieldOfView then
		fieldOfViewCamera.FieldOfView = savedFieldOfView
	end
	fieldOfViewCamera = nil
	savedFieldOfView = nil
end

local function updateButton()
	local button = toggleButton
	if not button then
		return
	end

	local hasPointer = isPointerPreferred()
	local inputHint = if UserInputService.KeyboardEnabled then "V/MMB" else "MMB"
	button.Visible = hasPointer and not isSpectating() and not externalCameraActive
	button.Text = if cursorUnlocked then `LOCK CURSOR  [{inputHint}]` else `{inputHint}  •  UNLOCK CURSOR`
	button.BackgroundColor3 = if cursorUnlocked then CURSOR_UNLOCKED_COLOR else CURSOR_LOCKED_COLOR
	button:SetAttribute("CursorUnlocked", cursorUnlocked)
	if modeGui then
		modeGui:SetAttribute(
			"AppliedMode",
			if externalCameraActive then "External" else if appliedFirstPerson then "FirstPerson" else "Spectating"
		)
		modeGui:SetAttribute("CursorUnlocked", cursorUnlocked)
	end
	if toggleStroke then
		toggleStroke.Color = if cursorUnlocked then ACCENT_COLOR else INACTIVE_STROKE_COLOR
		toggleStroke.Transparency = if cursorUnlocked then 0.08 else 0.32
	end
	applyCursorState()
end

local function completeThirdPersonTransition(revision: number)
	task.spawn(function()
		RunService.RenderStepped:Wait()
		if revision ~= modeRevision or not isSpectating() then
			return
		end

		-- LockFirstPerson's camera step resets the minimum zoom once while it unlocks.
		-- Reapply the third-person range after that handoff has completed.
		localPlayer.CameraMode = Enum.CameraMode.Classic
		localPlayer.CameraMaxZoomDistance = GameConfig.CAMERA.THIRD_PERSON_MAX_ZOOM_DISTANCE
		localPlayer.CameraMinZoomDistance = GameConfig.CAMERA.THIRD_PERSON_MIN_ZOOM_DISTANCE
		restoreManagedTransparency()
	end)
end

local function applyCameraMode()
	modeRevision += 1
	local revision = modeRevision
	if externalCameraActive then
		if appliedFirstPerson then
			restoreUnmodifiedCamera()
			resetFirstPersonMotion()
		end
		unbindFirstPersonRenderStep()
		setHeadOffsetEnabled(false)
		restoreCameraOffset()
		setNeckCoverVisible(false)
		updateButton()
		return
	end
	local shouldApplyFirstPerson = not isSpectating()
	if shouldApplyFirstPerson then
		if not appliedFirstPerson then
			resetFirstPersonMotion()
		end
		localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
		localPlayer.CameraMinZoomDistance = GameConfig.CAMERA.FIRST_PERSON_ZOOM_DISTANCE
		localPlayer.CameraMaxZoomDistance = GameConfig.CAMERA.FIRST_PERSON_ZOOM_DISTANCE
		setHeadOffsetEnabled(true)
		applyFirstPersonOffset()
		applyFirstPersonFieldOfView()
		bindFirstPersonRenderStep()
		applyManagedTransparency()
		appliedFirstPerson = true
		setNeckCoverVisible(true)
	else
		cursorUnlocked = false
		if appliedFirstPerson then
			restoreUnmodifiedCamera()
			resetFirstPersonMotion()
		end
		localPlayer.CameraMode = Enum.CameraMode.Classic
		localPlayer.CameraMaxZoomDistance = GameConfig.CAMERA.THIRD_PERSON_MAX_ZOOM_DISTANCE
		localPlayer.CameraMinZoomDistance = GameConfig.CAMERA.THIRD_PERSON_MIN_ZOOM_DISTANCE
		unbindFirstPersonRenderStep()
		restoreManagedTransparency()
		setHeadOffsetEnabled(false)
		restoreCameraOffset()
		restoreFieldOfView()
		appliedFirstPerson = false
		setNeckCoverVisible(false)
		completeThirdPersonTransition(revision)
	end
	updateButton()
end

local function toggleCursorLock()
	if not appliedFirstPerson or not UserInputService.MouseEnabled then
		return
	end
	cursorUnlocked = not cursorUnlocked
	updateButton()
end

local function handleToggleAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	inputObject: InputObject
): Enum.ContextActionResult
	if externalCameraActive then
		return Enum.ContextActionResult.Sink
	end
	if not appliedFirstPerson or not UserInputService.MouseEnabled then
		return Enum.ContextActionResult.Pass
	end
	if UserInputService:GetFocusedTextBox() and inputObject.UserInputType == Enum.UserInputType.Keyboard then
		return Enum.ContextActionResult.Pass
	end
	if inputState == Enum.UserInputState.Begin then
		toggleCursorLock()
	end
	return Enum.ContextActionResult.Sink
end

local function unbindCharacter()
	characterBindRevision += 1
	if descendantAddedConnection then
		descendantAddedConnection:Disconnect()
		descendantAddedConnection = nil
	end
	if descendantRemovingConnection then
		descendantRemovingConnection:Disconnect()
		descendantRemovingConnection = nil
	end
	restoreHeadOffset()
	destroyNeckCover()
	restoreUnmodifiedCamera()
	restoreManagedTransparency()
	table.clear(managedParts)
	resetFirstPersonMotion()
	currentCharacter = nil
	currentHumanoid = nil
	currentRootPart = nil
	restoreCameraOffset()
end

local function bindCharacter(character: Model)
	unbindCharacter()
	local revision = characterBindRevision
	currentCharacter = character
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	if revision ~= characterBindRevision or currentCharacter ~= character or localPlayer.Character ~= character then
		return
	end
	local rootPart = character:WaitForChild("HumanoidRootPart") :: BasePart
	if revision ~= characterBindRevision or currentCharacter ~= character or localPlayer.Character ~= character then
		return
	end
	currentHumanoid = humanoid
	currentRootPart = rootPart
	createNeckCover(character)

	for _, descendant in character:GetDescendants() do
		addManagedPart(descendant)
	end
	descendantAddedConnection = character.DescendantAdded:Connect(addManagedPart)
	descendantRemovingConnection = character.DescendantRemoving:Connect(function(instance)
		if instance:IsA("BasePart") then
			instance.LocalTransparencyModifier = 0
			managedParts[instance] = nil
		end
	end)
	applyCameraMode()
end

local function createTemporaryToggle()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	for _, existingName in { "CameraModeGui", "CursorLockGui" } do
		local existing = playerGui:FindFirstChild(existingName)
		if existing then
			existing:Destroy()
		end
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CursorLockGui"
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 20
	screenGui.IgnoreGuiInset = false
	screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screenGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	screenGui.ClipToDeviceSafeArea = true
	screenGui.Parent = playerGui
	modeGui = screenGui

	local button = Instance.new("TextButton")
	button.Name = "CursorLockButton"
	button.AnchorPoint = CURSOR_TOGGLE_CONFIG.ANCHOR_POINT
	button.Position = CURSOR_TOGGLE_CONFIG.POSITION
	button.Size = CURSOR_TOGGLE_CONFIG.SIZE
	button.BackgroundColor3 = CURSOR_LOCKED_COLOR
	button.BackgroundTransparency = 0.06
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Active = true
	button.Selectable = true
	button.Font = Enum.Font.GothamMedium
	button.TextColor3 = Color3.fromRGB(231, 247, 255)
	button.TextSize = 14
	button.ZIndex = 10
	button.Parent = screenGui
	toggleButton = button

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = INACTIVE_STROKE_COLOR
	stroke.Thickness = 1.5
	stroke.Transparency = 0.32
	stroke.Parent = button
	toggleStroke = stroke

	button.Activated:Connect(function()
		toggleCursorLock()
	end)
	updateButton()
end

function CameraModeController.SetCursorUnlocked(enabled: boolean)
	cursorUnlocked = enabled and UserInputService.MouseEnabled and (appliedFirstPerson or externalCameraActive)
	updateButton()
end

function CameraModeController.IsCursorUnlocked(): boolean
	return cursorUnlocked
end

function CameraModeController.IsGameplayCursorReleased(): boolean
	return isGameplayCursorReleased()
end

function CameraModeController.SetCustomCursorVisible(visible: boolean)
	customCursorVisible = visible
	applyCursorState()
end

function CameraModeController.SetExternalCameraActive(active: boolean)
	if externalCameraActive == active then
		return
	end
	externalCameraActive = active
	applyCameraMode()
end

function CameraModeController.IsExternalCameraActive(): boolean
	return externalCameraActive
end

function CameraModeController.IsFirstPersonEnabled(): boolean
	return appliedFirstPerson
end

local function addCameraImpact(strength: number, touchMultiplier: number)
	if
		not appliedFirstPerson
		or externalCameraActive
		or localPlayer:GetAttribute("ReducedHudMotion") == true
		or strength ~= strength
		or strength <= 0
	then
		return
	end
	local inputMultiplier = if touchPreferred then touchMultiplier else 1
	miningImpactStrength = math.max(
		miningImpactStrength,
		math.clamp(strength * inputMultiplier, 0, MINING_PRESENTATION.CAMERA_BREAK_STRENGTH)
	)
	miningImpactPhase = (miningImpactPhase + MINING_SHAKE_PHASE_STEP) % TAU
	miningImpactElapsed = 0
end

function CameraModeController.AddMiningImpact(strength: number)
	addCameraImpact(strength, MINING_PRESENTATION.CAMERA_KICK_TOUCH_MULTIPLIER)
end

function CameraModeController.AddCombatImpact(strength: number)
	addCameraImpact(strength, MELEE_FEEDBACK.CAMERA_TOUCH_MULTIPLIER)
end

function CameraModeController.Init()
	validateFirstPersonBodyConfig()
	createTemporaryToggle()
	updatePlayerMotionInputs()
	ContextActionService:BindAction(
		TOGGLE_ACTION_NAME,
		handleToggleAction,
		false,
		Enum.KeyCode.V,
		Enum.UserInputType.MouseButton3
	)

	localPlayer.CharacterAdded:Connect(bindCharacter)
	localPlayer.CharacterRemoving:Connect(function(character)
		if character == currentCharacter then
			unbindCharacter()
		end
	end)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(applyCameraMode)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(applyCameraMode)
	localPlayer:GetAttributeChangedSignal("IsSprinting"):Connect(updatePlayerMotionInputs)
	localPlayer:GetAttributeChangedSignal("Oxygen"):Connect(updatePlayerMotionInputs)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
		if localPlayer:GetAttribute("ReducedHudMotion") == true then
			miningImpactElapsed = MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS
			miningImpactStrength = 0
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		updatePlayerMotionInputs()
		updateButton()
	end)
	UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(updateButton)
	UserInputService:GetPropertyChangedSignal("MouseEnabled"):Connect(function()
		if not UserInputService.MouseEnabled then
			cursorUnlocked = false
		end
		updateButton()
	end)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		restoreUnmodifiedCamera()
		resetFirstPersonMotion()
		applyCameraMode()
	end)

	local character = localPlayer.Character
	if character then
		bindCharacter(character)
	else
		applyCameraMode()
	end
end

return CameraModeController

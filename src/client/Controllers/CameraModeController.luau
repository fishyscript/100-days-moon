--!strict

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local MOTION_CONFIG = GameConfig.CAMERA.MOTION
local NECK_COVER_CONFIG = GameConfig.CAMERA.NECK_COVER
local BODY_CLEARANCE_CONFIG = GameConfig.CAMERA.FIRST_PERSON_BODY_CLEARANCE
local CURSOR_TOGGLE_CONFIG = GameConfig.CAMERA.CURSOR_TOGGLE
local MINING_PRESENTATION = GameConfig.MINING.PRESENTATION
local MELEE_FEEDBACK = GameConfig.MELEE.FEEDBACK
local RANGED_PRESENTATION = GameConfig.RANGED_WEAPONS.PRESENTATION
local RAID_CUTSCENE_CONFIG = GameConfig.RAIDS.PRESENTATION.CUTSCENE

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

local localPlayer = Players.LocalPlayer
local cursorStateChanged = Instance.new("BindableEvent")

local CameraModeController = {
	Priority = 65,
	CursorStateChanged = cursorStateChanged.Event,
}

local appliedFirstPerson = false
local cursorUnlocked = false
local panelOpen = false
local resultsOpen = false
local hudPanelOpen = false
-- The dev panel's own claim on a free cursor (docs/specs/dev-panel.md).
local devPanelOpen = false
local publishedCursorUnlocked = false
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
local clearanceParts: { [BasePart]: boolean } = {}
local offsetHumanoid: Humanoid? = nil
local savedCameraOffset: Vector3? = nil
local fieldOfViewCamera: Camera? = nil
local savedFieldOfView: number? = nil
local toggleButton: TextButton? = nil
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
local legacyExternalCameraActive = false
local nextExternalCameraToken = 0
local externalCameraOwners: { [number]: string } = {}

type FocusMomentState = {
	token: number,
	owner: string,
	camera: Camera,
	savedCameraType: Enum.CameraType,
	savedCameraSubject: Instance?,
	tween: Tween,
	inputConnection: RBXScriptConnection,
	inputChangedConnection: RBXScriptConnection,
	dismissThread: thread,
}

local activeFocusMoment: FocusMomentState? = nil

type CinematicCameraState = {
	token: number,
	owner: string,
	camera: Camera,
	savedCameraType: Enum.CameraType,
	savedCameraSubject: Humanoid | BasePart?,
	savedCFrame: CFrame,
	savedFocus: CFrame,
	savedFieldOfView: number,
}

local activeCinematicCamera: CinematicCameraState? = nil
-- A dev panel camera (docs/specs/dev-panel.md): it holds a token like any owner, but steps aside
-- the moment anything else asks for the camera, so a cutscene never waits on it.
type YieldableCamera = {
	token: number,
	owner: string,
	cinematic: boolean,
	onPreempted: () -> (),
}
local yieldableCamera: YieldableCamera? = nil

local function validateFirstPersonBodyConfig()
	if
		BODY_CLEARANCE_CONFIG.CENTER_RAY_LENGTH_STUDS <= 0
		or BODY_CLEARANCE_CONFIG.PADDING_STUDS < 0
		or BODY_CLEARANCE_CONFIG.RESTORE_RAY_LENGTH_STUDS < BODY_CLEARANCE_CONFIG.CENTER_RAY_LENGTH_STUDS
		or BODY_CLEARANCE_CONFIG.RESTORE_PADDING_STUDS < BODY_CLEARANCE_CONFIG.PADDING_STUDS
	then
		error("[CameraModeController] First-person body clearance configuration is invalid", 2)
	end
	for _, partName in BODY_CLEARANCE_CONFIG.HIDDEN_BODY_PART_NAMES do
		if partName == "" then
			error("[CameraModeController] First-person hidden body part names cannot be empty", 2)
		end
	end
	if
		GameConfig.CAMERA.FIRST_PERSON_HEAD_FORWARD_OFFSET_STUDS < 0
		or GameConfig.CAMERA.FIRST_PERSON_HEAD_DOWN_OFFSET_STUDS < 0
	then
		error("[CameraModeController] First-person head offsets cannot be negative", 2)
	end
	if
		CURSOR_TOGGLE_CONFIG.COMPACT_MAX_WIDTH_PIXELS <= 0
		or CURSOR_TOGGLE_CONFIG.COMPACT_MAX_HEIGHT_PIXELS <= 0
		or CURSOR_TOGGLE_CONFIG.COMPACT_SIZE.X.Offset <= 0
		or CURSOR_TOGGLE_CONFIG.COMPACT_SIZE.Y.Offset <= 0
		or CURSOR_TOGGLE_CONFIG.COMPACT_TEXT_MIN_SIZE <= 0
		or CURSOR_TOGGLE_CONFIG.TEXT_MIN_SIZE < CURSOR_TOGGLE_CONFIG.COMPACT_TEXT_MIN_SIZE
		or CURSOR_TOGGLE_CONFIG.TEXT_MAX_SIZE < CURSOR_TOGGLE_CONFIG.TEXT_MIN_SIZE
	then
		error("[CameraModeController] Cursor-toggle layout configuration is invalid", 2)
	end
	if RAID_CUTSCENE_CONFIG.CAMERA_FOCUS_DISTANCE_STUDS <= 0 then
		error("[CameraModeController] Raid cutscene camera focus distance must be positive", 2)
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
	local maximum = localPlayer:GetAttribute("MaxOxygen")
	local resolvedMaximum = if type(maximum) == "number"
			and maximum == maximum
			and maximum > 0
			and maximum < math.huge
		then maximum
		else GameConfig.OXYGEN.MAX
	oxygenRatio = if type(oxygen) == "number" then math.clamp(oxygen / resolvedMaximum, 0, 1) else 1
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

local function isHiddenBodyPart(part: BasePart): boolean
	if part == neckCoverPart then
		-- The cover plugs the UpperTorso collar, so it hides with that torso.
		return table.find(BODY_CLEARANCE_CONFIG.HIDDEN_BODY_PART_NAMES, "UpperTorso") ~= nil
	end
	local character = currentCharacter
	if not character then
		return false
	end
	-- Authored suit models and the backpack are welded under UpperTorso, so classify by the
	-- character-level ancestor; Tools are not BaseParts and stay visible.
	local bodyPart: Instance? = part
	while bodyPart and bodyPart.Parent ~= character do
		bodyPart = bodyPart.Parent
	end
	return bodyPart ~= nil
		and bodyPart:IsA("BasePart")
		and table.find(BODY_CLEARANCE_CONFIG.HIDDEN_BODY_PART_NAMES, bodyPart.Name) ~= nil
end

local function addManagedPart(instance: Instance)
	if instance:IsA("BasePart") then
		local targetTransparency = if isHiddenFirstPersonPart(instance) or isHiddenBodyPart(instance) then 1 else 0
		managedParts[instance] = targetTransparency
		-- Parts the hidden-body list already hides skip the per-frame center box test.
		if
			targetTransparency == 0
			and (
				instance == neckCoverPart
				or (
					instance.Parent == currentCharacter
					and (instance.Name == "UpperTorso" or instance.Name == "LowerTorso" or instance.Name == "Torso")
				)
			)
		then
			clearanceParts[instance] = false
		end
		if appliedFirstPerson and not externalCameraActive then
			instance.LocalTransparencyModifier = targetTransparency
		else
			instance.LocalTransparencyModifier = 0
		end
	end
end

local function restoreManagedTransparency()
	for part in managedParts do
		if clearanceParts[part] ~= nil then
			clearanceParts[part] = false
		end
		if part.Parent and part.LocalTransparencyModifier ~= 0 then
			part.LocalTransparencyModifier = 0
		end
	end
end

local function intersectClearanceAxis(
	origin: number,
	direction: number,
	halfExtent: number,
	nearDistance: number,
	farDistance: number
): (number, number)
	if direction == 0 then
		if math.abs(origin) > halfExtent then
			return math.huge, -math.huge
		end
		return nearDistance, farDistance
	end
	local first = (-halfExtent - origin) / direction
	local second = (halfExtent - origin) / direction
	return math.max(nearDistance, math.min(first, second)), math.min(farDistance, math.max(first, second))
end

local function obstructsFirstPersonCenter(part: BasePart, cameraCFrame: CFrame, wasHidden: boolean): boolean
	local padding = if wasHidden
		then BODY_CLEARANCE_CONFIG.RESTORE_PADDING_STUDS
		else BODY_CLEARANCE_CONFIG.PADDING_STUDS
	local rayLength = if wasHidden
		then BODY_CLEARANCE_CONFIG.RESTORE_RAY_LENGTH_STUDS
		else BODY_CLEARANCE_CONFIG.CENTER_RAY_LENGTH_STUDS
	local origin = part.CFrame:PointToObjectSpace(cameraCFrame.Position)
	local direction = part.CFrame:VectorToObjectSpace(cameraCFrame.LookVector)
	local size = part.Size
	local nearDistance, farDistance =
		intersectClearanceAxis(origin.X, direction.X, size.X * 0.5 + padding, 0, rayLength)
	nearDistance, farDistance =
		intersectClearanceAxis(origin.Y, direction.Y, size.Y * 0.5 + padding, nearDistance, farDistance)
	nearDistance, farDistance =
		intersectClearanceAxis(origin.Z, direction.Z, size.Z * 0.5 + padding, nearDistance, farDistance)
	return nearDistance <= farDistance
end

local function applyManagedTransparency(cameraCFrame: CFrame?)
	if not appliedFirstPerson or externalCameraActive then
		return
	end
	for part, targetTransparency in managedParts do
		local wasHidden = clearanceParts[part]
		if part.Parent and cameraCFrame and wasHidden ~= nil then
			-- Only cached torso/cover parts the hidden-body list leaves visible need these allocation-free box tests.
			local hidden = obstructsFirstPersonCenter(part, cameraCFrame, wasHidden)
			clearanceParts[part] = hidden
			targetTransparency = if hidden then 1 else targetTransparency
		end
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
		clearanceParts[cover] = nil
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

local function isCursorUnlocked(): boolean
	return cursorUnlocked or hudPanelOpen
end

local function isGameplayCursorReleased(): boolean
	return (appliedFirstPerson or externalCameraActive or hudPanelOpen)
		and isCursorUnlocked()
		and isPointerPreferred()
		and not GuiService.MenuIsOpen
end

local function applyCursorState(): ()
	local menuOpen = GuiService.MenuIsOpen
	local gameplayCursorReleased = isGameplayCursorReleased()
	local cameraInteractionActive = appliedFirstPerson or externalCameraActive or hudPanelOpen
	local shouldUnlock = cameraInteractionActive
		and UserInputService.MouseEnabled
		and (menuOpen or hudPanelOpen or gameplayCursorReleased)
	if cameraInteractionActive and UserInputService.MouseEnabled then
		UserInputService.MouseBehavior = if shouldUnlock
			then Enum.MouseBehavior.Default
			else Enum.MouseBehavior.LockCenter
		if menuOpen then
			UserInputService.MouseIconEnabled = true
		elseif customCursorVisible and not (activeCinematicCamera ~= nil and gameplayCursorReleased) then
			-- The custom cursor lives in the helmet HUD, which cinematics hide. When a cinematic
			-- frees the mouse (the run intro's Skip), the system cursor is the only one left.
			-- Other external cameras, such as crafting, keep the HUD and its custom cursor.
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
		applyManagedTransparency(camera.CFrame)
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

	local lowOxygenIntensity = if GameConfig.OXYGEN.LOW_WARNING_RATIO > 0
		then 1 - math.clamp(oxygenRatio / GameConfig.OXYGEN.LOW_WARNING_RATIO, 0, 1)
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
	local offsetCFrame = baseCameraCFrame
		* CFrame.new(bobX + miningShakeX, bobY + breathY + landingY + miningKickY + miningShakeY, miningShakeZ)
	-- ControlModule and AutoRotate read this decorated camera. A camera-local yaw tilts the look vector
	-- sideways at steep pitch (3.25 degrees of lead became ~15 degrees of heading at -80), so yaw turns
	-- about world up while pitch and roll stay camera-local and cannot change the heading.
	camera.CFrame = CFrame.new(offsetCFrame.Position)
		* CFrame.Angles(0, totalYaw, 0)
		* offsetCFrame.Rotation
		* CFrame.Angles(totalPitch, 0, totalRoll)

	local targetFieldOfView = GameConfig.CAMERA.FIRST_PERSON_FIELD_OF_VIEW
		+ MOTION_CONFIG.SPRINT_FIELD_OF_VIEW_BONUS * sprintBlend * motionIntensity
	currentFirstPersonFieldOfView =
		smoothNumber(currentFirstPersonFieldOfView, targetFieldOfView, MOTION_CONFIG.FIELD_OF_VIEW_RESPONSE, frameDelta)
	camera.FieldOfView = currentFirstPersonFieldOfView
	applyManagedTransparency(camera.CFrame)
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

local function updateButton(): ()
	local unlocked = isCursorUnlocked()
	if publishedCursorUnlocked ~= unlocked then
		publishedCursorUnlocked = unlocked
		cursorStateChanged:Fire(unlocked)
	end

	local button = toggleButton
	if not button then
		return
	end

	-- The button is an invisible stand-in: Modal on a visible GuiButton is what frees the
	-- mouse while unlocked. Modal only matters for a mouse, so it shows only with a pointer.
	button.Visible = isPointerPreferred()
	button:SetAttribute("CursorUnlocked", unlocked)
	if modeGui then
		modeGui:SetAttribute(
			"AppliedMode",
			if externalCameraActive then "External" else if appliedFirstPerson then "FirstPerson" else "Spectating"
		)
		modeGui:SetAttribute("CursorUnlocked", unlocked)
	end
	applyCursorState()
end

local function updateToggleLayout()
	local button = toggleButton
	local gui = modeGui
	if button == nil or gui == nil then
		return
	end
	local safeSize = gui.AbsoluteSize
	local compact = safeSize.X <= CURSOR_TOGGLE_CONFIG.COMPACT_MAX_WIDTH_PIXELS
		and safeSize.Y <= CURSOR_TOGGLE_CONFIG.COMPACT_MAX_HEIGHT_PIXELS
	button.Position = if compact
		then if UserInputService.TouchEnabled
			then CURSOR_TOGGLE_CONFIG.COMPACT_TOUCH_POSITION
			else CURSOR_TOGGLE_CONFIG.COMPACT_POINTER_POSITION
		else CURSOR_TOGGLE_CONFIG.POSITION
	button.Size = UDim2.fromOffset(GameConfig.HUD.CONTROLS.CURSOR_SIZE.X, GameConfig.HUD.CONTROLS.CURSOR_SIZE.Y)
	gui:SetAttribute("CompactLayout", compact)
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
		restoreManagedTransparency()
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
		appliedFirstPerson = true
		local camera = Workspace.CurrentCamera
		applyManagedTransparency(if camera then camera.CFrame else nil)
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

local function toggleCursorLock(): ()
	if hudPanelOpen or not appliedFirstPerson or not UserInputService.MouseEnabled then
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
	table.clear(clearanceParts)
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
			clearanceParts[instance] = nil
		end
	end)
	applyCameraMode()
end

local function createTemporaryToggle(): ()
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
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Active = false
	button.Selectable = false
	button.Interactable = false
	button.Text = ""
	button.TextTransparency = 1
	button.TextStrokeTransparency = 1
	button.ZIndex = 10
	button.Parent = screenGui
	toggleButton = button
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateToggleLayout)
	updateToggleLayout()
	updateButton()
end

function CameraModeController.SetCursorUnlocked(enabled: boolean): ()
	cursorUnlocked = enabled and UserInputService.MouseEnabled and (appliedFirstPerson or externalCameraActive)
	updateButton()
end

function CameraModeController.SetHudPanelOpen(open: boolean): ()
	-- Panel ownership temporarily frees the cursor without changing the player's toggle preference.
	panelOpen = open
	hudPanelOpen = panelOpen or resultsOpen or devPanelOpen
	updateButton()
end

-- Results hold their own claim: HUDPanels closes its panels when results hide Main,
-- and that must not re-lock the cursor under the Return to Lobby button.
function CameraModeController.SetResultsOpen(open: boolean): ()
	if resultsOpen == open then
		return
	end
	resultsOpen = open
	hudPanelOpen = panelOpen or resultsOpen or devPanelOpen
	updateButton()
end

-- The dev panel frees the cursor while it is open, like a HUD panel, with its own claim.
function CameraModeController.SetDevPanelOpen(open: boolean): ()
	if devPanelOpen == open then
		return
	end
	devPanelOpen = open
	hudPanelOpen = panelOpen or resultsOpen or devPanelOpen
	updateButton()
end

function CameraModeController.IsCursorUnlocked(): boolean
	return isCursorUnlocked()
end

function CameraModeController.IsGameplayCursorReleased(): boolean
	return isGameplayCursorReleased()
end

function CameraModeController.SetCustomCursorVisible(visible: boolean)
	customCursorVisible = visible
	applyCursorState()
end

local function hasExternalCameraOwner(): boolean
	return next(externalCameraOwners) ~= nil
end

local function refreshExternalCameraState()
	local nextActive = legacyExternalCameraActive or hasExternalCameraOwner()
	if externalCameraActive == nextActive then
		return
	end
	externalCameraActive = nextActive
	applyCameraMode()
end

local function releaseExternalCameraToken(token: number)
	if externalCameraOwners[token] == nil then
		return
	end
	externalCameraOwners[token] = nil
	refreshExternalCameraState()
end

local function cancelActiveFocusMoment(owner: string?)
	local state = activeFocusMoment
	if state == nil or (owner ~= nil and state.owner ~= owner) then
		return
	end
	activeFocusMoment = nil
	state.inputConnection:Disconnect()
	state.inputChangedConnection:Disconnect()
	state.tween:Cancel()
	if coroutine.status(state.dismissThread) ~= "dead" and coroutine.running() ~= state.dismissThread then
		task.cancel(state.dismissThread)
	end
	if state.camera.Parent ~= nil and Workspace.CurrentCamera == state.camera then
		state.camera.CameraType = state.savedCameraType
		state.camera.CameraSubject = state.savedCameraSubject
	end
	releaseExternalCameraToken(state.token)
end

local function preemptYieldableCamera(requester: string)
	local yielding = yieldableCamera
	if yielding == nil or yielding.owner == requester then
		return
	end
	yieldableCamera = nil
	if yielding.cinematic then
		CameraModeController.ReleaseCinematicCamera(yielding.token, true)
	else
		CameraModeController.ReleaseExternalCamera(yielding.token)
	end
	task.spawn(yielding.onPreempted)
end

function CameraModeController.AcquireExternalCamera(owner: string): number
	if owner == "" then
		error("[CameraModeController] External camera owner cannot be empty", 2)
	end
	preemptYieldableCamera(owner)
	if activeFocusMoment ~= nil then
		cancelActiveFocusMoment(nil)
	end
	nextExternalCameraToken += 1
	local token = nextExternalCameraToken
	externalCameraOwners[token] = owner
	refreshExternalCameraState()
	return token
end

function CameraModeController.ReleaseExternalCamera(token: number)
	local yielding = yieldableCamera
	if yielding ~= nil and yielding.token == token then
		yieldableCamera = nil
	end
	local state = activeFocusMoment
	if state ~= nil and state.token == token then
		cancelActiveFocusMoment(state.owner)
		return
	end
	releaseExternalCameraToken(token)
end

function CameraModeController.AcquireCinematicCamera(owner: string): number?
	if owner == "" then
		error("[CameraModeController] Cinematic camera owner cannot be empty", 2)
	end
	preemptYieldableCamera(owner)
	if activeCinematicCamera ~= nil then
		return nil
	end
	cancelActiveFocusMoment(nil)
	if externalCameraActive then
		return nil
	end

	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local token = CameraModeController.AcquireExternalCamera(owner)
	activeCinematicCamera = {
		token = token,
		owner = owner,
		camera = camera,
		savedCameraType = camera.CameraType,
		savedCameraSubject = camera.CameraSubject,
		savedCFrame = camera.CFrame,
		savedFocus = camera.Focus,
		savedFieldOfView = camera.FieldOfView,
	}
	camera.CameraType = Enum.CameraType.Scriptable
	return token
end

function CameraModeController.SetCinematicCamera(token: number, cameraCFrame: CFrame, fieldOfView: number?): boolean
	local state = activeCinematicCamera
	if state == nil or state.token ~= token then
		return false
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = cameraCFrame
	camera.Focus = cameraCFrame * CFrame.new(0, 0, -RAID_CUTSCENE_CONFIG.CAMERA_FOCUS_DISTANCE_STUDS)
	if fieldOfView ~= nil and fieldOfView == fieldOfView and fieldOfView > 0 and fieldOfView < 120 then
		camera.FieldOfView = fieldOfView
	end
	return true
end

function CameraModeController.ReleaseCinematicCamera(
	token: number,
	restoreSnapshot: boolean?,
	returnCFrame: CFrame?
): boolean
	local state = activeCinematicCamera
	if state == nil or state.token ~= token then
		return false
	end
	activeCinematicCamera = nil
	local yielding = yieldableCamera
	if yielding ~= nil and yielding.token == token then
		yieldableCamera = nil
	end

	local camera = Workspace.CurrentCamera
	if restoreSnapshot ~= false and camera ~= nil and camera == state.camera then
		camera.CFrame = returnCFrame or state.savedCFrame
		camera.Focus = if returnCFrame
			then state.savedFocus + (returnCFrame.Position - state.savedCFrame.Position)
			else state.savedFocus
		camera.FieldOfView = state.savedFieldOfView
		local subject = state.savedCameraSubject
		if subject == nil or subject.Parent ~= nil then
			camera.CameraSubject = subject
		end
		camera.CameraType = state.savedCameraType
	end
	releaseExternalCameraToken(token)
	return true
end

function CameraModeController.IsCinematicCameraActive(): boolean
	return activeCinematicCamera ~= nil
end

-- The dev panel's free camera: a cinematic token that any other camera request takes back.
-- `onPreempted` runs (deferred) after the camera was restored for the new owner.
function CameraModeController.AcquireYieldableCinematicCamera(owner: string, onPreempted: () -> ()): number?
	local token = CameraModeController.AcquireCinematicCamera(owner)
	if token ~= nil then
		yieldableCamera = { token = token, owner = owner, cinematic = true, onPreempted = onPreempted }
	end
	return token
end

-- The dev panel's third-person view: an external token any other camera request takes back.
function CameraModeController.AcquireYieldableExternalCamera(owner: string, onPreempted: () -> ()): number?
	if activeCinematicCamera ~= nil or externalCameraActive then
		return nil
	end
	local token = CameraModeController.AcquireExternalCamera(owner)
	yieldableCamera = { token = token, owner = owner, cinematic = false, onPreempted = onPreempted }
	return token
end

-- True when no camera owner holds the camera.
function CameraModeController.IsCameraFree(): boolean
	return activeCinematicCamera == nil and not externalCameraActive
end

function CameraModeController.CancelFocusMoment(owner: string?)
	cancelActiveFocusMoment(owner)
end

function CameraModeController.TryFocusMoment(owner: string, targetPosition: Vector3, durationSeconds: number): boolean
	if
		owner == ""
		or durationSeconds ~= durationSeconds
		or durationSeconds <= 0
		or targetPosition.X ~= targetPosition.X
		or targetPosition.Y ~= targetPosition.Y
		or targetPosition.Z ~= targetPosition.Z
		or externalCameraActive
		or localPlayer:GetAttribute("ReducedHudMotion") == true
		or localPlayer:GetAttribute("IsAlive") ~= true
		or localPlayer:GetAttribute("RunParticipant") ~= true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
		or GuiService.MenuIsOpen
	then
		return false
	end

	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end

	local startCFrame = camera.CFrame
	local delta = targetPosition - startCFrame.Position
	if delta.Magnitude < 0.01 then
		return false
	end

	local savedCameraType = camera.CameraType
	local savedCameraSubject = camera.CameraSubject
	cancelActiveFocusMoment(nil)
	local token = CameraModeController.AcquireExternalCamera(owner)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = startCFrame
	local tween = TweenService:Create(
		camera,
		TweenInfo.new(math.min(durationSeconds * 0.42, 0.5), Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ CFrame = CFrame.lookAt(startCFrame.Position, targetPosition) }
	)
	local inputConnection: RBXScriptConnection
	inputConnection = UserInputService.InputBegan:Connect(function()
		cancelActiveFocusMoment(owner)
	end)
	local inputChangedConnection: RBXScriptConnection
	inputChangedConnection = UserInputService.InputChanged:Connect(function(input: InputObject)
		local inputType = input.UserInputType
		if
			inputType == Enum.UserInputType.MouseMovement
			or inputType == Enum.UserInputType.MouseWheel
			or inputType == Enum.UserInputType.Touch
			or string.find(inputType.Name, "Gamepad", 1, true) ~= nil
		then
			cancelActiveFocusMoment(owner)
		end
	end)
	local dismissThread = task.delay(durationSeconds, function()
		cancelActiveFocusMoment(owner)
	end)
	activeFocusMoment = {
		token = token,
		owner = owner,
		camera = camera,
		savedCameraType = savedCameraType,
		savedCameraSubject = savedCameraSubject,
		tween = tween,
		inputConnection = inputConnection,
		inputChangedConnection = inputChangedConnection,
		dismissThread = dismissThread,
	}
	tween:Play()
	return true
end

function CameraModeController.SetExternalCameraActive(active: boolean)
	if active and activeFocusMoment ~= nil then
		cancelActiveFocusMoment(nil)
	end
	if legacyExternalCameraActive == active then
		return
	end
	legacyExternalCameraActive = active
	refreshExternalCameraState()
end

function CameraModeController.IsExternalCameraActive(): boolean
	return externalCameraActive
end

function CameraModeController.IsFirstPersonEnabled(): boolean
	return appliedFirstPerson
end

local function addCameraImpact(strength: number, touchMultiplier: number): ()
	if
		not appliedFirstPerson
		or externalCameraActive
		or localPlayer:GetAttribute("ReducedHudMotion") == true
		or PlayerSettingsClient.Get("CameraShake") == false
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

function CameraModeController.AddRangedImpact(strength: number)
	addCameraImpact(strength, RANGED_PRESENTATION.CAMERA_TOUCH_MULTIPLIER)
end

function CameraModeController.Init()
	validateFirstPersonBodyConfig()
	createTemporaryToggle()
	updatePlayerMotionInputs()
	ContextActionService:BindAction(
		TOGGLE_ACTION_NAME,
		handleToggleAction,
		false,
		GameConfig.CAMERA.CURSOR_TOGGLE_KEY_CODE,
		Enum.UserInputType.MouseButton3
	)

	localPlayer.CharacterAdded:Connect(bindCharacter)
	localPlayer.CharacterRemoving:Connect(function(character)
		if character == currentCharacter then
			cancelActiveFocusMoment(nil)
			unbindCharacter()
		end
	end)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(function()
		if localPlayer:GetAttribute("RunParticipant") ~= true then
			cancelActiveFocusMoment(nil)
		end
		applyCameraMode()
	end)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(function()
		if localPlayer:GetAttribute("IsAlive") ~= true then
			cancelActiveFocusMoment(nil)
		end
		applyCameraMode()
	end)
	localPlayer:GetAttributeChangedSignal("IsSprinting"):Connect(updatePlayerMotionInputs)
	localPlayer:GetAttributeChangedSignal("Oxygen"):Connect(updatePlayerMotionInputs)
	localPlayer:GetAttributeChangedSignal("MaxOxygen"):Connect(updatePlayerMotionInputs)
	localPlayer
		:GetAttributeChangedSignal(GameConfig.FOUNDATION.TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME)
		:Connect(updateButton)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
		if localPlayer:GetAttribute("ReducedHudMotion") == true then
			cancelActiveFocusMoment(nil)
			miningImpactElapsed = MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS
			miningImpactStrength = 0
		end
	end)
	PlayerSettingsClient.Changed:Connect(
		function(name: PlayerSettingsClient.Name, value: PlayerSettingsClient.Value): ()
			if name == "CameraShake" and value == false then
				miningImpactElapsed = MINING_PRESENTATION.CAMERA_KICK_DURATION_SECONDS
				miningImpactStrength = 0
			end
		end
	)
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
		cancelActiveFocusMoment(nil)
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

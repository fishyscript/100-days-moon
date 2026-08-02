--!strict

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local CameraModeController = require(script.Parent.CameraModeController)
local EnemyHUDController = require(script.Parent.EnemyHUDController)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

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

type DragStateData = {
	accepted: boolean,
	item: Instance?,
	revision: number,
	reason: number,
}

local CONFIG = GameConfig.MELEE
local FEEDBACK = CONFIG.FEEDBACK
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME
local WORLD_ITEM_TAG = "WorldItem"
local WORLD_ITEM_ROOT_TAG = "WorldItemRoot"
local WORLD_ITEM_HANDLE_REFERENCE_NAME = "WorldItemHandle"
local SWING_BUTTON_NAME = "SwingButton"
local SEQUENCE_MODULUS = 65536
local TARGET_UPDATE_INTERVAL = 1 / CONFIG.TARGET_UPDATE_HZ
local VECTOR_EPSILON = 1e-4

local localPlayer = Players.LocalPlayer
local Packets = Network.Packets
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = false

local currentAim: MeleeAim? = nil
local cachedAnimator: Animator? = nil
local cachedTrack: AnimationTrack? = nil
local lastSwingAt = -math.huge
local swingRevision = 0
local requestSequence = 0
local targetElapsed = 0
local warnedAnimationFallback = false
local swingButton: GuiButton? = nil
local draggingWorldItem = false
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
		if child:IsA("Tool") and child:GetAttribute("ItemType") == "SpaceKnife" then
			return child
		end
	end
	return nil
end

local function setToolTrail(tool: Tool?, enabled: boolean)
	if tool == nil then
		return
	end
	local trail = tool:FindFirstChild(FEEDBACK.TRAIL_NAME, true)
	if trail and trail:IsA("Trail") then
		trail.Enabled = enabled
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

local function getAimScreenPosition(): Vector2
	local visorPosition = HelmetVisorHUDController.GetAimScreenPosition()
	if visorPosition then
		return visorPosition
	end
	local topLeftInset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - topLeftInset
end

local function refreshRaycastFilter()
	local character = localPlayer.Character
	raycastParams.FilterDescendantsInstances = if character then { character } else {}
end

local function raycastFromScreen(screenPosition: Vector2, distance: number): RaycastResult?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if camera == nil or root == nil then
		return nil
	end
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local rayLength = (ray.Origin - root.Position).Magnitude + distance
	return Workspace:Raycast(ray.Origin, ray.Direction * rayLength, raycastParams)
end

local function resolveWorldItemHandle(instance: Instance): BasePart?
	if instance:IsA("BasePart") and CollectionService:HasTag(instance, WORLD_ITEM_TAG) then
		return instance
	end
	local root = findTaggedAncestor(instance, WORLD_ITEM_ROOT_TAG)
	if root then
		local reference = root:FindFirstChild(WORLD_ITEM_HANDLE_REFERENCE_NAME)
		local handle = if reference and reference:IsA("ObjectValue") then reference.Value else nil
		if handle and handle:IsA("BasePart") and CollectionService:HasTag(handle, WORLD_ITEM_TAG) then
			return handle
		end
	end
	return nil
end

local function isWorldItemUnderCrosshair(): boolean
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if camera == nil or root == nil then
		return false
	end
	local screenPosition = getAimScreenPosition()
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local result =
		Workspace:Raycast(ray.Origin, ray.Direction * GameConfig.WORLD_ITEMS.SELECTION_RAY_DISTANCE, raycastParams)
	if result == nil then
		return false
	end
	local handle = resolveWorldItemHandle(result.Instance)
	return handle ~= nil and (handle.Position - root.Position).Magnitude <= GameConfig.WORLD_ITEMS.GRAB_DISTANCE
end

local function isActionAvailable(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute("EquippedItemType") == "SpaceKnife"
		and not draggingWorldItem
end

local function aimFromResult(result: RaycastResult?): MeleeAim?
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
		or (result.Position - root.Position).Magnitude > CONFIG.REACH
	then
		return nil
	end
	local humanoid = target:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return {
		target = target,
		position = result.Position,
	}
end

local function getAimAssistRadius(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then CONFIG.AIM_ASSIST_TOUCH_RADIUS_PIXELS
		else CONFIG.AIM_ASSIST_DESKTOP_RADIUS_PIXELS
end

local function getAssistedAim(screenPosition: Vector2): MeleeAim?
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
		local projectedPoint, onScreen = camera:WorldToScreenPoint(center)
		local screenDistance = (Vector2.new(projectedPoint.X, projectedPoint.Y) - screenPosition).Magnitude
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

local function getReticleCandidate(screenPosition: Vector2): Model?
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
		local projectedPoint, onScreen = camera:WorldToScreenPoint(center)
		local screenDistance = (Vector2.new(projectedPoint.X, projectedPoint.Y) - screenPosition).Magnitude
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

local function getAimState(): (MeleeAim?, boolean)
	local screenPosition = getAimScreenPosition()
	local aim = aimFromResult(raycastFromScreen(screenPosition, CONFIG.REACH)) or getAssistedAim(screenPosition)
	return aim, aim ~= nil or getReticleCandidate(screenPosition) ~= nil
end

local function refreshLockedAim(lockedAim: MeleeAim): MeleeAim?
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
	local refreshed = aimFromResult(result)
	return if refreshed and refreshed.target == lockedAim.target then refreshed else nil
end

local function setCurrentAim(aim: MeleeAim?, combatActive: boolean, candidate: boolean)
	currentAim = aim
	EnemyHUDController.SetAimTarget(if aim then aim.target else nil)
	HelmetVisorHUDController.SetCombatTargetState(combatActive, candidate, aim ~= nil)
end

local function refreshCurrentAim()
	local available = isActionAvailable()
	if not available then
		setCurrentAim(nil, false, false)
		return
	end
	local aim, candidate = getAimState()
	setCurrentAim(aim, true, candidate)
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

local function startSwing(allowMiss: boolean): boolean
	if not isActionAvailable() then
		return false
	end
	local aim, candidate = getAimState()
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
	local presentationTool = getEquippedTool()
	local hitSent = false
	local markerConnection: RBXScriptConnection? = nil
	if aim then
		EnemyHUDController.Focus(aim.target)
	end
	playToolSound(presentationTool, FEEDBACK.SWING_SOUND_NAME)
	setToolTrail(presentationTool, true)
	task.delay(FEEDBACK.TRAIL_DURATION_SECONDS, function()
		if swingRevision == revision then
			setToolTrail(presentationTool, false)
		end
	end)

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
		local refreshed = if aim then refreshLockedAim(aim) else nil
		if refreshed == nil then
			refreshed = getAimState()
		end
		if refreshed then
			EnemyHUDController.Focus(refreshed.target)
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

	local track = getSwingTrack()
	if track then
		markerConnection = track:GetMarkerReachedSignal(CONFIG.ANIMATION_MARKER):Connect(sendHit)
		pcall(function()
			track:Play(CONFIG.ANIMATION_FADE_SECONDS, 1, CONFIG.ANIMATION_PLAYBACK_SPEED)
		end)
	end
	task.delay(CONFIG.ANIMATION_HIT_FALLBACK_SECONDS, function()
		if hitSent or revision ~= swingRevision then
			disconnectMarker()
			return
		end
		if not warnedAnimationFallback then
			warnedAnimationFallback = true
			warn(
				`[MeleeController] SpaceKnife marker "{CONFIG.ANIMATION_MARKER}" did not fire; using configured hit fallback`
			)
		end
		sendHit()
	end)
	return true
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
	button.Visible = shouldShow
	button.Active = shouldShow
	button.BackgroundColor3 = if ready
		then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_READY_COLOR
		else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_COLOR
	if button:IsA("TextButton") then
		button.TextColor3 = if ready
			then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_TEXT_COLOR
			else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_TEXT_COLOR
	end
	local stroke = button:FindFirstChild("MissionControlStroke")
	if stroke and stroke:IsA("UIStroke") then
		stroke.Color = if ready
			then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_READY_STROKE_COLOR
			else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_STROKE_COLOR
	end
end

local function resetState()
	swingRevision += 1
	hitStopRevision += 1
	lastSwingAt = -math.huge
	setToolTrail(getEquippedTool(), false)
	if cachedTrack and cachedTrack.IsPlaying then
		pcall(function()
			cachedTrack:AdjustSpeed(CONFIG.ANIMATION_PLAYBACK_SPEED)
		end)
	end
	setCurrentAim(nil, false, false)
	updateButton()
end

local function updateAvailability()
	refreshCurrentAim()
	updateButton()
end

local function playHitStop()
	local track = cachedTrack
	if
		track == nil
		or not track.IsPlaying
		or FEEDBACK.HIT_STOP_SECONDS <= 0
		or localPlayer:GetAttribute("ReducedHudMotion") == true
	then
		return
	end
	hitStopRevision += 1
	local revision = hitStopRevision
	track:AdjustSpeed(0)
	task.delay(FEEDBACK.HIT_STOP_SECONDS, function()
		if hitStopRevision == revision and cachedTrack == track and track.IsPlaying then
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

local function onFeedback(data: MeleeFeedbackData)
	if data.sequence ~= requestSequence then
		return
	end
	if not data.accepted then
		playToolSound(getEquippedTool(), FEEDBACK.WHIFF_SOUND_NAME)
		HelmetVisorHUDController.PulseCombatRejected()
		return
	end
	playHitStop()
	HelmetVisorHUDController.PulseCombatConfirmed(data.killed)
	CameraModeController.AddCombatImpact(
		if data.killed then FEEDBACK.CAMERA_KILL_IMPACT_STRENGTH else FEEDBACK.CAMERA_IMPACT_STRENGTH
	)
	local target = data.target
	if target and target:IsA("Model") then
		EnemyHUDController.Focus(target)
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
	Packets.DragState.listen(function(data: DragStateData)
		draggingWorldItem = data.accepted and data.item ~= nil
		updateAvailability()
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
		if
			gameProcessedEvent
			or input.UserInputType ~= Enum.UserInputType.MouseButton1
			or UserInputService.PreferredInput == Enum.PreferredInput.Touch
			or not isActionAvailable()
			or isWorldItemUnderCrosshair()
		then
			return
		end
		startSwing(true)
	end)
	UserInputService.WindowFocusReleased:Connect(resetState)
	localPlayer:GetAttributeChangedSignal("EquippedItemType"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME):Connect(updateAvailability)
	Workspace:GetAttributeChangedSignal("RunState"):Connect(updateAvailability)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateAvailability)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateAvailability)
	localPlayer.CharacterAdded:Connect(function()
		resetState()
		cachedAnimator = nil
		cachedTrack = nil
		task.defer(function()
			refreshRaycastFilter()
			updateAvailability()
		end)
	end)
	localPlayer.CharacterRemoving:Connect(resetState)
	task.defer(updateAvailability)
end

function MeleeController.Start()
	RunService.RenderStepped:Connect(function(deltaTime)
		targetElapsed += deltaTime
		if targetElapsed >= TARGET_UPDATE_INTERVAL then
			targetElapsed %= TARGET_UPDATE_INTERVAL
			refreshCurrentAim()
			updateButton()
		end
	end)
end

return MeleeController

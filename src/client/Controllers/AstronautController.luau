--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local Moon = require(ReplicatedStorage.Shared.UI.MoonPresentation)
local MoonConfig = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)

type RescueConfig = {
	HEAD_TRACK_RANGE: number,
	HEAD_TRACK_UPDATE_INTERVAL: number,
	HEAD_TRACK_MAX_YAW_DEGREES: number,
	HEAD_TRACK_MAX_PITCH_DEGREES: number,
	HEAD_TRACK_REAR_CUTOFF_DEGREES: number,
	HEAD_TRACK_SWITCH_HYSTERESIS: number,
	HEAD_TRACK_TWEEN_TIME: number,
	HEAD_TRACK_RETURN_TIME: number,
	FEEDBACK_DURATION_SECONDS: number,
	FEEDBACK_ERROR_COLOR: Color3,
	FEEDBACK_SUCCESS_COLOR: Color3,
	FEEDBACK_TWEEN_SECONDS: number,
	MESSAGE_SACK_FULL: string,
}

type RescueFeedbackData = {
	code: number,
	message: string,
}

type PlayerCandidate = {
	player: Player,
	position: Vector3,
}

type NeckJoint = AnimationConstraint | Motor6D

type AstronautTracker = {
	model: Model,
	neck: NeckJoint?,
	baseC0: CFrame?,
	animator: Animator?,
	target: Player?,
	tween: Tween?,
	isNeutral: boolean,
	canLayerAnimation: boolean,
	desiredRotation: CFrame,
	desiredFromRotation: CFrame,
	desiredTargetRotation: CFrame,
	desiredStartedAt: number,
	desiredDuration: number,
	connections: { RBXScriptConnection },
}

type FeedbackSnapshot = {
	container: GuiObject,
	label: TextLabel,
	visible: boolean,
	backgroundTransparency: number,
	text: string,
	textColor: Color3,
	textTransparency: number,
	textStrokeTransparency: number,
}

local RESCUED_ASTRONAUT_TAG = "RescuedAstronaut"
local DELIVERED_STATE = "Delivered"
local IDLE_ACTIVITY = "Idle"
local VECTOR_EPSILON = 1e-4

local RESCUE_CONFIG = (GameConfig :: any).RESCUE :: RescueConfig
local Packets = Network.Packets
local RescueFeedbackCode = Network.RescueFeedbackCode
local localPlayer = Players.LocalPlayer

local TRACK_TWEEN_INFO =
	TweenInfo.new(RESCUE_CONFIG.HEAD_TRACK_TWEEN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RETURN_TWEEN_INFO =
	TweenInfo.new(RESCUE_CONFIG.HEAD_TRACK_RETURN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FEEDBACK_TWEEN_INFO =
	TweenInfo.new(RESCUE_CONFIG.FEEDBACK_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local MAX_YAW_RADIANS = math.rad(RESCUE_CONFIG.HEAD_TRACK_MAX_YAW_DEGREES)
local MAX_PITCH_RADIANS = math.rad(RESCUE_CONFIG.HEAD_TRACK_MAX_PITCH_DEGREES)
local REAR_CUTOFF_RADIANS = math.rad(RESCUE_CONFIG.HEAD_TRACK_REAR_CUTOFF_DEGREES)

local AstronautController = {
	Priority = 60,
}

local trackedAstronauts: { [Model]: AstronautTracker } = {}
local playerGui: PlayerGui? = nil

local feedbackRevision = 0
local feedbackSnapshot: FeedbackSnapshot? = nil
local feedbackTweens: { Tween } = {}

local function validateConfig()
	if
		RESCUE_CONFIG.HEAD_TRACK_RANGE <= 0
		or RESCUE_CONFIG.HEAD_TRACK_UPDATE_INTERVAL <= 0
		or RESCUE_CONFIG.HEAD_TRACK_MAX_YAW_DEGREES <= 0
		or RESCUE_CONFIG.HEAD_TRACK_MAX_YAW_DEGREES > 180
		or RESCUE_CONFIG.HEAD_TRACK_MAX_PITCH_DEGREES <= 0
		or RESCUE_CONFIG.HEAD_TRACK_MAX_PITCH_DEGREES > 90
		or RESCUE_CONFIG.HEAD_TRACK_REAR_CUTOFF_DEGREES <= 0
		or RESCUE_CONFIG.HEAD_TRACK_REAR_CUTOFF_DEGREES > 180
		or RESCUE_CONFIG.HEAD_TRACK_SWITCH_HYSTERESIS < 0
		or RESCUE_CONFIG.HEAD_TRACK_TWEEN_TIME < 0
		or RESCUE_CONFIG.HEAD_TRACK_RETURN_TIME < 0
		or RESCUE_CONFIG.FEEDBACK_DURATION_SECONDS < 0
		or RESCUE_CONFIG.FEEDBACK_TWEEN_SECONDS < 0
	then
		error("[AstronautController] Rescue presentation configuration is invalid", 2)
	end
end

local function isIdleAndDelivered(model: Model): boolean
	return model:GetAttribute("AstronautState") == DELIVERED_STATE
		and model:GetAttribute("AstronautActivity") == IDLE_ACTIVITY
		and model:IsDescendantOf(Workspace)
end

local function findNeck(model: Model): NeckJoint?
	local candidate = model:FindFirstChild("Neck", true)
	if candidate and candidate:IsA("AnimationConstraint") and candidate.Part0 ~= nil then
		return candidate :: AnimationConstraint
	elseif candidate and candidate:IsA("Motor6D") and candidate.Part0 ~= nil then
		return candidate :: Motor6D
	end
	return nil
end

local function findAnimator(model: Model): Animator?
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	return if animator and animator:IsA("Animator") then animator else nil
end

local function cancelTrackerTween(tracker: AstronautTracker)
	local tween = tracker.tween
	if tween then
		tween:Cancel()
		tracker.tween = nil
	end
end

local function sampleDesiredRotation(tracker: AstronautTracker, now: number): CFrame
	local duration = tracker.desiredDuration
	if duration <= 0 then
		tracker.desiredRotation = tracker.desiredTargetRotation
		return tracker.desiredRotation
	end

	local alpha = math.clamp((now - tracker.desiredStartedAt) / duration, 0, 1)
	tracker.desiredRotation = tracker.desiredFromRotation:Lerp(tracker.desiredTargetRotation, alpha)
	return tracker.desiredRotation
end

local function setDesiredRotation(tracker: AstronautTracker, goal: CFrame, duration: number)
	local now = os.clock()
	local current = sampleDesiredRotation(tracker, now)
	tracker.desiredRotation = current
	tracker.desiredFromRotation = current
	tracker.desiredTargetRotation = goal
	tracker.desiredStartedAt = now
	tracker.desiredDuration = duration
end

local function resetDesiredRotation(tracker: AstronautTracker)
	tracker.desiredRotation = CFrame.identity
	tracker.desiredFromRotation = CFrame.identity
	tracker.desiredTargetRotation = CFrame.identity
	tracker.desiredStartedAt = os.clock()
	tracker.desiredDuration = 0
end

local function ensureNeck(tracker: AstronautTracker): boolean
	local currentNeck = tracker.neck
	if
		currentNeck
		and currentNeck.Parent ~= nil
		and currentNeck:IsDescendantOf(tracker.model)
		and currentNeck.Part0 ~= nil
		and tracker.baseC0 ~= nil
	then
		if currentNeck:IsA("AnimationConstraint") then
			local animator = tracker.animator
			if not animator or animator.Parent == nil or not animator:IsDescendantOf(tracker.model) then
				tracker.animator = findAnimator(tracker.model)
			end
		end
		return true
	end

	cancelTrackerTween(tracker)
	local neck = findNeck(tracker.model)
	tracker.neck = neck
	tracker.baseC0 = if neck then neck.C0 else nil
	tracker.animator = if neck and neck:IsA("AnimationConstraint") then findAnimator(tracker.model) else nil
	tracker.target = nil
	tracker.isNeutral = true
	tracker.canLayerAnimation = false
	resetDesiredRotation(tracker)
	return neck ~= nil
end

local function tweenNeck(tracker: AstronautTracker, goal: CFrame, tweenInfo: TweenInfo)
	local neck = tracker.neck
	if not neck or not neck:IsA("Motor6D") or neck.Parent == nil then
		return
	end

	cancelTrackerTween(tracker)
	local tween = TweenService:Create(neck, tweenInfo, { C0 = goal })
	tracker.tween = tween
	tween:Play()
end

local function neutralizeTracker(tracker: AstronautTracker, animationImmediate: boolean)
	tracker.target = nil
	if not ensureNeck(tracker) then
		return
	end

	local neck = tracker.neck
	if neck and neck:IsA("AnimationConstraint") then
		if animationImmediate then
			resetDesiredRotation(tracker)
		elseif not tracker.isNeutral then
			setDesiredRotation(tracker, CFrame.identity, RESCUE_CONFIG.HEAD_TRACK_RETURN_TIME)
		end
		tracker.isNeutral = true
		return
	elseif tracker.isNeutral then
		return
	end

	local baseC0 = tracker.baseC0
	if baseC0 then
		tracker.isNeutral = true
		tweenNeck(tracker, baseC0, RETURN_TWEEN_INFO)
	end
end

local function removeTracker(model: Model)
	local tracker = trackedAstronauts[model]
	if not tracker then
		return
	end

	trackedAstronauts[model] = nil
	tracker.canLayerAnimation = false
	neutralizeTracker(tracker, true)
	for _, connection in tracker.connections do
		connection:Disconnect()
	end
	table.clear(tracker.connections)
end

local function addTracker(instance: Instance)
	if not instance:IsA("Model") or trackedAstronauts[instance] ~= nil then
		return
	end

	local model = instance
	local tracker: AstronautTracker = {
		model = model,
		neck = nil,
		baseC0 = nil,
		animator = nil,
		target = nil,
		tween = nil,
		isNeutral = true,
		canLayerAnimation = false,
		desiredRotation = CFrame.identity,
		desiredFromRotation = CFrame.identity,
		desiredTargetRotation = CFrame.identity,
		desiredStartedAt = os.clock(),
		desiredDuration = 0,
		connections = {},
	}
	trackedAstronauts[model] = tracker
	ensureNeck(tracker)

	local function neutralizeWhenInactive()
		local currentTracker = trackedAstronauts[model]
		if currentTracker and not isIdleAndDelivered(model) then
			currentTracker.canLayerAnimation = false
			neutralizeTracker(currentTracker, true)
		end
	end

	table.insert(tracker.connections, model:GetAttributeChangedSignal("AstronautState"):Connect(neutralizeWhenInactive))
	table.insert(
		tracker.connections,
		model:GetAttributeChangedSignal("AstronautActivity"):Connect(neutralizeWhenInactive)
	)
	table.insert(
		tracker.connections,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				neutralizeWhenInactive()
			end
		end)
	)
end

local function getLivingPlayerPosition(player: Player): Vector3?
	if player.Parent ~= Players or player:GetAttribute("IsAlive") ~= true then
		return nil
	end

	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end

	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function collectPlayerCandidates(): { PlayerCandidate }
	local candidates: { PlayerCandidate } = {}
	for _, player in Players:GetPlayers() do
		local position = getLivingPlayerPosition(player)
		if position then
			table.insert(candidates, {
				player = player,
				position = position,
			})
		end
	end
	return candidates
end

local function getAstronautOrigin(tracker: AstronautTracker): Vector3?
	local neck = tracker.neck
	if neck then
		local head = neck.Part1
		if head and head:IsA("BasePart") then
			return head.Position
		end
	end

	local modelHead = tracker.model:FindFirstChild("Head")
	if modelHead and modelHead:IsA("BasePart") then
		return modelHead.Position
	end
	return nil
end

local function isInsideRearCutoff(tracker: AstronautTracker, origin: Vector3, targetPosition: Vector3): boolean
	local neck = tracker.neck
	local baseC0 = tracker.baseC0
	local part0 = if neck then neck.Part0 else nil
	if not part0 or not baseC0 then
		return false
	end

	local offset = targetPosition - origin
	local horizontalOffset = Vector3.new(offset.X, 0, offset.Z)
	local forward = (part0.CFrame * baseC0).LookVector
	local horizontalForward = Vector3.new(forward.X, 0, forward.Z)
	if horizontalOffset.Magnitude <= VECTOR_EPSILON or horizontalForward.Magnitude <= VECTOR_EPSILON then
		return true
	end

	local dot = math.clamp(horizontalForward.Unit:Dot(horizontalOffset.Unit), -1, 1)
	return math.acos(dot) <= REAR_CUTOFF_RADIANS
end

local function chooseTarget(
	tracker: AstronautTracker,
	origin: Vector3,
	candidates: { PlayerCandidate }
): PlayerCandidate?
	local nearest: PlayerCandidate? = nil
	local nearestDistance = math.huge
	local current: PlayerCandidate? = nil
	local currentDistance = math.huge

	for _, candidate in candidates do
		local distance = (candidate.position - origin).Magnitude
		if distance <= RESCUE_CONFIG.HEAD_TRACK_RANGE and isInsideRearCutoff(tracker, origin, candidate.position) then
			if candidate.player == tracker.target then
				current = candidate
				currentDistance = distance
			end
			if distance < nearestDistance then
				nearest = candidate
				nearestDistance = distance
			end
		end
	end

	if
		current
		and nearest
		and nearest.player ~= current.player
		and nearestDistance + RESCUE_CONFIG.HEAD_TRACK_SWITCH_HYSTERESIS >= currentDistance
	then
		return current
	end
	return nearest
end

local function getLookRotation(tracker: AstronautTracker, origin: Vector3, targetPosition: Vector3): CFrame?
	local neck = tracker.neck
	local baseC0 = tracker.baseC0
	local part0 = if neck then neck.Part0 else nil
	if not part0 or not baseC0 then
		return nil
	end

	local offset = targetPosition - origin
	if offset.Magnitude <= VECTOR_EPSILON then
		return CFrame.identity
	end

	local localDirection = (part0.CFrame * baseC0):VectorToObjectSpace(offset.Unit)
	local horizontalMagnitude = math.sqrt(localDirection.X * localDirection.X + localDirection.Z * localDirection.Z)
	local yaw = math.atan2(-localDirection.X, -localDirection.Z)
	local pitch = math.atan2(localDirection.Y, horizontalMagnitude)
	yaw = math.clamp(yaw, -MAX_YAW_RADIANS, MAX_YAW_RADIANS)
	pitch = math.clamp(pitch, -MAX_PITCH_RADIANS, MAX_PITCH_RADIANS)
	return CFrame.Angles(pitch, yaw, 0)
end

local function updateTracker(tracker: AstronautTracker, candidates: { PlayerCandidate })
	if not isIdleAndDelivered(tracker.model) or not ensureNeck(tracker) then
		tracker.canLayerAnimation = false
		neutralizeTracker(tracker, true)
		return
	end
	tracker.canLayerAnimation = true

	local origin = getAstronautOrigin(tracker)
	if not origin then
		neutralizeTracker(tracker, false)
		return
	end

	local candidate = chooseTarget(tracker, origin, candidates)
	if not candidate then
		neutralizeTracker(tracker, false)
		return
	end

	local rotation = getLookRotation(tracker, origin, candidate.position)
	if not rotation then
		neutralizeTracker(tracker, false)
		return
	end

	tracker.target = candidate.player
	tracker.isNeutral = false
	local neck = tracker.neck
	if neck and neck:IsA("AnimationConstraint") then
		setDesiredRotation(tracker, rotation, RESCUE_CONFIG.HEAD_TRACK_TWEEN_TIME)
	else
		local baseC0 = tracker.baseC0
		if baseC0 then
			tweenNeck(tracker, baseC0 * rotation, TRACK_TWEEN_INFO)
		end
	end
end

local function applyAnimationConstraintLayers(_deltaTime: number)
	local now = os.clock()
	for _, tracker in trackedAstronauts do
		if not tracker.canLayerAnimation then
			continue
		end

		local neck = tracker.neck
		local animator = tracker.animator
		if
			not neck
			or not neck:IsA("AnimationConstraint")
			or neck.Parent == nil
			or not animator
			or animator.Parent == nil
			or animator.EvaluationThrottled
		then
			continue
		end

		local desiredRotation = sampleDesiredRotation(tracker, now)
		neck.Transform = desiredRotation * neck.Transform
	end
end

local function cancelFeedbackTweens()
	for _, tween in feedbackTweens do
		tween:Cancel()
	end
	table.clear(feedbackTweens)
end

local function restoreFeedback()
	local snapshot = feedbackSnapshot
	feedbackSnapshot = nil
	cancelFeedbackTweens()
	if not snapshot or snapshot.container.Parent == nil or snapshot.label.Parent == nil then
		return
	end

	snapshot.container.Visible = snapshot.visible
	snapshot.container.BackgroundTransparency = snapshot.backgroundTransparency
	snapshot.label.Text = snapshot.text
	snapshot.label.TextColor3 = snapshot.textColor
	snapshot.label.TextTransparency = snapshot.textTransparency
	snapshot.label.TextStrokeTransparency = snapshot.textStrokeTransparency
end

local function findFeedbackLabel(container: GuiObject): TextLabel?
	if container:IsA("TextLabel") then
		return container
	end
	local namedLabel = container:FindFirstChild("Message", true)
	if namedLabel and namedLabel:IsA("TextLabel") then
		return namedLabel
	end
	local label = container:FindFirstChildWhichIsA("TextLabel", true)
	return if label and label:IsA("TextLabel") then label else nil
end

local function findFeedbackTarget(): (GuiObject?, TextLabel?)
	local currentPlayerGui = playerGui
	local gameHUD = if currentPlayerGui then currentPlayerGui:FindFirstChild("GameHUD") else nil
	if not gameHUD then
		return nil, nil
	end

	local actionFeedback = gameHUD:FindFirstChild("ActionFeedback")
	if actionFeedback and actionFeedback:IsA("GuiObject") then
		local label = findFeedbackLabel(actionFeedback)
		if label then
			return actionFeedback, label
		end
	end

	for _, promptName in { "SackStorePrompt", "EatPrompt" } do
		local prompt = gameHUD:FindFirstChild(promptName, true)
		if prompt and prompt:IsA("TextLabel") then
			return prompt, prompt
		end
	end
	return nil, nil
end

local function showFeedback(message: string, success: boolean): ()
	if not HUDConfig.LEGACY_ENABLED.NOTICES then
		return
	end
	local container, label = findFeedbackTarget()
	if not container or not label then
		return
	end

	local currentSnapshot = feedbackSnapshot
	if currentSnapshot and (currentSnapshot.container ~= container or currentSnapshot.label ~= label) then
		restoreFeedback()
		currentSnapshot = nil
	end
	if not currentSnapshot then
		currentSnapshot = {
			container = container,
			label = label,
			visible = container.Visible,
			backgroundTransparency = container.BackgroundTransparency,
			text = label.Text,
			textColor = label.TextColor3,
			textTransparency = label.TextTransparency,
			textStrokeTransparency = label.TextStrokeTransparency,
		}
		feedbackSnapshot = currentSnapshot
	end

	feedbackRevision += 1
	local revision = feedbackRevision
	cancelFeedbackTweens()
	container.Visible = true
	label.Text = message
	label.TextColor3 = if success then MoonConfig.ICE else MoonConfig.WARNING
	Moon.Shell(container, if success then nil else "warning")
	label.TextTransparency = 1

	local fadeIn = TweenService:Create(label, FEEDBACK_TWEEN_INFO, { TextTransparency = 0 })
	table.insert(feedbackTweens, fadeIn)
	fadeIn:Play()

	task.delay(RESCUE_CONFIG.FEEDBACK_DURATION_SECONDS, function()
		if revision ~= feedbackRevision or feedbackSnapshot == nil or label.Parent == nil then
			return
		end
		cancelFeedbackTweens()
		local fadeOut = TweenService:Create(label, FEEDBACK_TWEEN_INFO, { TextTransparency = 1 })
		table.insert(feedbackTweens, fadeOut)
		fadeOut:Play()
		fadeOut.Completed:Wait()
		if revision == feedbackRevision then
			restoreFeedback()
		end
	end)
end

local function onRescueFeedback(data: RescueFeedbackData): ()
	HUDNotificationSources.Publish(HUDNotificationSources.Rescue(data.code))
	local success = data.code == RescueFeedbackCode.Rescued
		or data.code == RescueFeedbackCode.Stored
		or data.code == RescueFeedbackCode.Delivered
	showFeedback(data.message, success)
end

function AstronautController.Init()
	validateConfig()
	playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local gameHUD = (playerGui :: PlayerGui):WaitForChild("GameHUD")
	local feedback: Frame = Moon.Node(gameHUD, "Frame", "ActionFeedback")
	feedback.AnchorPoint = Vector2.new(0.5, 0)
	feedback.Position = UDim2.new(0.5, 0, 0, 154)
	feedback.Size = UDim2.fromOffset(MoonConfig.NOTICE_WIDTH, MoonConfig.NOTICE_HEIGHT)
	feedback.ZIndex = 96
	feedback.Visible = false
	Moon.Shell(feedback)
	Moon.Icon(feedback, "FeedbackGlyph", MoonConfig.ASSETS.Users, UDim2.fromOffset(16, 20), UDim2.fromOffset(32, 32))
	local heading: TextLabel = Moon.Node(feedback, "TextLabel", "Heading")
	heading.BackgroundTransparency = 1
	heading.Position = UDim2.fromOffset(60, 9)
	heading.Size = UDim2.new(1, -76, 0, 26)
	heading.Text = "CREW UPDATE"
	heading.ZIndex = 99
	heading.TextXAlignment = Enum.TextXAlignment.Left
	Moon.Text(heading, 22, true)
	heading.TextColor3 = MoonConfig.CYAN
	local message: TextLabel = Moon.Node(feedback, "TextLabel", "Message")
	message.BackgroundTransparency = 1
	message.Position = UDim2.fromOffset(60, 35)
	message.Size = UDim2.new(1, -76, 0, 30)
	message.TextWrapped = true
	message.TextXAlignment = Enum.TextXAlignment.Left
	message.ZIndex = 99
	Moon.Text(message, 12)

	for _, instance in CollectionService:GetTagged(RESCUED_ASTRONAUT_TAG) do
		addTracker(instance)
	end
	CollectionService:GetInstanceAddedSignal(RESCUED_ASTRONAUT_TAG):Connect(addTracker)
	CollectionService:GetInstanceRemovedSignal(RESCUED_ASTRONAUT_TAG):Connect(function(instance)
		if instance:IsA("Model") then
			removeTracker(instance)
		end
	end)
	-- Animator writes AnimationConstraint.Transform immediately before PreSimulation. Layering here avoids
	-- attachment edits and frame-to-frame accumulation; the bounded astronaut count keeps this loop negligible.
	RunService.PreSimulation:Connect(applyAnimationConstraintLayers)

	Packets.RescueFeedback.listen(onRescueFeedback)
end

function AstronautController.Start()
	while true do
		task.wait(RESCUE_CONFIG.HEAD_TRACK_UPDATE_INTERVAL)
		local candidates = collectPlayerCandidates()
		for _, tracker in trackedAstronauts do
			updateTracker(tracker, candidates)
		end
	end
end

return AstronautController

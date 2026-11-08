--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local VISOR = GameConfig.VISOR

type PlayerState = {
	player: Player,
	character: Model?,
	characterAddedConnection: RBXScriptConnection,
	characterRemovingConnection: RBXScriptConnection,
	insideShieldConnection: RBXScriptConnection,
	aliveConnection: RBXScriptConnection,
	descendantAddedConnection: RBXScriptConnection?,
	descendantRemovingConnection: RBXScriptConnection?,
	motor: Motor6D?,
	openPose: Attachment?,
	closedPose: Attachment?,
	motorTween: Tween?,
	-- Hinge progress, 0 closed to 1 open; tweened, and each change re-poses the visor.
	hingeProgress: NumberValue?,
	hingeClosedC0: CFrame?,
	hingePivot: Vector3?,
	targetClosed: boolean?,
	requestedClosed: boolean?,
	stateRevision: number,
	rigRefreshRevision: number,
	warnedAboutRig: boolean,
}

local VisorController = {
	Priority = 70,
}

local localPlayer = Players.LocalPlayer
local statesByPlayer: { [Player]: PlayerState } = {}

local mechanismSound: Sound? = nil
local localVisorClosed = true
local soundRevision = 0
local localPresentationChanged = Instance.new("BindableEvent")

local function validateConfig()
	if
		VISOR.RIG_WARNING_SECONDS < 0
		or VISOR.OPEN_CONFIRM_SECONDS < 0
		or VISOR.CLOSE_DURATION_SECONDS <= 0
		or VISOR.OPEN_DURATION_SECONDS <= 0
		or VISOR.OPEN_HINGE_DEGREES < 0
		or VISOR.OPEN_HINGE_DEGREES >= 180
		or VISOR.SOUND_MAX_SECONDS <= 0
	then
		error("[VisorController] Visor configuration is invalid", 2)
	end
end

local function createLocalPresentation()
	local existingSound = SoundService:FindFirstChild("LocalHelmetVisorMechanism")
	if existingSound then
		existingSound:Destroy()
	end

	if VISOR.MECHANISM_SOUND_ID ~= "" then
		local sound = Instance.new("Sound")
		sound.Name = "LocalHelmetVisorMechanism"
		sound.SoundId = VISOR.MECHANISM_SOUND_ID
		sound.Volume = VISOR.CLOSE_SOUND_VOLUME
		sound.Parent = SoundService
		mechanismSound = sound
		task.spawn(function()
			local succeeded, message = pcall(function()
				ContentProvider:PreloadAsync({ sound })
			end)
			if not succeeded and sound.Parent then
				warn(`[VisorController] Failed to preload the visor mechanism sound: {message}`)
			end
		end)
	end
end

local function playMechanismSound(closed: boolean)
	local sound = mechanismSound
	if not sound or localPlayer:GetAttribute("IsAlive") ~= true then
		return
	end

	soundRevision += 1
	local revision = soundRevision
	sound:Stop()
	sound.TimePosition = 0
	sound.Volume = if closed then VISOR.CLOSE_SOUND_VOLUME else VISOR.OPEN_SOUND_VOLUME
	sound.PlaybackSpeed = if closed then VISOR.CLOSE_SOUND_SPEED else VISOR.OPEN_SOUND_SPEED
	sound:Play()
	task.delay(VISOR.SOUND_MAX_SECONDS, function()
		if revision == soundRevision then
			sound:Stop()
		end
	end)
end

local function cancelMotorTween(state: PlayerState)
	if state.motorTween then
		state.motorTween:Cancel()
		state.motorTween = nil
	end
end

local function getMotorTarget(motor: Motor6D, pose: Attachment): CFrame?
	local part0 = motor.Part0
	if not part0 or not part0:IsDescendantOf(workspace) then
		return nil
	end
	return part0.CFrame:ToObjectSpace(pose.WorldCFrame) * motor.C1
end

-- The authored open pose sits above the closed one with the same orientation. Solve for
-- the head-space pivot that carries the closed C0 onto the open position by a pitch of
-- `angle` about the head's X axis: P = (I - R)^-1 (E - R C) in the (Y, Z) plane.
local function getHingePivot(closedC0: CFrame, openC0: CFrame, angle: number): Vector3?
	local c, s = math.cos(angle), math.sin(angle)
	local det = 2 - 2 * c
	if det < 1e-6 then
		return nil
	end
	local dy = openC0.Y - (closedC0.Y * c - closedC0.Z * s)
	local dz = openC0.Z - (closedC0.Y * s + closedC0.Z * c)
	return Vector3.new(closedC0.X, ((1 - c) * dy - s * dz) / det, (s * dy + (1 - c) * dz) / det)
end

local function applyHingeProgress(state: PlayerState)
	local motor, closedC0, pivot, progress = state.motor, state.hingeClosedC0, state.hingePivot, state.hingeProgress
	if motor and closedC0 and pivot and progress then
		local angle = math.rad(VISOR.OPEN_HINGE_DEGREES) * progress.Value
		motor.C0 = CFrame.new(pivot) * CFrame.Angles(angle, 0, 0) * CFrame.new(-pivot) * closedC0
	end
end

local function getHingeProgress(state: PlayerState): NumberValue
	local progress = state.hingeProgress
	if progress then
		return progress
	end
	local created = Instance.new("NumberValue")
	-- Fires only while a visor tween runs (about 0.4 s), not every frame.
	created.Changed:Connect(function()
		applyHingeProgress(state)
	end)
	state.hingeProgress = created
	return created
end

local function applyMotorState(state: PlayerState, closed: boolean, animate: boolean)
	local motor = state.motor
	local closedPose, openPose = state.closedPose, state.openPose
	if
		not motor
		or not closedPose
		or not openPose
		or not motor.Parent
		or not closedPose.Parent
		or not openPose.Parent
	then
		return
	end
	local closedTarget = getMotorTarget(motor, closedPose)
	local openTarget = getMotorTarget(motor, openPose)
	if not closedTarget or not openTarget then
		return
	end
	local target = if closed then closedTarget else openTarget

	cancelMotorTween(state)
	local duration = if closed then VISOR.CLOSE_DURATION_SECONDS else VISOR.OPEN_DURATION_SECONDS
	local direction = if closed then VISOR.CLOSE_EASING_DIRECTION else VISOR.OPEN_EASING_DIRECTION
	-- Solve on the visor part's frames (C0 * C1^-1, what the pose attachments describe), so
	-- a C1 offset can't shift where the hinged visor ends up. Rotating C0 rotates the part.
	local pivot = if VISOR.OPEN_HINGE_DEGREES > 0
		then getHingePivot(
			closedTarget * motor.C1:Inverse(),
			openTarget * motor.C1:Inverse(),
			math.rad(VISOR.OPEN_HINGE_DEGREES)
		)
		else nil
	if pivot then
		state.hingeClosedC0, state.hingePivot = closedTarget, pivot
		local progress = getHingeProgress(state)
		local goal = if closed then 0 else 1
		if not animate then
			progress.Value = goal
			applyHingeProgress(state)
			return
		end
		local hingeTween =
			TweenService:Create(progress, TweenInfo.new(duration, VISOR.EASING_STYLE, direction), { Value = goal })
		state.motorTween = hingeTween
		hingeTween.Completed:Once(function()
			if state.motorTween == hingeTween then
				state.motorTween = nil
			end
		end)
		hingeTween:Play()
		return
	end

	if not animate then
		motor.C0 = target
		return
	end

	local tween = TweenService:Create(motor, TweenInfo.new(duration, VISOR.EASING_STYLE, direction), { C0 = target })
	state.motorTween = tween
	tween.Completed:Once(function()
		if state.motorTween == tween then
			state.motorTween = nil
		end
	end)
	tween:Play()
end

local function applyPresentationState(state: PlayerState, closed: boolean, animate: boolean)
	state.targetClosed = closed
	applyMotorState(state, closed, animate)
	if state.player == localPlayer then
		localVisorClosed = closed
		localPresentationChanged:Fire(closed, animate)
		if animate then
			playMechanismSound(closed)
		end
	end
end

local function findRig(character: Model): (Motor6D?, Attachment?, Attachment?)
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil, nil, nil
	end
	local helmet = head:FindFirstChild(VISOR.HELMET_NAME)
	if not helmet or not helmet:IsA("Model") then
		return nil, nil, nil
	end
	local visor = helmet:FindFirstChild(VISOR.VISOR_NAME)
	local motor = helmet:FindFirstChild(VISOR.MOTOR_NAME)
	local poseMarker = helmet:FindFirstChild(VISOR.POSE_MARKER_NAME)
	if
		not visor
		or not visor:IsA("BasePart")
		or not motor
		or not motor:IsA("Motor6D")
		or not poseMarker
		or not poseMarker:IsA("BasePart")
		or motor.Part0 ~= head
		or motor.Part1 ~= visor
	then
		return nil, nil, nil
	end

	local openPose = poseMarker:FindFirstChild(VISOR.OPEN_POSE_NAME)
	local closedPose = poseMarker:FindFirstChild(VISOR.CLOSED_POSE_NAME)
	if not openPose or not openPose:IsA("Attachment") or not closedPose or not closedPose:IsA("Attachment") then
		return nil, nil, nil
	end
	return motor, openPose, closedPose
end

local function refreshRig(state: PlayerState)
	local character = state.character
	if not character or character.Parent == nil then
		return
	end
	local motor, openPose, closedPose = findRig(character)
	if state.motor == motor and state.openPose == openPose and state.closedPose == closedPose then
		return
	end

	cancelMotorTween(state)
	state.motor = motor
	state.openPose = openPose
	state.closedPose = closedPose
	if motor and state.targetClosed ~= nil then
		applyMotorState(state, state.targetClosed, false)
	end
end

local function scheduleRigRefresh(state: PlayerState)
	state.rigRefreshRevision += 1
	local revision = state.rigRefreshRevision
	task.defer(function()
		if statesByPlayer[state.player] == state and revision == state.rigRefreshRevision then
			refreshRig(state)
		end
	end)
end

local function applyAuthoritativeState(state: PlayerState, animate: boolean)
	local closed = state.player:GetAttribute("IsInsideShield") ~= true or state.player:GetAttribute("IsAlive") ~= true
	if animate and state.requestedClosed == closed then
		return
	end
	state.requestedClosed = closed
	state.stateRevision += 1
	local revision = state.stateRevision
	if state.targetClosed == closed then
		return
	end
	if closed or not animate then
		applyPresentationState(state, closed, animate)
		return
	end

	task.delay(VISOR.OPEN_CONFIRM_SECONDS, function()
		if
			statesByPlayer[state.player] == state
			and revision == state.stateRevision
			and state.player:GetAttribute("IsInsideShield") == true
		then
			applyPresentationState(state, false, true)
		end
	end)
end

local function unbindCharacter(state: PlayerState)
	state.stateRevision += 1
	state.rigRefreshRevision += 1
	cancelMotorTween(state)
	if state.descendantAddedConnection then
		state.descendantAddedConnection:Disconnect()
		state.descendantAddedConnection = nil
	end
	if state.descendantRemovingConnection then
		state.descendantRemovingConnection:Disconnect()
		state.descendantRemovingConnection = nil
	end
	state.character = nil
	state.motor = nil
	state.openPose = nil
	state.closedPose = nil
	state.targetClosed = nil
	state.requestedClosed = nil
end

local function bindCharacter(state: PlayerState, character: Model)
	unbindCharacter(state)
	state.character = character
	state.warnedAboutRig = false
	state.descendantAddedConnection = character.DescendantAdded:Connect(function()
		scheduleRigRefresh(state)
	end)
	state.descendantRemovingConnection = character.DescendantRemoving:Connect(function()
		scheduleRigRefresh(state)
	end)
	applyAuthoritativeState(state, false)
	refreshRig(state)

	task.delay(VISOR.RIG_WARNING_SECONDS, function()
		if
			statesByPlayer[state.player] == state
			and state.character == character
			and state.motor == nil
			and not state.warnedAboutRig
		then
			state.warnedAboutRig = true
			warn(`[VisorController] {state.player.Name}'s character is missing the authored visor rig`)
		end
	end)
end

local function addPlayer(player: Player)
	if statesByPlayer[player] then
		return
	end

	local state = {} :: PlayerState
	state.player = player
	state.character = nil
	state.descendantAddedConnection = nil
	state.descendantRemovingConnection = nil
	state.motor = nil
	state.openPose = nil
	state.closedPose = nil
	state.motorTween = nil
	state.hingeProgress = nil
	state.hingeClosedC0 = nil
	state.hingePivot = nil
	state.targetClosed = nil
	state.requestedClosed = nil
	state.stateRevision = 0
	state.rigRefreshRevision = 0
	state.warnedAboutRig = false
	state.insideShieldConnection = player:GetAttributeChangedSignal("IsInsideShield"):Connect(function()
		applyAuthoritativeState(state, true)
	end)
	state.aliveConnection = player:GetAttributeChangedSignal("IsAlive"):Connect(function()
		applyAuthoritativeState(state, true)
	end)
	state.characterAddedConnection = player.CharacterAdded:Connect(function(character)
		bindCharacter(state, character)
	end)
	state.characterRemovingConnection = player.CharacterRemoving:Connect(function(character)
		if state.character == character then
			unbindCharacter(state)
		end
	end)
	statesByPlayer[player] = state

	local character = player.Character
	if character then
		bindCharacter(state, character)
	end
end

local function removePlayer(player: Player)
	local state = statesByPlayer[player]
	if not state then
		return
	end
	statesByPlayer[player] = nil
	unbindCharacter(state)
	if state.hingeProgress then
		state.hingeProgress:Destroy()
		state.hingeProgress = nil
	end
	state.characterAddedConnection:Disconnect()
	state.characterRemovingConnection:Disconnect()
	state.insideShieldConnection:Disconnect()
	state.aliveConnection:Disconnect()
end

function VisorController.IsLocalVisorClosed(): boolean
	return localVisorClosed
end

function VisorController.OnLocalPresentationChanged(callback: (boolean, boolean) -> ()): RBXScriptConnection
	return localPresentationChanged.Event:Connect(callback)
end

function VisorController.Init()
	validateConfig()
	createLocalPresentation()
	Players.PlayerAdded:Connect(addPlayer)
	Players.PlayerRemoving:Connect(removePlayer)
	for _, player in Players:GetPlayers() do
		addPlayer(player)
	end
end

return VisorController

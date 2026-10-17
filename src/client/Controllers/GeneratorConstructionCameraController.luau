--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.CampConstructionRules)
local VisibilityLease = require(script.Parent.Parent.Modules.CinematicVisibilityLease)
local CameraMode = require(script.Parent.CameraModeController)
local CraftingFlow = require(script.Parent.CraftingFlowController)
local Helmet = require(script.Parent.HelmetPostProcessingController)
local Interaction = require(script.Parent.InteractionController)
local Spectate = require(script.Parent.SpectateController)

type Scene = {
	timeline: Rules.CameraTimeline,
	token: number,
	visibilityToken: number,
	camera: Camera,
	startFrame: CFrame,
	startFieldOfView: number,
	targetFrame: CFrame,
	rootPosition: Vector3?,
	cursorUnlocked: boolean,
	reducedMotion: boolean,
	viewportConnection: RBXScriptConnection?,
}

local Controller = { Priority = 96 }
local CONSTRUCTION = GameConfig.RUN_OPENING.CONSTRUCTION
local CAMERA = CONSTRUCTION.CAMERA
local OWNER = "GeneratorConstruction"
local ACTION = "BlockGeneratorConstructionInput"
local RENDER_STEP = "GeneratorConstructionCamera"
local player = Players.LocalPlayer
local scene: Scene? = nil
local completedAt: number? = nil
local retryScheduled = false
local removingCharacter: Model? = nil

local function rootPosition(): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function returnFrame(current: Scene): CFrame
	local position = rootPosition()
	return if position and current.rootPosition
		then current.startFrame + (position - current.rootPosition)
		else current.startFrame
end

local function cleanup()
	local current = scene
	if current == nil then
		return
	end
	scene = nil
	RunService:UnbindFromRenderStep(RENDER_STEP)
	ContextActionService:UnbindAction(ACTION)
	if current.viewportConnection then
		current.viewportConnection:Disconnect()
	end
	-- Construction can safely move a character out of a newly enabled collider;
	-- return to the corresponding current first-person pose, not the old footprint.
	CameraMode.ReleaseCinematicCamera(current.token, true, returnFrame(current))
	CameraMode.SetCursorUnlocked(current.cursorUnlocked)
	VisibilityLease.Release(current.visibilityToken)
	CraftingFlow.SetCinematicSuspended(false)
	Spectate.SetCinematicSuspended(false)
	Helmet.SetCinematicSuspended(false)
	player:SetAttribute(CAMERA.LOCAL_ACTIVE_ATTRIBUTE, false)
end

local function readTimeline(): Rules.CameraTimeline?
	local cameraAt = Workspace:GetAttribute(CAMERA.STARTED_AT_ATTRIBUTE)
	local gameplayAt = Workspace:GetAttribute(CAMERA.ENDS_AT_ATTRIBUTE)
	local buildAt = Workspace:GetAttribute(CONSTRUCTION.GENERATOR_STARTED_AT_ATTRIBUTE)
	if
		type(cameraAt) ~= "number"
		or cameraAt <= 0
		or cameraAt >= math.huge
		or cameraAt ~= cameraAt
		or type(buildAt) ~= "number"
		or buildAt < cameraAt
		or buildAt >= math.huge
		or buildAt ~= buildAt
		or type(gameplayAt) ~= "number"
		or gameplayAt < buildAt + CONSTRUCTION.DURATION_SECONDS
		or gameplayAt >= math.huge
		or gameplayAt ~= gameplayAt
	then
		return nil
	end
	return {
		cameraAt = cameraAt,
		buildAt = buildAt,
		returnAt = buildAt + CONSTRUCTION.DURATION_SECONDS,
		gameplayAt = gameplayAt,
	}
end

local function targetFrame(camera: Camera): CFrame?
	local map = Workspace:FindFirstChild(GameConfig.CRAFTING.GAME_MAP_NAME)
	local generator = if map then map:FindFirstChild(GameConfig.GENERATOR.VISUALS.RUNTIME_MODEL_NAME) else nil
	if not generator or not generator:IsA("Model") then
		return nil
	end
	local bounds, size = generator:GetBoundingBox()
	local viewport = camera.ViewportSize
	local aspect = if viewport.X > 0 and viewport.Y > 0 then viewport.X / viewport.Y else 1
	local verticalHalfAngle = math.rad(CAMERA.FIELD_OF_VIEW) * 0.5
	local limitingHalfAngle = math.atan(math.tan(verticalHalfAngle) * math.min(aspect, 1))
	local distance =
		math.max(CAMERA.MIN_DISTANCE_STUDS, size.Magnitude * 0.5 * CAMERA.FRAME_PADDING / math.sin(limitingHalfAngle))
	local direction = bounds:VectorToWorldSpace(CAMERA.LOCAL_DIRECTION.Unit)
	return CFrame.lookAt(bounds.Position + direction * distance, bounds.Position)
end

local function canWatch(): boolean
	local character = player.Character
	return Workspace:GetAttribute("RunState") == "Active"
		and player:GetAttribute("RunParticipant") == true
		and player:GetAttribute("IsAlive") == true
		and character ~= nil
		and character ~= removingCharacter
		and character.Parent ~= nil
end

local function render()
	local current = scene
	if current == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local phase = Rules.GetCameraPhase(current.timeline, now)
	if phase == "Complete" then
		completedAt = current.timeline.cameraAt
		cleanup()
		return
	elseif not canWatch() or Workspace.CurrentCamera ~= current.camera then
		cleanup()
		return
	end
	current.reducedMotion = current.reducedMotion or player:GetAttribute("ReducedHudMotion") == true
	local reducedMotion = current.reducedMotion
	local frame = current.startFrame
	local fieldOfView = current.startFieldOfView
	if phase == "Approach" then
		local fraction = math.clamp((now - current.timeline.cameraAt) / CAMERA.APPROACH_SECONDS, 0, 1)
		local alpha = if reducedMotion
			then 1
			else TweenService:GetValue(fraction, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		frame = current.startFrame:Lerp(current.targetFrame, alpha)
		fieldOfView += (CAMERA.FIELD_OF_VIEW - fieldOfView) * alpha
	elseif phase == "Build" then
		frame = current.targetFrame
		fieldOfView = CAMERA.FIELD_OF_VIEW
	elseif phase == "Return" then
		local fraction = math.clamp((now - current.timeline.returnAt) / CAMERA.RETURN_SECONDS, 0, 1)
		local alpha = if reducedMotion
			then 1
			else TweenService:GetValue(fraction, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		frame = current.targetFrame:Lerp(returnFrame(current), alpha)
		fieldOfView = CAMERA.FIELD_OF_VIEW + (current.startFieldOfView - CAMERA.FIELD_OF_VIEW) * alpha
	end
	-- Only a bounded cinematic samples its camera each frame. Its plan, bounds,
	-- ownership and input leases are prepared once, with no per-frame allocations.
	CameraMode.SetCinematicCamera(current.token, frame, fieldOfView)
end

local function begin(timeline: Rules.CameraTimeline): boolean
	local camera = Workspace.CurrentCamera
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if camera == nil or playerGui == nil or VisibilityLease.IsActive() then
		return false
	end
	local target = targetFrame(camera)
	if target == nil then
		return false
	end
	local cursorUnlocked = CameraMode.IsCursorUnlocked()
	local token = CameraMode.AcquireCinematicCamera(OWNER)
	if token == nil then
		return false
	end
	local ok, visibilityToken = pcall(VisibilityLease.Acquire, playerGui)
	if not ok then
		CameraMode.ReleaseCinematicCamera(token, true)
		return false
	end
	local current: Scene = {
		timeline = timeline,
		token = token,
		visibilityToken = visibilityToken,
		camera = camera,
		startFrame = camera.CFrame,
		startFieldOfView = camera.FieldOfView,
		targetFrame = target,
		rootPosition = rootPosition(),
		cursorUnlocked = cursorUnlocked,
		reducedMotion = player:GetAttribute("ReducedHudMotion") == true,
		viewportConnection = nil,
	}
	scene = current
	current.viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		current.targetFrame = targetFrame(camera) or current.targetFrame
	end)
	CraftingFlow.SetCinematicSuspended(true)
	Interaction.PrepareForCinematic()
	Spectate.SetCinematicSuspended(true)
	Helmet.SetCinematicSuspended(true)
	CameraMode.SetCursorUnlocked(false)
	player:SetAttribute(CAMERA.LOCAL_ACTIVE_ATTRIBUTE, true)
	ContextActionService:BindActionAtPriority(
		ACTION,
		function()
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.PlayerActions.CharacterForward,
		Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight,
		Enum.PlayerActions.CharacterJump,
		Enum.KeyCode.Thumbstick1,
		Enum.KeyCode.Thumbstick2,
		Enum.UserInputType.Touch,
		Enum.UserInputType.MouseButton1,
		Enum.UserInputType.MouseButton2
	)
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 5, render)
	render()
	return true
end

local reconcile: () -> ()
local function retry()
	if retryScheduled then
		return
	end
	retryScheduled = true
	task.delay(CONSTRUCTION.UPDATE_SECONDS, function()
		retryScheduled = false
		reconcile()
	end)
end

reconcile = function()
	local timeline = readTimeline()
	if timeline == nil or not canWatch() then
		cleanup()
		if
			timeline
			and Workspace:GetAttribute("RunState") == "Active"
			and Workspace:GetServerTimeNow() < timeline.gameplayAt
		then
			retry()
		end
		return
	end
	if Workspace:GetServerTimeNow() >= timeline.gameplayAt or completedAt == timeline.cameraAt then
		completedAt = timeline.cameraAt
		cleanup()
		return
	end
	if scene and scene.timeline.cameraAt == timeline.cameraAt then
		return
	end
	cleanup()
	if not begin(timeline) then
		retry()
	end
end

function Controller.Init()
	player:SetAttribute(CAMERA.LOCAL_ACTIVE_ATTRIBUTE, false)
	Workspace:GetAttributeChangedSignal(CAMERA.STARTED_AT_ATTRIBUTE):Connect(reconcile)
	Workspace:GetAttributeChangedSignal(CAMERA.ENDS_AT_ATTRIBUTE):Connect(reconcile)
	Workspace:GetAttributeChangedSignal("RunState"):Connect(reconcile)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		cleanup()
		task.defer(reconcile)
	end)
	player:GetAttributeChangedSignal("RunParticipant"):Connect(reconcile)
	player:GetAttributeChangedSignal("IsAlive"):Connect(reconcile)
	player.CharacterRemoving:Connect(function(character)
		removingCharacter = character
		cleanup()
	end)
	player.CharacterAdded:Connect(function()
		removingCharacter = nil
		task.defer(reconcile)
	end)
	task.defer(reconcile)
end

return Controller

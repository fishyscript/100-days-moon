--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local Timeline = require(ReplicatedStorage.Shared.Modules.RunIntroTimeline)
local RaidCutsceneStore = require(ReplicatedStorage.Shared.UI.Foundation.RaidCutsceneStore)
local RunIntroStore = require(ReplicatedStorage.Shared.UI.Foundation.RunIntroStore)
local VisibilityLease = require(script.Parent.Parent.Modules.CinematicVisibilityLease)
local StandIn = require(script.Parent.Parent.Modules.RunIntroStandIn)
local CameraMode = require(script.Parent.CameraModeController)
local CraftingFlow = require(script.Parent.CraftingFlowController)
local Helmet = require(script.Parent.HelmetPostProcessingController)
local Interaction = require(script.Parent.InteractionController)
local Spectate = require(script.Parent.SpectateController)

type Session = {
	landing: CFrame,
	fallDirection: Vector3,
	crewCount: number,
	scene: StandIn.Scene?,
	token: number?,
	visibilityToken: number?,
	suspended: boolean,
	cursorUnlocked: boolean,
	startFrame: CFrame?,
	rootPosition: Vector3?,
	plan: Timeline.Plan?,
	phase: Timeline.Phase?,
	captionIndex: number?,
	skipVisible: boolean,
	skipPressed: boolean,
	reducedMotion: boolean,
	overlayShown: boolean,
	restored: boolean,
	cancelling: boolean,
}

-- Runs after RaidCutsceneController, whose Init resets the shared fade store.
local Controller = { Priority = 97 }
local CONFIG = GameConfig.RUN_INTRO
local ATTRIBUTES = CONFIG.ATTRIBUTES
local STATES = CONFIG.STATES
local CUTSCENE = GameConfig.RAIDS.PRESENTATION.CUTSCENE
local OPENING = GameConfig.RUN_OPENING
local HUD_INTRO = HUDConfig.RUN_INTRO
local OWNER = "RunIntro"
local INPUT_ACTION = "BlockInputDuringRunIntro"
local SKIP_ACTION = "SkipRunIntro"
local RENDER_STEP = "RunIntroCamera"
local player = Players.LocalPlayer
local playerGui: PlayerGui
local session: Session? = nil
local backdrop: ScreenGui? = nil
local invalidRevision = -1

local function removeBackdrop()
	local current = backdrop
	backdrop = nil
	if current then
		current:Destroy()
	end
end

local function createBackdrop()
	local screen = Instance.new("ScreenGui")
	screen.Name = CONFIG.BACKDROP_SCREEN_GUI_NAME
	screen.DisplayOrder = GameConfig.HUD.LOADING_SCREEN.DISPLAY_ORDER - 1
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen:SetAttribute("RaidCutsceneOverlay", true)
	local black = Instance.new("Frame")
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
	black.Size = UDim2.fromScale(1, 1)
	black.Parent = screen
	screen.Parent = playerGui
	backdrop = screen
end

-- A cancelled session stays current through its fade, but mustn't take anything new.
local function isLive(current: Session): boolean
	return session == current and not current.cancelling
end

local function isLoaderGone(): boolean
	return playerGui:FindFirstChild(GameConfig.HUD.LOADING_SCREEN.SCREEN_GUI_NAME) == nil
end

local function isPastIntro(): boolean
	local state = Workspace:GetAttribute(ATTRIBUTES.STATE)
	local phase = Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE)
	return state == STATES.OFF
		or state == STATES.FINISHED
		or (phase ~= nil and phase ~= OPENING.PHASES.BLACKOUT)
		or Workspace:GetAttribute("RunState") == "Won"
		or Workspace:GetAttribute("RunState") == "Lost"
end

local function setOverlay(blackAlpha: number, vignetteAlpha: number, transitionSeconds: number)
	RaidCutsceneStore.SetState({
		active = true,
		blackAlpha = blackAlpha,
		vignetteAlpha = vignetteAlpha,
		inputBlocked = true,
		transitionSeconds = transitionSeconds,
	})
end

local function rootPosition(): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function sinkInput(): Enum.ContextActionResult
	return Enum.ContextActionResult.Sink
end

local function pressSkip()
	local current = session
	if current == nil or not current.skipVisible or current.skipPressed then
		return
	end
	current.skipPressed = true
	Network.Packets.RunIntroRequest.send(Network.RunIntroAction.Skip)
	local count = Workspace:GetAttribute(ATTRIBUTES.SKIP_COUNT)
	local needed = Workspace:GetAttribute(ATTRIBUTES.SKIP_NEEDED)
	if type(count) == "number" and type(needed) == "number" and needed > 1 then
		RunIntroStore.SetState({
			skipLabel = string.format(HUD_INTRO.SKIP_WAITING_FORMAT, count + 1, needed),
		})
	end
end

local function refreshSkipLabel()
	local current = session
	if current == nil or not current.skipPressed then
		return
	end
	local count = Workspace:GetAttribute(ATTRIBUTES.SKIP_COUNT)
	local needed = Workspace:GetAttribute(ATTRIBUTES.SKIP_NEEDED)
	if type(count) == "number" and type(needed) == "number" and needed > 1 then
		RunIntroStore.SetState({ skipLabel = string.format(HUD_INTRO.SKIP_WAITING_FORMAT, count, needed) })
	end
end

local function handleSkipAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	_inputObject: InputObject
): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin then
		pressSkip()
	end
	return Enum.ContextActionResult.Sink
end

local function bindInput()
	ContextActionService:BindActionAtPriority(
		INPUT_ACTION,
		sinkInput,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.PlayerActions.CharacterForward,
		Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight,
		Enum.PlayerActions.CharacterJump,
		Enum.KeyCode.Q,
		Enum.KeyCode.E,
		Enum.KeyCode.F,
		Enum.KeyCode.R,
		Enum.KeyCode.T,
		Enum.KeyCode.V,
		Enum.KeyCode.One,
		Enum.KeyCode.Two,
		Enum.KeyCode.Three,
		Enum.KeyCode.Four,
		Enum.KeyCode.Five,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.ButtonA,
		Enum.KeyCode.ButtonX,
		Enum.KeyCode.ButtonY,
		Enum.KeyCode.ButtonL1,
		Enum.KeyCode.ButtonL2,
		Enum.KeyCode.ButtonR1,
		Enum.KeyCode.ButtonR2,
		Enum.KeyCode.ButtonL3,
		Enum.KeyCode.ButtonR3,
		Enum.KeyCode.DPadUp,
		Enum.KeyCode.DPadDown,
		Enum.KeyCode.DPadLeft,
		Enum.KeyCode.DPadRight,
		Enum.KeyCode.Thumbstick1,
		Enum.KeyCode.Thumbstick2,
		Enum.UserInputType.MouseButton1,
		Enum.UserInputType.MouseButton2,
		Enum.UserInputType.Touch
	)
	ContextActionService:BindActionAtPriority(
		SKIP_ACTION,
		handleSkipAction,
		false,
		Enum.ContextActionPriority.High.Value + 1,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonB
	)
end

local function setLocalActive(active: boolean)
	player:SetAttribute(CONFIG.LOCAL_ACTIVE_ATTRIBUTE_NAME, active)
	player:SetAttribute(CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME, active)
end

local function acquireLeases(current: Session)
	CraftingFlow.SetCinematicSuspended(true)
	Interaction.PrepareForCinematic()
	Spectate.SetCinematicSuspended(true)
	Helmet.SetCinematicSuspended(true)
	current.suspended = true
	current.cursorUnlocked = CameraMode.IsCursorUnlocked()
	CameraMode.SetCursorUnlocked(false)
	local camera = Workspace.CurrentCamera
	current.startFrame = if camera then camera.CFrame else nil
	current.rootPosition = rootPosition()
	current.token = CameraMode.AcquireCinematicCamera(OWNER)
	if current.token == nil then
		warn("[RunIntroController] Another camera owner holds the camera; staying on black")
	end
	if VisibilityLease.IsActive() then
		return
	end
	local ok, result = pcall(VisibilityLease.Acquire, playerGui)
	if ok then
		current.visibilityToken = result
	else
		warn(`[RunIntroController] Could not hide gameplay UI: {tostring(result)}`)
	end
end

-- Runs under black, so nothing here can be seen to pop.
local function restoreScene(current: Session)
	if current.restored then
		return
	end
	current.restored = true
	-- Flashlight, breathing and the boundary line come back here, not after the fade in.
	player:SetAttribute(CONFIG.LOCAL_ACTIVE_ATTRIBUTE_NAME, false)
	RunIntroStore.Reset()
	local scene = current.scene
	current.scene = nil
	if scene then
		StandIn.Destroy(scene)
	end
	local token = current.token
	current.token = nil
	if token then
		local returnFrame = current.startFrame
		local position = rootPosition()
		if returnFrame and position and current.rootPosition then
			returnFrame += position - current.rootPosition
		end
		CameraMode.ReleaseCinematicCamera(token, true, returnFrame)
	end
	if current.suspended then
		current.suspended = false
		CameraMode.SetCursorUnlocked(current.cursorUnlocked)
		CraftingFlow.SetCinematicSuspended(false)
		Spectate.SetCinematicSuspended(false)
		Helmet.SetCinematicSuspended(false)
	end
	local visibilityToken = current.visibilityToken
	current.visibilityToken = nil
	if visibilityToken then
		VisibilityLease.Release(visibilityToken)
	end
end

local function finishSession(current: Session)
	if session ~= current then
		return
	end
	session = nil
	RunService:UnbindFromRenderStep(RENDER_STEP)
	ContextActionService:UnbindAction(INPUT_ACTION)
	ContextActionService:UnbindAction(SKIP_ACTION)
	restoreScene(current)
	RaidCutsceneStore.Reset()
	setLocalActive(false)
	removeBackdrop()
end

-- The server ended the intro early. Hide the handoff under black, then show the game.
local function cancelSession(current: Session)
	if current.cancelling then
		return
	end
	current.cancelling = true
	if not current.overlayShown then
		finishSession(current)
		return
	end
	RunService:UnbindFromRenderStep(RENDER_STEP)
	setOverlay(1, 0, 0)
	task.spawn(function()
		RunService.RenderStepped:Wait()
		if session ~= current then
			return
		end
		restoreScene(current)
		setOverlay(0, 0, CONFIG.RETURN_FADE_SECONDS)
		task.delay(CONFIG.RETURN_FADE_SECONDS, finishSession, current)
	end)
end

local function updateCaption(current: Session, elapsed: number)
	local index = Timeline.FindWindow(HUD_INTRO.CAPTIONS, elapsed)
	if index ~= current.captionIndex then
		current.captionIndex = index
		RunIntroStore.SetState({ caption = if index then HUD_INTRO.CAPTIONS[index].text else "" })
	end
end

-- The camera keeps the mouse locked to the centre otherwise, and Skip couldn't be clicked.
local function setSkipVisible(current: Session, visible: boolean)
	current.skipVisible = visible
	CameraMode.SetCursorUnlocked(visible)
	RunIntroStore.SetState({ skipVisible = visible })
end

local function updateSkip(current: Session, elapsed: number)
	local visible = elapsed >= CONFIG.SKIP_ENABLED_AFTER_SECONDS + HUD_INTRO.SKIP_BUTTON_MARGIN_SECONDS
	if visible ~= current.skipVisible then
		setSkipVisible(current, visible)
	end
end

local function updateShot(current: Session, elapsed: number)
	local index = Timeline.FindWindow(CONFIG.SHOTS, elapsed)
	local token = current.token
	local camera = Workspace.CurrentCamera
	-- Settings can arrive after the session starts, as they do for the construction camera.
	current.reducedMotion = current.reducedMotion or player:GetAttribute("ReducedHudMotion") == true
	if index and token and camera then
		local shot = CONFIG.SHOTS[index]
		local viewport = camera.ViewportSize
		local alpha = ShotRules.GetShotAlpha(shot, elapsed, current.reducedMotion)
		local fieldOfView = ShotRules.GetShotFieldOfView(
			shot,
			viewport.X / viewport.Y,
			CONFIG.REFERENCE_ASPECT,
			CONFIG.MAX_FIELD_OF_VIEW
		)
		CameraMode.SetCinematicCamera(token, ShotRules.GetCameraFrame(shot, alpha, current.landing), fieldOfView)
	end
	local scene = current.scene
	if scene then
		StandIn.Update(scene, elapsed, current.crewCount, current.fallDirection)
	end
end

local function applyPhase(current: Session, plan: Timeline.Plan, phase: Timeline.Phase, now: number)
	local vignette = CUTSCENE.VIGNETTE_MAX_TRANSPARENCY
	if phase == "Lead" or phase == "Black" then
		setOverlay(1, vignette, 0)
		RunIntroStore.SetState({ active = true, skipLabel = HUD_INTRO.SKIP_TEXT })
	elseif phase == "Shots" then
		setOverlay(0, vignette, CONFIG.OPENING_FADE_SECONDS)
		RunIntroStore.SetState({ active = true, skipLabel = HUD_INTRO.SKIP_TEXT })
	elseif phase == "FadeOut" then
		setSkipVisible(current, false)
		setOverlay(1, vignette, math.max(0, plan.restoreAt - now))
	elseif phase == "ReturnBlack" then
		setOverlay(1, 0, 0)
		restoreScene(current)
	elseif phase == "ReturnFade" then
		setOverlay(1, 0, 0)
		restoreScene(current)
		setOverlay(0, 0, math.max(0, plan.gameplayAt - now))
	else
		finishSession(current)
	end
end

-- The only per-frame work in the intro: a bounded camera, shuttle and crew pose sampled from
-- server time so every client sees the same frame. The plan is built once.
local function render()
	local current = session
	local plan = if current then current.plan else nil
	if current == nil or plan == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local phase: Timeline.Phase = Timeline.GetPhase(plan, now)
	if phase ~= current.phase then
		current.phase = phase
		applyPhase(current, plan, phase, now)
		if session ~= current then
			return
		end
	end
	if phase == "Black" or phase == "Shots" or phase == "FadeOut" then
		local elapsed = now - plan.startAt
		updateShot(current, elapsed)
		updateCaption(current, elapsed)
		if phase == "Shots" then
			updateSkip(current, elapsed)
		end
	end
end

local function readCount(name: string, fallback: number): number
	local value = Workspace:GetAttribute(name)
	return if type(value) == "number" and value == value then value else fallback
end

local function refreshPlan(current: Session)
	local state = Workspace:GetAttribute(ATTRIBUTES.STATE)
	if state ~= STATES.PLAYING and state ~= STATES.FINISHED then
		return
	end
	local plan = Timeline.FromTimestamps(
		Workspace:GetAttribute(ATTRIBUTES.START_AT),
		Workspace:GetAttribute(ATTRIBUTES.FADE_OUT_AT),
		Workspace:GetAttribute(ATTRIBUTES.RESTORE_AT),
		Workspace:GetAttribute(ATTRIBUTES.GAMEPLAY_AT)
	)
	if plan == nil then
		local revision = readCount(ATTRIBUTES.REVISION, 0)
		-- An intro that never started finishes with no timestamps; that isn't malformed.
		if state == STATES.PLAYING and invalidRevision ~= revision then
			invalidRevision = revision
			warn(`[RunIntroController] Ignoring malformed intro revision {revision}`)
		end
		return
	end
	current.crewCount = math.clamp(math.floor(readCount(ATTRIBUTES.CREW_COUNT, 1)), 1, CONFIG.MAX_CREW)
	current.plan = plan
end

local function prepare(current: Session)
	local streamed = false
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(current.landing.Position, CONFIG.PRELOAD_TIMEOUT_SECONDS)
		end)
		streamed = true
	end)
	local deadline = os.clock() + CONFIG.PRELOAD_TIMEOUT_SECONDS
	local scene = StandIn.Build(current.landing)
	current.scene = scene
	StandIn.Update(scene, 0, current.crewCount, current.fallDirection)

	-- The lease would disable the loader and snapshot its suppressed CoreGui, and the fade
	-- overlay draws over it, so all of that waits until it has gone.
	while isLive(current) and not isLoaderGone() do
		task.wait(CONFIG.POLL_SECONDS)
	end
	if not isLive(current) then
		return
	end
	current.overlayShown = true
	setOverlay(1, 0, 0)
	-- The overlay applies through React effects, so the backdrop stays until they have run.
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()
	if not isLive(current) then
		return
	end
	removeBackdrop()
	acquireLeases(current)
	while isLive(current) and not streamed and os.clock() < deadline do
		task.wait(CONFIG.POLL_SECONDS)
	end
	if not isLive(current) then
		return
	end
	if Workspace:GetAttribute(ATTRIBUTES.STATE) == STATES.PENDING then
		Network.Packets.RunIntroRequest.send(Network.RunIntroAction.Ready)
	end
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 5, render)
end

local function beginSession()
	local landing = Workspace:GetAttribute(ATTRIBUTES.LANDING_CFRAME)
	if typeof(landing) ~= "CFrame" then
		return
	end
	local wreckYaw = Workspace:GetAttribute(ATTRIBUTES.WRECK_YAW)
	local current: Session = {
		landing = landing,
		fallDirection = ShotRules.GetFallDirection(
			landing,
			if type(wreckYaw) == "number" then wreckYaw else nil,
			CONFIG.SHUTTLE.FALL.MAX_TURN_DEGREES
		),
		crewCount = 1,
		scene = nil,
		token = nil,
		visibilityToken = nil,
		suspended = false,
		cursorUnlocked = false,
		startFrame = nil,
		rootPosition = nil,
		plan = nil,
		phase = nil,
		captionIndex = nil,
		skipVisible = false,
		skipPressed = false,
		reducedMotion = player:GetAttribute("ReducedHudMotion") == true,
		overlayShown = false,
		restored = false,
		cancelling = false,
	}
	session = current
	setLocalActive(true)
	bindInput()
	task.spawn(prepare, current)
end

local function reconcile()
	local state = Workspace:GetAttribute(ATTRIBUTES.STATE)
	local live = (state == STATES.PENDING or state == STATES.PLAYING)
		and player:GetAttribute("RunParticipant") == true
		and player:GetAttribute("RejoiningRun") ~= true
	local current = session
	if live then
		if current == nil then
			beginSession()
			current = session
		end
		if current then
			refreshPlan(current)
		end
		return
	end
	if current then
		-- A finished intro plays out its own fade; anything else is a cancellation. The plan is
		-- read again because a stalled client can get the skip and the finish together.
		if state == STATES.FINISHED then
			refreshPlan(current)
		end
		local plan = current.plan
		local stillFading = state == STATES.FINISHED and plan ~= nil and Workspace:GetServerTimeNow() < plan.gameplayAt
		if not stillFading then
			cancelSession(current)
		end
	end
	if isPastIntro() and session == nil then
		removeBackdrop()
	end
end

function Controller.Init()
	playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	setLocalActive(false)
	if not CONFIG.ENABLED then
		return
	end
	if not isPastIntro() then
		createBackdrop()
	end
	RunIntroStore.OnSkipPressed(pressSkip)
	Workspace:GetAttributeChangedSignal(ATTRIBUTES.REVISION):Connect(reconcile)
	Workspace:GetAttributeChangedSignal(ATTRIBUTES.SKIP_COUNT):Connect(refreshSkipLabel)
	Workspace:GetAttributeChangedSignal(ATTRIBUTES.SKIP_NEEDED):Connect(refreshSkipLabel)
	player:GetAttributeChangedSignal("RunParticipant"):Connect(reconcile)
	player:GetAttributeChangedSignal("RejoiningRun"):Connect(reconcile)
	task.spawn(function()
		-- Once the loader has gone the backdrop has no job unless a session took over from it.
		while not isLoaderGone() do
			task.wait(CONFIG.POLL_SECONDS)
		end
		if session == nil then
			removeBackdrop()
		end
	end)
	task.defer(reconcile)
end

return Controller

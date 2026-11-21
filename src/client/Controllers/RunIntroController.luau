--!strict

local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local Caption = require(ReplicatedStorage.Shared.Modules.RunIntroCaption)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local Timeline = require(ReplicatedStorage.Shared.Modules.RunIntroTimeline)
local RaidCutsceneStore = require(ReplicatedStorage.Shared.UI.Foundation.RaidCutsceneStore)
local RunIntroStore = require(ReplicatedStorage.Shared.UI.Foundation.RunIntroStore)
local VisibilityLease = require(script.Parent.Parent.Modules.CinematicVisibilityLease)
local StandIn = require(script.Parent.Parent.Modules.RunIntroStandIn)
local Wrecks = require(script.Parent.Parent.Modules.RunIntroWrecks)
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
	music: Sound?,
	musicStarted: boolean,
	musicNeedsSeek: boolean,
	soundCues: { Timeline.SoundCue },
	cueSounds: { [number]: Sound },
	cueSeeking: { [number]: boolean },
	cueWaiting: { [number]: boolean },
	cueFaded: { [number]: boolean },
	blur: BlurEffect?,
	blurSize: number,
	-- Where the shot before a blended one ended; fixed per session, so it's worked out once.
	blendFromIndex: number?,
	blendFrom: CFrame?,
	crewAdded: RBXScriptConnection?,
	nextCueIndex: number,
	endingCut: boolean,
	titleStarted: boolean,
	lineStarted: boolean,
	hiddenParts: { [BasePart]: boolean },
	hiddenDecals: { [Decal]: boolean },
	wrecks: Wrecks.Wrecks?,
	nextHideAt: number,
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
local TITLE = HUD_INTRO.TITLE
local MUSIC = CONFIG.MUSIC
local CABIN_OFFSET = CFrame.new(CONFIG.CABIN.OFFSET)
local SOUNDS = CONFIG.SOUNDS
type Clip = { ASSET_ID: string, VOLUME: number, LENGTH_SECONDS: number, LOOPED: boolean? }

local function getJoinLength(clip: Clip): number
	return Timeline.GetJoinLength(clip.LENGTH_SECONDS, clip.LOOPED == true)
end

-- Loops wrap on the uploaded take's real length once it's known, not the configured one.
local function getTakePosition(clip: Clip, sound: Sound, offset: number): number
	local length = if sound.TimeLength > 0 then sound.TimeLength else clip.LENGTH_SECONDS
	return Timeline.GetTakePosition(offset, length, clip.LOOPED == true)
end

-- A faded loop would play on silently until the session ends, so it stops once it's quiet.
local function fadeOut(sound: Sound, seconds: number, looped: boolean)
	local tween = TweenService:Create(sound, TweenInfo.new(seconds), { Volume = 0 })
	if looped then
		tween.Completed:Once(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed and sound.Parent then
				sound:Stop()
			end
		end)
	end
	tween:Play()
end
local CLIPS: { [string]: Clip } = SOUNDS.CLIPS :: any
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

-- The last shot's pull-back rises over the camp, where the real characters are waiting.
-- Other players' characters stay in their slots, so this hides them for this client only.
local function hideCharacters(current: Session)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character then
			for _, descendant in character:GetDescendants() do
				if descendant:IsA("BasePart") then
					descendant.LocalTransparencyModifier = 1
					current.hiddenParts[descendant] = true
				elseif descendant:IsA("Decal") then
					descendant.LocalTransparencyModifier = 1
					current.hiddenDecals[descendant] = true
				end
			end
		end
	end
end

local function showCharacters(current: Session)
	for part in current.hiddenParts do
		part.LocalTransparencyModifier = 0
	end
	for decal in current.hiddenDecals do
		decal.LocalTransparencyModifier = 0
	end
	table.clear(current.hiddenParts)
	table.clear(current.hiddenDecals)
end

-- Runs under black, so nothing here can be seen to pop.
local function restoreScene(current: Session)
	if current.restored then
		return
	end
	current.restored = true
	-- Flashlight, breathing and the boundary line come back here, not after the fade in.
	player:SetAttribute(CONFIG.LOCAL_ACTIVE_ATTRIBUTE_NAME, false)
	RunIntroStore.SetState({ caption = "", skipVisible = false, titleAlpha = 0, titleSeconds = TITLE.FADE_OUT_SECONDS })
	showCharacters(current)
	local wrecks = current.wrecks
	current.wrecks = nil
	if wrecks then
		Wrecks.Show(wrecks)
	end
	local crewAdded = current.crewAdded
	current.crewAdded = nil
	if crewAdded then
		crewAdded:Disconnect()
	end
	local blur = current.blur
	current.blur = nil
	if blur then
		blur:Destroy()
	end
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
	RunIntroStore.Reset()
	local music = current.music
	current.music = nil
	if music then
		music:Destroy()
	end
	for _, sound in current.cueSounds do
		sound:Destroy()
	end
	table.clear(current.cueSounds)
	setLocalActive(false)
	removeBackdrop()
end

-- A skip or cancel cuts the build short, so the title and music go with the fade.
local function cutEndingShort(current: Session)
	if current.endingCut then
		return
	end
	current.endingCut = true
	current.titleStarted, current.lineStarted, current.musicStarted = true, true, true
	RunIntroStore.SetState({ titleAlpha = 0, titleSeconds = TITLE.SKIP_FADE_SECONDS })
	local music = current.music
	if music then
		TweenService:Create(music, TweenInfo.new(MUSIC.SKIP_FADE_SECONDS), { Volume = 0 }):Play()
	end
	current.nextCueIndex = #current.soundCues + 1
	for _, sound in current.cueSounds do
		fadeOut(sound, SOUNDS.SKIP_FADE_SECONDS, sound.Looped)
	end
end

-- The server ended the intro early. Hide the handoff under black, then show the game.
local function cancelSession(current: Session)
	if current.cancelling then
		return
	end
	current.cancelling = true
	cutEndingShort(current)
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
		if index == nil then
			RunIntroStore.SetState({ caption = "", captionVisibleFrom = 0, captionTypeSeconds = 0 })
			return
		end
		-- Typed from scene time, so a late client sees as much of the line as everyone else.
		local entry = HUD_INTRO.CAPTIONS[index]
		-- RunMode is set while the run is still Waiting, before the intro starts (RunSessionSystem).
		local infinite = Workspace:GetAttribute(GameConfig.RUN.MODE_ATTRIBUTE) == GameConfig.RUN.MODES.INFINITE
		local text = if infinite then HUD_INTRO.INFINITE_CAPTION_TEXT[index] or entry.text else entry.text
		local rate = HUD_INTRO.CAPTION_TYPE_CHARS_PER_SECOND
		local formatted = Caption.Format(text, HUD_INTRO.CAPTION_SPEAKER_COLORS)
		local visible = Caption.GetVisibleGraphemes(formatted, elapsed - entry.startsAt, rate, current.reducedMotion)
		RunIntroStore.SetState({
			caption = text,
			captionVisibleFrom = visible,
			captionTypeSeconds = if current.reducedMotion
				then 0
				else Caption.GetRemainingSeconds(formatted, visible, rate),
		})
	end
end

-- The camera keeps the mouse locked to the centre otherwise, and Skip couldn't be clicked.
local function setSkipVisible(current: Session, visible: boolean)
	current.skipVisible = visible
	CameraMode.SetCursorUnlocked(visible)
	RunIntroStore.SetState({ skipVisible = visible })
end

local function updateSkip(current: Session, elapsed: number)
	-- The title gets the screen to itself, and by then the scene is nearly over anyway.
	local visible = elapsed >= CONFIG.SKIP_ENABLED_AFTER_SECONDS + HUD_INTRO.SKIP_BUTTON_MARGIN_SECONDS
		and elapsed < TITLE.FADE_IN_AT
	if visible ~= current.skipVisible then
		setSkipVisible(current, visible)
	end
end

-- Times are measured from the scene, so a late client catches up with the same crescendo.
local function updateTitle(current: Session, elapsed: number)
	if not current.titleStarted and elapsed >= TITLE.FADE_IN_AT then
		current.titleStarted = true
		RunIntroStore.SetState({
			titleAlpha = 1,
			titleSeconds = math.max(0, TITLE.FADE_IN_AT + TITLE.FADE_IN_SECONDS - elapsed),
		})
	end
	if not current.lineStarted and elapsed >= TITLE.LINE_AT then
		current.lineStarted = true
		RunIntroStore.SetState({
			lineAlpha = 1,
			lineSeconds = if current.reducedMotion
				then 0
				else math.max(0, TITLE.LINE_AT + TITLE.LINE_SECONDS - elapsed),
		})
	end
end

local function updateMusic(current: Session, elapsed: number)
	local music = current.music
	if not music then
		return
	end
	if not current.musicStarted and elapsed >= MUSIC.STARTS_AT then
		current.musicStarted = true
		current.musicNeedsSeek = not music.IsLoaded
		music.TimePosition = elapsed - MUSIC.STARTS_AT
		music:Play()
	elseif current.musicNeedsSeek and music.IsLoaded then
		-- A seek before the track has loaded is lost, and the peak would miss the title.
		current.musicNeedsSeek = false
		music.TimePosition = elapsed - MUSIC.STARTS_AT
	end
end

-- Cues are sorted, so only the next one is checked for a start. The started ones (fifteen
-- or so) are checked for a late seek or a fade.
local function updateSounds(current: Session, elapsed: number)
	local cues = current.soundCues
	while current.nextCueIndex <= #cues and elapsed >= cues[current.nextCueIndex].at do
		local index = current.nextCueIndex
		current.nextCueIndex += 1
		local cue = cues[index]
		local sound = current.cueSounds[index]
		local clip = CLIPS[cue.clip]
		local offset = if sound then Timeline.GetCueOffset(cue, getJoinLength(clip), elapsed) else nil
		if sound and offset then
			if cue.seeks or sound.IsLoaded then
				sound.TimePosition = getTakePosition(clip, sound, offset)
				sound:Play()
				-- A seek before the take has loaded is lost, as with the music.
				if not sound.IsLoaded then
					current.cueSeeking[index] = true
				end
			else
				-- Roblox would play an unloaded one-shot whenever it loads, however late.
				current.cueWaiting[index] = true
			end
		end
	end
	for index = 1, current.nextCueIndex - 1 do
		local sound = current.cueSounds[index]
		if sound then
			local cue = cues[index]
			local clip = CLIPS[cue.clip]
			if current.cueSeeking[index] and sound.IsLoaded then
				current.cueSeeking[index] = nil
				sound.TimePosition = getTakePosition(clip, sound, elapsed - cue.at)
			elseif current.cueWaiting[index] and sound.IsLoaded then
				current.cueWaiting[index] = nil
				local offset = Timeline.GetCueOffset(cue, getJoinLength(clip), elapsed)
				if offset then
					sound.TimePosition = getTakePosition(clip, sound, offset)
					sound:Play()
				end
			end
			local fadeOutAt = cue.fadeOutAt
			if fadeOutAt and elapsed >= fadeOutAt and not current.cueFaded[index] then
				current.cueFaded[index] = true
				fadeOut(sound, math.max(0, fadeOutAt + cue.fadeSeconds - elapsed), clip.LOOPED == true)
			end
		end
	end
end

-- A shot's camera at `elapsed`, before any shake. Also used to find where the shot before a
-- blended one left off.
local function getShotFrame(current: Session, shot: ShotRules.Shot, elapsed: number): CFrame
	local alpha = ShotRules.GetShotAlpha(shot, elapsed, current.reducedMotion)
	local frame: CFrame
	if shot.space == "Cabin" then
		frame = ShotRules.GetCameraFrame(shot, alpha, current.landing * CABIN_OFFSET)
	elseif shot.space == "Ship" then
		local ship = ShotRules.GetShuttleFrame(elapsed, current.fallDirection)
		frame = ShotRules.GetCameraFrame(shot, alpha, current.landing * ship)
	else
		local followSeconds = ShotRules.GetFollowSeconds(shot, elapsed, current.reducedMotion)
		frame = ShotRules.GetCameraFrame(shot, alpha, current.landing, followSeconds)
	end
	if shot.tracksShuttle then
		-- Looking at the real ship is looking at its stage copy: same line of sight.
		local ship = current.landing * ShotRules.GetShuttleFrame(elapsed, current.fallDirection)
		local shotTarget = current.landing * ShotRules.GetShotTarget(shot, alpha)
		local aim = ShotRules.GetTrackingTarget(shot, elapsed, shotTarget, ship.Position)
		frame = CFrame.lookAt(frame.Position, aim, Vector3.yAxis)
	end
	return frame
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
		local aspect = viewport.X / viewport.Y
		local fieldOfView =
			ShotRules.GetFieldOfView(shot.fieldOfView, aspect, CONFIG.REFERENCE_ASPECT, CONFIG.MAX_FIELD_OF_VIEW)
		local frame = getShotFrame(current, shot, elapsed)
		local blendIn = ShotRules.GetBlendInAlpha(shot, elapsed, current.reducedMotion)
		local previous = CONFIG.SHOTS[index - 1]
		if blendIn < 1 and previous then
			-- One continuous move from where the last shot ended, instead of a cut.
			local from = current.blendFrom
			if from == nil or current.blendFromIndex ~= index then
				from = getShotFrame(current, previous, previous.endsAt)
				current.blendFrom, current.blendFromIndex = from, index
			end
			local fromView = ShotRules.GetFieldOfView(
				previous.fieldOfView,
				aspect,
				CONFIG.REFERENCE_ASPECT,
				CONFIG.MAX_FIELD_OF_VIEW
			)
			frame = (from :: CFrame):Lerp(frame, blendIn)
			fieldOfView = fromView + (fieldOfView - fromView) * blendIn
		end
		if not current.reducedMotion and PlayerSettingsClient.Get("CameraShake") ~= false then
			frame *= ShotRules.GetShake(elapsed)
		end
		CameraMode.SetCinematicCamera(token, frame, fieldOfView)
		if shot.showsCamp and os.clock() >= current.nextHideAt then
			current.nextHideAt = os.clock() + CONFIG.CHARACTER_HIDE_REFRESH_SECONDS
			hideCharacters(current)
		end
	end
	local blur = current.blur
	if blur then
		local size = ShotRules.GetBlurSize(elapsed, current.reducedMotion)
		if size ~= current.blurSize then
			current.blurSize = size
			blur.Size = size
			blur.Enabled = size > 0
		end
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
		if Timeline.WasSkipped(plan) then
			cutEndingShort(current)
		end
	elseif phase == "ReturnBlack" then
		setOverlay(1, 0, 0)
		restoreScene(current)
		-- A client that stalled through a skip can arrive here without seeing FadeOut.
		if Timeline.WasSkipped(plan) then
			cutEndingShort(current)
		end
	elseif phase == "ReturnFade" then
		setOverlay(1, 0, 0)
		restoreScene(current)
		if Timeline.WasSkipped(plan) then
			cutEndingShort(current)
		end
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
		-- The first caption's squelch plays over the black.
		if phase ~= "FadeOut" then
			updateSounds(current, elapsed)
		end
		if phase == "Shots" then
			updateSkip(current, elapsed)
			updateTitle(current, elapsed)
			updateMusic(current, elapsed)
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
	-- The server tops the crew up just before it publishes the plan.
	local scene = current.scene
	if scene then
		StandIn.RefreshCrew(scene)
	end
end

local function prepareMusic(current: Session): Sound?
	if MUSIC.ASSET_ID == "" then
		return nil
	end
	local folder = SoundService:FindFirstChild(MUSIC.FOLDER_NAME)
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = MUSIC.FOLDER_NAME
		folder.Parent = SoundService
	end
	local sound = Instance.new("Sound")
	sound.Name = MUSIC.SOUND_NAME
	sound.SoundId = MUSIC.ASSET_ID
	sound.Volume = MUSIC.VOLUME
	sound.Parent = folder
	current.music = sound
	return sound
end

-- One Sound per cue, so a repeated clip can overlap itself. Clips not uploaded yet are left out.
local function prepareSounds(current: Session, assets: { Instance })
	local folder = SoundService:FindFirstChild(SOUNDS.FOLDER_NAME)
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = SOUNDS.FOLDER_NAME
		folder.Parent = SoundService
	end
	for index, cue in current.soundCues do
		local clip = CLIPS[cue.clip]
		if clip and clip.ASSET_ID ~= "" then
			local sound = Instance.new("Sound")
			sound.Name = cue.clip
			sound.SoundId = clip.ASSET_ID
			sound.Volume = clip.VOLUME
			sound.Looped = clip.LOOPED == true
			sound.Parent = folder
			current.cueSounds[index] = sound
			table.insert(assets, sound)
		end
	end
end

local function prepare(current: Session)
	current.wrecks = Wrecks.Hide()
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
	local crewFolder = ReplicatedStorage:FindFirstChild(CONFIG.CREW.SOURCE_FOLDER)
	if crewFolder then
		-- A copy's parts can replicate after the copy itself, so this waits a moment.
		current.crewAdded = crewFolder.ChildAdded:Connect(function()
			task.delay(CONFIG.CREW.REFRESH_DELAY_SECONDS, function()
				if current.scene == scene then
					StandIn.RefreshCrew(scene)
				end
			end)
		end)
	end
	local blur = Instance.new("BlurEffect")
	blur.Name = CONFIG.BLUR.NAME
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = Lighting
	current.blur = blur
	StandIn.Update(scene, 0, current.crewCount, current.fallDirection)
	local preloaded = false
	task.spawn(function()
		local assets = StandIn.GetPreloadAssets(scene)
		local sound = prepareMusic(current)
		if sound then
			table.insert(assets, sound)
		end
		prepareSounds(current, assets)
		pcall(function()
			ContentProvider:PreloadAsync(assets)
		end)
		preloaded = true
	end)

	-- Vote Ready as soon as streaming and preloading finish, even while the loading screen is
	-- still up: it holds until the server starts the intro, so the scene begins as it leaves.
	task.spawn(function()
		while isLive(current) and not (streamed and preloaded) and os.clock() < deadline do
			task.wait(CONFIG.POLL_SECONDS)
		end
		if isLive(current) and Workspace:GetAttribute(ATTRIBUTES.STATE) == STATES.PENDING then
			Network.Packets.RunIntroRequest.send(Network.RunIntroAction.Ready)
		end
	end)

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
	while isLive(current) and not (streamed and preloaded) and os.clock() < deadline do
		task.wait(CONFIG.POLL_SECONDS)
	end
	if not isLive(current) then
		return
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
		music = nil,
		musicStarted = false,
		musicNeedsSeek = false,
		soundCues = Timeline.BuildSoundCues(HUD_INTRO.CAPTIONS),
		cueSounds = {},
		cueSeeking = {},
		cueWaiting = {},
		cueFaded = {},
		blur = nil,
		blurSize = 0,
		blendFromIndex = nil,
		blendFrom = nil,
		crewAdded = nil,
		nextCueIndex = 1,
		endingCut = false,
		titleStarted = false,
		lineStarted = false,
		hiddenParts = {},
		hiddenDecals = {},
		wrecks = nil,
		nextHideAt = 0,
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

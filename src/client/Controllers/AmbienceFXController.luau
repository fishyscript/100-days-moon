--!strict

-- World ambience around the local player: glowing motes and low ground mist that
-- follow the camera, the in-suit room tone outside the dome, an occasional distant
-- rumble, and the grade flash when the player walks through the shield.
-- Presentation only: everything reads replicated attributes, and the camera-follow
-- and rumble schedules are task loops, not RunService callbacks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local EffectPoolConfig = require(ReplicatedStorage.Shared.Config.EffectPoolConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local WorldLightingConfig = require(ReplicatedStorage.Shared.Config.WorldLightingConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CameraModeController = require(script.Parent.CameraModeController)
local MoodLightingController = require(script.Parent.MoodLightingController)

local DOME = AmbienceConfig.DOME
local MOTES = AmbienceConfig.MOTES
local MIST = AmbienceConfig.MIST
local SUIT = AmbienceConfig.SUIT_AMBIENCE
local RUMBLE = AmbienceConfig.RUMBLE
local CINEMATIC_ATTRIBUTE = GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME
local RAID_STATE_ATTRIBUTE = GameConfig.RAIDS.ATTRIBUTES.STATE

local localPlayer = Players.LocalPlayer
local rng = Random.new()

local AmbienceFXController = {
	Priority = 82,
}

type FieldConfig = {
	TEMPLATE_NAME: string,
	RUNTIME_NAME: string,
	PERFORMANCE_RATE: number,
	CINEMATIC_RATE: number,
	INSIDE_DOME_RATE_SCALE: number,
	-- Emitted one particle at a time on the ground instead of from a Rate box.
	GROUND_SCATTER: boolean?,
}

-- Camera-following particles: the motes box, or the ground-scattered mist.
type Field = {
	config: FieldConfig,
	part: BasePart,
	emitter: ParticleEmitter,
	rate: number?,
	enabled: boolean?,
	pending: number,
}

local started = false
local motes: Field? = nil
local mist: Field? = nil
-- Terrain or the flat ground plates; synced before each scatter (GroundQuery).
local groundParams = GroundQuery.GroundRaycastParams()
local suitSound: Sound? = nil
local suitVolume = 0
local suitPlaying: boolean? = nil
local suitTween: Tween? = nil
local previousInside: unknown = nil
local aliveSince = -math.huge
local shieldToggledAt = -math.huge
local gameMap: Instance? = nil
local marker: Instance? = nil
local markerConnection: RBXScriptConnection? = nil
local mapConnections: { RBXScriptConnection } = {}

-- An alive run participant in normal play, outside any cinematic.
local function inPlay(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and Workspace:GetAttribute(CINEMATIC_ATTRIBUTE) ~= true
		and RunOpeningPresentationRules.ShouldShowOperationalHud(
			Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
			false
		)
end

-- IsInsideShield is unset until the server's oxygen loop first writes it.
local function isOutside(): boolean
	return localPlayer:GetAttribute("IsInsideShield") == false
end

local function isRaidActive(): boolean
	return table.find(AmbienceConfig.RAID_STATES, Workspace:GetAttribute(RAID_STATE_ATTRIBUTE)) ~= nil
end

local function createField(config: FieldConfig): Field?
	local templates = ReplicatedStorage.Shared:FindFirstChild(EffectPoolConfig.TEMPLATES_FOLDER_NAME)
	local template = if templates ~= nil then templates:FindFirstChild(config.TEMPLATE_NAME) else nil
	if template == nil or not template:IsA("BasePart") then
		warn(
			`[AmbienceFXController] Missing {EffectPoolConfig.TEMPLATES_FOLDER_NAME}.{config.TEMPLATE_NAME}; it is disabled`
		)
		return nil
	end
	local part = template:Clone()
	local emitter = part:FindFirstChildWhichIsA("ParticleEmitter")
	if emitter == nil then
		part:Destroy()
		warn(`[AmbienceFXController] {config.TEMPLATE_NAME} has no ParticleEmitter; it is disabled`)
		return nil
	end
	part.Name = config.RUNTIME_NAME
	emitter.Enabled = false
	part.Parent = Workspace
	return { config = config, part = part, emitter = emitter, rate = nil, enabled = nil, pending = 0 }
end

-- Same rule as MoodLightingController's mask: diagnostics apply in Studio only. The
-- terrain checks that turn the Atmosphere off get no client haze either.
local function diagnosticsMasked(): boolean
	local map = gameMap
	if
		map == nil
		or not (RunService:IsStudio() or WorldLightingConfig.DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO)
		or map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED) ~= true
	then
		return false
	end
	local mode = map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTIC_MODE)
	return mode == WorldLightingConfig.MODES.NEUTRAL_TERRAIN or mode == WorldLightingConfig.MODES.NO_ATMOSPHERE
end

local function refreshField(field: Field?): ()
	if field == nil then
		return
	end
	local config = field.config
	local rate = if GraphicsQuality.IsOn() then config.PERFORMANCE_RATE else config.CINEMATIC_RATE
	if localPlayer:GetAttribute("IsInsideShield") == true then
		rate *= config.INSIDE_DOME_RATE_SCALE
	end
	-- Cinematics, the run intro and death get none; their own shots are framed without them.
	if not inPlay() or diagnosticsMasked() then
		rate = 0
	end
	if rate ~= field.rate then
		field.rate = rate
		if config.GROUND_SCATTER ~= true then
			field.emitter.Rate = rate
		end
	end
	local enabled = rate > 0
	if enabled ~= field.enabled then
		field.enabled = enabled
		field.pending = 0
		if config.GROUND_SCATTER ~= true then
			GraphicsQuality.SetEnabled(field.emitter, enabled)
		end
		if not enabled then
			field.emitter:Clear()
		end
	end
end

local function refreshMotes(): ()
	refreshField(motes)
	refreshField(mist)
end

-- Emits this step's share of mist sheets, each on its own ground point ahead of the view.
local function scatterMist(field: Field, view: CFrame): ()
	local rate = field.rate
	local flat = Vector3.new(view.LookVector.X, 0, view.LookVector.Z)
	if rate == nil or rate <= 0 or flat.Magnitude < 1e-3 then
		return
	end
	field.pending = math.min(field.pending + rate * MOTES.FOLLOW_INTERVAL_SECONDS, MIST.MAX_EMITS_PER_STEP)
	local forward = flat.Unit
	local rayTop = view.Position.Y + MIST.RAY_START_ABOVE_CAMERA_STUDS
	GroundQuery.SyncGroundRaycastParams(groundParams)
	while field.pending >= 1 do
		field.pending -= 1
		local turn = math.rad(rng:NextNumber(-MIST.SPREAD_DEGREES, MIST.SPREAD_DEGREES))
		local direction = CFrame.Angles(0, turn, 0):VectorToWorldSpace(forward)
		local point = view.Position + direction * rng:NextNumber(MIST.MIN_DISTANCE_STUDS, MIST.MAX_DISTANCE_STUDS)
		local hit = Workspace:Raycast(
			Vector3.new(point.X, rayTop, point.Z),
			Vector3.new(0, -MIST.GROUND_RAY_STUDS, 0),
			groundParams
		)
		-- A hit at the ray's start means it began inside a ridge.
		if hit ~= nil and hit.Position.Y < rayTop - 0.5 then
			field.part.CFrame = CFrame.new(hit.Position + Vector3.new(0, MIST.GROUND_OFFSET_STUDS, 0))
			field.emitter:Emit(1)
		end
	end
end

-- Particles are world-space, so moving the motes box a few times a second only changes
-- where new motes appear.
local function followCamera(): ()
	while true do
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			local view = camera.CFrame
			local motesField = motes
			if motesField ~= nil then
				motesField.part.CFrame = CFrame.new(view.Position + view.LookVector * MOTES.FORWARD_OFFSET_STUDS)
			end
			local mistField = mist
			if mistField ~= nil then
				scatterMist(mistField, view)
			end
		end
		task.wait(MOTES.FOLLOW_INTERVAL_SECONDS)
	end
end

local function createSuitLoop(): ()
	local loop = SoundCueConfig.LOOPS[SUIT.LOOP_NAME]
	if loop == nil or loop.assetId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = SUIT.SOUND_NAME
	sound.SoundId = loop.assetId
	sound.Looped = true
	sound.Volume = 0
	-- Under SoundService it is 2D, and AudioMixer routes it to the SFX group.
	sound.Parent = SoundService
	suitSound = sound
	suitVolume = loop.volume
end

local function refreshSuitLoop(): ()
	local sound = suitSound
	if sound == nil then
		return
	end
	local shouldPlay = inPlay() and isOutside()
	if shouldPlay == suitPlaying then
		return
	end
	suitPlaying = shouldPlay
	local previous = suitTween
	if previous ~= nil then
		previous:Cancel()
	end
	if shouldPlay then
		sound:Resume()
	end
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(
			if shouldPlay then SUIT.FADE_IN_SECONDS else SUIT.FADE_OUT_SECONDS,
			SUIT.FADE_STYLE,
			SUIT.FADE_DIRECTION
		),
		{ Volume = if shouldPlay then suitVolume else 0 }
	)
	suitTween = tween
	if not shouldPlay then
		tween.Completed:Once(function(state: Enum.PlaybackState): ()
			if state == Enum.PlaybackState.Completed and suitTween == tween then
				sound:Pause()
			end
		end)
	end
	tween:Play()
end

local function tremorAllowed(): boolean
	return RUMBLE.TREMOR_ENABLED
		and PlayerSettingsClient.Get("CameraShake") ~= false
		and localPlayer:GetAttribute("ReducedHudMotion") ~= true
end

local function runRumbles(): ()
	while true do
		task.wait(rng:NextNumber(RUMBLE.MIN_INTERVAL_SECONDS, RUMBLE.MAX_INTERVAL_SECONDS))
		if inPlay() and isOutside() and not (RUMBLE.SKIP_DURING_RAID and isRaidActive()) then
			-- No tremor without the sound: a silent cue (no asset yet) shakes nothing.
			if SoundCues.play(RUMBLE.CUE) ~= nil and tremorAllowed() then
				task.delay(RUMBLE.TREMOR_DELAY_SECONDS, function(): ()
					if tremorAllowed() then
						CameraModeController.AddCombatImpact(RUMBLE.TREMOR_STRENGTH)
					end
				end)
			end
		end
	end
end

-- IsInsideShield comes from the server oxygen loop, about 0.25 s behind the player.
-- The first value is a baseline; respawns and the shield switching on or off move
-- the attribute without the player crossing the membrane, so those are skipped.
local function onInsideChanged(): ()
	local inside = localPlayer:GetAttribute("IsInsideShield")
	local previous = previousInside
	previousInside = inside
	refreshMotes()
	refreshSuitLoop()
	if type(inside) ~= "boolean" or type(previous) ~= "boolean" or inside == previous then
		return
	end
	local now = os.clock()
	if
		now - aliveSince < DOME.RESPAWN_GRACE_SECONDS
		or now - shieldToggledAt < DOME.SHIELD_TOGGLE_GRACE_SECONDS
		or not inPlay()
	then
		return
	end
	-- No sound here: VisorController's helmet mechanism already marks the crossing.
	if inside then
		MoodLightingController.Flash("DomeEnter")
	else
		MoodLightingController.Flash("DomeExit")
	end
end

local function onAliveChanged(): ()
	if localPlayer:GetAttribute("IsAlive") == true then
		aliveSince = os.clock()
	end
	refreshMotes()
	refreshSuitLoop()
end

local function refreshPresentation(): ()
	refreshMotes()
	refreshSuitLoop()
end

local function bindMarker(nextMarker: Instance?): ()
	if marker == nextMarker then
		return
	end
	local previous = markerConnection
	markerConnection = nil
	if previous ~= nil then
		previous:Disconnect()
	end
	marker = nextMarker
	if nextMarker ~= nil then
		markerConnection = nextMarker:GetAttributeChangedSignal("IsActive"):Connect(function(): ()
			shieldToggledAt = os.clock()
		end)
	end
end

local function bindGameMap(nextMap: Instance?): ()
	if gameMap == nextMap then
		return
	end
	for _, connection in mapConnections do
		connection:Disconnect()
	end
	table.clear(mapConnections)
	bindMarker(nil)
	gameMap = nextMap
	refreshMotes()
	if nextMap == nil then
		return
	end
	for _, attribute in
		{ WorldLightingConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED, WorldLightingConfig.ATTRIBUTES.DIAGNOSTIC_MODE }
	do
		table.insert(mapConnections, nextMap:GetAttributeChangedSignal(attribute):Connect(refreshMotes))
	end
	local markerName = AmbienceConfig.GENERATOR_MARKER_NAME
	table.insert(
		mapConnections,
		nextMap.ChildAdded:Connect(function(child: Instance): ()
			if gameMap == nextMap and child.Name == markerName then
				bindMarker(child)
			end
		end)
	)
	table.insert(
		mapConnections,
		nextMap.ChildRemoved:Connect(function(child: Instance): ()
			if gameMap == nextMap and child == marker then
				bindMarker(nextMap:FindFirstChild(markerName))
			end
		end)
	)
	bindMarker(nextMap:FindFirstChild(markerName))
end

function AmbienceFXController.Start(): ()
	if started then
		return
	end
	started = true
	aliveSince = os.clock()
	previousInside = localPlayer:GetAttribute("IsInsideShield")
	motes = createField(MOTES)
	mist = createField(MIST)
	createSuitLoop()
	refreshMotes()
	refreshSuitLoop()

	localPlayer:GetAttributeChangedSignal("IsInsideShield"):Connect(onInsideChanged)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(onAliveChanged)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(refreshPresentation)
	localPlayer.CharacterAdded:Connect(function(): ()
		aliveSince = os.clock()
	end)
	for _, attribute in { "RunState", CINEMATIC_ATTRIBUTE, GameConfig.RUN_OPENING.ATTRIBUTES.PHASE } do
		Workspace:GetAttributeChangedSignal(attribute):Connect(refreshPresentation)
	end
	GraphicsQuality.Changed:Connect(refreshMotes)
	Workspace.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == AmbienceConfig.GAME_MAP_NAME then
			bindGameMap(child)
		end
	end)
	Workspace.ChildRemoved:Connect(function(child: Instance): ()
		if child == gameMap then
			bindGameMap(Workspace:FindFirstChild(AmbienceConfig.GAME_MAP_NAME))
		end
	end)
	bindGameMap(Workspace:FindFirstChild(AmbienceConfig.GAME_MAP_NAME))

	task.spawn(followCamera)
	task.spawn(runRumbles)
end

return AmbienceFXController

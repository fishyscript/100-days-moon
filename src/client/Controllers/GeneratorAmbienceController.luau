--!strict

-- Spatial generator hum on the generator anchor, following the replicated generator
-- marker: the hum fades out while the generator is offline and back in when it runs,
-- its pitch sags a little as fuel drains, and an active generator that is nearly out
-- of fuel shows a low-fuel notification, repeated while it stays low.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)

local GeneratorAmbienceController = {
	Priority = 35,
}

local GENERAL_AUDIO = GameConfig.AUDIO.GENERAL
local CONFIG = GameConfig.AUDIO.GENERATOR_AMBIENCE
local GENERATOR_VISUALS = GameConfig.GENERATOR.VISUALS
local FUEL = AmbienceConfig.GENERATOR
local MAX_FUEL_PERCENT = GameConfig.GENERATOR.MAX_FUEL_PERCENT

local humSound: Sound? = nil
local humBaseVolume = 0
local humBaseSpeed = 1
local humActive: boolean? = nil
local humSpeedTarget: number? = nil
local volumeTween: Tween? = nil
local speedTween: Tween? = nil
local humSource: Sound? = nil
local gameMap: Instance? = nil
local mapConnections: { RBXScriptConnection } = {}
local anchor: BasePart? = nil
local anchorSeen = false
local marker: Instance? = nil
local markerSeen = false
-- Set only when no marker has ever bound: keeps the old always-on hum.
local markerFallback = false
local markerConnections: { RBXScriptConnection } = {}
local previousFuel: number? = nil
local lowFuelActive = false
local lowFuelRevision = 0

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function validateConfig()
	for name, value in
		{
			GENERAL_FOLDER_NAME = GENERAL_AUDIO.FOLDER_NAME,
			SOURCE_SOUND_NAME = GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME,
			RUNTIME_SOUND_NAME = CONFIG.RUNTIME_SOUND_NAME,
			OWNED_ATTRIBUTE_NAME = CONFIG.OWNED_ATTRIBUTE_NAME,
			VISUAL_ANCHOR_NAME = GENERATOR_VISUALS.VISUAL_ANCHOR_NAME,
		}
	do
		if type(value) ~= "string" or value == "" then
			error(`[GeneratorAmbienceController] {name} must be a non-empty string`, 2)
		end
	end
	if
		not isFinite(CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
		or CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS <= 0
		or not isFinite(CONFIG.ANCHOR_WARNING_SECONDS)
		or CONFIG.ANCHOR_WARNING_SECONDS <= 0
		or not isFinite(CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS)
		or CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS < 0
		or not isFinite(CONFIG.ROLL_OFF_MAX_DISTANCE_STUDS)
		or CONFIG.ROLL_OFF_MAX_DISTANCE_STUDS <= CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS
	then
		error("[GeneratorAmbienceController] Generator ambience timing or rolloff configuration is invalid", 2)
	end
	if FUEL.LOW_FUEL_REPEAT_SECONDS <= 0 or FUEL.LOW_FUEL_HYSTERESIS_PERCENT < 0 or MAX_FUEL_PERCENT <= 0 then
		error("[GeneratorAmbienceController] Generator low-fuel configuration is invalid", 2)
	end
end

local function waitForSound(parent: Instance, name: string): Sound?
	local instance = parent:WaitForChild(name, CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if instance == nil or not instance:IsA("Sound") then
		return nil
	end
	return instance
end

local function resolveSource(): Sound?
	local folder = SoundService:WaitForChild(GENERAL_AUDIO.FOLDER_NAME, CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if folder == nil or not folder:IsA("Folder") then
		warn(`[GeneratorAmbienceController] SoundService.{GENERAL_AUDIO.FOLDER_NAME} must be a Folder`)
		return nil
	end
	local source = waitForSound(folder, GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME)
	if source == nil then
		warn(
			`[GeneratorAmbienceController] Missing optional SoundService.{GENERAL_AUDIO.FOLDER_NAME}.{GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME}; generator ambience disabled`
		)
		return nil
	end
	if not source.Archivable or source.SoundId == "" then
		warn(`[GeneratorAmbienceController] {source:GetFullName()} must be Archivable and define a SoundId`)
		return nil
	end
	return source
end

local function createHum(source: Sound, parent: BasePart): ()
	local existing = parent:FindFirstChild(CONFIG.RUNTIME_SOUND_NAME)
	if existing ~= nil then
		if existing:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) ~= true then
			warn(`[GeneratorAmbienceController] Refusing to replace unowned {existing:GetFullName()}`)
			return
		end
		existing:Destroy()
	end

	-- SoundService holds the authored source. Only the local clone under the
	-- stable generator anchor should play, otherwise the source is heard globally.
	source:Stop()
	local sound = source:Clone()
	sound.Name = CONFIG.RUNTIME_SOUND_NAME
	sound:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS
	sound.RollOffMaxDistance = CONFIG.ROLL_OFF_MAX_DISTANCE_STUDS
	sound.TimePosition = 0
	sound.Parent = parent
	humSound = sound
	humBaseVolume = sound.Volume
	humBaseSpeed = sound.PlaybackSpeed
end

local function setHumActive(active: boolean, instant: boolean): ()
	local sound = humSound
	if sound == nil or humActive == active then
		return
	end
	humActive = active
	local previous = volumeTween
	volumeTween = nil
	if previous ~= nil then
		previous:Cancel()
	end
	if instant then
		sound.Volume = if active then humBaseVolume else 0
		if active then
			sound:Resume()
		else
			sound:Pause()
		end
		return
	end
	if active then
		sound:Resume()
	end
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(
			if active then FUEL.HUM_FADE_IN_SECONDS else FUEL.HUM_FADE_OUT_SECONDS,
			FUEL.HUM_FADE_STYLE,
			FUEL.HUM_FADE_DIRECTION
		),
		{ Volume = if active then humBaseVolume else 0 }
	)
	volumeTween = tween
	if not active then
		tween.Completed:Once(function(state: Enum.PlaybackState): ()
			if state == Enum.PlaybackState.Completed and volumeTween == tween then
				sound:Pause()
			end
		end)
	end
	tween:Play()
end

-- Retargets only when the speed moves by a full step, so fuel ticks do not restart it.
local function updateHumSpeed(fuel: number, instant: boolean): ()
	local sound = humSound
	if sound == nil then
		return
	end
	local ratio = math.clamp(fuel / MAX_FUEL_PERCENT, 0, 1)
	local scale = FUEL.HUM_EMPTY_FUEL_SPEED_SCALE + (1 - FUEL.HUM_EMPTY_FUEL_SPEED_SCALE) * ratio
	local target = humBaseSpeed * scale
	local previous = humSpeedTarget
	if previous ~= nil and not instant and math.abs(previous - target) < FUEL.HUM_SPEED_STEP * humBaseSpeed then
		return
	end
	humSpeedTarget = target
	local running = speedTween
	speedTween = nil
	if running ~= nil then
		running:Cancel()
	end
	if instant then
		sound.PlaybackSpeed = target
		return
	end
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(FUEL.HUM_SPEED_TWEEN_SECONDS, FUEL.HUM_FADE_STYLE, FUEL.HUM_FADE_DIRECTION),
		{ PlaybackSpeed = target }
	)
	speedTween = tween
	tween:Play()
end

-- Low fuel shows a notification rather than a sound (the human's call, 2026-11-05).
local function playLowFuelChirp(): ()
	HUDNotificationSources.Publish(HUDNotificationSources.GeneratorLowFuel())
end

local function scheduleLowFuelChirp(revision: number): ()
	task.delay(FUEL.LOW_FUEL_REPEAT_SECONDS, function(): ()
		if revision == lowFuelRevision then
			playLowFuelChirp()
			scheduleLowFuelChirp(revision)
		end
	end)
end

local function setLowFuel(active: boolean, playNow: boolean): ()
	if active == lowFuelActive then
		return
	end
	lowFuelActive = active
	lowFuelRevision += 1
	if not active then
		return
	end
	if playNow then
		playLowFuelChirp()
	end
	scheduleLowFuelChirp(lowFuelRevision)
end

-- `instant` marks a snapshot (first bind, streaming return): it sets state without
-- fades, and a generator already low only arms the repeat instead of chirping.
local function refresh(instant: boolean): ()
	local current = marker
	if current == nil then
		return
	end
	local active = current:GetAttribute("IsActive") == true
	setHumActive(active, instant)
	local fuel = current:GetAttribute("FuelPercent")
	if type(fuel) ~= "number" or not isFinite(fuel) then
		previousFuel = nil
		setLowFuel(false, false)
		return
	end
	if active then
		updateHumSpeed(fuel, instant)
	end
	local previous = previousFuel
	previousFuel = fuel
	if not active or Workspace:GetAttribute("RunState") ~= "Active" then
		setLowFuel(false, false)
	elseif lowFuelActive then
		if fuel > FUEL.LOW_FUEL_PERCENT + FUEL.LOW_FUEL_HYSTERESIS_PERCENT then
			setLowFuel(false, false)
		end
	elseif fuel < FUEL.LOW_FUEL_PERCENT then
		setLowFuel(true, not instant and previous ~= nil and previous >= FUEL.LOW_FUEL_PERCENT)
	end
end

local function bindMarker(nextMarker: Instance?): ()
	if marker == nextMarker then
		return
	end
	for _, connection in markerConnections do
		connection:Disconnect()
	end
	table.clear(markerConnections)
	marker = nextMarker
	previousFuel = nil
	if nextMarker == nil then
		setLowFuel(false, false)
		return
	end
	markerSeen = true
	markerFallback = false
	for _, attribute in { "IsActive", "FuelPercent" } do
		table.insert(
			markerConnections,
			nextMarker:GetAttributeChangedSignal(attribute):Connect(function(): ()
				if marker == nextMarker then
					refresh(false)
				end
			end)
		)
	end
	refresh(true)
end

-- Forgets the hum on an anchor that left (streamed out or replaced), so the next
-- anchor starts from a fresh snapshot.
local function releaseHum(): ()
	local sound = humSound
	local fade = volumeTween
	local pitch = speedTween
	humSound = nil
	humActive = nil
	humSpeedTarget = nil
	volumeTween = nil
	speedTween = nil
	if fade ~= nil then
		fade:Cancel()
	end
	if pitch ~= nil then
		pitch:Cancel()
	end
	if sound ~= nil then
		sound:Destroy()
	end
end

-- The server makes the anchor only after map generation, which can outlast any fixed
-- wait, so the hum binds whenever an anchor is in the map.
local function bindAnchor(nextAnchor: BasePart?): ()
	if anchor == nextAnchor then
		return
	end
	releaseHum()
	anchor = nextAnchor
	local source = humSource
	if nextAnchor == nil then
		return
	end
	anchorSeen = true
	if source == nil then
		return
	end
	createHum(source, nextAnchor)
	if marker ~= nil then
		refresh(true)
	elseif markerFallback then
		setHumActive(true, true)
	end
end

local function findAnchor(map: Instance): BasePart?
	local child = map:FindFirstChild(GENERATOR_VISUALS.VISUAL_ANCHOR_NAME)
	return if child ~= nil and child:IsA("BasePart") then child else nil
end

local function bindGameMap(nextMap: Instance?): ()
	if gameMap == nextMap then
		return
	end
	for _, connection in mapConnections do
		connection:Disconnect()
	end
	table.clear(mapConnections)
	gameMap = nextMap
	bindAnchor(nil)
	bindMarker(nil)
	if nextMap == nil then
		return
	end
	local markerName = AmbienceConfig.GENERATOR_MARKER_NAME
	table.insert(
		mapConnections,
		nextMap.ChildAdded:Connect(function(child: Instance): ()
			if gameMap ~= nextMap then
				return
			end
			if child.Name == markerName then
				bindMarker(child)
			elseif child.Name == GENERATOR_VISUALS.VISUAL_ANCHOR_NAME and child:IsA("BasePart") then
				bindAnchor(child)
			end
		end)
	)
	table.insert(
		mapConnections,
		nextMap.ChildRemoved:Connect(function(child: Instance): ()
			if gameMap ~= nextMap then
				return
			end
			if child == marker then
				bindMarker(nextMap:FindFirstChild(markerName))
			elseif child == anchor then
				bindAnchor(findAnchor(nextMap))
			end
		end)
	)
	bindAnchor(findAnchor(nextMap))
	bindMarker(nextMap:FindFirstChild(markerName))
end

-- Neither check gives up: a marker or anchor that shows up later still binds. Both look
-- at whether one ever bound, so a part streamed out at that moment doesn't count.
local function watchMissingParts(): ()
	task.delay(CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS, function(): ()
		if not markerSeen then
			-- Without the marker there is no power state to follow; keep the old always-on hum.
			warn(
				`[GeneratorAmbienceController] Missing {GameConfig.RAIDS.GAME_MAP_NAME}.{AmbienceConfig.GENERATOR_MARKER_NAME}; hum stays on`
			)
			markerFallback = true
			setHumActive(true, true)
		end
	end)
	task.delay(CONFIG.ANCHOR_WARNING_SECONDS, function(): ()
		if not anchorSeen then
			warn(
				`[GeneratorAmbienceController] No {GameConfig.RAIDS.GAME_MAP_NAME}.{GENERATOR_VISUALS.VISUAL_ANCHOR_NAME} BasePart after {CONFIG.ANCHOR_WARNING_SECONDS} s; generator ambience starts when it appears`
			)
		end
	end)
end

local function startAmbience(): ()
	humSource = resolveSource()
	Workspace:GetAttributeChangedSignal("RunState"):Connect(function(): ()
		refresh(false)
	end)
	local mapName = GameConfig.RAIDS.GAME_MAP_NAME
	Workspace.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == mapName then
			bindGameMap(child)
		end
	end)
	Workspace.ChildRemoved:Connect(function(child: Instance): ()
		if child == gameMap then
			bindGameMap(Workspace:FindFirstChild(mapName))
		end
	end)
	bindGameMap(Workspace:FindFirstChild(mapName))
	watchMissingParts()
end

function GeneratorAmbienceController.Init()
	validateConfig()
	local folder = SoundService:FindFirstChild(GENERAL_AUDIO.FOLDER_NAME)
	local source = if folder then folder:FindFirstChild(GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME) else nil
	if source ~= nil and source:IsA("Sound") then
		source:Stop()
	end
end

function GeneratorAmbienceController.Start()
	startAmbience()
end

return GeneratorAmbienceController

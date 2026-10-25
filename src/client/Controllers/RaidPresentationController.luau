--!strict

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RaidLandingRules = require(ReplicatedStorage.Shared.Modules.RaidLandingRules)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)
local CameraModeController = require(script.Parent.CameraModeController)
local HelmetPostProcessingController = require(script.Parent.HelmetPostProcessingController)

type RaidAttributes = {
	STATE: string,
	ID: string,
	NUMBER: string,
	WAVE: string,
	WAVE_COUNT: string,
	ENEMIES_REMAINING: string,
	PHASE_ENDS_AT: string,
	PRESENTATION_ID: string,
	PRESENTATION_REVISION: string,
	DROP_POSITION: string,
	DROP_AT: string,
	DROP_INTENSITY: string,
	DROP_KIND: string,
	DROP_FACING: string,
	DROP_REVISION: string,
}

type RaidStates = {
	IDLE: string,
	CINEMATIC: string,
	WARNING: string,
	DROPPING: string,
	ACTIVE: string,
	INTERMISSION: string,
	CLEARED: string,
	ABORTED: string,
}

type PresentationConfig = {
	ASSETS_FOLDER_NAME: string,
	DROP_FX_NAME: string,
	LANDING: {
		TEMPLATE_NAME: string,
		IMPACT_TIME_ATTRIBUTE: string,
		CAMERA_IMPACT_STRENGTH: number,
		START_TOLERANCE_SECONDS: number,
	},
	AUDIO_FOLDER_NAME: string,
	WARNING_SOUND_NAME: string,
	DROP_SOUND_NAME: string,
	INCOMING_SOUND_NAME: string,
	CLEARED_SOUND_NAME: string,
	THEME_SOUND_NAME: string,
	THEME_FADE_OUT_SECONDS: number,
	ENEMY_SOURCE_ATTRIBUTE_NAME: string,
	RAID_SOURCE_PREFIX: string,
	WAVE_FOCUS_SECONDS: number,
	WAVE_FOCUS_HEIGHT_STUDS: number,
	COLOR_CORRECTION_NAME: string,
	BLOOM_NAME: string,
	WARNING_INTERFERENCE_PULSE_COUNT: number,
	WARNING_INTERFERENCE_PULSE_SPACING_SECONDS: number,
	INTERFERENCE_STRENGTH: number,
	INTERFERENCE_DURATION_SECONDS: number,
	CAMERA_IMPACT_STRENGTH: number,
	LIGHTING_SWEEP_SECONDS: number,
	RAID_GRADE_TINT_COLOR: Color3,
	RAID_GRADE_BRIGHTNESS: number,
	RAID_GRADE_CONTRAST: number,
	RAID_GRADE_SATURATION: number,
	RAID_BLOOM_INTENSITY: number,
	RAID_BLOOM_SIZE: number,
	RAID_BLOOM_THRESHOLD: number,
	DROP_PARTICLE_EMIT_COUNT_ATTRIBUTE_NAME: string,
	DROP_PARTICLE_DEFAULT_EMIT_COUNT: number,
	DROP_PARTICLE_EMIT_LIMIT: number,
	DROP_EFFECT_LIFETIME_SECONDS: number,
}

type RaidConfig = {
	STATE_POLL_INTERVAL_SECONDS: number,
	DEFAULT_PRESENTATION_ID: string,
	DROP_INTENSITY: number,
	LANDING: {
		KIND_LANDING: string,
		KIND_GROUP: string,
	},
	ATTRIBUTES: RaidAttributes,
	STATES: RaidStates,
	PRESENTATION: PresentationConfig,
}

type RaidSnapshot = {
	state: string,
	id: string,
	number: number,
	wave: number,
	waveCount: number,
	enemiesRemaining: number,
	phaseEndsAt: number,
	presentationId: string,
}

type GradeBaseline = {
	instance: ColorCorrectionEffect,
	enabled: boolean,
	tintColor: Color3,
	brightness: number,
	contrast: number,
	saturation: number,
}

type BloomBaseline = {
	instance: BloomEffect,
	enabled: boolean,
	intensity: number,
	size: number,
	threshold: number,
}

local RAID_CONFIG: RaidConfig = (GameConfig :: any).RAIDS
local ATTRIBUTES = RAID_CONFIG.ATTRIBUTES
local STATES = RAID_CONFIG.STATES
local PRESENTATION = RAID_CONFIG.PRESENTATION
local localPlayer = Players.LocalPlayer

local RaidPresentationController = {
	Priority = 74,
}

local gradeBaseline: GradeBaseline? = nil
local bloomBaseline: BloomBaseline? = nil
local lightingTweens: { Tween } = {}
local lightingRevision = 0
local presentationEpoch = 0
local dropEpoch = 0
local lastState: string? = nil
local lastRaidId: string? = nil
local lastWave = -1
local lastPresentationRevision = -1
local lastDropRevision = -1
local currentSnapshot: RaidSnapshot? = nil
local warnedKeys: { [string]: boolean } = {}
local activeDropRoots: { [Instance]: boolean } = {}
local activeLandingHandles: { [VFXEmit.Handle]: boolean } = {}
local heardRaidWaveSources: { [string]: boolean } = {}
local focusedWaveSources: { [string]: boolean } = {}
local previousRunState: any = nil
local raidThemeSound: Sound? = nil
local raidThemeBaselineVolume: number? = nil
local raidThemeTween: Tween? = nil
local raidThemeRevision = 0
local raidThemeRaidId: string? = nil

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function validateConfig()
	if
		not isFiniteNumber(RAID_CONFIG.STATE_POLL_INTERVAL_SECONDS)
		or RAID_CONFIG.STATE_POLL_INTERVAL_SECONDS <= 0
		or type(ATTRIBUTES.DROP_KIND) ~= "string"
		or ATTRIBUTES.DROP_KIND == ""
		or type(ATTRIBUTES.DROP_FACING) ~= "string"
		or ATTRIBUTES.DROP_FACING == ""
		or ATTRIBUTES.DROP_KIND == ATTRIBUTES.DROP_FACING
		or type(RAID_CONFIG.LANDING.KIND_LANDING) ~= "string"
		or RAID_CONFIG.LANDING.KIND_LANDING == ""
		or type(RAID_CONFIG.LANDING.KIND_GROUP) ~= "string"
		or RAID_CONFIG.LANDING.KIND_GROUP == ""
		or RAID_CONFIG.LANDING.KIND_LANDING == RAID_CONFIG.LANDING.KIND_GROUP
		or type(PRESENTATION.LANDING.TEMPLATE_NAME) ~= "string"
		or PRESENTATION.LANDING.TEMPLATE_NAME == ""
		or type(PRESENTATION.LANDING.IMPACT_TIME_ATTRIBUTE) ~= "string"
		or PRESENTATION.LANDING.IMPACT_TIME_ATTRIBUTE == ""
		or not isFiniteNumber(PRESENTATION.LANDING.CAMERA_IMPACT_STRENGTH)
		or PRESENTATION.LANDING.CAMERA_IMPACT_STRENGTH <= 0
		or not isFiniteNumber(PRESENTATION.LANDING.START_TOLERANCE_SECONDS)
		or PRESENTATION.LANDING.START_TOLERANCE_SECONDS < 0
		or PRESENTATION.WARNING_INTERFERENCE_PULSE_COUNT < 1
		or PRESENTATION.WARNING_INTERFERENCE_PULSE_COUNT % 1 ~= 0
		or PRESENTATION.WARNING_INTERFERENCE_PULSE_SPACING_SECONDS < 0
		or PRESENTATION.INTERFERENCE_STRENGTH <= 0
		or PRESENTATION.INTERFERENCE_STRENGTH > 1
		or PRESENTATION.INTERFERENCE_DURATION_SECONDS <= 0
		or PRESENTATION.CAMERA_IMPACT_STRENGTH <= 0
		or not isFiniteNumber(PRESENTATION.WAVE_FOCUS_SECONDS)
		or PRESENTATION.WAVE_FOCUS_SECONDS <= 0
		or not isFiniteNumber(PRESENTATION.WAVE_FOCUS_HEIGHT_STUDS)
		or PRESENTATION.WAVE_FOCUS_HEIGHT_STUDS <= 0
		or PRESENTATION.LIGHTING_SWEEP_SECONDS <= 0
		or PRESENTATION.DROP_PARTICLE_EMIT_COUNT_ATTRIBUTE_NAME == ""
		or PRESENTATION.DROP_PARTICLE_DEFAULT_EMIT_COUNT < 1
		or PRESENTATION.DROP_PARTICLE_DEFAULT_EMIT_COUNT % 1 ~= 0
		or PRESENTATION.DROP_PARTICLE_EMIT_LIMIT < 1
		or PRESENTATION.DROP_PARTICLE_EMIT_LIMIT % 1 ~= 0
		or PRESENTATION.DROP_PARTICLE_DEFAULT_EMIT_COUNT > PRESENTATION.DROP_PARTICLE_EMIT_LIMIT
		or PRESENTATION.DROP_EFFECT_LIFETIME_SECONDS <= 0
		or PRESENTATION.THEME_SOUND_NAME == ""
		or not isFiniteNumber(PRESENTATION.THEME_FADE_OUT_SECONDS)
		or PRESENTATION.THEME_FADE_OUT_SECONDS <= 0
	then
		error("[RaidPresentationController] Raid presentation configuration is invalid", 2)
	end
end

local function warnOnce(key: string, message: string)
	if warnedKeys[key] then
		return
	end
	warnedKeys[key] = true
	warn(`[RaidPresentationController] {message}`)
end

local function readStringAttribute(name: string, fallback: string): string
	local value = Workspace:GetAttribute(name)
	return if type(value) == "string" and value ~= "" then value else fallback
end

local function readNumberAttribute(name: string, fallback: number): number
	local value = Workspace:GetAttribute(name)
	return if type(value) == "number" and isFiniteNumber(value) then value else fallback
end

local function readIntegerAttribute(name: string): number
	local value = readNumberAttribute(name, 0)
	return if value >= 0 and value % 1 == 0 then value else 0
end

local function readSnapshot(): RaidSnapshot
	return {
		state = readStringAttribute(ATTRIBUTES.STATE, STATES.IDLE),
		id = readStringAttribute(ATTRIBUTES.ID, ""),
		number = readIntegerAttribute(ATTRIBUTES.NUMBER),
		wave = readIntegerAttribute(ATTRIBUTES.WAVE),
		waveCount = readIntegerAttribute(ATTRIBUTES.WAVE_COUNT),
		enemiesRemaining = readIntegerAttribute(ATTRIBUTES.ENEMIES_REMAINING),
		phaseEndsAt = readNumberAttribute(ATTRIBUTES.PHASE_ENDS_AT, 0),
		presentationId = readStringAttribute(ATTRIBUTES.PRESENTATION_ID, RAID_CONFIG.DEFAULT_PRESENTATION_ID),
	}
end

local function findSound(name: string): Sound?
	local folder = SoundService:FindFirstChild(PRESENTATION.AUDIO_FOLDER_NAME)
	if folder == nil then
		warnOnce(
			"AudioFolder",
			`Optional SoundService.{PRESENTATION.AUDIO_FOLDER_NAME} is missing; raid audio is disabled`
		)
		return nil
	end
	local instance = folder:FindFirstChild(name, true)
	if instance == nil or not instance:IsA("Sound") then
		warnOnce(`Sound:{name}`, `Optional raid sound {PRESENTATION.AUDIO_FOLDER_NAME}.{name} is missing`)
		return nil
	end
	return instance
end

local function playSound(name: string)
	local sound = findSound(name)
	if sound then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
	end
end

local function getRaidThemeSound(): Sound?
	local cached = raidThemeSound
	if cached ~= nil and cached.Parent ~= nil then
		return cached
	end

	local sound = findSound(PRESENTATION.THEME_SOUND_NAME)
	raidThemeSound = sound
	raidThemeBaselineVolume = if sound then sound.Volume else nil
	return sound
end

local function cancelRaidThemeTween()
	raidThemeRevision += 1
	local tween = raidThemeTween
	raidThemeTween = nil
	if tween then
		tween:Cancel()
	end
end

local function restoreRaidThemeVolume(sound: Sound)
	local baseline = raidThemeBaselineVolume
	if baseline ~= nil then
		sound.Volume = baseline
	end
end

local function resetRaidTheme()
	cancelRaidThemeTween()
	local sound = getRaidThemeSound()
	if sound then
		sound:Stop()
		sound.TimePosition = 0
		restoreRaidThemeVolume(sound)
	end
	raidThemeRaidId = nil
end

local function startRaidTheme(raidId: string, forceRestart: boolean)
	local sound = getRaidThemeSound()
	if sound == nil then
		return
	end

	local shouldRestart = forceRestart or raidThemeRaidId ~= raidId or not sound.IsPlaying
	cancelRaidThemeTween()
	restoreRaidThemeVolume(sound)
	sound.Looped = true
	if shouldRestart then
		sound:Stop()
		sound.TimePosition = 0
		sound:Play()
	end
	raidThemeRaidId = raidId
end

local function fadeOutRaidTheme()
	local sound = getRaidThemeSound()
	if sound == nil then
		raidThemeRaidId = nil
		return
	end
	if not sound.IsPlaying then
		cancelRaidThemeTween()
		sound.TimePosition = 0
		restoreRaidThemeVolume(sound)
		raidThemeRaidId = nil
		return
	end

	cancelRaidThemeTween()
	raidThemeRevision += 1
	local revision = raidThemeRevision
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(PRESENTATION.THEME_FADE_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Volume = 0 }
	)
	raidThemeTween = tween
	tween.Completed:Once(function(playbackState: Enum.PlaybackState)
		if
			playbackState ~= Enum.PlaybackState.Completed
			or revision ~= raidThemeRevision
			or raidThemeTween ~= tween
			or raidThemeSound ~= sound
		then
			return
		end
		raidThemeTween = nil
		sound:Stop()
		sound.TimePosition = 0
		restoreRaidThemeVolume(sound)
		raidThemeRaidId = nil
	end)
	tween:Play()
end

local function isRaidInProgress(state: string): boolean
	return state == STATES.CINEMATIC
		or state == STATES.WARNING
		or state == STATES.DROPPING
		or state == STATES.ACTIVE
		or state == STATES.INTERMISSION
end

local function handleWaveFocus(data: { sourceId: string, focus: boolean, target: Vector3 })
	if
		Workspace:GetAttribute("RunState") ~= "Active"
		or string.find(data.sourceId, PRESENTATION.RAID_SOURCE_PREFIX, 1, true) ~= 1
	then
		return
	end
	if not heardRaidWaveSources[data.sourceId] then
		heardRaidWaveSources[data.sourceId] = true
		playSound(PRESENTATION.INCOMING_SOUND_NAME)
	end
	if not data.focus or focusedWaveSources[data.sourceId] then
		return
	end
	focusedWaveSources[data.sourceId] = true
	CameraModeController.TryFocusMoment(`RaidWaveArrival/{data.sourceId}`, data.target, PRESENTATION.WAVE_FOCUS_SECONDS)
end

local function stopPresentationSounds()
	for _, name in
		{
			PRESENTATION.WARNING_SOUND_NAME,
			PRESENTATION.DROP_SOUND_NAME,
			PRESENTATION.INCOMING_SOUND_NAME,
			PRESENTATION.CLEARED_SOUND_NAME,
		}
	do
		local sound = findSound(name)
		if sound and sound.IsPlaying then
			sound:Stop()
		end
	end
end

local function stopWarningSounds()
	local sound = findSound(PRESENTATION.WARNING_SOUND_NAME)
	if sound and sound.IsPlaying then
		sound:Stop()
	end
end

local function bindLighting()
	local grade = Lighting:FindFirstChild(PRESENTATION.COLOR_CORRECTION_NAME)
	if grade and grade:IsA("ColorCorrectionEffect") then
		if gradeBaseline == nil or gradeBaseline.instance ~= grade then
			gradeBaseline = {
				instance = grade,
				enabled = grade.Enabled,
				tintColor = grade.TintColor,
				brightness = grade.Brightness,
				contrast = grade.Contrast,
				saturation = grade.Saturation,
			}
		end
	else
		warnOnce("RaidGrade", `Optional Lighting.{PRESENTATION.COLOR_CORRECTION_NAME} ColorCorrectionEffect is missing`)
	end
	local bloom = Lighting:FindFirstChild(PRESENTATION.BLOOM_NAME)
	if bloom and bloom:IsA("BloomEffect") then
		if bloomBaseline == nil or bloomBaseline.instance ~= bloom then
			bloomBaseline = {
				instance = bloom,
				enabled = GraphicsQuality.GetEnabled(bloom) == true,
				intensity = bloom.Intensity,
				size = bloom.Size,
				threshold = bloom.Threshold,
			}
		end
	else
		warnOnce("RaidBloom", `Optional Lighting.{PRESENTATION.BLOOM_NAME} BloomEffect is missing`)
	end
end

local function cancelLightingTweens()
	for _, tween in lightingTweens do
		tween:Cancel()
	end
	table.clear(lightingTweens)
end

local function restoreLighting()
	cancelLightingTweens()
	local grade = gradeBaseline
	if grade and grade.instance.Parent then
		grade.instance.Enabled = grade.enabled
		grade.instance.TintColor = grade.tintColor
		grade.instance.Brightness = grade.brightness
		grade.instance.Contrast = grade.contrast
		grade.instance.Saturation = grade.saturation
	end
	local bloom = bloomBaseline
	if bloom and bloom.instance.Parent then
		GraphicsQuality.SetEnabled(bloom.instance, bloom.enabled)
		bloom.instance.Intensity = bloom.intensity
		bloom.instance.Size = bloom.size
		bloom.instance.Threshold = bloom.threshold
	end
end

local function sweepLighting()
	bindLighting()
	lightingRevision += 1
	local revision = lightingRevision
	restoreLighting()
	if localPlayer:GetAttribute("ReducedHudMotion") == true then
		return
	end
	local halfDuration = PRESENTATION.LIGHTING_SWEEP_SECONDS / 2
	local tweenInfo = TweenInfo.new(halfDuration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local grade = gradeBaseline
	if grade and grade.instance.Parent then
		grade.instance.Enabled = true
		local tween = TweenService:Create(grade.instance, tweenInfo, {
			TintColor = PRESENTATION.RAID_GRADE_TINT_COLOR,
			Brightness = PRESENTATION.RAID_GRADE_BRIGHTNESS,
			Contrast = PRESENTATION.RAID_GRADE_CONTRAST,
			Saturation = PRESENTATION.RAID_GRADE_SATURATION,
		})
		table.insert(lightingTweens, tween)
		tween:Play()
	end
	local bloom = bloomBaseline
	if bloom and bloom.instance.Parent then
		GraphicsQuality.SetEnabled(bloom.instance, true)
		local tween = TweenService:Create(bloom.instance, tweenInfo, {
			Intensity = PRESENTATION.RAID_BLOOM_INTENSITY,
			Size = PRESENTATION.RAID_BLOOM_SIZE,
			Threshold = PRESENTATION.RAID_BLOOM_THRESHOLD,
		})
		table.insert(lightingTweens, tween)
		tween:Play()
	end

	task.delay(halfDuration, function()
		if revision ~= lightingRevision then
			return
		end
		cancelLightingTweens()
		if grade and grade.instance.Parent then
			local tween = TweenService:Create(grade.instance, tweenInfo, {
				TintColor = grade.tintColor,
				Brightness = grade.brightness,
				Contrast = grade.contrast,
				Saturation = grade.saturation,
			})
			table.insert(lightingTweens, tween)
			tween:Play()
		end
		if bloom and bloom.instance.Parent then
			local tween = TweenService:Create(bloom.instance, tweenInfo, {
				Intensity = bloom.intensity,
				Size = bloom.size,
				Threshold = bloom.threshold,
			})
			table.insert(lightingTweens, tween)
			tween:Play()
		end
	end)
	task.delay(PRESENTATION.LIGHTING_SWEEP_SECONDS, function()
		if revision == lightingRevision then
			restoreLighting()
		end
	end)
end

local function findAssetsFolder(): Instance?
	local folder = ReplicatedStorage:FindFirstChild(PRESENTATION.ASSETS_FOLDER_NAME, true)
	if folder == nil then
		warnOnce(
			"AssetsFolder",
			`Optional ReplicatedStorage.{PRESENTATION.ASSETS_FOLDER_NAME} is missing; raid drop FX is disabled`
		)
	end
	return folder
end

local function findNamedDescendant(root: Instance, name: string): Instance?
	local direct = root:FindFirstChild(name)
	if direct then
		return direct
	end
	for _, descendant in root:GetDescendants() do
		if descendant.Name == name then
			return descendant
		end
	end
	return nil
end

local function findDropFxTemplate(assets: Instance, presentationId: string): Instance?
	local variant = assets:FindFirstChild(presentationId)
	local template = if variant then findNamedDescendant(variant, PRESENTATION.DROP_FX_NAME) else nil
	if template == nil then
		template = findNamedDescendant(assets, PRESENTATION.DROP_FX_NAME)
	end
	if template == nil or not template.Archivable then
		warnOnce(
			"DropFx",
			`Optional {PRESENTATION.ASSETS_FOLDER_NAME}.{PRESENTATION.DROP_FX_NAME} is missing or not Archivable`
		)
		return nil
	end
	return template
end

local function trackDropRoot(root: Instance)
	activeDropRoots[root] = true
	root.Destroying:Once(function()
		activeDropRoots[root] = nil
	end)
end

local function destroyTrackedDropRoots()
	local handles: { VFXEmit.Handle } = {}
	for handle in activeLandingHandles do
		table.insert(handles, handle)
	end
	table.clear(activeLandingHandles)
	for _, handle in handles do
		handle:stop()
	end
	local roots: { Instance } = {}
	for root in activeDropRoots do
		table.insert(roots, root)
	end
	table.clear(activeDropRoots)
	for _, root in roots do
		if root.Parent then
			pcall(function()
				root:Destroy()
			end)
		end
	end
end

local function handleRunStateChanged()
	local runState = Workspace:GetAttribute("RunState")
	if runState == "Active" and previousRunState ~= "Active" then
		table.clear(focusedWaveSources)
		table.clear(heardRaidWaveSources)
	elseif runState == "Won" or runState == "Lost" then
		dropEpoch += 1
		destroyTrackedDropRoots()
	end
	previousRunState = runState
end

local function createDropAnchor(position: Vector3, name: string, parent: Instance): (Part, Attachment)
	local anchor = Instance.new("Part")
	anchor.Name = name
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = parent
	local attachment = Instance.new("Attachment")
	attachment.Parent = anchor
	return anchor, attachment
end

local function normalizeUnboundFx(root: Instance, anchor: BasePart, attachment: Attachment)
	for _, instance in root:GetDescendants() do
		local parent = instance.Parent
		if
			instance:IsA("Attachment")
			and parent ~= nil
			and not parent:IsA("BasePart")
			and not parent:IsA("Attachment")
		then
			instance.Parent = anchor
		elseif
			instance:IsA("ParticleEmitter")
			and parent ~= nil
			and not parent:IsA("BasePart")
			and not parent:IsA("Attachment")
		then
			instance.Parent = attachment
		elseif
			instance:IsA("Sound")
			and parent ~= nil
			and not parent:IsA("BasePart")
			and not parent:IsA("Attachment")
		then
			instance.Parent = attachment
		end
	end
end

local function configureLocalFx(root: Instance)
	local instances = root:GetDescendants()
	table.insert(instances, root)
	for _, instance in instances do
		if instance:IsA("BaseScript") then
			instance:Destroy()
		elseif instance:IsA("BasePart") then
			instance.Anchored = true
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
		elseif instance:IsA("ParticleEmitter") then
			instance.Enabled = false
			local emitCount = instance:GetAttribute(PRESENTATION.DROP_PARTICLE_EMIT_COUNT_ATTRIBUTE_NAME)
			local requestedCount = if type(emitCount) == "number"
					and emitCount >= 0
					and emitCount % 1 == 0
				then emitCount
				else PRESENTATION.DROP_PARTICLE_DEFAULT_EMIT_COUNT
			local boundedCount = math.min(requestedCount, PRESENTATION.DROP_PARTICLE_EMIT_LIMIT)
			if boundedCount > 0 then
				instance:Emit(GraphicsQuality.ScaleParticleCount(boundedCount))
			end
		elseif instance:IsA("Sound") then
			instance:Play()
		end
	end
end

local function playDropFx(position: Vector3, presentationId: string)
	local assets = findAssetsFolder()
	if assets == nil then
		return
	end
	local template = findDropFxTemplate(assets, presentationId)
	if template == nil then
		return
	end
	local cloned: Instance? = nil
	local succeeded = pcall(function()
		cloned = template:Clone()
	end)
	if not succeeded or cloned == nil then
		warnOnce("DropFxClone", `Optional raid drop FX {template:GetFullName()} could not be cloned`)
		return
	end

	local effect = cloned :: Instance
	local cleanupRoot = effect
	if effect:IsA("Model") then
		effect.Parent = Workspace
		effect:PivotTo(CFrame.new(position))
		local anchor, attachment = createDropAnchor(position, PRESENTATION.DROP_FX_NAME, effect)
		normalizeUnboundFx(effect, anchor, attachment)
	elseif effect:IsA("BasePart") then
		effect.CFrame = CFrame.new(position)
		effect.Parent = Workspace
	elseif effect:IsA("Attachment") or effect:IsA("ParticleEmitter") or effect:IsA("Sound") then
		local anchor, attachment = createDropAnchor(position, PRESENTATION.DROP_FX_NAME, Workspace)
		if effect:IsA("Attachment") then
			effect.Parent = anchor
		elseif effect:IsA("ParticleEmitter") then
			effect.Parent = attachment
		else
			(effect :: Sound).Parent = attachment
		end
		cleanupRoot = anchor
	elseif effect:IsA("Folder") then
		local container = Instance.new("Model")
		container.Name = PRESENTATION.DROP_FX_NAME
		for _, child in effect:GetChildren() do
			child.Parent = container
		end
		effect:Destroy()
		container.Parent = Workspace
		if container:FindFirstChildWhichIsA("BasePart", true) then
			container:PivotTo(CFrame.new(position))
		end
		local anchor, attachment = createDropAnchor(position, PRESENTATION.DROP_FX_NAME, container)
		normalizeUnboundFx(container, anchor, attachment)
		cleanupRoot = container
	else
		effect:Destroy()
		warnOnce(
			"DropFxType",
			`Optional raid drop FX must be a Folder, Model, BasePart, Attachment, ParticleEmitter, or Sound`
		)
		return
	end
	configureLocalFx(cleanupRoot)
	trackDropRoot(cleanupRoot)
	Debris:AddItem(cleanupRoot, PRESENTATION.DROP_EFFECT_LIFETIME_SECONDS)
end

local function playSpatialDropSound(position: Vector3)
	local source = findSound(PRESENTATION.DROP_SOUND_NAME)
	if source == nil then
		return
	end
	local anchor, attachment = createDropAnchor(position, PRESENTATION.DROP_SOUND_NAME, Workspace)
	local clonedSound: Instance? = nil
	local succeeded = pcall(function()
		clonedSound = source:Clone()
	end)
	if not succeeded or clonedSound == nil or not clonedSound:IsA("Sound") then
		if clonedSound then
			clonedSound:Destroy()
		end
		anchor:Destroy()
		warnOnce("DropSoundClone", `Optional raid sound {source:GetFullName()} could not be cloned`)
		return
	end
	clonedSound.Parent = attachment
	clonedSound:Play()
	trackDropRoot(anchor)
	Debris:AddItem(anchor, PRESENTATION.DROP_EFFECT_LIFETIME_SECONDS)
end

local function pulseInterference(strengthMultiplier: number)
	HelmetPostProcessingController.PulseInterference(
		PRESENTATION.INTERFERENCE_STRENGTH * math.clamp(strengthMultiplier, 0, 1),
		PRESENTATION.INTERFERENCE_DURATION_SECONDS
	)
end

local function startWarningSounds()
	playSound(PRESENTATION.WARNING_SOUND_NAME)
end

local function startWarningPulses(epoch: number)
	startWarningSounds()
	task.spawn(function()
		for pulseIndex = 1, PRESENTATION.WARNING_INTERFERENCE_PULSE_COUNT do
			if epoch ~= presentationEpoch then
				return
			end
			pulseInterference(1)
			if pulseIndex < PRESENTATION.WARNING_INTERFERENCE_PULSE_COUNT then
				task.wait(PRESENTATION.WARNING_INTERFERENCE_PULSE_SPACING_SECONDS)
			end
		end
	end)
end

local function handleTransition(snapshot: RaidSnapshot)
	presentationEpoch += 1
	local epoch = presentationEpoch
	if isRaidInProgress(snapshot.state) then
		local enteredRaid = lastState == nil or not isRaidInProgress(lastState) or snapshot.id ~= lastRaidId
		startRaidTheme(snapshot.id, enteredRaid)
	elseif snapshot.state == STATES.CLEARED or snapshot.state == STATES.ABORTED then
		fadeOutRaidTheme()
	elseif snapshot.state == STATES.IDLE then
		if lastState == nil then
			resetRaidTheme()
		elseif lastState ~= STATES.CLEARED and lastState ~= STATES.ABORTED then
			fadeOutRaidTheme()
		end
	end
	if
		(lastState == STATES.WARNING or lastState == STATES.CINEMATIC)
		and snapshot.state ~= STATES.WARNING
		and snapshot.state ~= STATES.CINEMATIC
	then
		stopWarningSounds()
	end
	if snapshot.state == STATES.IDLE then
		dropEpoch += 1
		HelmetPostProcessingController.ClearRaidInterference()
		lightingRevision += 1
		restoreLighting()
		destroyTrackedDropRoots()
		stopPresentationSounds()
	elseif snapshot.state == STATES.WARNING then
		startWarningPulses(epoch)
	elseif snapshot.state == STATES.CINEMATIC then
		startWarningSounds()
	elseif snapshot.state == STATES.DROPPING then
		sweepLighting()
	elseif snapshot.state == STATES.ACTIVE or snapshot.state == STATES.INTERMISSION then
		HelmetPostProcessingController.ClearRaidInterference()
		lightingRevision += 1
		restoreLighting()
	elseif snapshot.state == STATES.CLEARED then
		dropEpoch += 1
		HelmetPostProcessingController.ClearRaidInterference()
		lightingRevision += 1
		restoreLighting()
		destroyTrackedDropRoots()
		stopPresentationSounds()
		playSound(PRESENTATION.CLEARED_SOUND_NAME)
	elseif snapshot.state == STATES.ABORTED then
		dropEpoch += 1
		HelmetPostProcessingController.ClearRaidInterference()
		lightingRevision += 1
		restoreLighting()
		destroyTrackedDropRoots()
		stopPresentationSounds()
	end
end

local function reconcilePresentation()
	local revision = readNumberAttribute(ATTRIBUTES.PRESENTATION_REVISION, 0)
	if revision < lastPresentationRevision then
		return
	end
	local snapshot = readSnapshot()
	currentSnapshot = snapshot
	local transitioned = snapshot.state ~= lastState
		or snapshot.id ~= lastRaidId
		or ((snapshot.state == STATES.DROPPING or snapshot.state == STATES.ACTIVE) and snapshot.wave ~= lastWave)
	if transitioned then
		handleTransition(snapshot)
	end
	lastState = snapshot.state
	lastRaidId = snapshot.id
	lastWave = snapshot.wave
	lastPresentationRevision = revision
end

local function triggerDrop(position: Vector3, intensity: number, presentationId: string, landing: boolean?)
	if not landing then
		playDropFx(position, presentationId)
	end
	playSpatialDropSound(position)
	CameraModeController.AddCombatImpact(
		if landing then PRESENTATION.LANDING.CAMERA_IMPACT_STRENGTH else PRESENTATION.CAMERA_IMPACT_STRENGTH * intensity
	)
	pulseInterference(intensity)
	sweepLighting()
end

local function findLandingTemplate(): (Model?, number?)
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local vfx = if assets then assets:FindFirstChild("VFX") else nil
	local candidate = if vfx then vfx:FindFirstChild(PRESENTATION.LANDING.TEMPLATE_NAME) else nil
	if candidate == nil or not candidate:IsA("Model") or not candidate.Archivable then
		warnOnce(
			"LandingTemplate",
			`Missing optional Archivable Model ReplicatedStorage.Shared.Assets.VFX.{PRESENTATION.LANDING.TEMPLATE_NAME}; using ordinary raid drop FX`
		)
		return nil, nil
	end
	local impactTime = candidate:GetAttribute(PRESENTATION.LANDING.IMPACT_TIME_ATTRIBUTE)
	if type(impactTime) ~= "number" or not isFiniteNumber(impactTime) or impactTime <= 0 then
		warnOnce(
			"LandingImpactTime",
			`{candidate:GetFullName()} needs a finite positive {PRESENTATION.LANDING.IMPACT_TIME_ATTRIBUTE} attribute; using ordinary raid drop FX`
		)
		return nil, nil
	end
	return candidate, impactTime
end

local function reconcileDrop()
	local revision = readNumberAttribute(ATTRIBUTES.DROP_REVISION, 0)
	if revision <= lastDropRevision then
		return
	end
	lastDropRevision = revision
	local positionValue = Workspace:GetAttribute(ATTRIBUTES.DROP_POSITION)
	local dropAt = readNumberAttribute(ATTRIBUTES.DROP_AT, 0)
	local intensity = math.clamp(readNumberAttribute(ATTRIBUTES.DROP_INTENSITY, RAID_CONFIG.DROP_INTENSITY), 0, 1)
	if typeof(positionValue) ~= "Vector3" or dropAt <= 0 or intensity <= 0 then
		return
	end
	local lateness = Workspace:GetServerTimeNow() - dropAt
	if lateness > RAID_CONFIG.STATE_POLL_INTERVAL_SECONDS then
		return
	end
	local epoch = dropEpoch
	local snapshot = currentSnapshot or readSnapshot()
	local scheduledRaidId = snapshot.id
	local scheduledWave = snapshot.wave
	local position = positionValue :: Vector3
	local function isDropCurrent(): boolean
		local activeSnapshot = currentSnapshot
		local runState = Workspace:GetAttribute("RunState")
		return epoch == dropEpoch
			and runState ~= "Won"
			and runState ~= "Lost"
			and activeSnapshot ~= nil
			and activeSnapshot.id == scheduledRaidId
			and activeSnapshot.wave == scheduledWave
			and (activeSnapshot.state == STATES.DROPPING or activeSnapshot.state == STATES.ACTIVE)
	end
	local landingStarted = false
	local kind = Workspace:GetAttribute(ATTRIBUTES.DROP_KIND)
	local facingValue = Workspace:GetAttribute(ATTRIBUTES.DROP_FACING)
	if kind == RAID_CONFIG.LANDING.KIND_LANDING then
		local template, impactTime = findLandingTemplate()
		if not RaidLandingRules.IsValidFacing(facingValue) then
			warnOnce(
				"LandingFacing",
				"Raid landing facing must be a finite flat unit Vector3; using ordinary raid drop FX"
			)
		elseif template ~= nil and impactTime ~= nil then
			local delay = RaidLandingRules.GetStartDelay(
				Workspace:GetServerTimeNow(),
				dropAt,
				impactTime,
				PRESENTATION.LANDING.START_TOLERANCE_SECONDS
			)
			if delay ~= nil then
				local facing = facingValue :: Vector3
				task.delay(delay, function()
					if not isDropCurrent() then
						return
					end
					-- A stalled scheduler must also fall back instead of starting a partial landing late.
					if
						RaidLandingRules.GetStartDelay(
							Workspace:GetServerTimeNow(),
							dropAt,
							impactTime,
							PRESENTATION.LANDING.START_TOLERANCE_SECONDS
						) == nil
					then
						return
					end
					local playedHandle: VFXEmit.Handle? = nil
					local succeeded, playError = pcall(function()
						playedHandle = VFXEmit.play(template, CFrame.lookAt(position, position + facing), {
							onDone = function()
								if playedHandle ~= nil then
									activeLandingHandles[playedHandle] = nil
								end
							end,
						})
					end)
					local handle = playedHandle
					if succeeded and handle ~= nil then
						landingStarted = true
						if not handle.finished then
							activeLandingHandles[handle] = true
						end
					else
						warnOnce("LandingPlay", `Raid landing could not play; using ordinary raid drop FX: {playError}`)
					end
				end)
			end
		end
	elseif kind ~= RAID_CONFIG.LANDING.KIND_GROUP then
		warnOnce("DropKind", "Raid drop kind must be Landing or Group; using ordinary raid drop FX")
	end
	task.delay(math.max(0, -lateness), function()
		if isDropCurrent() then
			triggerDrop(position, intensity, snapshot.presentationId, landingStarted)
		end
	end)
end

function RaidPresentationController.Init()
	validateConfig()
	previousRunState = Workspace:GetAttribute("RunState")
	bindLighting()
	local assets = findAssetsFolder()
	if assets then
		findDropFxTemplate(assets, RAID_CONFIG.DEFAULT_PRESENTATION_ID)
	end
	for _, soundName in
		{
			PRESENTATION.WARNING_SOUND_NAME,
			PRESENTATION.DROP_SOUND_NAME,
			PRESENTATION.INCOMING_SOUND_NAME,
			PRESENTATION.CLEARED_SOUND_NAME,
		}
	do
		findSound(soundName)
	end
	getRaidThemeSound()
	reconcilePresentation()
	reconcileDrop()

	Workspace:GetAttributeChangedSignal(ATTRIBUTES.PRESENTATION_REVISION):Connect(reconcilePresentation)
	Workspace:GetAttributeChangedSignal(ATTRIBUTES.DROP_REVISION):Connect(reconcileDrop)
	Workspace:GetAttributeChangedSignal("RunState"):Connect(handleRunStateChanged)
	Network.Packets.RaidWaveFocus.listen(handleWaveFocus)
end

return RaidPresentationController

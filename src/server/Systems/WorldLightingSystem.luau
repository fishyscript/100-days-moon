--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local CONFIG = GameConfig.WORLD_LIGHTING

type LightingProfile = {
	ambient: Color3,
	brightness: number,
	clockTime: number,
	colorShiftBottom: Color3,
	colorShiftTop: Color3,
	environmentDiffuseScale: number,
	environmentSpecularScale: number,
	exposureCompensation: number,
	fogColor: Color3,
	fogEnd: number,
	fogStart: number,
	globalShadows: boolean,
	outdoorAmbient: Color3,
	shadowSoftness: number,
}

type AtmosphereProfile = {
	color: Color3,
	decay: Color3,
	density: number,
	glare: number,
	haze: number,
	offset: number,
}

type ColorCorrectionProfile = {
	brightness: number,
	contrast: number,
	enabled: boolean,
	saturation: number,
	tintColor: Color3,
}

type BloomProfile = {
	enabled: boolean,
	intensity: number,
	size: number,
	threshold: number,
}

type BlurProfile = {
	enabled: boolean,
	size: number,
}

type DepthOfFieldProfile = {
	enabled: boolean,
	farIntensity: number,
	focusDistance: number,
	inFocusRadius: number,
	nearIntensity: number,
}

type SunRaysProfile = {
	enabled: boolean,
	intensity: number,
	spread: number,
}

type LightingState = {
	ambient: Color3,
	brightness: number,
	clockTime: number,
	colorShiftBottom: Color3,
	colorShiftTop: Color3,
	environmentDiffuseScale: number,
	environmentSpecularScale: number,
	exposureCompensation: number,
	fogColor: Color3,
	fogEnd: number,
	fogStart: number,
	globalShadows: boolean,
	outdoorAmbient: Color3,
	shadowSoftness: number,
}

type AtmosphereState = {
	instance: Atmosphere,
	color: Color3,
	decay: Color3,
	density: number,
	glare: number,
	haze: number,
	offset: number,
}

type ColorCorrectionState = {
	instance: ColorCorrectionEffect,
	brightness: number,
	contrast: number,
	enabled: boolean,
	saturation: number,
	tintColor: Color3,
}

type BloomState = {
	instance: BloomEffect,
	enabled: boolean,
	intensity: number,
	size: number,
	threshold: number,
}

type BlurState = {
	instance: BlurEffect,
	enabled: boolean,
	size: number,
}

type DepthOfFieldState = {
	instance: DepthOfFieldEffect,
	enabled: boolean,
	farIntensity: number,
	focusDistance: number,
	inFocusRadius: number,
	nearIntensity: number,
}

type SunRaysState = {
	instance: SunRaysEffect,
	enabled: boolean,
	intensity: number,
	spread: number,
}

type SceneSnapshot = {
	lighting: LightingState,
	atmospheres: { AtmosphereState },
	colorCorrections: { ColorCorrectionState },
	blooms: { BloomState },
	blurs: { BlurState },
	depthOfFields: { DepthOfFieldState },
	sunRays: { SunRaysState },
}

local WorldLightingSystem = {
	Priority = CONFIG.SYSTEM_PRIORITY,
}

local gameMap: Instance? = nil
local authoredSnapshot: SceneSnapshot? = nil
local normalSnapshot: SceneSnapshot? = nil
local currentMode = CONFIG.MODES.NORMAL
local initialized = false
local ownedInstances: { Instance } = {}
local connections: { RBXScriptConnection } = {}

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function validateLightingProfile(label: string, profile: LightingProfile)
	if
		not isFinite(profile.brightness)
		or profile.brightness ~= CONFIG.LOCKED_BRIGHTNESS
		or not isFinite(profile.clockTime)
		or profile.clockTime < 0
		or profile.clockTime > 24
		or not isFinite(profile.environmentDiffuseScale)
		or profile.environmentDiffuseScale < 0
		or profile.environmentDiffuseScale > 1
		or not isFinite(profile.environmentSpecularScale)
		or profile.environmentSpecularScale < 0
		or profile.environmentSpecularScale > 1
		or not isFinite(profile.exposureCompensation)
		or not isFinite(profile.fogStart)
		or not isFinite(profile.fogEnd)
		or profile.fogEnd <= profile.fogStart
		or not isFinite(profile.shadowSoftness)
		or profile.shadowSoftness < 0
		or profile.shadowSoftness > 1
	then
		error(`[WorldLightingSystem] Invalid {label} lighting profile`, 2)
	end
end

local function expectNonemptyString(value: any, label: string, seen: { [string]: boolean }?)
	if type(value) ~= "string" or value == "" then
		error(`[WorldLightingSystem] {label} must not be empty`, 2)
	end
	if seen ~= nil then
		if seen[value] then
			error(`[WorldLightingSystem] {label} duplicates {value}`, 2)
		end
		seen[value] = true
	end
end

local function validatePostProcessingProfiles()
	local colorCorrection: ColorCorrectionProfile = CONFIG.PROFILES.NORMAL.colorCorrection
	if
		type(colorCorrection.enabled) ~= "boolean"
		or not isFinite(colorCorrection.brightness)
		or not isFinite(colorCorrection.contrast)
		or not isFinite(colorCorrection.saturation)
	then
		error("[WorldLightingSystem] Invalid normal color-correction profile", 2)
	end

	local bloom: BloomProfile = CONFIG.PROFILES.NORMAL.bloom
	if
		type(bloom.enabled) ~= "boolean"
		or not isFinite(bloom.intensity)
		or bloom.intensity < 0
		or not isFinite(bloom.size)
		or bloom.size < 0
		or not isFinite(bloom.threshold)
	then
		error("[WorldLightingSystem] Invalid normal Bloom profile", 2)
	end

	local blur: BlurProfile = CONFIG.PROFILES.NORMAL.blur
	if type(blur.enabled) ~= "boolean" or not isFinite(blur.size) or blur.size < 0 then
		error("[WorldLightingSystem] Invalid normal Blur profile", 2)
	end

	local depthOfField: DepthOfFieldProfile = CONFIG.PROFILES.NORMAL.depthOfField
	if
		type(depthOfField.enabled) ~= "boolean"
		or not isFinite(depthOfField.farIntensity)
		or depthOfField.farIntensity < 0
		or depthOfField.farIntensity > 1
		or not isFinite(depthOfField.focusDistance)
		or depthOfField.focusDistance < 0
		or not isFinite(depthOfField.inFocusRadius)
		or depthOfField.inFocusRadius < 0
		or not isFinite(depthOfField.nearIntensity)
		or depthOfField.nearIntensity < 0
		or depthOfField.nearIntensity > 1
	then
		error("[WorldLightingSystem] Invalid normal depth-of-field profile", 2)
	end

	local sunRays: SunRaysProfile = CONFIG.PROFILES.NORMAL.sunRays
	if
		type(sunRays.enabled) ~= "boolean"
		or not isFinite(sunRays.intensity)
		or sunRays.intensity < 0
		or not isFinite(sunRays.spread)
		or sunRays.spread < 0
		or sunRays.spread > 1
	then
		error("[WorldLightingSystem] Invalid normal sun-rays profile", 2)
	end
end

local function validateConfig()
	expectNonemptyString(CONFIG.GAME_MAP_NAME, "GAME_MAP_NAME")
	expectNonemptyString(CONFIG.OWNED_ATTRIBUTE_NAME, "OWNED_ATTRIBUTE_NAME")
	expectNonemptyString(CONFIG.ATTRIBUTES.DIAGNOSTICS_ENABLED, "ATTRIBUTES.DIAGNOSTICS_ENABLED")
	expectNonemptyString(CONFIG.ATTRIBUTES.DIAGNOSTIC_MODE, "ATTRIBUTES.DIAGNOSTIC_MODE")
	if not isFinite(CONFIG.GAME_MAP_WAIT_SECONDS) or CONFIG.GAME_MAP_WAIT_SECONDS <= 0 then
		error("[WorldLightingSystem] GAME_MAP_WAIT_SECONDS must be positive", 2)
	end
	if not isFinite(CONFIG.LOCKED_BRIGHTNESS) or CONFIG.LOCKED_BRIGHTNESS ~= 0 then
		error("[WorldLightingSystem] LOCKED_BRIGHTNESS must remain 0", 2)
	end

	local modeNames: { [string]: boolean } = {}
	for modeName, modeValue in CONFIG.MODES do
		if type(modeValue) ~= "string" or modeValue == "" or modeNames[modeValue] then
			error(`[WorldLightingSystem] Invalid or duplicate mode {modeName}`, 2)
		end
		modeNames[modeValue] = true
	end
	local effectNames: { [string]: boolean } = {}
	for effectKey, effectName in CONFIG.EFFECT_NAMES do
		expectNonemptyString(effectName, `EFFECT_NAMES.{effectKey}`, effectNames)
	end

	validateLightingProfile("normal", CONFIG.PROFILES.NORMAL.lighting)
	validateLightingProfile("neutral terrain", CONFIG.PROFILES.NEUTRAL_TERRAIN.lighting)
	validatePostProcessingProfiles()

	local atmosphere = CONFIG.PROFILES.NORMAL.atmosphere
	if
		not isFinite(atmosphere.density)
		or atmosphere.density < 0
		or atmosphere.density > 1
		or not isFinite(atmosphere.offset)
		or atmosphere.offset < -1
		or atmosphere.offset > 1
		or not isFinite(atmosphere.haze)
		or atmosphere.haze < 0
		or not isFinite(atmosphere.glare)
		or atmosphere.glare < 0
	then
		error("[WorldLightingSystem] Invalid normal atmosphere profile", 2)
	end

	local noAtmosphere = CONFIG.NO_ATMOSPHERE
	if
		not isFinite(noAtmosphere.DENSITY)
		or noAtmosphere.DENSITY < 0
		or noAtmosphere.DENSITY > 1
		or not isFinite(noAtmosphere.GLARE)
		or noAtmosphere.GLARE < 0
		or not isFinite(noAtmosphere.HAZE)
		or noAtmosphere.HAZE < 0
		or not isFinite(noAtmosphere.LEGACY_FOG_START)
		or not isFinite(noAtmosphere.LEGACY_FOG_END)
		or noAtmosphere.LEGACY_FOG_END <= noAtmosphere.LEGACY_FOG_START
	then
		error("[WorldLightingSystem] Invalid no-atmosphere profile", 2)
	end
end

local function captureLighting(): LightingState
	return {
		ambient = Lighting.Ambient,
		brightness = Lighting.Brightness,
		clockTime = Lighting.ClockTime,
		colorShiftBottom = Lighting.ColorShift_Bottom,
		colorShiftTop = Lighting.ColorShift_Top,
		environmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
		environmentSpecularScale = Lighting.EnvironmentSpecularScale,
		exposureCompensation = Lighting.ExposureCompensation,
		fogColor = Lighting.FogColor,
		fogEnd = Lighting.FogEnd,
		fogStart = Lighting.FogStart,
		globalShadows = Lighting.GlobalShadows,
		outdoorAmbient = Lighting.OutdoorAmbient,
		shadowSoftness = Lighting.ShadowSoftness,
	}
end

local function captureScene(): SceneSnapshot
	local snapshot: SceneSnapshot = {
		lighting = captureLighting(),
		atmospheres = {},
		colorCorrections = {},
		blooms = {},
		blurs = {},
		depthOfFields = {},
		sunRays = {},
	}
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") then
			table.insert(snapshot.atmospheres, {
				instance = child,
				color = child.Color,
				decay = child.Decay,
				density = child.Density,
				glare = child.Glare,
				haze = child.Haze,
				offset = child.Offset,
			})
		elseif child:IsA("ColorCorrectionEffect") then
			table.insert(snapshot.colorCorrections, {
				instance = child,
				brightness = child.Brightness,
				contrast = child.Contrast,
				enabled = child.Enabled,
				saturation = child.Saturation,
				tintColor = child.TintColor,
			})
		elseif child:IsA("BloomEffect") then
			table.insert(snapshot.blooms, {
				instance = child,
				enabled = child.Enabled,
				intensity = child.Intensity,
				size = child.Size,
				threshold = child.Threshold,
			})
		elseif child:IsA("BlurEffect") then
			table.insert(snapshot.blurs, {
				instance = child,
				enabled = child.Enabled,
				size = child.Size,
			})
		elseif child:IsA("DepthOfFieldEffect") then
			table.insert(snapshot.depthOfFields, {
				instance = child,
				enabled = child.Enabled,
				farIntensity = child.FarIntensity,
				focusDistance = child.FocusDistance,
				inFocusRadius = child.InFocusRadius,
				nearIntensity = child.NearIntensity,
			})
		elseif child:IsA("SunRaysEffect") then
			table.insert(snapshot.sunRays, {
				instance = child,
				enabled = child.Enabled,
				intensity = child.Intensity,
				spread = child.Spread,
			})
		end
	end
	return snapshot
end

local function applyLightingProfile(profile: LightingProfile)
	Lighting.Ambient = profile.ambient
	Lighting.Brightness = CONFIG.LOCKED_BRIGHTNESS
	Lighting.ClockTime = profile.clockTime
	Lighting.ColorShift_Bottom = profile.colorShiftBottom
	Lighting.ColorShift_Top = profile.colorShiftTop
	Lighting.EnvironmentDiffuseScale = profile.environmentDiffuseScale
	Lighting.EnvironmentSpecularScale = profile.environmentSpecularScale
	Lighting.ExposureCompensation = profile.exposureCompensation
	Lighting.FogColor = profile.fogColor
	Lighting.FogEnd = profile.fogEnd
	Lighting.FogStart = profile.fogStart
	Lighting.GlobalShadows = profile.globalShadows
	Lighting.OutdoorAmbient = profile.outdoorAmbient
	Lighting.ShadowSoftness = profile.shadowSoftness
end

local function restoreScene(snapshot: SceneSnapshot)
	applyLightingProfile(snapshot.lighting)
	for _, state in snapshot.atmospheres do
		local instance = state.instance
		if instance.Parent ~= nil then
			instance.Color = state.color
			instance.Decay = state.decay
			instance.Density = state.density
			instance.Glare = state.glare
			instance.Haze = state.haze
			instance.Offset = state.offset
		end
	end
	for _, state in snapshot.colorCorrections do
		local instance = state.instance
		if instance.Parent ~= nil then
			instance.Brightness = state.brightness
			instance.Contrast = state.contrast
			instance.Enabled = state.enabled
			instance.Saturation = state.saturation
			instance.TintColor = state.tintColor
		end
	end
	for _, state in snapshot.blooms do
		local instance = state.instance
		if instance.Parent ~= nil then
			instance.Enabled = state.enabled
			instance.Intensity = state.intensity
			instance.Size = state.size
			instance.Threshold = state.threshold
		end
	end
	for _, state in snapshot.blurs do
		local instance = state.instance
		if instance.Parent ~= nil then
			instance.Enabled = state.enabled
			instance.Size = state.size
		end
	end
	for _, state in snapshot.depthOfFields do
		local instance = state.instance
		if instance.Parent ~= nil then
			instance.Enabled = state.enabled
			instance.FarIntensity = state.farIntensity
			instance.FocusDistance = state.focusDistance
			instance.InFocusRadius = state.inFocusRadius
			instance.NearIntensity = state.nearIntensity
		end
	end
	for _, state in snapshot.sunRays do
		local instance = state.instance
		if instance.Parent ~= nil then
			instance.Enabled = state.enabled
			instance.Intensity = state.intensity
			instance.Spread = state.spread
		end
	end
end

local function markOwned(instance: Instance)
	instance:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	table.insert(ownedInstances, instance)
end

local function findAtmosphere(): Atmosphere?
	local existing = Lighting:FindFirstChild(CONFIG.EFFECT_NAMES.ATMOSPHERE)
	if existing ~= nil then
		if existing:IsA("Atmosphere") then
			return existing
		end
		warn(`[WorldLightingSystem] Lighting.{CONFIG.EFFECT_NAMES.ATMOSPHERE} is not an Atmosphere`)
		return nil
	end
	local instance = Instance.new("Atmosphere")
	instance.Name = CONFIG.EFFECT_NAMES.ATMOSPHERE
	markOwned(instance)
	instance.Parent = Lighting
	return instance
end

local function findColorCorrection(): ColorCorrectionEffect?
	local existing = Lighting:FindFirstChild(CONFIG.EFFECT_NAMES.COLOR_CORRECTION)
	if existing ~= nil then
		if existing:IsA("ColorCorrectionEffect") then
			return existing
		end
		warn(`[WorldLightingSystem] Lighting.{CONFIG.EFFECT_NAMES.COLOR_CORRECTION} is not a ColorCorrectionEffect`)
		return nil
	end
	local instance = Instance.new("ColorCorrectionEffect")
	instance.Name = CONFIG.EFFECT_NAMES.COLOR_CORRECTION
	markOwned(instance)
	instance.Parent = Lighting
	return instance
end

local function findBloom(): BloomEffect?
	local existing = Lighting:FindFirstChild(CONFIG.EFFECT_NAMES.BLOOM)
	if existing ~= nil then
		if existing:IsA("BloomEffect") then
			return existing
		end
		warn(`[WorldLightingSystem] Lighting.{CONFIG.EFFECT_NAMES.BLOOM} is not a BloomEffect`)
		return nil
	end
	local instance = Instance.new("BloomEffect")
	instance.Name = CONFIG.EFFECT_NAMES.BLOOM
	markOwned(instance)
	instance.Parent = Lighting
	return instance
end

local function findBlur(): BlurEffect?
	local existing = Lighting:FindFirstChild(CONFIG.EFFECT_NAMES.BLUR)
	if existing ~= nil then
		if existing:IsA("BlurEffect") then
			return existing
		end
		warn(`[WorldLightingSystem] Lighting.{CONFIG.EFFECT_NAMES.BLUR} is not a BlurEffect`)
		return nil
	end
	local instance = Instance.new("BlurEffect")
	instance.Name = CONFIG.EFFECT_NAMES.BLUR
	markOwned(instance)
	instance.Parent = Lighting
	return instance
end

local function findDepthOfField(): DepthOfFieldEffect?
	local existing = Lighting:FindFirstChild(CONFIG.EFFECT_NAMES.DEPTH_OF_FIELD)
	if existing ~= nil then
		if existing:IsA("DepthOfFieldEffect") then
			return existing
		end
		warn(`[WorldLightingSystem] Lighting.{CONFIG.EFFECT_NAMES.DEPTH_OF_FIELD} is not a DepthOfFieldEffect`)
		return nil
	end
	local instance = Instance.new("DepthOfFieldEffect")
	instance.Name = CONFIG.EFFECT_NAMES.DEPTH_OF_FIELD
	markOwned(instance)
	instance.Parent = Lighting
	return instance
end

local function findSunRays(): SunRaysEffect?
	local existing = Lighting:FindFirstChild(CONFIG.EFFECT_NAMES.SUN_RAYS)
	if existing ~= nil then
		if existing:IsA("SunRaysEffect") then
			return existing
		end
		warn(`[WorldLightingSystem] Lighting.{CONFIG.EFFECT_NAMES.SUN_RAYS} is not a SunRaysEffect`)
		return nil
	end
	local instance = Instance.new("SunRaysEffect")
	instance.Name = CONFIG.EFFECT_NAMES.SUN_RAYS
	markOwned(instance)
	instance.Parent = Lighting
	return instance
end

local function applyAtmosphereProfile(instance: Atmosphere, profile: AtmosphereProfile)
	instance.Color = profile.color
	instance.Decay = profile.decay
	instance.Density = profile.density
	instance.Glare = profile.glare
	instance.Haze = profile.haze
	instance.Offset = profile.offset
end

local function applyColorCorrectionProfile(instance: ColorCorrectionEffect, profile: ColorCorrectionProfile)
	instance.Brightness = profile.brightness
	instance.Contrast = profile.contrast
	instance.Enabled = profile.enabled
	instance.Saturation = profile.saturation
	instance.TintColor = profile.tintColor
end

local function applyBloomProfile(instance: BloomEffect, profile: BloomProfile)
	instance.Enabled = profile.enabled
	instance.Intensity = profile.intensity
	instance.Size = profile.size
	instance.Threshold = profile.threshold
end

local function applyBlurProfile(instance: BlurEffect, profile: BlurProfile)
	instance.Enabled = profile.enabled
	instance.Size = profile.size
end

local function applyDepthOfFieldProfile(instance: DepthOfFieldEffect, profile: DepthOfFieldProfile)
	instance.Enabled = profile.enabled
	instance.FarIntensity = profile.farIntensity
	instance.FocusDistance = profile.focusDistance
	instance.InFocusRadius = profile.inFocusRadius
	instance.NearIntensity = profile.nearIntensity
end

local function applySunRaysProfile(instance: SunRaysEffect, profile: SunRaysProfile)
	instance.Enabled = profile.enabled
	instance.Intensity = profile.intensity
	instance.Spread = profile.spread
end

local function applyNormalProfile()
	local profile = CONFIG.PROFILES.NORMAL
	applyLightingProfile(profile.lighting)

	local atmosphere = findAtmosphere()
	if atmosphere ~= nil then
		applyAtmosphereProfile(atmosphere, profile.atmosphere)
	end
	local colorCorrection = findColorCorrection()
	if colorCorrection ~= nil then
		applyColorCorrectionProfile(colorCorrection, profile.colorCorrection)
	end
	local bloom = findBloom()
	if bloom ~= nil then
		applyBloomProfile(bloom, profile.bloom)
	end
	local blur = findBlur()
	if blur ~= nil then
		applyBlurProfile(blur, profile.blur)
	end
	local depthOfField = findDepthOfField()
	if depthOfField ~= nil then
		applyDepthOfFieldProfile(depthOfField, profile.depthOfField)
	end
	local sunRays = findSunRays()
	if sunRays ~= nil then
		applySunRaysProfile(sunRays, profile.sunRays)
	end
	for _, child in Lighting:GetChildren() do
		if child:IsA("SunRaysEffect") and child ~= sunRays then
			applySunRaysProfile(child, profile.sunRays)
		end
	end
end

local function disableAtmosphereAndFog()
	local noAtmosphere = CONFIG.NO_ATMOSPHERE
	Lighting.FogEnd = noAtmosphere.LEGACY_FOG_END
	Lighting.FogStart = noAtmosphere.LEGACY_FOG_START
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") then
			child.Density = noAtmosphere.DENSITY
			child.Glare = noAtmosphere.GLARE
			child.Haze = noAtmosphere.HAZE
		end
	end
end

local function disablePostProcessing()
	for _, child in Lighting:GetChildren() do
		if
			child:IsA("ColorCorrectionEffect")
			or child:IsA("BloomEffect")
			or child:IsA("BlurEffect")
			or child:IsA("DepthOfFieldEffect")
			or child:IsA("SunRaysEffect")
		then
			child.Enabled = false
		end
	end
end

local function diagnosticsAuthorized(): boolean
	return RunService:IsStudio() or CONFIG.DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO
end

local function resolveRequestedMode(): string
	local map = gameMap
	if map == nil or map:GetAttribute(CONFIG.ATTRIBUTES.DIAGNOSTICS_ENABLED) ~= true or not diagnosticsAuthorized() then
		return CONFIG.MODES.NORMAL
	end
	local requested = map:GetAttribute(CONFIG.ATTRIBUTES.DIAGNOSTIC_MODE)
	if
		requested == CONFIG.MODES.NEUTRAL_TERRAIN
		or requested == CONFIG.MODES.NO_ATMOSPHERE
		or requested == CONFIG.MODES.NO_POST_PROCESSING
	then
		return requested :: string
	end
	return CONFIG.MODES.NORMAL
end

local function applyMode(mode: string)
	if initialized and currentMode == mode then
		return
	end

	if mode == CONFIG.MODES.NORMAL then
		if normalSnapshot ~= nil then
			restoreScene(normalSnapshot)
			normalSnapshot = nil
		end
		applyNormalProfile()
	else
		if normalSnapshot == nil then
			applyNormalProfile()
			normalSnapshot = captureScene()
		else
			restoreScene(normalSnapshot)
		end

		if mode == CONFIG.MODES.NEUTRAL_TERRAIN then
			applyLightingProfile(CONFIG.PROFILES.NEUTRAL_TERRAIN.lighting)
			disableAtmosphereAndFog()
			disablePostProcessing()
		elseif mode == CONFIG.MODES.NO_ATMOSPHERE then
			disableAtmosphereAndFog()
		elseif mode == CONFIG.MODES.NO_POST_PROCESSING then
			disablePostProcessing()
		end
	end

	currentMode = mode
	initialized = true
	print(`[WorldLightingSystem] Applied {mode}`)
end

local function refreshMode()
	applyMode(resolveRequestedMode())
end

function WorldLightingSystem.GetCurrentMode(): string
	return currentMode
end

function WorldLightingSystem.RestoreAuthored()
	local snapshot = authoredSnapshot
	if snapshot ~= nil then
		restoreScene(snapshot)
	end
	for _, instance in ownedInstances do
		if instance.Parent ~= nil and instance:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) == true then
			instance:Destroy()
		end
	end
	table.clear(ownedInstances)
	normalSnapshot = nil
	currentMode = CONFIG.MODES.NORMAL
	initialized = false
end

function WorldLightingSystem.Init()
	validateConfig()
	authoredSnapshot = captureScene()
	applyNormalProfile()
	initialized = true
	currentMode = CONFIG.MODES.NORMAL

	local resolvedMap = Workspace:WaitForChild(CONFIG.GAME_MAP_NAME, CONFIG.GAME_MAP_WAIT_SECONDS)
	if resolvedMap == nil then
		error(`[WorldLightingSystem] Workspace.{CONFIG.GAME_MAP_NAME} was not found`, 2)
	end
	gameMap = resolvedMap

	table.insert(
		connections,
		resolvedMap:GetAttributeChangedSignal(CONFIG.ATTRIBUTES.DIAGNOSTICS_ENABLED):Connect(refreshMode)
	)
	table.insert(
		connections,
		resolvedMap:GetAttributeChangedSignal(CONFIG.ATTRIBUTES.DIAGNOSTIC_MODE):Connect(refreshMode)
	)
	refreshMode()
	game:BindToClose(WorldLightingSystem.RestoreAuthored)
end

return WorldLightingSystem

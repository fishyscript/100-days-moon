--!strict

-- Client mood grade layered over the server's lighting profile. It owns its effects
-- under Lighting and never writes anyone else's: MoodGrade holds steady states (low
-- and critical oxygen, low fuel inside the dome, raids, dusk, death, run end);
-- MoodGradePulse holds short pulses (dome flashes, the day-start lift, raid
-- breathing, low-fuel flicker); MoodBlur exists only in cinematic mode. Targets are
-- re-evaluated from replicated attributes at most four times a second and reached
-- with tweens. Performance Mode scales every offset down, ReducedHudMotion drops the
-- pulses, and the Studio map diagnostics that hide post-processing hide these too.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldLightingConfig = require(ReplicatedStorage.Shared.Config.WorldLightingConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local DayNightController = require(script.Parent.DayNightController)

export type FlashKind = "DomeEnter" | "DomeExit"

type Grade = AmbienceConfig.Grade
type Pulse = AmbienceConfig.Pulse
type Mix = {
	brightness: number,
	contrast: number,
	saturation: number,
	tint: Color3,
	blur: number,
}

local MOOD = AmbienceConfig.MOOD
local OPENING = GameConfig.RUN_OPENING
local RAID_STATE_ATTRIBUTE = GameConfig.RAIDS.ATTRIBUTES.STATE
local CINEMATIC_ATTRIBUTE = GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME
local WHITE = Color3.new(1, 1, 1)
local EPSILON = 1e-3

local localPlayer = Players.LocalPlayer

local MoodLightingController = {
	Priority = 70,
}

local started = false
local gradeEffect: ColorCorrectionEffect? = nil
local pulseEffect: ColorCorrectionEffect? = nil
local blurEffect: BlurEffect? = nil
local gradeTween: Tween? = nil
local pulseTween: Tween? = nil
local blurTween: Tween? = nil
local blurWanted = false
local masked = false
local gameMap: Instance? = nil
local marker: Instance? = nil
local mapConnections: { RBXScriptConnection } = {}
local markerConnections: { RBXScriptConnection } = {}
local evaluateQueued = false
local lastEvaluatedAt = -math.huge
local appliedTarget: Mix? = nil
local reapplyQueued = false
local previousDay: number? = nil
local pulseRevision = 0
local pulseBusy = false
local breathing = false
local breathRevision = 0
local flickering = false
local flickerRevision = 0
local rng = Random.new()

local function isFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function intensity(): number
	return if GraphicsQuality.IsOn() then MOOD.PERFORMANCE_INTENSITY else MOOD.CINEMATIC_INTENSITY
end

local function reducedMotion(): boolean
	return localPlayer:GetAttribute("ReducedHudMotion") == true
end

local function stepWeight(weight: number): number
	local steps = MOOD.WEIGHT_STEPS
	return math.clamp(math.floor(weight * steps + 0.5) / steps, 0, 1)
end

local function newMix(): Mix
	return { brightness = 0, contrast = 0, saturation = 0, tint = WHITE, blur = 0 }
end

local function addGrade(mix: Mix, grade: Grade, weight: number): ()
	if weight <= 0 then
		return
	end
	mix.brightness += grade.BRIGHTNESS * weight
	mix.contrast += grade.CONTRAST * weight
	mix.saturation += grade.SATURATION * weight
	local tint = WHITE:Lerp(grade.TINT, weight)
	mix.tint = Color3.new(mix.tint.R * tint.R, mix.tint.G * tint.G, mix.tint.B * tint.B)
	mix.blur = math.max(mix.blur, grade.BLUR * weight)
end

local function scaleMix(mix: Mix, scale: number): Mix
	return {
		brightness = math.clamp(mix.brightness * scale, -1, 1),
		contrast = math.clamp(mix.contrast * scale, -1, 1),
		saturation = math.clamp(mix.saturation * scale, -1, 1),
		tint = WHITE:Lerp(mix.tint, math.clamp(scale, 0, 1)),
		blur = if GraphicsQuality.IsOn() then 0 else math.max(0, mix.blur * scale),
	}
end

local function gradeMix(grade: Grade): Mix
	local mix = newMix()
	addGrade(mix, grade, 1)
	return scaleMix(mix, intensity())
end

local function sameMix(a: Mix, b: Mix): boolean
	return math.abs(a.brightness - b.brightness) < EPSILON
		and math.abs(a.contrast - b.contrast) < EPSILON
		and math.abs(a.saturation - b.saturation) < EPSILON
		and math.abs(a.tint.R - b.tint.R) < EPSILON
		and math.abs(a.tint.G - b.tint.G) < EPSILON
		and math.abs(a.tint.B - b.tint.B) < EPSILON
		and math.abs(a.blur - b.blur) < EPSILON
end

local function gradeGoal(mix: Mix): { [string]: any }
	return {
		Brightness = mix.brightness,
		Contrast = mix.contrast,
		Saturation = mix.saturation,
		TintColor = mix.tint,
	}
end

local function runActive(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
end

local function vitalsVisible(): boolean
	return runActive()
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and Workspace:GetAttribute(CINEMATIC_ATTRIBUTE) ~= true
		and RunOpeningPresentationRules.ShouldShowOperationalHud(
			Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE),
			false
		)
end

local function isRaidActive(): boolean
	return runActive() and table.find(AmbienceConfig.RAID_STATES, Workspace:GetAttribute(RAID_STATE_ATTRIBUTE)) ~= nil
end

local function isLowFuelInDome(): boolean
	local current = marker
	if
		current == nil
		or not runActive()
		or localPlayer:GetAttribute("IsAlive") ~= true
		or localPlayer:GetAttribute("IsInsideShield") ~= true
		or current:GetAttribute("IsActive") ~= true
	then
		return false
	end
	local fuel = current:GetAttribute("FuelPercent")
	return isFiniteNumber(fuel) and fuel < AmbienceConfig.GENERATOR.LOW_FUEL_PERCENT
end

-- Low oxygen ramps in from the warning ratio to the critical ratio; critical ramps
-- from there to empty.
local function oxygenWeights(): (number, number)
	if not vitalsVisible() then
		return 0, 0
	end
	local value = localPlayer:GetAttribute("Oxygen")
	local maximum = localPlayer:GetAttribute("MaxOxygen")
	if not isFiniteNumber(value) or not isFiniteNumber(maximum) or maximum <= 0 then
		return 0, 0
	end
	local ratio = math.clamp(value / maximum, 0, 1)
	local low = GameConfig.OXYGEN.LOW_WARNING_RATIO
	local critical = AmbienceConfig.OXYGEN.CRITICAL_RATIO
	local lowWeight = if ratio <= low then stepWeight((low - ratio) / math.max(low - critical, EPSILON)) else 0
	local criticalWeight = if ratio < critical then stepWeight((critical - ratio) / math.max(critical, EPSILON)) else 0
	return lowWeight, criticalWeight
end

local function duskWeight(): number
	if not runActive() or Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE) ~= OPENING.PHASES.NORMAL_RUN then
		return 0
	end
	local remaining = Workspace:GetAttribute("DayTimeRemaining")
	if not isFiniteNumber(remaining) or remaining <= 0 then
		return 0
	end
	local window = MOOD.DUSK_SECONDS
	local dayLength = Workspace:GetAttribute("DayLengthSeconds")
	if isFiniteNumber(dayLength) and dayLength > 0 then
		window = math.min(window, dayLength * MOOD.DUSK_MAX_DAY_FRACTION)
	end
	if window <= 0 or remaining >= window then
		return 0
	end
	return stepWeight((window - remaining) / window)
end

local function computeTarget(): Mix
	local mix = newMix()
	local runState = Workspace:GetAttribute("RunState")
	if runState == "Won" then
		addGrade(mix, MOOD.RUN_WON, 1)
	elseif runState == "Lost" then
		addGrade(mix, MOOD.RUN_LOST, 1)
	elseif runState == "Active" then
		if localPlayer:GetAttribute("RunParticipant") == true and localPlayer:GetAttribute("IsAlive") == false then
			addGrade(mix, MOOD.DEAD, 1)
		else
			local lowWeight, criticalWeight = oxygenWeights()
			addGrade(mix, MOOD.LOW_OXYGEN, lowWeight)
			addGrade(mix, MOOD.CRITICAL_OXYGEN, criticalWeight)
			if isLowFuelInDome() then
				addGrade(mix, MOOD.LOW_FUEL_DOME, 1)
			end
		end
		if isRaidActive() then
			addGrade(mix, MOOD.RAID, 1)
		end
		-- The dusk grade fades out as the night's grows (docs/specs/day-night.md).
		local night = stepWeight(DayNightController.GetDarkness())
		addGrade(mix, MOOD.DUSK, duskWeight() * (1 - night))
		addGrade(mix, MOOD.NIGHT, night)
	end
	return scaleMix(mix, intensity())
end

local function applyEnabled(): ()
	local grade = gradeEffect
	if grade ~= nil then
		grade.Enabled = not masked
	end
	local pulse = pulseEffect
	if pulse ~= nil then
		pulse.Enabled = not masked
	end
	local blur = blurEffect
	if blur ~= nil then
		blur.Enabled = blurWanted and not masked
	end
end

local function createColorCorrection(name: string): ColorCorrectionEffect
	local existing = Lighting:FindFirstChild(name)
	if existing ~= nil and existing:GetAttribute(MOOD.OWNED_ATTRIBUTE_NAME) == true then
		existing:Destroy()
	end
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = name
	effect:SetAttribute(MOOD.OWNED_ATTRIBUTE_NAME, true)
	effect.Enabled = not masked
	effect.Parent = Lighting
	return effect
end

local function cancelBlurTween(): ()
	local tween = blurTween
	blurTween = nil
	if tween ~= nil then
		tween:Cancel()
	end
end

-- The blur exists only in cinematic mode; Performance Mode removes it outright.
local function syncBlurExistence(): ()
	if GraphicsQuality.IsOn() then
		cancelBlurTween()
		local existing = blurEffect
		blurEffect = nil
		blurWanted = false
		if existing ~= nil then
			existing:Destroy()
		end
		return
	end
	if blurEffect == nil then
		local blur = Instance.new("BlurEffect")
		blur.Name = MOOD.BLUR_NAME
		blur.Size = 0
		blur.Enabled = false
		blur:SetAttribute(MOOD.OWNED_ATTRIBUTE_NAME, true)
		blur.Parent = Lighting
		blurEffect = blur
	end
end

local function applyBlur(size: number, instant: boolean): ()
	local blur = blurEffect
	if blur == nil then
		return
	end
	cancelBlurTween()
	if size > 0 then
		blurWanted = true
		blur.Enabled = not masked
	end
	if instant then
		blur.Size = size
		if size <= 0 then
			blurWanted = false
			blur.Enabled = false
		end
		return
	end
	local tween = TweenService:Create(
		blur,
		TweenInfo.new(MOOD.BLEND_SECONDS, MOOD.BLEND_STYLE, MOOD.BLEND_DIRECTION),
		{ Size = size }
	)
	blurTween = tween
	if size <= 0 then
		tween.Completed:Once(function(state: Enum.PlaybackState): ()
			if state == Enum.PlaybackState.Completed and blurTween == tween then
				blurWanted = false
				blur.Enabled = false
			end
		end)
	end
	tween:Play()
end

local function applyGrade(target: Mix, instant: boolean): ()
	local effect = gradeEffect
	if effect == nil then
		return
	end
	local previous = gradeTween
	gradeTween = nil
	if previous ~= nil then
		previous:Cancel()
	end
	if instant then
		effect.Brightness = target.brightness
		effect.Contrast = target.contrast
		effect.Saturation = target.saturation
		effect.TintColor = target.tint
	else
		local tween = TweenService:Create(
			effect,
			TweenInfo.new(MOOD.BLEND_SECONDS, MOOD.BLEND_STYLE, MOOD.BLEND_DIRECTION),
			gradeGoal(target)
		)
		gradeTween = tween
		tween:Play()
	end
	applyBlur(target.blur, instant)
end

local function tweenPulse(target: Mix, seconds: number, style: Enum.EasingStyle, direction: Enum.EasingDirection): ()
	local effect = pulseEffect
	if effect == nil then
		return
	end
	local previous = pulseTween
	if previous ~= nil then
		previous:Cancel()
	end
	local tween = TweenService:Create(effect, TweenInfo.new(seconds, style, direction), gradeGoal(target))
	pulseTween = tween
	tween:Play()
end

local function playPulse(pulse: Pulse): ()
	if pulseEffect == nil or masked or reducedMotion() then
		return
	end
	pulseRevision += 1
	local revision = pulseRevision
	pulseBusy = true
	tweenPulse(gradeMix(pulse.GRADE), pulse.IN_SECONDS, MOOD.PULSE_IN_STYLE, MOOD.PULSE_IN_DIRECTION)
	task.delay(pulse.IN_SECONDS + pulse.HOLD_SECONDS, function(): ()
		if revision ~= pulseRevision then
			return
		end
		tweenPulse(newMix(), pulse.OUT_SECONDS, MOOD.PULSE_OUT_STYLE, MOOD.PULSE_OUT_DIRECTION)
		task.delay(pulse.OUT_SECONDS, function(): ()
			if revision == pulseRevision then
				pulseBusy = false
			end
		end)
	end)
end

-- Slow cold-red breathing while a raid runs; one-shot pulses take priority.
local function setBreathing(active: boolean): ()
	if active == breathing then
		return
	end
	breathing = active
	breathRevision += 1
	local revision = breathRevision
	local half = MOOD.RAID_BREATH_HALF_SECONDS
	if not active then
		if not pulseBusy then
			tweenPulse(newMix(), half, MOOD.BLEND_STYLE, MOOD.BLEND_DIRECTION)
		end
		return
	end
	task.spawn(function(): ()
		local high = true
		while revision == breathRevision do
			if not pulseBusy then
				tweenPulse(
					if high then gradeMix(MOOD.RAID_BREATH) else newMix(),
					half,
					MOOD.BLEND_STYLE,
					MOOD.BLEND_DIRECTION
				)
			end
			high = not high
			task.wait(half)
		end
	end)
end

-- A faint stutter while the dome's generator is nearly out of fuel.
local function setFlickering(active: boolean): ()
	if active == flickering then
		return
	end
	flickering = active
	flickerRevision += 1
	if not active then
		return
	end
	local revision = flickerRevision
	task.spawn(function(): ()
		while revision == flickerRevision do
			task.wait(rng:NextNumber(MOOD.LOW_FUEL_FLICKER_MIN_GAP_SECONDS, MOOD.LOW_FUEL_FLICKER_MAX_GAP_SECONDS))
			if revision == flickerRevision and not pulseBusy then
				playPulse(MOOD.LOW_FUEL_FLICKER)
			end
		end
	end)
end

local function evaluate(): ()
	evaluateQueued = false
	lastEvaluatedAt = os.clock()
	local target = computeTarget()
	local previous = appliedTarget
	if previous == nil or reapplyQueued or not sameMix(previous, target) then
		reapplyQueued = false
		appliedTarget = target
		-- The first grade is a state the player joins into, not a change to watch.
		applyGrade(target, previous == nil)
	end
	local motionAllowed = pulseEffect ~= nil and not masked and not reducedMotion()
	setBreathing(motionAllowed and isRaidActive())
	setFlickering(motionAllowed and isLowFuelInDome())
end

local function requestEvaluate(): ()
	if evaluateQueued or not started then
		return
	end
	evaluateQueued = true
	local wait = MOOD.EVALUATE_MIN_INTERVAL_SECONDS - (os.clock() - lastEvaluatedAt)
	if wait > 0 then
		task.delay(wait, evaluate)
	else
		task.defer(evaluate)
	end
end

local function onDayChanged(): ()
	local day = Workspace:GetAttribute("CurrentDay")
	local previous = previousDay
	previousDay = if isFiniteNumber(day) then day else nil
	if previous ~= nil and isFiniteNumber(day) and day > previous and runActive() then
		playPulse(MOOD.DAY_START)
	end
	requestEvaluate()
end

-- Same rule as GraphicsQuality's bloom mask: diagnostics apply in Studio only.
local function refreshMask(): ()
	local map = gameMap
	local authorized = RunService:IsStudio() or WorldLightingConfig.DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO
	local mode = if map ~= nil
			and authorized
			and map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED) == true
		then map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTIC_MODE)
		else WorldLightingConfig.MODES.NORMAL
	local nextMasked = mode == WorldLightingConfig.MODES.NO_POST_PROCESSING
		or mode == WorldLightingConfig.MODES.NEUTRAL_TERRAIN
	if nextMasked == masked then
		return
	end
	masked = nextMasked
	applyEnabled()
	requestEvaluate()
end

local function bindMarker(nextMarker: Instance?): ()
	if marker == nextMarker then
		return
	end
	disconnectAll(markerConnections)
	marker = nextMarker
	if nextMarker ~= nil then
		for _, attribute in { "IsActive", "FuelPercent" } do
			table.insert(markerConnections, nextMarker:GetAttributeChangedSignal(attribute):Connect(requestEvaluate))
		end
	end
	requestEvaluate()
end

local function bindGameMap(nextMap: Instance?): ()
	if gameMap == nextMap then
		return
	end
	disconnectAll(mapConnections)
	bindMarker(nil)
	gameMap = nextMap
	refreshMask()
	if nextMap == nil then
		return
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
	for _, attribute in
		{
			WorldLightingConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED,
			WorldLightingConfig.ATTRIBUTES.DIAGNOSTIC_MODE,
		}
	do
		table.insert(mapConnections, nextMap:GetAttributeChangedSignal(attribute):Connect(refreshMask))
	end
	bindMarker(nextMap:FindFirstChild(markerName))
end

-- A short grade pulse for presentation events owned by other controllers.
function MoodLightingController.Flash(kind: FlashKind): ()
	playPulse(if kind == "DomeEnter" then MOOD.FLASHES.DomeEnter else MOOD.FLASHES.DomeExit)
end

function MoodLightingController.Start(): ()
	if started then
		return
	end
	started = true
	gradeEffect = createColorCorrection(MOOD.GRADE_NAME)
	pulseEffect = createColorCorrection(MOOD.PULSE_NAME)
	syncBlurExistence()
	local day = Workspace:GetAttribute("CurrentDay")
	previousDay = if isFiniteNumber(day) then day else nil

	for _, attribute in
		{
			"Oxygen",
			"MaxOxygen",
			"IsAlive",
			"RunParticipant",
			"IsInsideShield",
			"ReducedHudMotion",
		}
	do
		localPlayer:GetAttributeChangedSignal(attribute):Connect(requestEvaluate)
	end
	for _, attribute in
		{
			"RunState",
			"DayTimeRemaining",
			"DayLengthSeconds",
			RAID_STATE_ATTRIBUTE,
			CINEMATIC_ATTRIBUTE,
			OPENING.ATTRIBUTES.PHASE,
		}
	do
		Workspace:GetAttributeChangedSignal(attribute):Connect(requestEvaluate)
	end
	Workspace:GetAttributeChangedSignal("CurrentDay"):Connect(onDayChanged)
	DayNightController.DarknessChanged:Connect(requestEvaluate)
	GraphicsQuality.Changed:Connect(function(): ()
		syncBlurExistence()
		-- The blur may be new, so re-apply even when the scaled target looks unchanged.
		reapplyQueued = true
		requestEvaluate()
	end)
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
	requestEvaluate()
end

return MoodLightingController

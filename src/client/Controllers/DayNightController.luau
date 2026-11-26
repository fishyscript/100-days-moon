--!strict

-- Day and night, step 1 (docs/specs/day-night.md): moves the sun through each day and darkens
-- raid nights on this client, from the replicated day and raid attributes (DayNightRules).
-- It writes Lighting.ClockTime, Ambient, OutdoorAmbient and Brightness over the server's NORMAL
-- profile (WorldLightingSystem writes those once at Init, and again only for Studio
-- diagnostics), and publishes its darkness for MoodLightingController's NIGHT grade.
--
-- Clear days, foggy nights (docs/specs/day-night-fog-chunks.md, decision B2(a)): it also carries a
-- fog weight that follows the night (1 on raid nights, a shallow dip through the short night, 0
-- otherwise) and blends the Atmosphere from the clear NORMAL profile toward
-- WorldLightingConfig.NIGHT_FOG, and a soft home light at the generator with it.
--
-- Modes: Moving in an active run after the opening; Holding at run end (the light stays as it
-- ended); Base before that, and under the NoAtmosphere and NoPostProcessing diagnostics (the
-- fixed profile, restored if this controller had changed it); Off under the NeutralTerrain
-- diagnostic, whose own lighting profile replicates over these properties.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldLightingConfig = require(ReplicatedStorage.Shared.Config.WorldLightingConfig)
local DayNightRules = require(ReplicatedStorage.Shared.Modules.DayNightRules)
local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local DevPanelMath = require(ReplicatedStorage.Shared.Modules.DevPanelMath)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)

local CONFIG = WorldLightingConfig.DAY_NIGHT
local BASE = WorldLightingConfig.PROFILES.NORMAL.lighting
local NIGHT = CONFIG.NIGHT
local RULES_CONFIG: DayNightRules.Config = DayNightRules.BuildConfig(
	CONFIG :: any,
	AmbienceConfig.MOOD.DUSK_SECONDS,
	AmbienceConfig.MOOD.DUSK_MAX_DAY_FRACTION,
	GameConfig.RAIDS.WARNING.CALLOUT_SECONDS
)
-- The mood grade steps its weights this finely; finer darkness changes don't need a re-grade.
local GRADE_STEPS: number = AmbienceConfig.MOOD.WEIGHT_STEPS
local RAID_ATTRIBUTES = GameConfig.RAIDS.ATTRIBUTES
local CYCLES_ATTRIBUTE = GameConfig.RAIDS.WARNING.CYCLES_ATTRIBUTE_NAME
local DAY_ENDS_AT_ATTRIBUTE = GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE
local TRANSITION_ENDS_AT_ATTRIBUTE = GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE
local OPENING = GameConfig.RUN_OPENING
local MODES = WorldLightingConfig.MODES
local FOG = WorldLightingConfig.NIGHT_FOG
local HOME_LIGHT = WorldLightingConfig.HOME_LIGHT
local BASE_ATMOSPHERE = WorldLightingConfig.PROFILES.NORMAL.atmosphere
local ATMOSPHERE_NAME = WorldLightingConfig.EFFECT_NAMES.ATMOSPHERE

type Mode = "Off" | "Base" | "Moving" | "Holding"
-- The direction is fixed when the blend starts, so a moving target can't flip it part-way.
type Blend = { clock: number, darkness: number, startedAt: number, forward: boolean }

local DayNightController = {
	Priority = CONFIG.CONTROLLER_PRIORITY,
}

local darknessChanged = Instance.new("BindableEvent")
-- Fires when the darkness crosses one of the mood grade's weight steps.
DayNightController.DarknessChanged = darknessChanged.Event

local started = false
local mode: Mode = "Base"
local hasEvaluated = false
local wroteLighting = false
local appliedClock: number? = nil
local appliedDarkness = 0
local publishedDarkness = 0
local publishedStep = 0
local lastStepAt: number? = nil
local blend: Blend? = nil
-- The fog weight moves toward its phase's target at 1 / TRANSITION_SECONDS per second.
local fogWeight = 0
local appliedFogWeight = 0
local wroteFog = false
local lastFogStepAt: number? = nil
local homeLight: PointLight? = nil

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- The signed hours from one clock to another the short way round.
local function shortestHours(from: number, to: number): number
	local difference = (to - from) % 24
	return if difference > 12 then difference - 24 else difference
end

local function numberAttribute(name: string): number?
	local value = Workspace:GetAttribute(name)
	return if isFinite(value) then value :: number else nil
end

local function validateConfig(): ()
	local message = DayNightRules.Validate(RULES_CONFIG) or DayNightRules.ValidatePresentation(CONFIG :: any)
	if message ~= nil then
		error(`[DayNightController] WorldLightingConfig.DAY_NIGHT: {message}`, 2)
	end
	if typeof(NIGHT.ambient) ~= "Color3" or typeof(NIGHT.outdoorAmbient) ~= "Color3" then
		error("[DayNightController] WorldLightingConfig.DAY_NIGHT.NIGHT colors must be Color3", 2)
	end
	if not isFinite(GRADE_STEPS) or GRADE_STEPS <= 0 then
		error("[DayNightController] AmbienceConfig.MOOD.WEIGHT_STEPS must be positive", 2)
	end
	local fogAtmosphere = FOG.atmosphere
	if
		not isFinite(FOG.TRANSITION_SECONDS)
		or FOG.TRANSITION_SECONDS <= 0
		or not isFinite(FOG.SHORT_NIGHT_WEIGHT)
		or FOG.SHORT_NIGHT_WEIGHT < 0
		or FOG.SHORT_NIGHT_WEIGHT > 1
		or not isFinite(FOG.WEIGHT_EPSILON)
		or not isFinite(fogAtmosphere.density)
		or fogAtmosphere.density < 0
		or fogAtmosphere.density > 1
		or not isFinite(fogAtmosphere.haze)
		or not isFinite(fogAtmosphere.offset)
	then
		error("[DayNightController] WorldLightingConfig.NIGHT_FOG is invalid", 2)
	end
end

-- The diagnostic mode as WorldLightingSystem resolves it: Studio only, and an unknown value is
-- Normal.
local function diagnosticMode(): string
	if not (RunService:IsStudio() or WorldLightingConfig.DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO) then
		return MODES.NORMAL
	end
	local map = Workspace:FindFirstChild(WorldLightingConfig.GAME_MAP_NAME)
	if map == nil or map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED) ~= true then
		return MODES.NORMAL
	end
	local requested = map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTIC_MODE)
	if
		requested == MODES.NEUTRAL_TERRAIN
		or requested == MODES.NO_ATMOSPHERE
		or requested == MODES.NO_POST_PROCESSING
	then
		return requested :: string
	end
	return MODES.NORMAL
end

local function desiredMode(): Mode
	if not CONFIG.ENABLED then
		return "Base"
	end
	local diagnostic = diagnosticMode()
	if diagnostic == MODES.NEUTRAL_TERRAIN then
		return "Off"
	elseif diagnostic ~= MODES.NORMAL then
		return "Base"
	end
	local runState = Workspace:GetAttribute("RunState")
	if runState == "Won" or runState == "Lost" then
		if mode == "Moving" or mode == "Holding" then
			return "Holding"
		end
		return "Base"
	end
	if runState == "Active" and Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE) == OPENING.PHASES.NORMAL_RUN then
		return "Moving"
	end
	return "Base"
end

local function snapshot(now: number): DayNightRules.Snapshot
	return {
		now = now,
		dayLength = numberAttribute("DayLengthSeconds") or 0,
		dayEndsAt = numberAttribute(DAY_ENDS_AT_ATTRIBUTE) or 0,
		dayRemaining = numberAttribute("DayTimeRemaining"),
		transitionEndsAt = numberAttribute(TRANSITION_ENDS_AT_ATTRIBUTE) or 0,
		raidNext = Workspace:GetAttribute(CYCLES_ATTRIBUTE) == 0,
		raidNight = Workspace:GetAttribute(RAID_ATTRIBUTES.NIGHT_ACTIVE) == true,
		raidNightChangedAt = numberAttribute(RAID_ATTRIBUTES.NIGHT_CHANGED_AT) or 0,
	}
end

local function publishDarkness(darkness: number): ()
	publishedDarkness = darkness
	local stepIndex = math.floor(darkness * GRADE_STEPS + 0.5)
	if stepIndex ~= publishedStep then
		publishedStep = stepIndex
		darknessChanged:Fire()
	end
end

local function applyLighting(clock: number, darkness: number): ()
	local previousClock = appliedClock
	if previousClock == nil or math.abs(shortestHours(previousClock, clock)) > CONFIG.CLOCK_EPSILON_HOURS then
		Lighting.ClockTime = clock
		appliedClock = clock
	end
	if not wroteLighting or math.abs(darkness - appliedDarkness) > CONFIG.DARKNESS_EPSILON then
		Lighting.Ambient = BASE.ambient:Lerp(NIGHT.ambient, darkness)
		Lighting.OutdoorAmbient = BASE.outdoorAmbient:Lerp(NIGHT.outdoorAmbient, darkness)
		Lighting.Brightness = lerp(BASE.brightness, NIGHT.brightness, darkness)
		appliedDarkness = darkness
	end
	wroteLighting = true
	publishDarkness(darkness)
end

local function forgetApplied(): ()
	wroteLighting = false
	appliedClock = nil
	appliedDarkness = 0
	lastStepAt = nil
	blend = nil
	publishDarkness(0)
end

local function restoreBase(): ()
	if wroteLighting then
		Lighting.ClockTime = BASE.clockTime
		Lighting.Ambient = BASE.ambient
		Lighting.OutdoorAmbient = BASE.outdoorAmbient
		Lighting.Brightness = BASE.brightness
	end
	forgetApplied()
end

-- How much night fog a phase wants: full on raid nights, a shallow dip in the short night.
local function fogTarget(phase: DayNightRules.Phase): number
	if not FOG.ENABLED then
		return 0
	elseif phase == "RaidDusk" or phase == "RaidNight" then
		return 1
	elseif phase == "ShortNight" then
		return FOG.SHORT_NIGHT_WEIGHT
	end
	return 0
end

local function findAtmosphere(): Atmosphere?
	local atmosphere = Lighting:FindFirstChild(ATMOSPHERE_NAME)
	return if atmosphere ~= nil and atmosphere:IsA("Atmosphere") then atmosphere else nil
end

-- The soft light at the generator, created on first use and again if the marker streams back in.
local function getHomeLight(): PointLight?
	local existing = homeLight
	if existing ~= nil and existing:IsDescendantOf(Workspace) then
		return existing
	end
	homeLight = nil
	if not HOME_LIGHT.ENABLED then
		return nil
	end
	local map = Workspace:FindFirstChild(WorldLightingConfig.GAME_MAP_NAME)
	local marker = if map then map:FindFirstChild(HOME_LIGHT.MARKER_NAME) else nil
	if marker == nil or not marker:IsA("BasePart") then
		return nil
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = HOME_LIGHT.ATTACHMENT_NAME
	attachment.Parent = marker
	attachment.WorldPosition = marker.Position + Vector3.new(0, HOME_LIGHT.HEIGHT_OFFSET_STUDS, 0)
	local light = Instance.new("PointLight")
	light.Brightness = 0
	light.Range = HOME_LIGHT.RANGE_STUDS
	light.Color = HOME_LIGHT.COLOR
	light.Shadows = HOME_LIGHT.SHADOWS
	light.Enabled = false
	light.Parent = attachment
	homeLight = light
	return light
end

local function setHomeLight(t: number): ()
	local light = if t > 0 then getHomeLight() else homeLight
	if light == nil then
		return
	end
	light.Brightness = HOME_LIGHT.BRIGHTNESS * t
	light.Enabled = t > 0
end

-- Writes the fog for a 0-1 weight, skipping changes below WEIGHT_EPSILON (the end points are
-- always written), like applyLighting.
local function applyFog(weight: number): ()
	if not wroteFog and weight <= 0 then
		return
	end
	local atEnd = (weight <= 0 or weight >= 1) and weight ~= appliedFogWeight
	if wroteFog and not atEnd and math.abs(weight - appliedFogWeight) <= FOG.WEIGHT_EPSILON then
		return
	end
	local t = smooth(weight)
	local night = FOG.atmosphere
	local atmosphere = findAtmosphere()
	if atmosphere ~= nil then
		atmosphere.Density = lerp(BASE_ATMOSPHERE.density, night.density, t)
		atmosphere.Haze = lerp(BASE_ATMOSPHERE.haze, night.haze, t)
		atmosphere.Offset = lerp(BASE_ATMOSPHERE.offset, night.offset, t)
		atmosphere.Color = BASE_ATMOSPHERE.color:Lerp(night.color, t)
		atmosphere.Decay = BASE_ATMOSPHERE.decay:Lerp(night.decay, t)
	end
	setHomeLight(t)
	appliedFogWeight = weight
	wroteFog = weight > 0
end

local function stepFog(phase: DayNightRules.Phase): ()
	local now = os.clock()
	local previous = lastFogStepAt
	lastFogStepAt = now
	local elapsed = if previous ~= nil then now - previous else 0
	local limit = elapsed / FOG.TRANSITION_SECONDS
	fogWeight += math.clamp(fogTarget(phase) - fogWeight, -limit, limit)
	applyFog(fogWeight)
end

-- Clears the fog state without writing (Off mode: another profile owns the properties).
local function forgetFog(): ()
	fogWeight = 0
	appliedFogWeight = 0
	wroteFog = false
	lastFogStepAt = nil
	setHomeLight(0)
end

-- Puts the clear profile back if this controller had fogged it (Base mode). Under the
-- NoAtmosphere diagnostic the server has zeroed the density and haze (WorldLightingSystem
-- disableAtmosphereAndFog), so only the colours it leaves alone go back.
local function restoreFog(): ()
	if wroteFog then
		if diagnosticMode() == MODES.NO_ATMOSPHERE then
			local atmosphere = findAtmosphere()
			if atmosphere ~= nil then
				atmosphere.Color = BASE_ATMOSPHERE.color
				atmosphere.Decay = BASE_ATMOSPHERE.decay
			end
		else
			fogWeight = 0
			applyFog(0)
		end
	end
	forgetFog()
end

-- The dev panel's local time-of-day override (docs/specs/dev-panel.md), or nil.
local function clockOverride(): number?
	local value = Lighting:GetAttribute(DevPanelConfig.ATTRIBUTES.CLOCK_OVERRIDE)
	if type(value) == "number" and value == value and math.abs(value) < math.huge then
		return value % 24
	end
	return nil
end

-- One evaluation; returns how long to wait before the next.
local function step(): number
	local override = clockOverride()
	if override ~= nil then
		-- The real clock resumes from here when the override ends; LimitClock eases it back.
		local times = DevPanelConfig.TIME_OF_DAY
		applyLighting(
			override,
			DevPanelMath.DarknessForClock(override, times.DAWN_HOUR, times.DUSK_HOUR, times.BLEND_HOURS)
		)
		-- Kept current so the clock and darkness limits ease back when the override ends.
		lastStepAt = os.clock()
		-- The fog holds through the override and resumes its rate-limited move afterwards.
		lastFogStepAt = nil
		return CONFIG.STEP_SECONDS
	end
	local nextMode: Mode = desiredMode()
	local previousMode: Mode = mode
	mode = nextMode
	if nextMode == "Off" then
		if previousMode ~= "Off" then
			forgetApplied()
			forgetFog()
		end
		hasEvaluated = true
		return CONFIG.STEP_SECONDS
	elseif nextMode == "Base" then
		restoreBase()
		restoreFog()
		hasEvaluated = true
		return CONFIG.STEP_SECONDS
	elseif nextMode == "Holding" then
		return CONFIG.STEP_SECONDS
	end

	local target = DayNightRules.Evaluate(RULES_CONFIG, snapshot(Workspace:GetServerTimeNow()))

	-- Joining a run already under way takes its sky as it is; seeing the run's light start (after
	-- the opening, or after a diagnostic) blends into it from what is on screen.
	if previousMode ~= "Moving" and previousMode ~= "Holding" and hasEvaluated then
		local from = Lighting.ClockTime
		blend = {
			clock = from,
			darkness = if wroteLighting then appliedDarkness else 0,
			startedAt = os.clock(),
			forward = shortestHours(from, target.clock) >= 0,
		}
	end
	hasEvaluated = true

	local clock = target.clock
	local darkness = target.darkness
	local now = os.clock()
	local previousStep = lastStepAt
	local elapsed = if previousStep ~= nil then now - previousStep else 0
	local current = blend
	if current ~= nil then
		local t = (now - current.startedAt) / CONFIG.ACTIVATE_BLEND_SECONDS
		if t >= 1 then
			blend = nil
		else
			-- A backward blend whose target moves past its start waits there instead of wrapping.
			local hours = if current.forward
				then (clock - current.clock) % 24
				else math.min(0, shortestHours(current.clock, clock))
			local s = smooth(t)
			clock = (current.clock + hours * s) % 24
			darkness = lerp(current.darkness, darkness, s)
		end
	end
	local lastClock = appliedClock
	if blend == nil and wroteLighting and previousStep ~= nil and lastClock ~= nil then
		clock = DayNightRules.LimitClock(
			lastClock,
			clock,
			elapsed,
			CONFIG.MAX_CLOCK_RATE_HOURS_PER_SECOND,
			CONFIG.MAX_CLOCK_HOLD_HOURS
		)
	end
	if wroteLighting and previousStep ~= nil then
		local limit = CONFIG.MAX_DARKNESS_RATE_PER_SECOND * elapsed
		darkness = appliedDarkness + math.clamp(darkness - appliedDarkness, -limit, limit)
	end
	lastStepAt = now
	applyLighting(clock, darkness)
	stepFog(target.phase)

	if blend ~= nil or DayNightRules.IsFastPhase(target.phase) then
		return CONFIG.LAPSE_STEP_SECONDS
	end
	return if GraphicsQuality.IsOn() then CONFIG.PERFORMANCE_STEP_SECONDS else CONFIG.STEP_SECONDS
end

-- The current darkness, 0-1, for the mood grade.
function DayNightController.GetDarkness(): number
	return publishedDarkness
end

function DayNightController.Init(): ()
	validateConfig()
end

function DayNightController.Start(): ()
	if started then
		return
	end
	started = true
	-- Dragging the dev panel's time slider relights at once instead of on the next step.
	Lighting:GetAttributeChangedSignal(DevPanelConfig.ATTRIBUTES.CLOCK_OVERRIDE):Connect(function(): ()
		local override = clockOverride()
		if override ~= nil then
			local times = DevPanelConfig.TIME_OF_DAY
			applyLighting(
				override,
				DevPanelMath.DarknessForClock(override, times.DAWN_HOUR, times.DUSK_HOUR, times.BLEND_HOURS)
			)
			lastStepAt = os.clock()
		end
	end)
	task.spawn(function(): ()
		while true do
			local ok, result = pcall(step)
			if not ok then
				warn(`[DayNightController] Step failed: {result}`)
			end
			task.wait(if ok then result :: number else CONFIG.STEP_SECONDS)
		end
	end)
end

return DayNightController

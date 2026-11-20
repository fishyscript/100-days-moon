--!strict

-- Day and night, step 1 (docs/specs/day-night.md): where the sun is and how dark it is at a
-- moment, from the replicated day and raid attributes. Pure, so every rule runs offline
-- (DayNightRulesTests). Config: Shared.Config.WorldLightingConfig.DAY_NIGHT, assembled with the
-- dusk and raid-callout windows by Rules.BuildConfig.
--
-- Inside these rules a clock can run past 24 so a time-lapse never runs backwards; Evaluate
-- returns it wrapped to [0, 24).

local Rules = {}

export type Config = {
	DAY_START_CLOCK: number,
	DUSK_START_CLOCK: number,
	SUNSET_CLOCK: number,
	NIGHT_CLOCK: number,
	DUSK_DARKNESS: number,
	SHORT_NIGHT_DARKNESS: number,
	SHORT_NIGHT_MIN_SECONDS: number,
	DAWN_SECONDS: number,
	-- The mood controller's dusk window (AmbienceConfig.MOOD), so the sun and the grade agree.
	DUSK_SECONDS: number,
	DUSK_MAX_DAY_FRACTION: number,
	-- The raid callout (RAIDS.WARNING.CALLOUT_SECONDS).
	RAID_DUSK_SECONDS: number,
	RAID_DUSK_MAX_DAY_FRACTION: number,
}

export type Snapshot = {
	-- Server time (Workspace:GetServerTimeNow()).
	now: number,
	dayLength: number,
	-- Server time the day ends, or 0 while it isn't counting (raid pause, past the last day).
	dayEndsAt: number,
	-- DayTimeRemaining, read only while dayEndsAt is 0.
	dayRemaining: number?,
	-- DayTransitionEndsAt: when the day banner finishes.
	transitionEndsAt: number,
	-- RaidCyclesUntilNext == 0: the next day change starts a raid.
	raidNext: boolean,
	raidNight: boolean,
	raidNightChangedAt: number,
}

export type Phase = "Day" | "Dusk" | "ShortNight" | "RaidDusk" | "RaidNight" | "Dawn"

export type Result = {
	phase: Phase,
	clock: number,
	darkness: number,
}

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

local function wrap(clock: number): number
	return clock % 24
end

function Rules.BuildConfig(
	dayNight: { [string]: any },
	duskSeconds: number,
	duskMaxDayFraction: number,
	raidCalloutSeconds: number
): Config
	return {
		DAY_START_CLOCK = dayNight.DAY_START_CLOCK,
		DUSK_START_CLOCK = dayNight.DUSK_START_CLOCK,
		SUNSET_CLOCK = dayNight.SUNSET_CLOCK,
		NIGHT_CLOCK = dayNight.NIGHT_CLOCK,
		DUSK_DARKNESS = dayNight.DUSK_DARKNESS,
		SHORT_NIGHT_DARKNESS = dayNight.SHORT_NIGHT_DARKNESS,
		SHORT_NIGHT_MIN_SECONDS = dayNight.SHORT_NIGHT_MIN_SECONDS,
		DAWN_SECONDS = dayNight.DAWN_SECONDS,
		DUSK_SECONDS = duskSeconds,
		DUSK_MAX_DAY_FRACTION = duskMaxDayFraction,
		RAID_DUSK_SECONDS = raidCalloutSeconds,
		RAID_DUSK_MAX_DAY_FRACTION = dayNight.RAID_DUSK_MAX_DAY_FRACTION,
	}
end

-- Returns an error message, or nil when the config is usable.
function Rules.Validate(config: Config): string?
	for _, key in
		{
			"DAY_START_CLOCK",
			"DUSK_START_CLOCK",
			"SUNSET_CLOCK",
			"NIGHT_CLOCK",
		}
	do
		local value = (config :: any)[key]
		if not isFinite(value) or value < 0 or value >= 24 then
			return `{key} must be a clock time in [0, 24)`
		end
	end
	if not (config.DAY_START_CLOCK < config.DUSK_START_CLOCK and config.DUSK_START_CLOCK < config.SUNSET_CLOCK) then
		return "DAY_START_CLOCK < DUSK_START_CLOCK < SUNSET_CLOCK is required"
	end
	-- A night clock inside the daylight hours would spin the raid dusk through a whole night
	-- and run the dawn backwards.
	if config.NIGHT_CLOCK < config.SUNSET_CLOCK and config.NIGHT_CLOCK >= config.DAY_START_CLOCK then
		return "NIGHT_CLOCK must be at or after SUNSET_CLOCK, or before DAY_START_CLOCK"
	end
	for _, key in { "DUSK_DARKNESS", "SHORT_NIGHT_DARKNESS" } do
		local value = (config :: any)[key]
		if not isFinite(value) or value < 0 or value > 1 then
			return `{key} must be in [0, 1]`
		end
	end
	for _, key in { "SHORT_NIGHT_MIN_SECONDS", "DAWN_SECONDS", "DUSK_SECONDS", "RAID_DUSK_SECONDS" } do
		local value = (config :: any)[key]
		if not isFinite(value) or value <= 0 then
			return `{key} must be positive`
		end
	end
	for _, key in { "DUSK_MAX_DAY_FRACTION", "RAID_DUSK_MAX_DAY_FRACTION" } do
		local value = (config :: any)[key]
		if not isFinite(value) or value <= 0 or value >= 1 then
			return `{key} must be in (0, 1)`
		end
	end
	-- The raid dusk must start no later than the ordinary dusk, so a raid day never starts its
	-- dusk from a sun already lowering.
	if
		config.RAID_DUSK_SECONDS < config.DUSK_SECONDS
		or config.RAID_DUSK_MAX_DAY_FRACTION < config.DUSK_MAX_DAY_FRACTION
	then
		return "the raid dusk window must be at least the dusk window"
	end
	return nil
end

-- The controller-only keys of WorldLightingConfig.DAY_NIGHT (Color3 types are checked by the
-- controller, which has the real Color3). Returns an error message, or nil.
function Rules.ValidatePresentation(dayNight: { [string]: any }): string?
	for _, key in
		{
			"ACTIVATE_BLEND_SECONDS",
			"MAX_DARKNESS_RATE_PER_SECOND",
			"MAX_CLOCK_RATE_HOURS_PER_SECOND",
			"MAX_CLOCK_HOLD_HOURS",
			"STEP_SECONDS",
			"LAPSE_STEP_SECONDS",
			"PERFORMANCE_STEP_SECONDS",
			"CLOCK_EPSILON_HOURS",
			"DARKNESS_EPSILON",
		}
	do
		local value = dayNight[key]
		if not isFinite(value) or value <= 0 then
			return `{key} must be positive`
		end
	end
	local night = dayNight.NIGHT
	if type(night) ~= "table" or night.ambient == nil or night.outdoorAmbient == nil then
		return "NIGHT needs ambient and outdoorAmbient"
	end
	if not isFinite(night.brightness) or night.brightness < 0 then
		return "NIGHT.brightness must be non-negative"
	end
	return nil
end

function Rules.DuskWindow(config: Config, dayLength: number): number
	return math.max(0, math.min(config.DUSK_SECONDS, dayLength * config.DUSK_MAX_DAY_FRACTION))
end

function Rules.RaidDuskWindow(config: Config, dayLength: number): number
	return math.max(0, math.min(config.RAID_DUSK_SECONDS, dayLength * config.RAID_DUSK_MAX_DAY_FRACTION))
end

-- The sun at a point of the counting day (progress 0-1), before any dusk.
function Rules.DayClock(config: Config, dayLength: number, progress: number): number
	local span = 1 - Rules.DuskWindow(config, dayLength) / dayLength
	local t = if span > 0 then math.clamp(progress / span, 0, 1) else 1
	return lerp(config.DAY_START_CLOCK, config.DUSK_START_CLOCK, t)
end

-- The night clock in the evening's frame (after the sunset hour), so the sky only moves forward.
local function eveningNightClock(config: Config): number
	return if config.NIGHT_CLOCK < config.SUNSET_CLOCK then config.NIGHT_CLOCK + 24 else config.NIGHT_CLOCK
end

local function remainingAt(snapshot: Snapshot, at: number): number
	if snapshot.dayEndsAt > 0 then
		return math.max(0, snapshot.dayEndsAt - at)
	end
	local frozen = snapshot.dayRemaining
	if frozen ~= nil and isFinite(frozen) then
		return math.clamp(frozen, 0, snapshot.dayLength)
	end
	return snapshot.dayLength / 2
end

local function progressAt(snapshot: Snapshot, at: number): number
	return math.clamp(1 - remainingAt(snapshot, at) / snapshot.dayLength, 0, 1)
end

local function result(phase: Phase, clock: number, darkness: number): Result
	return { phase = phase, clock = wrap(clock), darkness = math.clamp(darkness, 0, 1) }
end

function Rules.Evaluate(config: Config, snapshot: Snapshot): Result
	local dayLength = snapshot.dayLength
	local now = snapshot.now
	if not isFinite(dayLength) or dayLength <= 0 or not isFinite(now) then
		return result("Day", lerp(config.DAY_START_CLOCK, config.DUSK_START_CLOCK, 0.5), 0)
	end
	local nightClock = eveningNightClock(config)

	if snapshot.raidNight then
		return result("RaidNight", nightClock, 1)
	end

	-- The sun rises after the last queued raid ends; the day was paused, so it rises into morning.
	local changedAt = snapshot.raidNightChangedAt
	if isFinite(changedAt) and changedAt > 0 then
		local since = now - changedAt
		if since >= 0 and since < config.DAWN_SECONDS then
			local t = since / config.DAWN_SECONDS
			local target = Rules.DayClock(config, dayLength, progressAt(snapshot, now)) + 24
			return result("Dawn", lerp(nightClock, target, t), 1 - smooth(t))
		end
	end

	-- A day change with no raid: a time-lapse night through the banner, ending on the new
	-- day's own sun so nothing jumps. Only when the banner belongs to this day: day 1 starts
	-- when power is restored, with no banner (DayTransitionEndsAt is 0), and stays daylight.
	if snapshot.dayEndsAt > 0 then
		local dayStart = snapshot.dayEndsAt - dayLength
		local windowEnd = math.max(snapshot.transitionEndsAt, dayStart + config.SHORT_NIGHT_MIN_SECONDS)
		if snapshot.transitionEndsAt > dayStart and now >= dayStart and now < windowEnd then
			local t = (now - dayStart) / (windowEnd - dayStart)
			local target = Rules.DayClock(config, dayLength, progressAt(snapshot, windowEnd)) + 24
			local darkness = if t < 0.5
				then lerp(config.DUSK_DARKNESS, config.SHORT_NIGHT_DARKNESS, smooth(t * 2))
				else lerp(config.SHORT_NIGHT_DARKNESS, 0, smooth((t - 0.5) * 2))
			return result("ShortNight", lerp(config.SUNSET_CLOCK, target, t), darkness)
		end
	end

	local remaining = remainingAt(snapshot, now)

	if snapshot.raidNext then
		local window = Rules.RaidDuskWindow(config, dayLength)
		if window > 0 and remaining < window then
			local t = 1 - remaining / window
			local startClock = Rules.DayClock(config, dayLength, 1 - window / dayLength)
			return result("RaidDusk", lerp(startClock, nightClock, t), smooth(t))
		end
	else
		local window = Rules.DuskWindow(config, dayLength)
		if window > 0 and remaining < window then
			local t = 1 - remaining / window
			return result(
				"Dusk",
				lerp(config.DUSK_START_CLOCK, config.SUNSET_CLOCK, t),
				config.DUSK_DARKNESS * smooth(t)
			)
		end
	end

	return result("Day", Rules.DayClock(config, dayLength, progressAt(snapshot, now)), 0)
end

-- The next clock to show when the last shown one was `last` and the rules now say `target`,
-- `elapsed` seconds later. The sun only moves forward, at most `maxRate` hours a second; a
-- target up to `maxHoldHours` behind (a rescue that cancels a raid dusk) is waited for. A target
-- further behind than that is really far ahead after a long gap (a hitch across a time-lapse),
-- so the sun chases it forward.
function Rules.LimitClock(last: number, target: number, elapsed: number, maxRate: number, maxHoldHours: number): number
	local ahead = (target - last) % 24
	if ahead > 12 and 24 - ahead <= maxHoldHours then
		return last
	end
	local limit = maxRate * math.max(0, elapsed)
	if ahead > limit then
		return (last + limit) % 24
	end
	return target % 24
end

-- True while the sky is moving fast enough that the caller should step more often.
function Rules.IsFastPhase(phase: Phase): boolean
	return phase == "ShortNight" or phase == "Dawn"
end

return Rules

--!strict

-- What the HUD day clock shows and when it next changes, from the server's DayEndsAt.

local DayClockRules = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

-- Whole seconds left in the day, never more than a day's length; nil while no day is counting
-- down (DayEndsAt is 0) or when the end is further off than a day plus clock skew allows.
function DayClockRules.GetSecondsShown(endsAt: any, now: number, maxSeconds: number, skewSeconds: number): number?
	if not isFiniteNumber(endsAt) or endsAt <= 0 then
		return nil
	end
	local remaining = endsAt - now
	if not isFiniteNumber(remaining) or remaining > maxSeconds + skewSeconds then
		return nil
	end
	return math.clamp(math.ceil(remaining), 0, maxSeconds)
end

function DayClockRules.Format(seconds: number): string
	local whole = if isFiniteNumber(seconds) then math.max(0, math.floor(seconds)) else 0
	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- Seconds until the shown value next drops, or nil once it reads 0:00.
function DayClockRules.GetWaitSeconds(endsAt: number, now: number, minimum: number, maxSeconds: number): number?
	local remaining = endsAt - now
	if not isFiniteNumber(remaining) or remaining <= 0 then
		return nil
	end
	local shown = math.min(math.ceil(remaining), maxSeconds)
	return math.max(minimum, remaining - (shown - 1))
end

function DayClockRules.ShouldPulse(seconds: number, finalSeconds: number): boolean
	return seconds > 0 and seconds <= finalSeconds
end

-- Whether the sun is up at this Lighting.ClockTime, for the clock's sun or moon icon. A clock
-- that isn't a finite number reads as day.
function DayClockRules.IsSunUp(clockTime: any, sunriseHour: number, sunsetHour: number): boolean
	if not isFiniteNumber(clockTime) then
		return true
	end
	local hour = clockTime % 24
	return hour >= sunriseHour and hour < sunsetHour
end

return table.freeze(DayClockRules)

--!strict

-- Pure math for the dev panel's camera tools and time of day (docs/specs/dev-panel.md). No
-- services, so the rules tests cover it.

local Math = {}

-- The share of the gap to close this frame for a response with this half-life (0 = snap).
function Math.DampAlpha(halfLife: number, deltaTime: number): number
	if halfLife <= 0 or deltaTime <= 0 then
		return 1
	end
	return 1 - 0.5 ^ (deltaTime / halfLife)
end

-- Smoothing 0-1 from the panel to a response half-life in seconds.
function Math.SmoothingHalfLife(smoothing: number, maxHalfLife: number): number
	local clamped = math.clamp(smoothing, 0, 1)
	-- Squared, so the low end of the slider stays responsive.
	return clamped * clamped * maxHalfLife
end

-- Ease in and out (smootherstep) for camera moves.
function Math.Ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * x * (x * (x * 6 - 15) + 10)
end

-- Progress 0-1 of a move that started `elapsed` seconds ago and lasts `duration`.
function Math.MoveProgress(elapsed: number, duration: number): number
	if duration <= 0 then
		return 1
	end
	return math.clamp(elapsed / duration, 0, 1)
end

-- Yaw and pitch (radians) of a look direction; pitch is clamped to +-limit.
function Math.YawPitch(lookX: number, lookY: number, lookZ: number, limit: number): (number, number)
	local yaw = math.atan2(-lookX, -lookZ)
	local horizontal = math.sqrt(lookX * lookX + lookZ * lookZ)
	local pitch = math.atan2(lookY, horizontal)
	return yaw, math.clamp(pitch, -limit, limit)
end

-- The orbit point at `angle` (radians) around a centre, `height` above it.
function Math.OrbitOffset(angle: number, radius: number, height: number): (number, number, number)
	return math.cos(angle) * radius, height, math.sin(angle) * radius
end

-- Night darkness 0-1 for a clock time, for the time-of-day override: full day between the
-- dawn and dusk hours, full night beyond them, with a linear blend of `blendHours` around each.
function Math.DarknessForClock(clock: number, dawn: number, dusk: number, blendHours: number): number
	local hour = clock % 24
	local half = blendHours / 2
	if hour >= dawn + half and hour <= dusk - half then
		return 0
	end
	if hour <= dawn - half or hour >= dusk + half then
		return 1
	end
	if hour < (dawn + dusk) / 2 then
		return math.clamp((dawn + half - hour) / blendHours, 0, 1)
	end
	return math.clamp((hour - (dusk - half)) / blendHours, 0, 1)
end

-- A value on a slider of `width` pixels for a pointer `offset` pixels from its left edge,
-- snapped to `step` (0 for none).
function Math.SliderValue(offset: number, width: number, minimum: number, maximum: number, step: number): number
	local t = if width > 0 then math.clamp(offset / width, 0, 1) else 0
	local value = minimum + (maximum - minimum) * t
	if step > 0 then
		value = minimum + math.floor((value - minimum) / step + 0.5) * step
	end
	return math.clamp(value, minimum, maximum)
end

return table.freeze(Math)

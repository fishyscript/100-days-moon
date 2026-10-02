--!strict

local Rules = {}

export type GlowConfig = {
	ENABLED: boolean,
	RESOURCE_ATTRIBUTE: string,
	RESOURCE_ID: string,
	APPEARANCE_ATTRIBUTE: string,
	FULL_DISTANCE_STUDS: number,
	OFF_DISTANCE_STUDS: number,
	PERIOD_SECONDS: number,
	MIN_STRENGTH: number,
	MAX_STRENGTH: number,
	UPDATE_SECONDS: number,
	STRENGTH_EPSILON: number,
}

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function safeAlpha(value: number): number
	return if isFinite(value) then math.clamp(value, 0, 1) else 0
end

function Rules.GetAlpha(distance: number, near: number, far: number): number
	assert(isFinite(near) and isFinite(far) and near >= 0 and far > near, "[OreRevealRules] Invalid reveal band")
	if not isFinite(distance) then
		return 0
	end
	if distance <= near then
		return 1
	end
	if distance >= far then
		return 0
	end
	local progress = (distance - near) / (far - near)
	return 1 - progress * progress * (3 - 2 * progress)
end

function Rules.SmoothAlpha(current: number, target: number, dt: number, responseSeconds: number): number
	assert(isFinite(responseSeconds) and responseSeconds > 0, "[OreRevealRules] Invalid smoothing response")
	local from = safeAlpha(current)
	local to = safeAlpha(target)
	if not isFinite(dt) or dt <= 0 then
		return from
	end
	local fraction = 1 - math.exp(-dt / responseSeconds)
	return math.clamp(from + (to - from) * fraction, math.min(from, to), math.max(from, to))
end

function Rules.GetGlowStrength(distance: number, visibility: number, elapsed: number, config: GlowConfig): number
	if not config.ENABLED or not isFinite(elapsed) then
		return 0
	end
	assert(isFinite(config.PERIOD_SECONDS) and config.PERIOD_SECONDS > 0, "[OreRevealRules] Invalid glow period")
	assert(
		isFinite(config.MIN_STRENGTH)
			and isFinite(config.MAX_STRENGTH)
			and config.MIN_STRENGTH >= 0
			and config.MAX_STRENGTH >= config.MIN_STRENGTH,
		"[OreRevealRules] Invalid glow strength"
	)
	local proximity = Rules.GetAlpha(distance, config.FULL_DISTANCE_STUDS, config.OFF_DISTANCE_STUDS)
	if proximity == 0 then
		return 0
	end
	local phase = (elapsed % config.PERIOD_SECONDS) / config.PERIOD_SECONDS
	local pulse = (1 - math.cos(phase * math.pi * 2)) * 0.5
	return (config.MIN_STRENGTH + (config.MAX_STRENGTH - config.MIN_STRENGTH) * pulse)
		* proximity
		* safeAlpha(visibility)
end

return table.freeze(Rules)

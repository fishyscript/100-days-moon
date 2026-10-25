--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config.ScreenEdgeConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = {}

local function finite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

function Rules.DamageIntensity(drop: number, reduced: boolean): number
	if not finite(drop) or drop < Config.DAMAGE_MINIMUM_HP then
		return 0
	end
	local strength = math.clamp(drop / Config.DAMAGE_HP_FOR_MAXIMUM, Config.DAMAGE_MINIMUM_INTENSITY, 1)
	return Config.DAMAGE_MAX_OPACITY * strength * (if reduced then Config.REDUCED_DAMAGE_MULTIPLIER else 1)
end

function Rules.FlashIntensity(start: number, peak: number, elapsed: number, reduced: boolean): number
	local rise = if reduced then Config.REDUCED_FLASH_RISE_SECONDS else Config.FLASH_RISE_SECONDS
	local fade = if reduced then Config.REDUCED_FLASH_FADE_SECONDS else Config.FLASH_FADE_SECONDS
	local cap = Config.DAMAGE_MAX_OPACITY * (if reduced then Config.REDUCED_DAMAGE_MULTIPLIER else 1)
	start = math.clamp(start, 0, cap)
	peak = math.clamp(math.max(start, peak), 0, cap)
	if elapsed < rise then
		return start + (peak - start) * math.clamp(elapsed / rise, 0, 1)
	end
	return peak * math.clamp(1 - (elapsed - rise) / fade, 0, 1)
end

function Rules.OxygenIntensity(
	oxygen: number?,
	maximum: number?,
	elapsed: number,
	reduced: boolean,
	alive: boolean
): number
	if not alive or oxygen == nil or not finite(oxygen) then
		return 0
	end
	local capacity = if maximum ~= nil and finite(maximum) and maximum > 0 then maximum else GameConfig.OXYGEN.MAX
	local ratio = math.clamp(oxygen / capacity, 0, 1)
	local threshold = GameConfig.OXYGEN.LOW_WARNING_RATIO
	if ratio > threshold then
		return 0
	end
	local severity = Config.OXYGEN_THRESHOLD_STRENGTH + (1 - Config.OXYGEN_THRESHOLD_STRENGTH) * (1 - ratio / threshold)
	local pulse = Config.OXYGEN_PULSE_HIGH
	if not reduced then
		local wave = (1 - math.cos(elapsed * 2 * math.pi / Config.OXYGEN_PULSE_PERIOD_SECONDS)) / 2
		pulse = Config.OXYGEN_PULSE_LOW + (Config.OXYGEN_PULSE_HIGH - Config.OXYGEN_PULSE_LOW) * wave
	end
	return Config.OXYGEN_MAX_OPACITY * severity * pulse
end

function Rules.Combine(damage: number, oxygen: number): number
	return math.clamp(math.max(damage, oxygen), 0, 1)
end

return Rules

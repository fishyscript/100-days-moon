--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config.ScreenEdgeConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.ScreenEdgeRules)
local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string): ()
		cases += 1
		assert(condition, `[ScreenEdgeRulesTests] {message}`)
	end
	local function near(a: number, b: number): boolean
		return math.abs(a - b) < 0.000001
	end
	expect(Rules.DamageIntensity(0, false) == 0, "unchanged health must not flash")
	expect(Rules.DamageIntensity(-10, false) == 0, "healing must not flash")
	expect(Rules.DamageIntensity(Config.DAMAGE_MINIMUM_HP - 0.01, false) == 0, "subminimum damage")
	expect(Rules.DamageIntensity(Config.DAMAGE_MINIMUM_HP, false) > 0, "minimum damage must be visible")
	expect(Rules.DamageIntensity(20, false) > Rules.DamageIntensity(5, false), "larger hits are stronger")
	expect(Rules.DamageIntensity(10000, false) == Config.DAMAGE_MAX_OPACITY, "damage opacity cap")
	expect(Rules.DamageIntensity(10, true) < Rules.DamageIntensity(10, false), "gentler reduced flash")
	for _, invalid in { 0 / 0, math.huge, -math.huge } do
		expect(Rules.DamageIntensity(invalid, false) == 0, "invalid damage")
	end
	local peak = Rules.DamageIntensity(20, false)
	expect(Rules.FlashIntensity(0, peak, 0, false) == 0, "flash starts at current level")
	expect(near(Rules.FlashIntensity(0, peak, Config.FLASH_RISE_SECONDS, false), peak), "rise reaches peak")
	expect(
		near(Rules.FlashIntensity(0, peak, Config.FLASH_RISE_SECONDS + Config.FLASH_FADE_SECONDS / 2, false), peak / 2),
		"fade midpoint"
	)
	expect(
		Rules.FlashIntensity(0, peak, Config.FLASH_RISE_SECONDS + Config.FLASH_FADE_SECONDS, false) == 0,
		"flash finishes"
	)
	expect(near(Rules.FlashIntensity(peak / 2, peak, 0, false), peak / 2), "overlap preserves current opacity")
	expect(Rules.FlashIntensity(0, peak, Config.FLASH_RISE_SECONDS, true) < peak, "reduced flash rises gently")
	expect(
		Rules.FlashIntensity(0, peak, Config.REDUCED_FLASH_RISE_SECONDS + Config.REDUCED_FLASH_FADE_SECONDS, true) == 0,
		"reduced flash finishes"
	)
	local maximum = GameConfig.OXYGEN.MAX
	local threshold = maximum * GameConfig.OXYGEN.LOW_WARNING_RATIO
	expect(Rules.OxygenIntensity(threshold + 0.01, maximum, 0, false, true) == 0, "oxygen above threshold")
	local low = Rules.OxygenIntensity(threshold, maximum, 0, false, true)
	expect(low > 0, "oxygen threshold is inclusive")
	expect(Rules.OxygenIntensity(0, maximum, 0, false, true) > low, "empty oxygen is stronger")
	local high = Rules.OxygenIntensity(0, maximum, Config.OXYGEN_PULSE_PERIOD_SECONDS / 2, false, true)
	expect(near(high, Config.OXYGEN_MAX_OPACITY * Config.OXYGEN_PULSE_HIGH), "pulse peak")
	expect(
		near(
			Rules.OxygenIntensity(0, maximum, Config.OXYGEN_PULSE_PERIOD_SECONDS, false, true),
			Rules.OxygenIntensity(0, maximum, 0, false, true)
		),
		"pulse repeats"
	)
	expect(
		Rules.OxygenIntensity(0, maximum, 0, true, true) == Rules.OxygenIntensity(0, maximum, 0.41, true, true),
		"reduced oxygen stays steady"
	)
	expect(Rules.OxygenIntensity(0, maximum, 0, true, true) > 0, "reduced oxygen remains visible")
	expect(Rules.OxygenIntensity(0, maximum, 0, false, false) == 0, "dead characters have no oxygen warning")
	expect(Rules.OxygenIntensity(nil, maximum, 0, false, true) == 0, "missing oxygen has no warning")
	for _, invalid in { 0, -1, 0 / 0, math.huge } do
		expect(near(Rules.OxygenIntensity(threshold, invalid, 0, false, true), low), "invalid max uses fallback")
	end
	expect(near(Rules.OxygenIntensity(threshold, nil, 0, false, true), low), "missing max uses fallback")
	expect(Rules.OxygenIntensity(0 / 0, maximum, 0, false, true) == 0, "invalid oxygen")
	expect(
		Rules.OxygenIntensity(-10, maximum, 0, false, true) == Rules.OxygenIntensity(0, maximum, 0, false, true),
		"negative oxygen clamps"
	)
	expect(Rules.Combine(0.2, 0.5) == 0.5, "stronger oxygen wins")
	expect(Rules.Combine(0.6, 0.1) == 0.6, "stronger damage wins")
	expect(Rules.Combine(0, 0) == 0, "idle combination clears")
	return { casesTested = cases }
end

return Tests

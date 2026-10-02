--!strict

local Rules = require(game:GetService("ReplicatedStorage").Shared.Modules.OreRevealRules)
local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string)
		cases += 1
		assert(condition, "[OreRevealRulesTests] " .. message)
	end
	local function close(actual: number, expected: number, tolerance: number): boolean
		return math.abs(actual - expected) <= tolerance
	end

	local near, far = 12, 36
	expect(Rules.GetAlpha(0, near, far) == 1, "ore stays fully visible inside the near radius")
	expect(Rules.GetAlpha(near, near, far) == 1, "near boundary has no visibility step")
	expect(Rules.GetAlpha(far, near, far) == 0, "far boundary is fully hidden")
	expect(Rules.GetAlpha(far + 20, near, far) == 0, "distant ore stays hidden")
	expect(close(Rules.GetAlpha(18, near, far), 0.84375, 0.000001), "first quarter retains most visibility")
	expect(close(Rules.GetAlpha(24, near, far), 0.5, 0.000001), "mid-band is half visible")
	expect(close(Rules.GetAlpha(30, near, far), 0.15625, 0.000001), "last quarter is mostly hidden")
	expect(Rules.GetAlpha(near + 0.001, near, far) > 0.999999, "near crossing is continuous")
	expect(Rules.GetAlpha(far - 0.001, near, far) < 0.000001, "far crossing is continuous")
	local previous = 1
	for _, distance in { 12, 16, 20, 24, 28, 32, 36 } do
		local alpha = Rules.GetAlpha(distance, near, far)
		expect(alpha <= previous and alpha >= 0, "visibility never rises as distance grows")
		previous = alpha
	end
	for _, invalid in { math.huge, -math.huge, 0 / 0 } do
		expect(Rules.GetAlpha(invalid, near, far) == 0, "nonfinite camera distance hides ore safely")
	end
	for _, band in { { 12, 12 }, { 36, 12 }, { -1, 36 }, { 12, math.huge }, { 0 / 0, 36 } } do
		local ok = pcall(Rules.GetAlpha, 20, band[1], band[2])
		expect(not ok, "invalid reveal band is rejected")
	end

	expect(Rules.SmoothAlpha(0.25, 1, 0, 0.2) == 0.25, "zero elapsed time preserves current visibility")
	local whole = Rules.SmoothAlpha(0, 1, 1, 1)
	expect(close(whole, 0.6321205588, 0.000001), "one response time approaches without snapping")
	local half = Rules.SmoothAlpha(Rules.SmoothAlpha(0, 1, 0.5, 1), 1, 0.5, 1)
	expect(close(half, whole, 0.000001), "two half frames match one whole frame")
	local uneven = Rules.SmoothAlpha(Rules.SmoothAlpha(0, 1, 0.1, 1), 1, 0.9, 1)
	expect(close(uneven, whole, 0.000001), "uneven frame partitions preserve the same response")
	expect(close(Rules.SmoothAlpha(1, 0, 1, 1), 0.3678794412, 0.000001), "retreat fades smoothly")
	local retreat = Rules.SmoothAlpha(0.8, 0, 0.1, 0.2)
	local returnAlpha = Rules.SmoothAlpha(retreat, 1, 0.1, 0.2)
	expect(
		retreat > 0 and retreat < 0.8 and returnAlpha > retreat and returnAlpha < 1,
		"rapid retreat and return never overshoot"
	)
	expect(Rules.SmoothAlpha(0.2, 0.8, 100, 0.1) <= 0.8, "long frame does not overshoot target")
	expect(Rules.SmoothAlpha(2, -1, 0, 1) == 1, "invalid finite alpha inputs are clamped")
	expect(Rules.SmoothAlpha(0 / 0, 1, 0, 1) == 0, "nonfinite current alpha is sanitized")
	expect(Rules.SmoothAlpha(0.7, math.huge, 0, 1) == 0.7, "nonfinite target cannot change a zero-time frame")
	expect(Rules.SmoothAlpha(0.7, 1, -0.1, 1) == 0.7, "negative elapsed time cannot reverse smoothing")
	expect(Rules.SmoothAlpha(0.7, 1, math.huge, 1) == 0.7, "nonfinite elapsed time is ignored")
	for _, invalid in { 0, -1, math.huge, 0 / 0 } do
		local ok = pcall(Rules.SmoothAlpha, 0, 1, 0.1, invalid)
		expect(not ok, "invalid smoothing response is rejected")
	end

	local glow = {
		ENABLED = true,
		RESOURCE_ATTRIBUTE = "LunarResourceId",
		RESOURCE_ID = "Lunacite",
		APPEARANCE_ATTRIBUTE = "OreGlowReady",
		FULL_DISTANCE_STUDS = 24,
		OFF_DISTANCE_STUDS = 40,
		PERIOD_SECONDS = 3.2,
		MIN_STRENGTH = 0.08,
		MAX_STRENGTH = 0.3,
		UPDATE_SECONDS = 0.05,
		STRENGTH_EPSILON = 0.001,
	}
	expect(close(Rules.GetGlowStrength(12, 1, 0, glow), 0.08, 1e-6), "close pulse starts faint")
	expect(close(Rules.GetGlowStrength(12, 1, 1.6, glow), 0.3, 1e-6), "close pulse peaks below a harsh glow")
	expect(close(Rules.GetGlowStrength(12, 1, 3.2, glow), 0.08, 1e-6), "pulse wraps without a jump")
	expect(close(Rules.GetGlowStrength(32, 1, 1.6, glow), 0.15, 1e-6), "proximity fades smoothly in mid band")
	expect(Rules.GetGlowStrength(40, 1, 1.6, glow) == 0, "glow is off at its outer edge")
	expect(Rules.GetGlowStrength(80, 1, 1.6, glow) == 0, "ore reveal distance cannot expose glow")
	expect(Rules.GetGlowStrength(12, 0, 1.6, glow) == 0, "unrevealed ore cannot glow")
	expect(close(Rules.GetGlowStrength(12, 0.5, 1.6, glow), 0.15, 1e-6), "glow follows mineral visibility")
	for _, invalid in { math.huge, -math.huge, 0 / 0 } do
		expect(Rules.GetGlowStrength(invalid, 1, 0, glow) == 0, "invalid distance disables glow")
		expect(Rules.GetGlowStrength(12, 1, invalid, glow) == 0, "invalid pulse time disables glow")
	end
	local disabledGlow = table.clone(glow)
	disabledGlow.ENABLED = false
	expect(Rules.GetGlowStrength(12, 1, 1.6, disabledGlow) == 0, "disabled effect is inert")
	for step = 0, 64 do
		local strength = Rules.GetGlowStrength(12, 1, step * 0.1, glow)
		expect(strength >= glow.MIN_STRENGTH - 1e-6 and strength <= glow.MAX_STRENGTH + 1e-6, "pulse stays bounded")
	end
	print("[OreRevealRulesTests] Passed", cases)
	return { casesTested = cases }
end

return table.freeze(Tests)

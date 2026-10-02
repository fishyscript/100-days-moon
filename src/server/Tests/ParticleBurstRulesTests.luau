--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ParticleBurstRules = require(ReplicatedStorage.Shared.Modules.ParticleBurstRules)

export type TestReport = {
	casesTested: number,
}

local ParticleBurstRulesTests = {}

local function expectEqual(actual: number, expected: number, label: string)
	if actual ~= expected then
		error(`[ParticleBurstRulesTests] {label}: expected {expected}, got {actual}`, 3)
	end
end

function ParticleBurstRulesTests.Run(): TestReport
	local maximumCount = GameConfig.GENERATOR.PRESENTATION.FUEL_ACCEPT_VFX.MAX_EMIT_COUNT_PER_EMITTER
	expectEqual(ParticleBurstRules.ResolveEmitCount(0, maximumCount), 0, "zero rate")
	expectEqual(ParticleBurstRules.ResolveEmitCount(12, maximumCount), 12, "integer rate")
	expectEqual(ParticleBurstRules.ResolveEmitCount(12.4, maximumCount), 12, "fractional rate rounds down")
	expectEqual(ParticleBurstRules.ResolveEmitCount(12.6, maximumCount), 13, "fractional rate rounds up")
	expectEqual(ParticleBurstRules.ResolveEmitCount(-1, maximumCount), 0, "negative rate")
	expectEqual(ParticleBurstRules.ResolveEmitCount(0 / 0, maximumCount), 0, "NaN rate")
	expectEqual(ParticleBurstRules.ResolveEmitCount(math.huge, maximumCount), 0, "infinite rate")
	expectEqual(ParticleBurstRules.ResolveEmitCount(maximumCount + 50, maximumCount), maximumCount, "rate cap")
	expectEqual(ParticleBurstRules.ResolveEmitCount(12, 0), 0, "invalid cap")

	local report = table.freeze({
		casesTested = 9,
	})
	print(`[ParticleBurstRulesTests] Passed {report.casesTested} particle-count cases`)
	return report
end

return table.freeze(ParticleBurstRulesTests)

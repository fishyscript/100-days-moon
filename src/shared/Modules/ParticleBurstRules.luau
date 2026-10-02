--!strict

local ParticleBurstRules = {}

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

function ParticleBurstRules.ResolveEmitCount(rate: number, maximumCount: number): number
	if
		not isFiniteNumber(rate)
		or rate <= 0
		or not isFiniteNumber(maximumCount)
		or maximumCount < 1
		or maximumCount % 1 ~= 0
	then
		return 0
	end
	return math.clamp(math.round(rate), 0, maximumCount)
end

return table.freeze(ParticleBurstRules)

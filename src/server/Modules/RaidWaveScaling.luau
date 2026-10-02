--!strict

export type RaidWave = { [string]: number }

local FLOAT_EPSILON = 1e-9

local RaidWaveScaling = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

function RaidWaveScaling.Scale(wave: RaidWave, multiplier: number, effectiveCap: number): (RaidWave, number)
	if not isFiniteNumber(multiplier) or multiplier <= 0 then
		error("[RaidWaveScaling] multiplier must be a positive finite number", 2)
	end
	if not isFiniteNumber(effectiveCap) or effectiveCap <= 0 or effectiveCap % 1 ~= 0 then
		error("[RaidWaveScaling] effectiveCap must be a positive integer", 2)
	end

	local enemyTypes: { string } = {}
	local baseTotal = 0
	for enemyType, count in wave do
		if
			type(enemyType) ~= "string"
			or enemyType == ""
			or type(count) ~= "number"
			or not isFiniteNumber(count)
			or count <= 0
			or count % 1 ~= 0
		then
			error("[RaidWaveScaling] wave contains an invalid enemy entry", 2)
		end
		table.insert(enemyTypes, enemyType)
		baseTotal += count
	end
	table.sort(enemyTypes)
	if #enemyTypes == 0 then
		error("[RaidWaveScaling] wave must contain at least one enemy type", 2)
	end
	if effectiveCap < #enemyTypes then
		error("[RaidWaveScaling] effectiveCap cannot preserve every enemy type", 2)
	end

	local targetTotal = math.min(effectiveCap, math.max(#enemyTypes, math.round(baseTotal * multiplier)))
	local scaledEnemies: RaidWave = {}
	local scaledTotal = 0
	-- Round once at the whole-wave level, then apportion slots without dropping a configured enemy type.
	for _, enemyType in enemyTypes do
		scaledEnemies[enemyType] = 1
		scaledTotal += 1
	end

	while scaledTotal < targetTotal do
		local selectedType = enemyTypes[1]
		local selectedDeficit = -math.huge
		for _, enemyType in enemyTypes do
			local idealCount = wave[enemyType] / baseTotal * targetTotal
			local deficit = idealCount - scaledEnemies[enemyType]
			if deficit > selectedDeficit + FLOAT_EPSILON then
				selectedType = enemyType
				selectedDeficit = deficit
			end
		end
		scaledEnemies[selectedType] += 1
		scaledTotal += 1
	end

	return scaledEnemies, scaledTotal
end

return table.freeze(RaidWaveScaling)

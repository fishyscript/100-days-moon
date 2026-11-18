--!strict

export type RaidWave = { [string]: number }

local FLOAT_EPSILON = 1e-9

local RaidWaveScaling = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

-- The fewest enemies a wave can scale down to: every unscaled type's full count, and one of
-- each other type.
function RaidWaveScaling.GetMinimumTotal(wave: RaidWave, unscaledTypes: { [string]: boolean }?): number
	local minimum = 0
	for enemyType, count in wave do
		minimum += if unscaledTypes ~= nil and unscaledTypes[enemyType] == true then count else 1
	end
	return minimum
end

-- Types in unscaledTypes keep their configured count; the other types share the rest of the
-- scaled total. The total itself does not depend on which types are unscaled.
function RaidWaveScaling.Scale(
	wave: RaidWave,
	multiplier: number,
	effectiveCap: number,
	unscaledTypes: { [string]: boolean }?
): (RaidWave, number)
	if not isFiniteNumber(multiplier) or multiplier <= 0 then
		error("[RaidWaveScaling] multiplier must be a positive finite number", 2)
	end
	if not isFiniteNumber(effectiveCap) or effectiveCap <= 0 or effectiveCap % 1 ~= 0 then
		error("[RaidWaveScaling] effectiveCap must be a positive integer", 2)
	end

	local enemyTypes: { string } = {}
	local scaledTypes: { string } = {}
	local baseTotal = 0
	local scaledBaseTotal = 0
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
		if unscaledTypes == nil or unscaledTypes[enemyType] ~= true then
			table.insert(scaledTypes, enemyType)
			scaledBaseTotal += count
		end
	end
	table.sort(enemyTypes)
	table.sort(scaledTypes)
	if #enemyTypes == 0 then
		error("[RaidWaveScaling] wave must contain at least one enemy type", 2)
	end
	if effectiveCap < #enemyTypes then
		error("[RaidWaveScaling] effectiveCap cannot preserve every enemy type", 2)
	end

	local minimumTotal = RaidWaveScaling.GetMinimumTotal(wave, unscaledTypes)
	if effectiveCap < minimumTotal then
		error("[RaidWaveScaling] effectiveCap cannot hold every unscaled enemy", 2)
	end

	local targetTotal = math.min(effectiveCap, math.max(minimumTotal, math.round(baseTotal * multiplier)))
	if #scaledTypes == 0 then
		targetTotal = minimumTotal
	end
	local scaledEnemies: RaidWave = {}
	local scaledTotal = 0
	-- Round once at the whole-wave level, then apportion slots without dropping a configured enemy type.
	for _, enemyType in enemyTypes do
		local count = if unscaledTypes ~= nil and unscaledTypes[enemyType] == true then wave[enemyType] else 1
		scaledEnemies[enemyType] = count
		scaledTotal += count
	end

	local scaledTargetTotal = targetTotal - (baseTotal - scaledBaseTotal)
	while scaledTotal < targetTotal do
		local selectedType = scaledTypes[1]
		local selectedDeficit = -math.huge
		for _, enemyType in scaledTypes do
			local idealCount = wave[enemyType] / scaledBaseTotal * scaledTargetTotal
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

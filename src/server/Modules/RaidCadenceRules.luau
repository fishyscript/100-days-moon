--!strict

local RaidCadenceRules = {}

function RaidCadenceRules.RecordDayAdvance(
	previousDay: number,
	currentDay: number,
	normalCyclesCompleted: number,
	firstNormalDay: number,
	cyclesPerRaid: number,
	finalDay: number
): (number, boolean)
	if currentDay <= previousDay then
		return normalCyclesCompleted, false
	end

	-- Recurring cadence starts after the first complete normal day at power-up,
	-- regardless of the number of displayed days advanced by rescue bonuses.
	if previousDay < firstNormalDay then
		return 0, false
	end

	local completed = normalCyclesCompleted + 1
	local shouldRaid = currentDay < finalDay and completed % cyclesPerRaid == 0
	return completed, shouldRaid
end

return table.freeze(RaidCadenceRules)

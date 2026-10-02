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

	-- First Contact owns the day-1-to-day-2 transition. Recurring cadence begins
	-- only after a complete normal day, regardless of displayed-day bonuses.
	if previousDay < firstNormalDay then
		return 0, false
	end

	local completed = normalCyclesCompleted + 1
	local shouldRaid = currentDay < finalDay and completed % cyclesPerRaid == 0
	return completed, shouldRaid
end

return table.freeze(RaidCadenceRules)

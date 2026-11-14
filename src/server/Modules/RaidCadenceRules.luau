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

-- Day changes left before the next recurring raid: 0 means the next day change starts one.
-- nil when no raid is coming, because that day change would land on or past `finalDay`
-- (each change adds `dayAdvance` displayed days, more with rescued astronauts).
function RaidCadenceRules.CyclesUntilNextRaid(
	normalCyclesCompleted: number,
	cyclesPerRaid: number,
	currentDay: number,
	dayAdvance: number,
	finalDay: number
): number?
	if
		normalCyclesCompleted ~= normalCyclesCompleted
		or math.abs(normalCyclesCompleted) == math.huge
		or normalCyclesCompleted < 0
		or cyclesPerRaid < 1
		or cyclesPerRaid % 1 ~= 0
		or currentDay ~= currentDay
		or math.abs(currentDay) == math.huge
		or dayAdvance ~= dayAdvance
		or dayAdvance < 1
		or finalDay ~= finalDay
	then
		return nil
	end
	local changes = cyclesPerRaid - (math.floor(normalCyclesCompleted) % cyclesPerRaid)
	if currentDay + changes * dayAdvance >= finalDay then
		return nil
	end
	return changes - 1
end

return table.freeze(RaidCadenceRules)

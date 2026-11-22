--!strict

-- Counts the run's normal day changes (MeteorShowerSystem schedules by them) and says whether one
-- starts a recurring raid. Raid days are fixed (RaidScheduleRules); this module adds the opening rule:
-- day changes before the first normal day never count or raid.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RaidScheduleRules = require(ReplicatedStorage.Shared.Modules.RaidScheduleRules)

local RaidCadenceRules = {}

-- Returns the change count, whether this change raids, and the raided-through day after it.
function RaidCadenceRules.RecordDayAdvance(
	previousDay: number,
	currentDay: number,
	normalChangesCompleted: number,
	raidedThroughDay: number,
	firstNormalDay: number,
	schedule: RaidScheduleRules.Schedule,
	finalDay: number
): (number, boolean, number)
	if currentDay <= previousDay then
		return normalChangesCompleted, false, raidedThroughDay
	end
	-- Counting starts after the first complete normal day at power-up.
	if previousDay < firstNormalDay then
		return 0, false, raidedThroughDay
	end
	local raids, nextRaidedThrough = RaidScheduleRules.ShouldRaid(schedule, raidedThroughDay, currentDay, finalDay)
	return normalChangesCompleted + 1, raids, nextRaidedThrough
end

-- Day changes left before the next recurring raid: 0 means the next day change starts one; nil when
-- none comes before `finalDay` (each change adds `dayAdvance` displayed days, more with rescued
-- astronauts).
function RaidCadenceRules.ChangesUntilNextRaid(
	schedule: RaidScheduleRules.Schedule,
	raidedThroughDay: number,
	currentDay: number,
	dayAdvance: number,
	finalDay: number
): number?
	return RaidScheduleRules.ChangesUntilNextRaid(schedule, raidedThroughDay, currentDay, dayAdvance, finalDay)
end

return table.freeze(RaidCadenceRules)

--!strict

-- Which displayed days have a recurring raid. Raids come on fixed days instead of every few day
-- changes (human, 2026-11-21: "lets move over to a fixed day system where there's raids at fixed
-- days"; docs/specs/playtest-2026-11-21-plan.md#1-raids-on-fixed-days). Pure: RaidDirector (through
-- RaidCadenceRules), MeteorShowerRules and their tests share it.
--
-- `raidedThroughDay` is the last raid day already held. A day change raids when the next raid day
-- after it has been reached or passed, and holds just that one: rescued astronauts can move the day
-- on several at once, so a change that passes two raid days raids for the first and the next change
-- raids for the second. No raid is ever skipped (the plan's rule).

export type Schedule = {
	-- Raid days, ascending.
	FIXED_DAYS: { number },
	-- Past this day (infinite runs only; normal runs end on it) a raid comes every REPEAT_EVERY_DAYS.
	REPEAT_AFTER_DAY: number,
	REPEAT_EVERY_DAYS: number,
}

local RaidScheduleRules = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- The first raid day after `afterDay`, or nil when none comes before `finalDay` (the run's raid
-- final day: 100, or no end for infinite runs).
function RaidScheduleRules.NextRaidDay(schedule: Schedule, afterDay: number, finalDay: number): number?
	if not isFinite(afterDay) or finalDay ~= finalDay then
		return nil
	end
	for _, day in schedule.FIXED_DAYS do
		if day > afterDay then
			return if day < finalDay then day else nil
		end
	end
	local base = schedule.REPEAT_AFTER_DAY
	local every = schedule.REPEAT_EVERY_DAYS
	if every < 1 then
		return nil
	end
	local from = math.max(afterDay, base)
	local day = base + (math.floor((from - base) / every) + 1) * every
	return if day < finalDay then day else nil
end

-- Whether a day change that lands on `currentDay` raids, and the raided-through day after it. Nothing
-- raids on or past `finalDay`.
function RaidScheduleRules.ShouldRaid(
	schedule: Schedule,
	raidedThroughDay: number,
	currentDay: number,
	finalDay: number
): (boolean, number)
	if not isFinite(currentDay) or not isFinite(raidedThroughDay) or currentDay >= finalDay then
		return false, raidedThroughDay
	end
	local pending = RaidScheduleRules.NextRaidDay(schedule, raidedThroughDay, finalDay)
	if pending ~= nil and pending <= currentDay then
		return true, pending
	end
	return false, raidedThroughDay
end

-- Whether a day change landing on `dayAfter` raids, given the raids already held.
function RaidScheduleRules.IsRaidChange(
	schedule: Schedule,
	raidedThroughDay: number,
	dayAfter: number,
	finalDay: number
): boolean
	local raids = RaidScheduleRules.ShouldRaid(schedule, raidedThroughDay, dayAfter, finalDay)
	return raids
end

-- Day changes left before the next raid: 0 means the next day change starts one. Each change adds
-- `dayAdvance` displayed days (1 plus the astronauts delivered). nil when no raid comes before the
-- run reaches `finalDay`.
function RaidScheduleRules.ChangesUntilNextRaid(
	schedule: Schedule,
	raidedThroughDay: number,
	currentDay: number,
	dayAdvance: number,
	finalDay: number
): number?
	if not isFinite(currentDay) or not isFinite(dayAdvance) or dayAdvance < 1 then
		return nil
	end
	local pending = RaidScheduleRules.NextRaidDay(schedule, raidedThroughDay, finalDay)
	if pending == nil then
		return nil
	end
	-- An overdue raid (a change passed two raid days) comes on the very next change.
	local changes = math.max(1, math.ceil((pending - currentDay) / dayAdvance))
	if currentDay + changes * dayAdvance >= finalDay then
		return nil
	end
	return changes - 1
end

-- Problems with a schedule's shape, or nil when it's usable.
function RaidScheduleRules.Validate(schedule: unknown): string?
	if type(schedule) ~= "table" then
		return "the schedule must be a table"
	end
	local shape = schedule :: { [string]: unknown }
	local fixedDays = shape.FIXED_DAYS
	if type(fixedDays) ~= "table" then
		return "FIXED_DAYS must be a list of days"
	end
	local previous = -math.huge
	for index, day in fixedDays :: { unknown } do
		if not isFinite(day) or (day :: number) % 1 ~= 0 or (day :: number) < 1 then
			return `FIXED_DAYS[{index}] must be a whole day of at least 1`
		end
		if (day :: number) <= previous then
			return "FIXED_DAYS must be in ascending order"
		end
		previous = day :: number
	end
	if not isFinite(shape.REPEAT_AFTER_DAY) or (shape.REPEAT_AFTER_DAY :: number) < previous then
		return "REPEAT_AFTER_DAY must be a finite day on or after the last fixed day"
	end
	local every = shape.REPEAT_EVERY_DAYS
	if not isFinite(every) or (every :: number) % 1 ~= 0 or (every :: number) < 1 then
		return "REPEAT_EVERY_DAYS must be a whole number of at least 1"
	end
	return nil
end

return table.freeze(RaidScheduleRules)

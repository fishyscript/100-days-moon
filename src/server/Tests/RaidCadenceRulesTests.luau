--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidScheduleRules = require(ReplicatedStorage.Shared.Modules.RaidScheduleRules)
local RaidCadenceRules = require(script.Parent.Parent.Modules.RaidCadenceRules)

export type TestReport = {
	casesTested: number,
}

local RaidCadenceRulesTests = {}

local function expectEqual<T>(actual: T, expected: T, label: string)
	if actual ~= expected then
		error(`[RaidCadenceRulesTests] {label}: expected {tostring(expected)}, got {tostring(actual)}`, 3)
	end
end

function RaidCadenceRulesTests.Run(): TestReport
	local firstNormalDay = GameConfig.RUN_OPENING.NORMAL_START_DAY
	local finalDay = GameConfig.RUN.TOTAL_DAYS_TO_WIN
	local schedule = GameConfig.RAIDS.RECURRING_SCHEDULE
	local casesTested = 0
	local function check<T>(actual: T, expected: T, label: string)
		expectEqual(actual, expected, label)
		casesTested += 1
	end

	-- The approved days (human, 2026-11-21; docs/specs/playtest-2026-11-21-plan.md).
	local approved = { 4, 9, 15, 20, 27, 35, 43, 50, 60, 70, 78, 85, 92, 98 }
	check(#schedule.FIXED_DAYS, #approved, "fixed raid count")
	for index, day in approved do
		check(schedule.FIXED_DAYS[index], day, `fixed raid {index}`)
	end
	check(RaidScheduleRules.Validate(schedule), nil, "the configured schedule is valid")
	check(schedule.REPEAT_AFTER_DAY, finalDay, "infinite repeats start where a normal run ends")

	-- Simulates a run as RaidDirector records it; `advanceAt(step)` is the days a change adds.
	local function simulate(advanceAt: (number) -> number): ({ number }, number)
		local changes, raidedThrough, day = 0, 0, firstNormalDay
		local raidDays: { number } = {}
		while day < finalDay do
			local nextDay = math.min(finalDay, day + advanceAt(changes + 1))
			local raids: boolean
			changes, raids, raidedThrough = RaidCadenceRules.RecordDayAdvance(
				day,
				nextDay,
				changes,
				raidedThrough,
				firstNormalDay,
				schedule,
				finalDay
			)
			if raids then
				table.insert(raidDays, nextDay)
			end
			day = nextDay
		end
		return raidDays, changes
	end

	-- A day at a time: raids on exactly the fixed days, 14 in a run.
	local raidDays, changes = simulate(function(): number
		return 1
	end)
	check(#raidDays, #approved, "raids in a run without rescues")
	for index, day in approved do
		check(raidDays[index], day, `raid {index} lands on its day`)
	end
	check(changes, finalDay - firstNormalDay, "every normal day change is counted")

	-- Rescues: 8 days a change (the most, RESCUE.MAX_DELIVERED 7) never adds raids, and one passed
	-- with another comes on the next change; only raids still due when day 100 arrives are lost.
	local jumping = simulate(function(): number
		return 1 + GameConfig.RESCUE.MAX_DELIVERED
	end)
	check(#jumping <= #approved, true, "rescues never add raids")
	check(#jumping >= #approved - 3, true, "rescues hold nearly every raid, catching up after skips")

	-- The opening and repeated days never raid or count.
	local count, raid, through =
		RaidCadenceRules.RecordDayAdvance(0, firstNormalDay, 5, 0, firstNormalDay, schedule, finalDay)
	check(count, 0, "opening transition count")
	check(raid, false, "opening transition raid")
	check(through, 0, "opening transition holds no raid")
	count, raid, through = RaidCadenceRules.RecordDayAdvance(9, 9, 7, 4, firstNormalDay, schedule, finalDay)
	check(count, 7, "a repeated day keeps the count")
	check(raid, false, "a repeated day doesn't raid")
	check(through, 4, "a repeated day holds nothing new")

	-- Skips: passing day 9 still raids; passing days 15 and 20 raids for 15, then 20 on the next change.
	count, raid, through = RaidCadenceRules.RecordDayAdvance(7, 10, 6, 4, firstNormalDay, schedule, finalDay)
	check(raid, true, "skipping over day 9 still raids")
	check(through, 9, "it holds day 9")
	count, raid, through = RaidCadenceRules.RecordDayAdvance(14, 21, 8, 9, firstNormalDay, schedule, finalDay)
	check(raid and through == 15, true, "passing 15 and 20 raids for 15")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, through, 21, 1, finalDay), 0, "day 20's raid is due next")
	count, raid, through = RaidCadenceRules.RecordDayAdvance(21, 22, 9, through, firstNormalDay, schedule, finalDay)
	check(raid and through == 20, true, "the next change catches up day 20")
	count, raid, through = RaidCadenceRules.RecordDayAdvance(22, 23, 10, through, firstNormalDay, schedule, finalDay)
	check(raid, false, "then nothing until day 27")
	check(count, 11, "the count keeps going")
	-- Nothing reaches or passes the final day, overdue or not.
	count, raid = RaidCadenceRules.RecordDayAdvance(96, 100, 50, 92, firstNormalDay, schedule, finalDay)
	check(raid, false, "a change onto the final day doesn't raid, even with day 98 due")
	count, raid = RaidCadenceRules.RecordDayAdvance(97, 98, 50, 92, firstNormalDay, schedule, finalDay)
	check(raid, true, "day 98 raids")

	-- Infinite runs: past day 100 a raid every REPEAT_EVERY_DAYS days.
	local infinite = math.huge
	local every = schedule.REPEAT_EVERY_DAYS
	check(RaidScheduleRules.NextRaidDay(schedule, 98, infinite), finalDay + every, "infinite: first raid past 100")
	check(RaidScheduleRules.NextRaidDay(schedule, finalDay + every, infinite), finalDay + every * 2, "then every few")
	check(RaidScheduleRules.NextRaidDay(schedule, finalDay + every + 1, infinite), finalDay + every * 2, "mid-gap")
	check(RaidScheduleRules.NextRaidDay(schedule, 98, finalDay), nil, "normal runs have none after day 98")
	count, raid = RaidCadenceRules.RecordDayAdvance(104, 105, 100, 98, firstNormalDay, schedule, infinite)
	check(raid, true, "infinite: day 105 raids")
	check(RaidScheduleRules.NextRaidDay(schedule, 0 / 0, finalDay), nil, "a NaN day has no next raid")

	-- What players are told: day changes left before the next raid (0: the next change starts it).
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 0, 1, 1, finalDay), 2, "day 1: three changes to day 4")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 0, 3, 1, finalDay), 0, "day 3: the raid ends the day")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 4, 4, 1, finalDay), 4, "day 4 held: day 9 is five off")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 4, 5, 3, finalDay), 1, "rescues: 5, 8, 11 reaches day 9")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 92, 97, 1, finalDay), 0, "day 97: day 98 is next")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 98, 98, 1, finalDay), nil, "after day 98 nothing comes")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 92, 96, 4, finalDay), nil, "a jump onto day 100: none")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 500, 500, 1, infinite), 4, "infinite runs keep warning")
	check(RaidCadenceRules.ChangesUntilNextRaid(schedule, 0, 1, 0, finalDay), nil, "a bad advance tells nothing")
	-- The warning always matches what the next day change does, raid due or not.
	for day = firstNormalDay, finalDay - 1 do
		for _, held in { 0, day - 6, day - 1, day } do
			for advance = 1, 4 do
				local warned = RaidCadenceRules.ChangesUntilNextRaid(schedule, held, day, advance, finalDay)
				local _count, raids =
					RaidCadenceRules.RecordDayAdvance(day, day + advance, 1, held, firstNormalDay, schedule, finalDay)
				if (warned == 0) ~= raids then
					error(
						`[RaidCadenceRulesTests] warning and raid disagree on day {day}, held {held}, advance {advance}`
					)
				end
			end
		end
	end
	casesTested += 1

	-- Malformed schedules are refused, not thrown on.
	local bad: { any } = {
		{ FIXED_DAYS = { 5, 4 }, REPEAT_AFTER_DAY = 100, REPEAT_EVERY_DAYS = 5 },
		{ FIXED_DAYS = { 4 }, REPEAT_AFTER_DAY = 100, REPEAT_EVERY_DAYS = 0 },
		{ FIXED_DAYS = { 4.5 }, REPEAT_AFTER_DAY = 100, REPEAT_EVERY_DAYS = 5 },
		{ FIXED_DAYS = { 4 }, REPEAT_AFTER_DAY = "100", REPEAT_EVERY_DAYS = 5 },
		{ FIXED_DAYS = "4" },
		"schedule",
	}
	for index, badSchedule in bad do
		check(RaidScheduleRules.Validate(badSchedule) ~= nil, true, `malformed schedule {index} is refused`)
	end

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[RaidCadenceRulesTests] Passed {report.casesTested} raid schedule cases`)
	return report
end

return table.freeze(RaidCadenceRulesTests)

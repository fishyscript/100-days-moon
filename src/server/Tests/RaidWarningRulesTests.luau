--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.RaidWarningRules)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end
	check(Rules.IsRaidNext(0), "0 day changes left: the raid ends this day")
	check(not Rules.IsRaidNext(1) and not Rules.IsRaidNext(nil), "otherwise no raid is next")
	check(not Rules.IsRaidNext(0 / 0) and not Rules.IsRaidNext("0"), "bad values are no raid")
	check(Rules.ShouldCallout(0, 30, 30, 3, 4, nil), "the callout fires at the callout time")
	check(Rules.ShouldCallout(0, 5, 30, 3, 4, nil), "a player joining late still gets it")
	check(not Rules.ShouldCallout(0, 31, 30, 3, 4, nil), "not before the callout time")
	check(not Rules.ShouldCallout(0, 2, 30, 3, 4, nil), "not on the day change itself")
	check(not Rules.ShouldCallout(0, 0, 30, 3, 4, nil), "not once the day is over")
	check(not Rules.ShouldCallout(1, 10, 30, 3, 4, nil), "not on a day without a raid next")
	check(not Rules.ShouldCallout(0, 10, 30, 3, 4, 4), "once per day before a raid")
	check(Rules.ShouldCallout(0, 10, 30, 3, 6, 4), "the next one calls out again")
	check(not Rules.ShouldCallout(0, nil, 30, 3, 4, nil), "no end time, no callout")
	check(not Rules.ShouldCallout(0, 0 / 0, 30, 3, 4, nil), "a NaN time left is ignored")
	check(not Rules.ShouldCallout(0, 10, 30, 3, nil, nil), "no day, no callout")
	return { casesTested = cases }
end

return Tests

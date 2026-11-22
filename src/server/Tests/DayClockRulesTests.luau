--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.DayClockRules)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[DayClockRulesTests] {message}`)
		count += 1
	end
	local function near(a: number?, b: number): boolean
		return a ~= nil and math.abs(a - b) < 1e-6
	end

	expect(Rules.GetSecondsShown(1000, 900, 120, 1) == 100, "whole seconds left")
	expect(Rules.GetSecondsShown(1000, 900.2, 120, 1) == 100, "a part second rounds up, so 0:00 means the day is over")
	expect(Rules.GetSecondsShown(1000, 999.99, 120, 1) == 1, "the last part second still shows 0:01")
	expect(Rules.GetSecondsShown(1000, 1000, 120, 1) == 0, "the end shows 0:00")
	expect(Rules.GetSecondsShown(1000, 1003, 120, 1) == 0, "it holds at 0:00 until the next day starts")
	expect(Rules.GetSecondsShown(0, 900, 120, 1) == nil, "0 means no day is counting down")
	expect(Rules.GetSecondsShown(-5, 900, 120, 1) == nil, "a negative end is ignored")
	expect(Rules.GetSecondsShown(0 / 0, 900, 120, 1) == nil, "NaN is ignored")
	expect(Rules.GetSecondsShown(math.huge, 900, 120, 1) == nil, "infinity is ignored")
	expect(Rules.GetSecondsShown("1000", 900, 120, 1) == nil, "a string is ignored")
	expect(Rules.GetSecondsShown(nil, 900, 120, 1) == nil, "a missing attribute is ignored")
	expect(Rules.GetSecondsShown(930.4, 900, 30, 1) == 30, "clock skew never shows more than a day")
	expect(Rules.GetSecondsShown(932, 900, 30, 1) == nil, "an end further off than a day is ignored")
	expect(Rules.GetSecondsShown(1e17, 900, 30, 1) == nil, "a huge finite end is ignored")

	expect(Rules.Format(120) == "2:00", "two minutes")
	expect(Rules.Format(107) == "1:47", "minutes and padded seconds")
	expect(Rules.Format(9) == "0:09", "single seconds are padded")
	expect(Rules.Format(0) == "0:00", "zero")
	expect(Rules.Format(3600) == "60:00", "an hour stays in minutes")
	expect(Rules.Format(-4) == "0:00", "negative clamps to zero")
	expect(Rules.Format(0 / 0) == "0:00", "NaN shows zero")

	expect(near(Rules.GetWaitSeconds(1000, 970.3, 0.05, 120), 0.7), "waits until the shown second drops")
	expect(near(Rules.GetWaitSeconds(1000, 970, 0.05, 120), 1), "on a boundary it waits a whole second")
	expect(near(Rules.GetWaitSeconds(1000, 970.99999, 0.05, 120), 0.05), "never waits less than the minimum")
	expect(near(Rules.GetWaitSeconds(1000, 999.5, 0.05, 120), 0.5), "the last second ends at the deadline")
	expect(Rules.GetWaitSeconds(1000, 1000, 0.05, 120) == nil, "no wait once it reads 0:00")
	expect(Rules.GetWaitSeconds(1000, 1010, 0.05, 120) == nil, "no wait past the end")
	expect(Rules.GetWaitSeconds(0 / 0, 10, 0.05, 120) == nil, "no wait for NaN")
	expect(near(Rules.GetWaitSeconds(930.4, 900, 0.05, 30), 1.4), "a skewed end waits until 0:29 is due")

	expect(Rules.ShouldPulse(10, 10), "the window's first second pulses")
	expect(Rules.ShouldPulse(1, 10), "the last second pulses")
	expect(not Rules.ShouldPulse(11, 10), "earlier seconds don't")
	expect(not Rules.ShouldPulse(0, 10), "0:00 doesn't")

	expect(Rules.IsSunUp(12, 6, 18), "noon is day")
	expect(Rules.IsSunUp(6, 6, 18), "sunrise is day")
	expect(not Rules.IsSunUp(18, 6, 18), "sunset is night")
	expect(not Rules.IsSunUp(0, 6, 18), "a raid night's midnight is night")
	expect(not Rules.IsSunUp(5.99, 6, 18), "just before sunrise is night")
	expect(Rules.IsSunUp(30, 6, 18), "hours wrap round the day")
	expect(not Rules.IsSunUp(-1, 6, 18), "a negative hour wraps to late night")
	expect(Rules.IsSunUp(0 / 0, 6, 18), "NaN reads as day")
	expect(Rules.IsSunUp(nil, 6, 18), "a missing clock reads as day")

	return { casesTested = count }
end
return Tests

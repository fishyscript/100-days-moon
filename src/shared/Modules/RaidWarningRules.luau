--!strict

-- When to warn players about the next raid (docs/specs/astronaut-tutorial-and-raid-warning.md).
-- RaidDirector publishes the day changes left before it; on the day before a raid (0 left) the
-- HUD clock counts down to it, and CALLOUT_SECONDS before the day ends a callout plays once.

local RaidWarningRules = {}

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- True on the day before a raid: the next day change starts one.
function RaidWarningRules.IsRaidNext(cyclesUntilNext: any): boolean
	return finite(cyclesUntilNext) and cyclesUntilNext == 0
end

-- The callout fires once per day before a raid: once `secondsLeft` in the day is at or under
-- `calloutSeconds` but not under `minSeconds`, and only if it hasn't fired on `day` yet.
function RaidWarningRules.ShouldCallout(
	cyclesUntilNext: any,
	secondsLeft: number?,
	calloutSeconds: number,
	minSeconds: number,
	day: any,
	lastCalloutDay: number?
): boolean
	return RaidWarningRules.IsRaidNext(cyclesUntilNext)
		and secondsLeft ~= nil
		and finite(secondsLeft)
		and secondsLeft >= minSeconds
		and secondsLeft <= calloutSeconds
		and finite(day)
		and day ~= lastCalloutDay
end

return table.freeze(RaidWarningRules)

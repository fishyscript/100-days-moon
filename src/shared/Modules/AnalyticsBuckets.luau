--!strict
-- Turns raw values into the small fixed sets of strings that analytics custom fields
-- may carry (docs/specs/analytics-funnel.md "Buckets"). Pure, so nothing free-form
-- reaches Roblox's cap on distinct field values.

local AnalyticsBuckets = {}

export type RunEndCause = "Won" | "Wipe" | "GeneratorDestroyed" | "AllLeft"
export type DeathCause = "Alien" | "Oxygen" | "Hunger" | "Meteor" | "Burrower" | "Other"
export type RaidOutcome = "Cleared" | "Aborted" | "RunLost"
export type DayMark = { day: number, step: number, name: string }

-- Lower bound of each band, highest first. The bands are the raid tiers.
local DAY_BANDS: { { from: number, label: string } } = {
	{ from = 100, label = "100+" },
	{ from = 85, label = "85-99" },
	{ from = 70, label = "70-84" },
	{ from = 50, label = "50-69" },
	{ from = 35, label = "35-49" },
	{ from = 20, label = "20-34" },
	{ from = 10, label = "10-19" },
	{ from = 7, label = "7-9" },
	{ from = 3, label = "3-6" },
}
local DEATH_CAUSES: { [string]: DeathCause } = {
	Alien = "Alien",
	Oxygen = "Oxygen",
	Hunger = "Hunger",
	-- Meteor showers (MeteorShowerSystem, docs/specs/exploration-content.md).
	Meteor = "Meteor",
	-- The Burrower's eruption and bite (BurrowerSystem, docs/specs/exploration-phase-2.md).
	Burrower = "Burrower",
}
local UNKNOWN = "Unknown"

local function finite(value: unknown): number?
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return value
end

function AnalyticsBuckets.PartySize(size: unknown): string
	local count = finite(size)
	if count == nil or count < 1 then
		return UNKNOWN
	end
	count = math.floor(count)
	return if count >= 5 then "5-6" else tostring(count)
end

function AnalyticsBuckets.DayBand(day: unknown): string
	local value = finite(day)
	if value == nil or value < 1 then
		return UNKNOWN
	end
	for _, band in DAY_BANDS do
		if value >= band.from then
			return band.label
		end
	end
	return "1-2"
end

function AnalyticsBuckets.Mode(isInfinite: boolean): string
	return if isInfinite then "Infinite" else "Normal"
end

function AnalyticsBuckets.DeathCause(cause: unknown): DeathCause
	return if type(cause) == "string" then DEATH_CAUSES[cause] or "Other" else "Other"
end

-- Why a run ended. A lost run that the generator didn't end is a wipe when every
-- participant had died, and otherwise ended because the last living player left.
function AnalyticsBuckets.RunEndCause(won: boolean, generatorDestroyed: boolean, everyoneDied: boolean): RunEndCause
	if won then
		return "Won"
	elseif generatorDestroyed then
		return "GeneratorDestroyed"
	elseif everyoneDied then
		return "Wipe"
	end
	return "AllLeft"
end

-- The marks a day change crosses: every mark above previousDay and at or below
-- currentDay. A rescue bonus can cross several at once.
function AnalyticsBuckets.CrossedDayMarks(marks: { DayMark }, previousDay: unknown, currentDay: unknown): { DayMark }
	local crossed: { DayMark } = {}
	local previous, current = finite(previousDay), finite(currentDay)
	if previous == nil or current == nil or current <= previous then
		return crossed
	end
	for _, mark in marks do
		if mark.day > previous and mark.day <= current then
			table.insert(crossed, mark)
		end
	end
	return crossed
end

-- A share as a 10% band ("0-9%" ... "90-99%", "100%"); Unknown without a positive total.
function AnalyticsBuckets.PercentBand(part: unknown, total: unknown): string
	local count = finite(part)
	local whole = finite(total)
	if count == nil or whole == nil or whole <= 0 then
		return UNKNOWN
	end
	local percent = math.clamp(count / whole * 100, 0, 100)
	if percent >= 100 then
		return "100%"
	end
	local band = math.floor(percent / 10) * 10
	return `{band}-{band + 9}%`
end

-- A whole number in [minimum, maximum] for an event value; 0 for anything unusable.
function AnalyticsBuckets.Count(value: unknown, minimum: number, maximum: number): number
	local number = finite(value)
	if number == nil then
		return 0
	end
	return math.clamp(math.floor(number + 0.5), minimum, maximum)
end

return AnalyticsBuckets

--!strict

-- Pure rules for the run mode (docs/specs/infinite-mode.md). Normal runs win on
-- RUN.TOTAL_DAYS_TO_WIN; infinite runs pass it and end only when the whole party is down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type Mode = "Normal" | "Infinite"
export type DayAdvance = {
	day: number,
	-- A normal run reached the win day.
	won: boolean,
	-- An infinite run passed the milestone day on this boundary (once, even on a skip).
	crossedMilestone: boolean,
}

local MODES = GameConfig.RUN.MODES
local INFINITE = GameConfig.INFINITE_MODE
local TOTAL_DAYS: number = GameConfig.RUN.TOTAL_DAYS_TO_WIN

local RunModeRules = {}

local function isFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Only the exact infinite mode string counts; anything else, including a route written
-- before modes existed, is a normal run.
function RunModeRules.Normalize(value: unknown): Mode
	return if value == MODES.INFINITE then "Infinite" else "Normal"
end

function RunModeRules.IsInfinite(mode: unknown): boolean
	return mode == MODES.INFINITE
end

-- The last day a run counts to: the win day, or the uint16 cap for infinite runs.
function RunModeRules.GetMaxDay(mode: unknown): number
	return if RunModeRules.IsInfinite(mode) then INFINITE.MAX_DAY else TOTAL_DAYS
end

-- Whether the day loop keeps running at `day`.
function RunModeRules.CanAdvance(mode: unknown, day: number): boolean
	return isFiniteNumber(day) and day < RunModeRules.GetMaxDay(mode)
end

-- One day boundary. `step` is 1 plus the rescues delivered; skips continue past the
-- milestone in infinite runs (human, 2026-11-05: "Keep skipping").
function RunModeRules.AdvanceDay(mode: unknown, currentDay: number, step: number): DayAdvance
	local maxDay = RunModeRules.GetMaxDay(mode)
	local from = if isFiniteNumber(currentDay) then math.clamp(math.floor(currentDay), 1, maxDay) else 1
	local amount = if isFiniteNumber(step) then math.max(1, math.floor(step)) else 1
	local nextDay = math.min(maxDay, from + amount)
	local infinite = RunModeRules.IsInfinite(mode)
	return {
		day = nextDay,
		won = not infinite and nextDay >= TOTAL_DAYS,
		crossedMilestone = infinite and from < INFINITE.MILESTONE_DAY and nextDay >= INFINITE.MILESTONE_DAY,
	}
end

-- Whether an infinite run has passed the milestone, where raids scale and supplies respawn.
function RunModeRules.IsPastMilestone(mode: unknown, day: unknown): boolean
	return RunModeRules.IsInfinite(mode) and isFiniteNumber(day) and (day :: number) >= INFINITE.MILESTONE_DAY
end

-- A full-party wipe. Past the milestone an infinite run survived day 100, so it counts as
-- a win (Stats.Wins, shared BestDay); before it, it is a loss like any run.
function RunModeRules.GetWipeResult(mode: unknown, day: unknown): "Won" | "Lost"
	return if RunModeRules.IsPastMilestone(mode, day) then "Won" else "Lost"
end

-- Raid alien health and damage multiplier: 1 until the milestone, then PER_STEP more for
-- every STEP_DAYS past it.
function RunModeRules.GetRaidStatMultiplier(mode: unknown, day: unknown): number
	if not RunModeRules.IsPastMilestone(mode, day) then
		return 1
	end
	local scaling = INFINITE.RAID_SCALING
	local steps = math.floor(((day :: number) - INFINITE.MILESTONE_DAY) / scaling.STEP_DAYS)
	return 1 + steps * scaling.PER_STEP
end

-- The raid cadence's last day: none for infinite runs.
function RunModeRules.GetRaidFinalDay(mode: unknown): number
	return if RunModeRules.IsInfinite(mode) then math.huge else TOTAL_DAYS
end

return table.freeze(RunModeRules)

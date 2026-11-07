--!strict
-- Pure leaderboard rules: which saved stats may be submitted, how a stored score
-- merges, how a sorted page becomes board rows, value text, and which lobby model
-- shows which board. See docs/specs/lobby-leaderboards.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Config.LeaderboardConfig)

type BoardSpec = LeaderboardConfig.BoardSpec

export type Row = {
	rank: number,
	userId: number,
	value: number,
}

export type Candidate<T> = {
	x: number,
	-- A board key named on the model, if any.
	pinned: string?,
	ref: T,
}

local LeaderboardRules = {}

local function isWhole(value: unknown, maxValue: number): boolean
	return type(value) == "number"
		and value == value
		and value >= 0
		and value <= maxValue
		and value == math.floor(value)
end

-- The score a profile snapshot gives a board, or nil when it can't be trusted.
function LeaderboardRules.ScoreFor(spec: BoardSpec, snapshot: { [string]: unknown }): number?
	local value = snapshot[spec.statField]
	if not isWhole(value, spec.maxValue) then
		return nil
	end
	if spec.key == LeaderboardConfig.WINS_KEY then
		local runs = snapshot[LeaderboardConfig.RUNS_PLAYED_FIELD]
		if type(runs) ~= "number" or (value :: number) > runs then
			return nil
		end
	end
	return value :: number
end

-- Zero scores stay off the boards, and a score this server already wrote isn't sent again.
function LeaderboardRules.ShouldSubmit(lastWritten: number?, value: number): boolean
	return value > 0 and value ~= lastWritten
end

-- UpdateAsync transform: the stats only rise, so a stored score is never lowered. nil
-- keeps the stored value without a write.
function LeaderboardRules.Merge(stored: unknown, value: number): number?
	if type(stored) == "number" and stored == stored and stored >= value then
		return nil
	end
	return value
end

-- GetSortedAsync entries ({ key, value }) to ranked rows, dropping anything malformed.
function LeaderboardRules.ParsePage(entries: unknown, limit: number, maxValue: number): { Row }
	local rows: { Row } = {}
	if type(entries) ~= "table" then
		return rows
	end
	for _, entry in entries :: { any } do
		if #rows >= limit then
			break
		end
		if type(entry) == "table" and type(entry.key) == "string" then
			local userId = tonumber(entry.key)
			local value = entry.value
			if
				userId ~= nil
				and userId > 0
				and userId == math.floor(userId)
				and isWhole(value, maxValue)
				and value > 0
			then
				table.insert(rows, { rank = #rows + 1, userId = userId, value = value })
			end
		end
	end
	return rows
end

-- 15201 -> "15,201".
function LeaderboardRules.Group(value: number): string
	local reversed = string.reverse(string.format("%.0f", math.max(0, value)))
	local grouped = string.gsub(reversed, "(%d%d%d)", "%1,")
	local trimmed = string.gsub(grouped, ",$", "")
	return string.reverse(trimmed)
end

function LeaderboardRules.FormatValue(spec: BoardSpec, value: number): string
	return string.format(spec.valueFormat, LeaderboardRules.Group(value))
end

function LeaderboardRules.FallbackName(userId: number): string
	return string.format(LeaderboardConfig.TEXT.UNKNOWN_NAME_FORMAT, userId)
end

-- Which candidate shows which board key. A model pinned to a key takes it. Only when
-- there is exactly one candidate per key do the rest take the remaining keys in order,
-- left to right (+X); with any other count a guess could draw a board over some other
-- sign, so unpinned models are left alone.
function LeaderboardRules.AssignBoards<T>(candidates: { Candidate<T> }, keys: { string }): { [string]: T }
	local assigned: { [string]: T } = {}
	local known: { [string]: boolean } = {}
	for _, key in keys do
		known[key] = true
	end
	local loose: { Candidate<T> } = {}
	for _, candidate in candidates do
		local pinned = candidate.pinned
		if pinned ~= nil and known[pinned] and assigned[pinned] == nil then
			assigned[pinned] = candidate.ref
		else
			table.insert(loose, candidate)
		end
	end
	if #candidates ~= #keys then
		return assigned
	end
	table.sort(loose, function(a, b)
		return a.x < b.x
	end)
	local index = 1
	for _, key in keys do
		if assigned[key] == nil then
			local candidate = loose[index]
			if candidate == nil then
				break
			end
			assigned[key] = candidate.ref
			index += 1
		end
	end
	return assigned
end

return LeaderboardRules

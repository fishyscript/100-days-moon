--!strict

-- Offline tests for the daily quest rules (docs/specs/lobby-quests.md "Tests").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local QuestRules = require(ReplicatedStorage.Shared.Modules.QuestRules)

local Tests = {}

local DAY = 86400
local NOW = DAY * 400 + 3600

local function profile(balance: number?): any
	return { Currencies = { StarDust = balance or 0 }, Quests = QuestRules.CreateDefault() }
end

function Tests.Run(): { casesTested: number }
	local count = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		count += 1
	end

	-- The pool: every tier has quests, and every quest is complete.
	for _, tier in QuestConfig.TIER_ORDER do
		check((QuestConfig.REWARDS[tier] or 0) > 0, tier .. " has a reward")
	end
	for id, definition in QuestConfig.POOL do
		check(definition.target > 0 and definition.target % 1 == 0, id .. " has a whole target")
		check(table.find(QuestConfig.TIER_ORDER, definition.tier) ~= nil, id .. " has a known tier")
		check(#definition.text > 0 and #definition.text <= 24, id .. " text fits a row")
	end

	-- Picks: three, one per tier, the same every time, varied across days and players.
	local day = QuestRules.GetDay(NOW)
	local picks = QuestRules.PickQuests(42, day)
	check(#picks == #QuestConfig.TIER_ORDER, "one quest per tier")
	for index, id in picks do
		check(QuestConfig.POOL[id].tier == QuestConfig.TIER_ORDER[index], "picks follow the tier order")
	end
	local again = QuestRules.PickQuests(42, day)
	check(table.concat(again, ",") == table.concat(picks, ","), "the same picks for the same player and day")
	local seen: { [string]: boolean } = {}
	for offset = 0, 29 do
		seen[table.concat(QuestRules.PickQuests(42, day + offset), ",")] = true
	end
	local variety = 0
	for _ in seen do
		variety += 1
	end
	check(variety > 5, "picks change across days")
	local players: { [string]: boolean } = {}
	for userId = 1, 30 do
		players[table.concat(QuestRules.PickQuests(userId * 1000003, day), ",")] = true
	end
	local playerVariety = 0
	for _ in players do
		playerVariety += 1
	end
	check(playerVariety > 5, "picks change across players")
	check(#QuestRules.PickQuests(9_000_000_000, day) == 3, "a huge user id still picks")

	-- Progress: counts its kind, caps at the target, ignores others.
	local data = profile(0)
	local easy, medium = picks[1], picks[2]
	local easyKind = QuestConfig.POOL[easy].kind
	local changed = QuestRules.AddProgress(data, 42, easyKind, 1, NOW)
	check(changed and data.Quests.Progress[easy] == 1, "progress counted")
	check(data.Quests.Day == day, "data moved to today")
	QuestRules.AddProgress(data, 42, easyKind, 999, NOW)
	check(data.Quests.Progress[easy] == QuestConfig.POOL[easy].target, "progress caps at the target")
	check(not (QuestRules.AddProgress(data, 42, "NotAKind", 1, NOW)), "unknown kind ignored")
	check(not (QuestRules.AddProgress(data, 42, easyKind, 0 / 0, NOW)), "NaN amount ignored")
	check(not (QuestRules.AddProgress(data, 42, easyKind, -3, NOW)), "negative amount ignored")

	-- Claims.
	local result, reward = QuestRules.Claim(data, 42, medium, NOW)
	check(result == "NotComplete" and reward == 0, "an unfinished quest can't be claimed")
	result, reward = QuestRules.Claim(data, 42, easy, NOW)
	check(result == "Claimed" and reward == QuestConfig.REWARDS.Easy, "a finished quest pays its reward")
	check(data.Currencies.StarDust == QuestConfig.REWARDS.Easy, "coins landed")
	result = QuestRules.Claim(data, 42, easy, NOW)
	check(result == "AlreadyClaimed", "a quest claims once")
	check(data.Currencies.StarDust == QuestConfig.REWARDS.Easy, "no second payment")
	check(not (QuestRules.AddProgress(data, 42, easyKind, 1, NOW)), "a claimed quest stops counting")
	local other: string? = nil
	for id in QuestConfig.POOL do
		if table.find(picks, id) == nil then
			other = id
		end
	end
	result = QuestRules.Claim(data, 42, other :: string, NOW)
	check(result == "Expired", "another player's or day's quest can't be claimed")
	check((QuestRules.Claim(data, 42, "Nope", NOW)) == "Invalid", "unknown id")
	check((QuestRules.Claim(data, 42, 5 :: any, NOW)) == "Invalid", "non-string id")
	check(QuestRules.SavedHasClaim(data.Quests, day, easy), "claim marker")
	check(not QuestRules.SavedHasClaim(data.Quests, day + 1, easy), "claim marker for another day")

	-- Rollover: a finished, unclaimed quest is paid once; claimed ones aren't.
	local rolling = profile(10)
	QuestRules.AddProgress(rolling, 42, QuestConfig.POOL[medium].kind, 999, NOW)
	local tomorrow = NOW + DAY
	local paid = QuestRules.EnsureDay(rolling, 42, tomorrow)
	check(paid == QuestConfig.REWARDS.Medium, "unclaimed finished quest paid at rollover")
	check(rolling.Currencies.StarDust == 10 + QuestConfig.REWARDS.Medium, "rollover coins landed")
	check(rolling.Quests.Day == day + 1 and next(rolling.Quests.Progress) == nil, "fresh day")
	check(QuestRules.EnsureDay(rolling, 42, tomorrow) == 0, "rollover pays once")
	check(QuestRules.EnsureDay(data, 42, tomorrow) == 0, "claimed quests aren't paid again")
	local _, _, claimPaid = QuestRules.Claim(profile(0), 42, easy, NOW)
	check(claimPaid == 0, "a fresh profile pays nothing at rollover")

	-- The day only moves forwards: a clock behind by a little keeps the newer day.
	local ahead = profile(0)
	QuestRules.AddProgress(ahead, 42, QuestConfig.POOL[easy].kind, 1, NOW + DAY)
	check(QuestRules.EnsureDay(ahead, 42, NOW) == 0, "no rollover backwards")
	check(ahead.Quests.Day == day + 1, "the saved day stays ahead")
	-- A save from a later day holds an earlier day's claim.
	check(QuestRules.SavedHasClaim({ Day = day + 1, Claimed = {} }, day, easy), "a later save holds the claim")
	check(not QuestRules.SavedHasClaim({ Day = day - 1, Claimed = {} }, day, easy), "an earlier save doesn't")
	check(not QuestRules.SavedHasClaim(nil, day, easy), "no saved data")

	-- Views.
	local views = QuestRules.GetQuests(QuestRules.Normalize(data.Quests), 42)
	check(#views == 3, "three rows")

	-- Normalize.
	local cleaned = QuestRules.Normalize({
		Day = 2.5,
		Progress = { EatMeals = 1e9, MineHits = 0 / 0, Ghost = 3, DefeatAliens = -2, [5] = 1 },
		Claimed = { EatMeals = true, MineHits = "yes", Ghost = true },
	})
	check(cleaned.Day == -1, "fractional day")
	check(cleaned.Progress.EatMeals == QuestConfig.POOL.EatMeals.target, "huge count capped")
	check(cleaned.Progress.MineHits == nil and cleaned.Progress.Ghost == nil, "NaN and unknown dropped")
	check(cleaned.Progress.DefeatAliens == nil, "negative count dropped")
	check(cleaned.Claimed.EatMeals == true and cleaned.Claimed.MineHits == nil, "only true claims kept")
	check(cleaned.Claimed.Ghost == nil, "unknown claim dropped")
	check(QuestRules.Normalize(nil).Day == -1, "nil data")
	return { casesTested = count }
end

return Tests

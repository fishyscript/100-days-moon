--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Config.LeaderboardConfig)
local LeaderboardRules = require(script.Parent.Parent.Data.LeaderboardRules)

local Tests = {}

local function spec(key: string): LeaderboardConfig.BoardSpec
	for _, board in LeaderboardConfig.BOARDS do
		if board.key == key then
			return board
		end
	end
	error(`no board {key}`)
end

function Tests.Run(): { casesTested: number }
	local casesTested = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		casesTested += 1
	end

	local wins, bestDay, kills = spec("Wins"), spec("BestDay"), spec("Kills")
	local snapshot: { [string]: unknown } =
		{ ready = true, runsPlayed = 12, wins = 3, bestDay = 100, totalEnemyKills = 4567 }

	-- Approved boards and order (chat, 2026-11-07).
	check(#LeaderboardConfig.BOARDS == 3, "There are not three boards")
	check(LeaderboardConfig.BOARDS[1].key == "Wins", "Wins is not the left board")
	check(LeaderboardConfig.BOARDS[2].key == "BestDay", "Best Day is not the centre board")
	check(LeaderboardConfig.BOARDS[3].key == "Kills", "Aliens Defeated is not the right board")
	local storeNames: { [string]: boolean } = {}
	for _, board in LeaderboardConfig.BOARDS do
		check(storeNames[board.storeName] == nil, `Store name {board.storeName} is shared`)
		storeNames[board.storeName] = true
	end

	-- ScoreFor
	check(LeaderboardRules.ScoreFor(wins, snapshot) == 3, "Wins score was not read")
	check(LeaderboardRules.ScoreFor(bestDay, snapshot) == 100, "Best Day score was not read")
	check(LeaderboardRules.ScoreFor(kills, snapshot) == 4567, "Kills score was not read")
	check(LeaderboardRules.ScoreFor(bestDay, { bestDay = 0 / 0 }) == nil, "NaN was accepted")
	check(LeaderboardRules.ScoreFor(bestDay, { bestDay = math.huge }) == nil, "Infinity was accepted")
	check(LeaderboardRules.ScoreFor(bestDay, { bestDay = -1 }) == nil, "A negative score was accepted")
	check(LeaderboardRules.ScoreFor(bestDay, { bestDay = 12.5 }) == nil, "A fraction was accepted")
	check(LeaderboardRules.ScoreFor(bestDay, { bestDay = 65536 }) == nil, "Best Day above its clamp was accepted")
	check(LeaderboardRules.ScoreFor(bestDay, { bestDay = "100" }) == nil, "A string was accepted")
	check(LeaderboardRules.ScoreFor(bestDay, {}) == nil, "A missing stat was accepted")
	check(LeaderboardRules.ScoreFor(wins, { wins = 5, runsPlayed = 4 }) == nil, "More wins than runs was accepted")
	check(LeaderboardRules.ScoreFor(wins, { wins = 5 }) == nil, "Wins without runsPlayed was accepted")
	check(LeaderboardRules.ScoreFor(wins, { wins = 4, runsPlayed = 4 }) == 4, "Winning every run was refused")

	-- ShouldSubmit
	check(not LeaderboardRules.ShouldSubmit(nil, 0), "A zero score was submitted")
	check(LeaderboardRules.ShouldSubmit(nil, 7), "A first score was not submitted")
	check(not LeaderboardRules.ShouldSubmit(7, 7), "The same score was submitted again")
	check(LeaderboardRules.ShouldSubmit(7, 8), "A higher score was not submitted")

	-- Merge
	check(LeaderboardRules.Merge(nil, 5) == 5, "A first write was dropped")
	check(LeaderboardRules.Merge(3, 5) == 5, "A higher score was dropped")
	check(LeaderboardRules.Merge(9, 5) == nil, "A stale write lowered the stored score")
	check(LeaderboardRules.Merge(5, 5) == nil, "An equal score wrote again")
	check(LeaderboardRules.Merge(0 / 0, 5) == 5, "A NaN stored value blocked the write")
	check(LeaderboardRules.Merge("9", 5) == 5, "A non-number stored value blocked the write")

	-- ParsePage
	local rows = LeaderboardRules.ParsePage({
		{ key = "111", value = 90 },
		{ key = "bad", value = 80 },
		{ key = "222", value = 70.5 },
		{ key = "-3", value = 60 },
		{ key = "333", value = 0 },
		{ key = "444", value = 50 },
		{ key = "555", value = 40 },
	}, 3, bestDay.maxValue)
	check(#rows == 3, "The row limit or malformed entries were not handled")
	check(rows[1].userId == 111 and rows[1].rank == 1 and rows[1].value == 90, "Row 1 is wrong")
	check(rows[2].userId == 444 and rows[2].rank == 2, "A malformed entry took a rank")
	check(rows[3].userId == 555 and rows[3].rank == 3, "Row 3 is wrong")
	check(#LeaderboardRules.ParsePage(nil, 10, 10) == 0, "A missing page did not give no rows")
	check(
		#LeaderboardRules.ParsePage({ { key = "1", value = 70000 } }, 10, 65535) == 0,
		"An out-of-range row was shown"
	)

	-- Text
	check(LeaderboardRules.Group(0) == "0", "0 was not formatted")
	check(LeaderboardRules.Group(999) == "999", "999 was not formatted")
	check(LeaderboardRules.Group(1000) == "1,000", "1000 was not formatted")
	check(LeaderboardRules.Group(4_000_000_000) == "4,000,000,000", "The kill clamp was not formatted")
	check(LeaderboardRules.FormatValue(bestDay, 1234) == "Day 1,234", "Best Day text is wrong")
	check(LeaderboardRules.FormatValue(kills, 15201) == "15,201", "Kills text is wrong")
	check(LeaderboardRules.FallbackName(42) == "@42", "Fallback name is wrong")

	-- AssignBoards
	local keys = { "Wins", "BestDay", "Kills" }
	local byPosition = LeaderboardRules.AssignBoards({
		{ x = 319, ref = "right" },
		{ x = 241, ref = "left" },
		{ x = 278, ref = "centre" },
	}, keys)
	check(byPosition.Wins == "left", "The left board is not Wins")
	check(byPosition.BestDay == "centre", "The centre board is not Best Day")
	check(byPosition.Kills == "right", "The right board is not Aliens Defeated")
	local pinned = LeaderboardRules.AssignBoards({
		{ x = 241, ref = "left" },
		{ x = 278, ref = "centre", pinned = "Kills" },
		{ x = 319, ref = "right" },
	}, keys)
	check(pinned.Kills == "centre", "A pinned board was ignored")
	check(pinned.Wins == "left" and pinned.BestDay == "right", "Unpinned boards did not fill in order")
	local unknownPin = LeaderboardRules.AssignBoards({
		{ x = 1, ref = "a", pinned = "Nope" },
		{ x = 2, ref = "b" },
		{ x = 3, ref = "c" },
	}, keys)
	check(unknownPin.Wins == "a", "An unknown pin was not treated as unpinned")
	local short = LeaderboardRules.AssignBoards({ { x = 1, ref = "only" } }, keys)
	check(next(short) == nil, "A lone unpinned model was guessed at")
	local extraSign = LeaderboardRules.AssignBoards({
		{ x = 200, ref = "otherSign" },
		{ x = 241, ref = "left" },
		{ x = 278, ref = "centre" },
		{ x = 319, ref = "right" },
	}, keys)
	check(next(extraSign) == nil, "A fourth unpinned sign was drawn over")
	local extraPinned = LeaderboardRules.AssignBoards({
		{ x = 200, ref = "otherSign" },
		{ x = 241, ref = "left", pinned = "Wins" },
		{ x = 278, ref = "centre", pinned = "BestDay" },
		{ x = 319, ref = "right", pinned = "Kills" },
	}, keys)
	check(
		extraPinned.Wins == "left" and extraPinned.BestDay == "centre" and extraPinned.Kills == "right",
		"Pinned boards were not bound beside an extra sign"
	)
	local doublePin = LeaderboardRules.AssignBoards({
		{ x = 1, ref = "first", pinned = "Wins" },
		{ x = 2, ref = "second", pinned = "Wins" },
		{ x = 3, ref = "third" },
	}, keys)
	check(doublePin.Wins == "first", "A repeated pin replaced the first model")

	return { casesTested = casesTested }
end

return Tests

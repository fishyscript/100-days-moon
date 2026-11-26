--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.PlayAgainRules)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end
	local crew = { 1, 2, 3 }
	local r = Rules.Resolve(crew, {}, {}, 0, 15)
	check(not r.done and #r.voters == 0 and #r.others == 3, "nobody chose yet: keep waiting")
	r = Rules.Resolve(crew, { [1] = true }, {}, 5, 15)
	check(not r.done and #r.voters == 1 and r.voters[1] == 1, "one vote: still waiting for the rest")
	r = Rules.Resolve(crew, { [1] = true, [2] = true, [3] = true }, {}, 5, 15)
	check(r.done and #r.voters == 3 and #r.others == 0, "everyone voted: go now, all together")
	r = Rules.Resolve(crew, { [1] = true, [3] = true }, { [2] = true }, 5, 15)
	check(r.done and #r.voters == 2 and #r.others == 1 and r.others[1] == 2, "all chose: voters go, lobby-goer leaves")
	r = Rules.Resolve(crew, {}, { [1] = true, [2] = true, [3] = true }, 5, 15)
	check(r.done and #r.voters == 0 and #r.others == 3, "everyone chose the lobby: nobody rematches")
	r = Rules.Resolve(crew, { [2] = true }, {}, 15, 15)
	check(r.done and #r.voters == 1 and #r.others == 2, "timeout with one vote: that voter goes, others to lobby")
	r = Rules.Resolve(crew, {}, {}, 16, 15)
	check(r.done and #r.voters == 0, "timeout with no votes: everyone to the lobby")
	r = Rules.Resolve({}, {}, {}, 0, 15)
	check(r.done, "nobody left on the end screen ends the vote")
	r = Rules.Resolve(crew, { [99] = true }, {}, 0, 15)
	check(not r.done and #r.voters == 0, "a vote from someone not on the screen doesn't count")
	r = Rules.Resolve(crew, {}, {}, 0 / 0, 15)
	check(not r.done, "a NaN clock doesn't end the vote early")

	local lobby, gamePlace = 111, 222
	check(Rules.IsAcceptedJoinSource(lobby, nil, lobby, gamePlace, "Rematch"), "from the lobby")
	check(Rules.IsAcceptedJoinSource(gamePlace, "Rematch", lobby, gamePlace, "Rematch"), "a rematch from the game")
	check(not Rules.IsAcceptedJoinSource(gamePlace, nil, lobby, gamePlace, "Rematch"), "game without the rematch tag")
	check(not Rules.IsAcceptedJoinSource(gamePlace, "Other", lobby, gamePlace, "Rematch"), "game with another tag")
	check(not Rules.IsAcceptedJoinSource(333, "Rematch", lobby, gamePlace, "Rematch"), "another place with the tag")
	check(not Rules.IsAcceptedJoinSource(nil, nil, lobby, gamePlace, "Rematch"), "no source place")
	return { casesTested = cases }
end

return Tests

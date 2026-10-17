--!strict

local Tests = {}

function Tests.Run(): { casesTested: number }
	local module = script.Parent.Parent.Modules:FindFirstChild("LobbyRosterRules")
	assert(module and module:IsA("ModuleScript"), "Authored roster rules are not installed")
	local Rules = require(module)
	local cases = 0
	local function check(value: boolean, message: string)
		assert(value, message)
		cases += 1
	end
	check(Rules.FormatUsername("Moon") == "@Moon", "Short username changed")
	check(Rules.FormatUsername(string.rep("a", 19)) == "@" .. string.rep("a", 19), "19-character username truncated")
	check(Rules.FormatUsername(string.rep("a", 20)) == "@" .. string.rep("a", 16) .. "...", "Username cap excludes @")
	check(#Rules.FormatUsername(string.rep("b", 40)) == 20, "Long username exceeded 20 characters")
	check(Rules.GetAction(1, 1, 1, false) == "Disband", "Leader cannot disband")
	check(Rules.GetAction(1, 1, 2, false) == "Kick", "Leader cannot kick member")
	check(Rules.GetAction(2, 1, 2, false) == "Leave", "Member cannot leave")
	check(Rules.GetAction(2, 1, 1, false) == nil, "Member can remove leader")
	check(Rules.GetAction(2, 1, 3, false) == nil, "Member can remove another member")
	check(Rules.GetAction(1, 1, 2, true) == nil, "Teleport lock permits removal")
	return { casesTested = cases }
end

return Tests

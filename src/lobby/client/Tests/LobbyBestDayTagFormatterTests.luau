--!strict

local Formatter = require(script.Parent.Parent.Modules.LobbyBestDayTagFormatter)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local casesTested = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		casesTested += 1
	end

	check(Formatter.GetText(42) == "42", "Authored calendar tag did not use a number-only label")
	check(Formatter.GetText(0) == "0", "New-player best day was not rendered")
	check(Formatter.GetText(100) == "100", "Day 100 was not rendered")
	check(Formatter.GetText(-1) == nil, "Negative best day was rendered")
	check(Formatter.GetText(42.5) == nil, "Fractional best day was rendered")
	check(Formatter.GetText(math.huge) == nil, "Infinite best day was rendered")

	return { casesTested = casesTested }
end

return Tests

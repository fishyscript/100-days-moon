--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.SackInputRules)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end
	check(Rules.ResolveStoreKey(false, "Storable", true, 3) == nil, "no bracelet held: F does nothing")
	check(Rules.ResolveStoreKey(true, "Storable", false, 0) == "StoreCarried", "carrying ore stores it")
	check(Rules.ResolveStoreKey(true, "Storable", true, 3) == "StoreCarried", "carrying beats aiming and taking out")
	check(Rules.ResolveStoreKey(true, "Other", true, 3) == nil, "carrying something unstorable does nothing")
	check(Rules.ResolveStoreKey(true, "None", true, 3) == "StoreAimed", "aiming at ore stores it")
	check(Rules.ResolveStoreKey(true, "None", false, 3) == "TakeOut", "empty hands take out")
	check(Rules.ResolveStoreKey(true, "None", false, 1) == "TakeOut", "one stored item takes out")
	check(Rules.ResolveStoreKey(true, "None", false, 0) == nil, "empty bracelet does nothing")
	check(Rules.ResolveStoreKey(true, "None", false, 0 / 0) == nil, "NaN count reads as empty")
	check(Rules.ResolveStoreKey(true, "None", false, "3") == nil, "non-number count reads as empty")
	check(Rules.ResolveStoreKey(true, "None", false, nil) == nil, "missing count reads as empty")
	return { casesTested = cases }
end

return Tests

--!strict
local Transaction = require(script.Parent.Parent.Modules.OutcropRewardTransaction)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local cases = 0
	for failureIndex = 0, 4 do
		for _, throws in { false, true } do
			local created, removed = {}, {}
			local success = Transaction.TrySpawn(4, function(index: number): number?
				if index == failureIndex then
					if throws then
						error("simulated creation failure")
					end
					return nil
				end
				table.insert(created, index)
				return index
			end, function(item: number)
				table.insert(removed, item)
			end)
			assert(success == (failureIndex == 0))
			assert(#removed == (if success then 0 else #created))
			for _, item in created do
				assert(success or table.find(removed, item) ~= nil)
			end
			cases += 1
		end
	end
	return { casesTested = cases }
end
return Tests

--!strict
local Transaction = {}

-- Callbacks must not yield: failed creation rolls back before an item can be collected.
function Transaction.TrySpawn<T>(count: number, spawn: (number) -> T?, rollback: (T) -> ()): (boolean, string?)
	local created: { T } = {}
	local ok, reason = pcall(function()
		for index = 1, count do
			local item = spawn(index)
			assert(item ~= nil, "Reward creation returned no item")
			table.insert(created, item :: T)
		end
	end)
	if not ok then
		for _, item in created do
			rollback(item)
		end
		return false, tostring(reason)
	end
	return true, nil
end

return table.freeze(Transaction)

--!strict

local RaidWaveFocusRules = {}

function RaidWaveFocusRules.AssignUserIds(userIds: { number }, targetCount: number): { [number]: number }
	if targetCount ~= targetCount or targetCount == math.huge or targetCount < 1 or targetCount % 1 ~= 0 then
		error("[RaidWaveFocusRules] targetCount must be a positive integer", 2)
	end

	local orderedUserIds = table.clone(userIds)
	local seenUserIds: { [number]: boolean } = {}
	for _, userId in orderedUserIds do
		if
			userId ~= userId
			or userId == math.huge
			or userId == -math.huge
			or userId % 1 ~= 0
			or seenUserIds[userId]
		then
			error("[RaidWaveFocusRules] userIds must contain unique integers", 2)
		end
		seenUserIds[userId] = true
	end
	table.sort(orderedUserIds)
	local assignments: { [number]: number } = {}
	for index, userId in orderedUserIds do
		assignments[userId] = (index - 1) % targetCount + 1
	end
	return assignments
end

return table.freeze(RaidWaveFocusRules)

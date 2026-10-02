--!strict

local Rules = {}

function Rules.CapacityFraction(used: number, capacity: number): number
	if used ~= used or capacity ~= capacity or capacity <= 0 or capacity == math.huge then
		return 0
	end
	return math.clamp(used / capacity, 0, 1)
end

function Rules.SegmentFraction(fraction: number, index: number): number
	return math.clamp(fraction * 5 - (index - 1), 0, 1)
end

return Rules

--!strict

local Formatter = {}

function Formatter.GetText(value: any): string?
	if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge or value < 0 or value % 1 ~= 0 then
		return nil
	end

	return string.format("🗓️ %d", value)
end

return table.freeze(Formatter)

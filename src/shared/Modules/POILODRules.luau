--!strict

local Config = require(script.Parent.Parent.Config.POILODConfig)
local Rules = {}

function Rules.Select(distance: number, previous: number?, revealed: boolean, nearOverride: number?): number?
	if not revealed or distance ~= distance or distance < 0 or distance == math.huge then
		return nil
	end
	local near = if nearOverride ~= nil
		then math.min(nearOverride, Config.NEAR_DISTANCE_STUDS)
		else Config.NEAR_DISTANCE_STUDS
	local far = Config.FAR_DISTANCE_STUDS
	local margin = Config.HYSTERESIS_STUDS
	if previous == 0 and distance <= near + margin then
		return 0
	elseif previous == 1 and distance >= near - margin and distance <= far + margin then
		return 1
	elseif previous == 2 and distance >= far - margin then
		return 2
	end
	return if distance < near then 0 elseif distance < far then 1 else 2
end

return table.freeze(Rules)

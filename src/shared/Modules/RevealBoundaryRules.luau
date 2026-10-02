--!strict
local Rules = {}

local function positiveFinite(value: any): boolean
	return type(value) == "number" and value > 0 and value < math.huge
end

function Rules.AcceptRadius(previous: number?, candidate: number?, ready: boolean): (number?, number?)
	if not ready or not positiveFinite(candidate) then
		return previous, nil
	end
	if previous == nil then
		return candidate, nil
	end
	if (candidate :: number) > previous then
		return candidate, previous
	end
	return previous, nil
end

function Rules.IsWarningVisible(wasVisible: boolean, distance: number, threshold: number, hysteresis: number): boolean
	return distance <= threshold + (if wasVisible then hysteresis else 0)
end

function Rules.GetArc(radius: number, angle: number, segmentCount: number, spacing: number): (number, number)
	if not positiveFinite(radius) or not positiveFinite(spacing) or segmentCount < 3 then
		return 0, 0
	end
	local step = math.min(math.pi * 2 / segmentCount, spacing / radius)
	local middle = math.floor(angle / step + 0.5) * step
	return middle - segmentCount * step * 0.5, step
end

return table.freeze(Rules)

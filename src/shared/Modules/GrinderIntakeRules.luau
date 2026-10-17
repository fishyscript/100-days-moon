--!strict

local GrinderIntakeRules = {}
local EPSILON = 1e-5

local function finite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

function GrinderIntakeRules.IsInside(position: Vector3, intakeCFrame: CFrame, intakeSize: Vector3): boolean
	local point = intakeCFrame:PointToObjectSpace(position)
	local half = intakeSize * 0.5
	return finite(point.X)
		and finite(point.Y)
		and finite(point.Z)
		and math.abs(point.X) <= half.X
		and math.abs(point.Y) <= half.Y
		and math.abs(point.Z) <= half.Z
end

-- The open tray front is local -Z; side/rear approaches never authorize assisted capture.
function GrinderIntakeRules.IntersectFrontSegment(
	origin: Vector3,
	destination: Vector3,
	intakeCFrame: CFrame,
	intakeSize: Vector3
): Vector3?
	local start = intakeCFrame:PointToObjectSpace(origin)
	local finish = intakeCFrame:PointToObjectSpace(destination)
	local half = intakeSize * 0.5
	local delta = finish - start
	if
		not finite(delta.Magnitude)
		or intakeSize.X <= 0
		or intakeSize.Y <= 0
		or intakeSize.Z <= 0
		or start.Z > -half.Z + EPSILON
		or delta.Z <= EPSILON
	then
		return nil
	end
	local t = (-half.Z - start.Z) / delta.Z
	if not finite(t) or t < 0 or t > 1 then
		return nil
	end
	local point = start + delta * t
	if math.abs(point.X) > half.X or math.abs(point.Y) > half.Y then
		return nil
	end
	return intakeCFrame:PointToWorldSpace(point)
end

return table.freeze(GrinderIntakeRules)

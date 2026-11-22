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

-- The loose-ore capture zone around the whole grinder (docs/specs/playtest-2026-11-22-features.md,
-- part 1): its bounding box grown by `margin` on every horizontal side, raised `above` over the
-- top and lowered `below` under the base, in the box's own frame. Nil for any invalid input.
function GrinderIntakeRules.ResolveCaptureZone(
	boundsCFrame: CFrame,
	boundsSize: Vector3,
	margin: number,
	above: number,
	below: number
): (CFrame?, Vector3?)
	local position = boundsCFrame.Position
	if
		not finite(position.X)
		or not finite(position.Y)
		or not finite(position.Z)
		or not finite(boundsSize.X)
		or not finite(boundsSize.Y)
		or not finite(boundsSize.Z)
		or boundsSize.X <= 0
		or boundsSize.Y <= 0
		or boundsSize.Z <= 0
		or not finite(margin)
		or not finite(above)
		or not finite(below)
		or margin < 0
		or above < 0
		or below < 0
	then
		return nil, nil
	end
	local size = Vector3.new(boundsSize.X + margin * 2, boundsSize.Y + above + below, boundsSize.Z + margin * 2)
	return boundsCFrame * CFrame.new(0, (above - below) * 0.5, 0), size
end

return table.freeze(GrinderIntakeRules)

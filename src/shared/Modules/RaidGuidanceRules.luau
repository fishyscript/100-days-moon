--!strict

local RaidGuidanceRules = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

function RaidGuidanceRules.SelectNearest(origin: Vector3, candidates: { Vector3 }): (Vector3?, number)
	if typeof(origin) ~= "Vector3" or not isFiniteVector3(origin) then
		return nil, math.huge
	end

	local nearest: Vector3? = nil
	local nearestDistance = math.huge
	for _, candidate in candidates do
		if typeof(candidate) ~= "Vector3" or not isFiniteVector3(candidate) then
			continue
		end
		local distance = (candidate - origin).Magnitude
		if distance < nearestDistance then
			nearest = candidate
			nearestDistance = distance
		end
	end

	return nearest, nearestDistance
end

function RaidGuidanceRules.ShouldShow(
	currentlyVisible: boolean,
	distanceStuds: number,
	showDistanceStuds: number,
	hideDistanceStuds: number
): boolean
	if
		type(currentlyVisible) ~= "boolean"
		or not isFiniteNumber(distanceStuds)
		or distanceStuds < 0
		or not isFiniteNumber(showDistanceStuds)
		or not isFiniteNumber(hideDistanceStuds)
		or hideDistanceStuds < 0
		or showDistanceStuds <= hideDistanceStuds
	then
		return false
	end

	return if currentlyVisible then distanceStuds > hideDistanceStuds else distanceStuds >= showDistanceStuds
end

-- Rotation in degrees for chevron art drawn pointing right; a zero direction points up.
function RaidGuidanceRules.GetPointingRotation(direction: Vector2): number
	if not isFiniteNumber(direction.X) or not isFiniteNumber(direction.Y) or direction.Magnitude < 1e-6 then
		return -90
	end
	return math.deg(math.atan2(direction.Y, direction.X))
end

-- Where the label's center sits from the chevron's center: out along `side` until a box of
-- `halfSize` clears the chevron's radius plus the gap. A zero side puts it to the right.
function RaidGuidanceRules.GetLabelOffset(side: Vector2, chevronRadius: number, gap: number, halfSize: Vector2): Vector2
	local length = side.Magnitude
	local unit = if isFiniteNumber(length) and length > 1e-6 then side / length else Vector2.new(1, 0)
	local reach = chevronRadius + gap + math.abs(unit.X) * halfSize.X + math.abs(unit.Y) * halfSize.Y
	return unit * reach
end

-- The label's text aligns away from the chevron when it sits clearly to one side.
function RaidGuidanceRules.GetLabelAlignment(side: Vector2, threshold: number): "Left" | "Right" | "Center"
	local length = side.Magnitude
	if not isFiniteNumber(length) or length <= 1e-6 then
		return "Left"
	end
	local x = side.X / length
	if x >= threshold then
		return "Left"
	elseif x <= -threshold then
		return "Right"
	end
	return "Center"
end

-- Moves a marker out of the obstacles it overlaps, toward the screen center along whichever
-- axis needs less travel. The marker is its center (x, y) plus a box given as offsets from it;
-- each obstacle is { minX, minY, maxX, maxY }. It repeats until nothing overlaps, at most once
-- per obstacle, so stepping out of one can't leave it inside another.
function RaidGuidanceRules.AvoidObstacles(
	x: number,
	y: number,
	box: { number },
	obstacles: { { number } },
	centerX: number,
	centerY: number,
	gap: number
): (number, number)
	for _ = 1, #obstacles do
		local moved = false
		for _, obstacle in obstacles do
			local left, top, right, bottom = x + box[1], y + box[2], x + box[3], y + box[4]
			if left < obstacle[3] and right > obstacle[1] and top < obstacle[4] and bottom > obstacle[2] then
				local dx = if centerX >= x then obstacle[3] + gap - left else obstacle[1] - gap - right
				local dy = if centerY >= y then obstacle[4] + gap - top else obstacle[2] - gap - bottom
				if math.abs(dx) <= math.abs(dy) then
					x += dx
				else
					y += dy
				end
				moved = true
			end
		end
		if not moved then
			break
		end
	end
	return x, y
end

function RaidGuidanceRules.IsGuidanceState(state: any, firstContact: boolean, states: { [string]: string }): boolean
	return not firstContact and (state == states.DROPPING or state == states.ACTIVE or state == states.INTERMISSION)
end

return table.freeze(RaidGuidanceRules)

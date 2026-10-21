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

function RaidGuidanceRules.IsGuidanceState(state: any, firstContact: boolean, states: { [string]: string }): boolean
	return not firstContact and (state == states.DROPPING or state == states.ACTIVE or state == states.INTERMISSION)
end

return table.freeze(RaidGuidanceRules)

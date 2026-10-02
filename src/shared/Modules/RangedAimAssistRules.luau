--!strict

export type Candidate = {
	target: Model,
	aimPosition: Vector3,
	screenDistancePixels: number,
	worldDistanceStuds: number,
	stableId: string,
}

local RangedAimAssistRules = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isValidCandidate(
	candidate: Candidate,
	maximumScreenDistance: number,
	maximumWorldDistance: number
): boolean
	return candidate.target ~= nil
		and typeof(candidate.aimPosition) == "Vector3"
		and isFiniteNumber(candidate.aimPosition.X)
		and isFiniteNumber(candidate.aimPosition.Y)
		and isFiniteNumber(candidate.aimPosition.Z)
		and isFiniteNumber(candidate.screenDistancePixels)
		and candidate.screenDistancePixels >= 0
		and candidate.screenDistancePixels <= maximumScreenDistance
		and isFiniteNumber(candidate.worldDistanceStuds)
		and candidate.worldDistanceStuds >= 0
		and candidate.worldDistanceStuds <= maximumWorldDistance
		and type(candidate.stableId) == "string"
end

local function isBetterCandidate(candidate: Candidate, current: Candidate?): boolean
	if current == nil then
		return true
	end
	if candidate.screenDistancePixels ~= current.screenDistancePixels then
		return candidate.screenDistancePixels < current.screenDistancePixels
	end
	if candidate.worldDistanceStuds ~= current.worldDistanceStuds then
		return candidate.worldDistanceStuds < current.worldDistanceStuds
	end
	return candidate.stableId < current.stableId
end

function RangedAimAssistRules.SelectBest(
	candidates: { Candidate },
	maximumScreenDistance: number,
	maximumWorldDistance: number
): Candidate?
	if
		not isFiniteNumber(maximumScreenDistance)
		or maximumScreenDistance <= 0
		or not isFiniteNumber(maximumWorldDistance)
		or maximumWorldDistance <= 0
	then
		return nil
	end

	local selected: Candidate? = nil
	for _, candidate in candidates do
		if
			isValidCandidate(candidate, maximumScreenDistance, maximumWorldDistance)
			and isBetterCandidate(candidate, selected)
		then
			selected = candidate
		end
	end
	return selected
end

return table.freeze(RangedAimAssistRules)

--!strict

local GeneratorRevealRules = {}

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isInteger(value: number): boolean
	return isFiniteNumber(value) and value % 1 == 0
end

function GeneratorRevealRules.ShouldPresent(
	previousLevel: number,
	nextLevel: number,
	firstActiveLevel: number,
	maximumLevel: number,
	previousRadius: number,
	nextRadius: number
): boolean
	return isInteger(previousLevel)
		and isInteger(nextLevel)
		and isInteger(firstActiveLevel)
		and isInteger(maximumLevel)
		and firstActiveLevel >= 1
		and maximumLevel >= firstActiveLevel
		and nextLevel >= firstActiveLevel
		and nextLevel <= maximumLevel
		and nextLevel > previousLevel
		and isFiniteNumber(previousRadius)
		and previousRadius > 0
		and isFiniteNumber(nextRadius)
		and nextRadius > previousRadius
end

function GeneratorRevealRules.IsRevealStateReady(
	levelReady: boolean,
	explorationRadius: number?,
	targetRadius: number,
	tolerance: number
): boolean
	return levelReady
		and explorationRadius ~= nil
		and isFiniteNumber(explorationRadius)
		and isFiniteNumber(targetRadius)
		and targetRadius > 0
		and isFiniteNumber(tolerance)
		and tolerance >= 0
		and math.abs(explorationRadius - targetRadius) <= tolerance
end

function GeneratorRevealRules.GetSegmentChordLength(radius: number, segmentCount: number): number
	if not isFiniteNumber(radius) or radius <= 0 or not isInteger(segmentCount) or segmentCount < 3 then
		return 0
	end
	return 2 * radius * math.tan(math.pi / segmentCount)
end

function GeneratorRevealRules.GetBoundaryColliderRadius(boundaryRadius: number, colliderThickness: number): number
	if
		not isFiniteNumber(boundaryRadius)
		or boundaryRadius <= 0
		or not isFiniteNumber(colliderThickness)
		or colliderThickness <= 0
	then
		return 0
	end
	return boundaryRadius + colliderThickness * 0.5
end

return table.freeze(GeneratorRevealRules)

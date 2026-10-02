--!strict

export type InputValues = { [string]: number }

local OrganicProcessorRules = {}

local ENEMY_CORPSE_KIND = "EnemyCorpse"
local MINIMUM_PART_AXIS = 0.001

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function resolvePositiveValue(value: number?): number?
	if value == nil or not isFiniteNumber(value) or value <= 0 then
		return nil
	end

	return value
end

function OrganicProcessorRules.ResolveInputValue(
	itemType: string?,
	storedKind: string?,
	inputValues: InputValues,
	enemyCorpseFuelValue: number
): number?
	if storedKind == ENEMY_CORPSE_KIND then
		return resolvePositiveValue(enemyCorpseFuelValue)
	end

	if itemType == nil or itemType == "" then
		return nil
	end

	return resolvePositiveValue(inputValues[itemType])
end

function OrganicProcessorRules.CanAcceptFuel(currentFuel: number, capacity: number, fuelValue: number): boolean
	if
		not isFiniteNumber(currentFuel)
		or currentFuel < 0
		or not isFiniteNumber(capacity)
		or capacity <= 0
		or currentFuel > capacity
		or not isFiniteNumber(fuelValue)
		or fuelValue <= 0
	then
		return false
	end

	return fuelValue <= capacity - currentFuel
end

function OrganicProcessorRules.ConsumeProductionFuel(currentFuel: number, fuelCost: number): number?
	if
		not isFiniteNumber(currentFuel)
		or currentFuel < 0
		or not isFiniteNumber(fuelCost)
		or fuelCost <= 0
		or currentFuel < fuelCost
	then
		return nil
	end

	return currentFuel - fuelCost
end

function OrganicProcessorRules.GetOutputCFrame(baseCFrame: CFrame, zeroBasedSlot: number, verticalStep: number): CFrame?
	if
		not isFiniteNumber(zeroBasedSlot)
		or zeroBasedSlot < 0
		or zeroBasedSlot % 1 ~= 0
		or not isFiniteNumber(verticalStep)
		or verticalStep < 0
	then
		return nil
	end

	return baseCFrame * CFrame.new(0, zeroBasedSlot * verticalStep, 0)
end

function OrganicProcessorRules.ResolveFuelBar(
	maxSize: Vector3,
	maxCFrame: CFrame,
	ratio: number,
	minimumHeight: number
): (Vector3, CFrame)
	local resolvedMaximumHeight = math.max(maxSize.Y, MINIMUM_PART_AXIS)
	local resolvedMinimumHeight = if isFiniteNumber(minimumHeight)
		then math.clamp(minimumHeight, MINIMUM_PART_AXIS, resolvedMaximumHeight)
		else MINIMUM_PART_AXIS
	local resolvedRatio = if isFiniteNumber(ratio) then math.clamp(ratio, 0, 1) else 0
	local resolvedHeight = resolvedMinimumHeight + (resolvedMaximumHeight - resolvedMinimumHeight) * resolvedRatio
	local resolvedSize =
		Vector3.new(math.max(maxSize.X, MINIMUM_PART_AXIS), resolvedHeight, math.max(maxSize.Z, MINIMUM_PART_AXIS))
	local centerOffsetY = -(resolvedMaximumHeight - resolvedHeight) * 0.5

	return resolvedSize, maxCFrame * CFrame.new(0, centerOffsetY, 0)
end

return table.freeze(OrganicProcessorRules)

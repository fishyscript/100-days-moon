--!strict

local LevelBoundaryRules = require(script.Parent.Parent.Modules.LevelBoundaryRules)

export type TestReport = {
	casesTested: number,
}

local LevelBoundaryRulesTests = {}

local EPSILON = 1e-5

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[LevelBoundaryRulesTests] {message}`, 3)
	end
end

local function expectNear(actual: number, expected: number, message: string)
	expect(math.abs(actual - expected) <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function expectVectorNear(actual: Vector3, expected: Vector3, message: string)
	expect((actual - expected).Magnitude <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

function LevelBoundaryRulesTests.Run(): TestReport
	local center = Vector3.new(10, 20, -30)
	local radius = 100
	local inset = 4
	local casesTested = 0

	expect(LevelBoundaryRules.ResolveCorrection(center, center, radius, inset) == nil, "center was corrected")
	expect(
		LevelBoundaryRules.ResolveCorrection(center + Vector3.new(40, 500, 20), center, radius, inset) == nil,
		"inside position was corrected"
	)
	expect(
		LevelBoundaryRules.ResolveCorrection(center + Vector3.new(radius, 8, 0), center, radius, inset) == nil,
		"exact boundary position was corrected"
	)
	casesTested += 3

	local cardinalPosition = center + Vector3.new(radius + 0.01, 37, 0)
	local cardinalCorrection = LevelBoundaryRules.ResolveCorrection(cardinalPosition, center, radius, inset)
	expect(cardinalCorrection ~= nil, "cardinal crossing was not corrected")
	expectVectorNear(
		cardinalCorrection :: Vector3,
		Vector3.new(center.X + radius - inset, cardinalPosition.Y, center.Z),
		"cardinal correction changed direction or height"
	)
	casesTested += 2

	local diagonalDirection = Vector3.new(1, 0, 1).Unit
	local diagonalPosition = center + diagonalDirection * (radius + 25) + Vector3.new(0, 120, 0)
	local diagonalCorrection = LevelBoundaryRules.ResolveCorrection(diagonalPosition, center, radius, inset)
	expect(diagonalCorrection ~= nil, "diagonal crossing was not corrected")
	local correctedDiagonal = diagonalCorrection :: Vector3
	local correctedHorizontal = Vector3.new(correctedDiagonal.X - center.X, 0, correctedDiagonal.Z - center.Z)
	expectNear(correctedHorizontal.Magnitude, radius - inset, "diagonal correction radius changed")
	expectVectorNear(correctedHorizontal.Unit, diagonalDirection, "diagonal correction direction changed")
	expectNear(correctedDiagonal.Y, diagonalPosition.Y, "diagonal correction changed height")
	casesTested += 4

	local invalidVector = Vector3.new(0 / 0, 0, 0)
	expect(LevelBoundaryRules.ResolveCorrection(cardinalPosition, center, 0, inset) == nil, "zero radius was accepted")
	expect(
		LevelBoundaryRules.ResolveCorrection(cardinalPosition, center, radius, -1) == nil,
		"negative inset was accepted"
	)
	expect(
		LevelBoundaryRules.ResolveCorrection(cardinalPosition, center, radius, radius) == nil,
		"inset equal to radius was accepted"
	)
	expect(
		LevelBoundaryRules.ResolveCorrection(invalidVector, center, radius, inset) == nil,
		"non-finite position was accepted"
	)
	expect(
		LevelBoundaryRules.ResolveCorrection(cardinalPosition, invalidVector, radius, inset) == nil,
		"non-finite center was accepted"
	)
	casesTested += 5

	local outsidePosition = center + Vector3.new(120, 0, 0)
	expectVectorNear(
		LevelBoundaryRules.RemoveOutwardHorizontalVelocity(outsidePosition, center, Vector3.new(20, 7, 5)),
		Vector3.new(0, 7, 5),
		"outward velocity was not removed cleanly"
	)
	expectVectorNear(
		LevelBoundaryRules.RemoveOutwardHorizontalVelocity(outsidePosition, center, Vector3.new(-20, 7, 5)),
		Vector3.new(-20, 7, 5),
		"inward velocity changed"
	)
	expectVectorNear(
		LevelBoundaryRules.RemoveOutwardHorizontalVelocity(outsidePosition, center, Vector3.new(0, 7, 5)),
		Vector3.new(0, 7, 5),
		"tangential velocity changed"
	)
	expectVectorNear(
		LevelBoundaryRules.RemoveOutwardHorizontalVelocity(center, center, Vector3.new(20, 7, 5)),
		Vector3.new(20, 7, 5),
		"velocity changed at the center"
	)
	expectVectorNear(
		LevelBoundaryRules.RemoveOutwardHorizontalVelocity(outsidePosition, center, invalidVector),
		Vector3.zero,
		"non-finite velocity was not made safe"
	)
	casesTested += 5

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[LevelBoundaryRulesTests] Passed {report.casesTested} containment cases`)
	return report
end

return table.freeze(LevelBoundaryRulesTests)

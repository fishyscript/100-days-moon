--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OrganicProcessorRules = require(ReplicatedStorage.Shared.Modules.OrganicProcessorRules)

export type TestReport = {
	inputCasesTested: number,
	fuelCasesTested: number,
	geometryCasesTested: number,
}

local OrganicProcessorTests = {}

local EPSILON = 1e-5

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[OrganicProcessorTests] {message}`, 3)
	end
end

local function expectNear(actual: number, expected: number, message: string)
	expect(math.abs(actual - expected) <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function expectVectorNear(actual: Vector3, expected: Vector3, message: string)
	expect((actual - expected).Magnitude <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

function OrganicProcessorTests.Run(): TestReport
	local inputValues: OrganicProcessorRules.InputValues = {
		CarbonCore = 20,
	}

	expect(
		OrganicProcessorRules.ResolveInputValue("CarbonCore", nil, inputValues, 40) == 20,
		"configured Carbon input was rejected"
	)
	expect(
		OrganicProcessorRules.ResolveInputValue("SwordAlien", "EnemyCorpse", inputValues, 40) == 40,
		"enemy corpse input was rejected"
	)
	expect(
		OrganicProcessorRules.ResolveInputValue(nil, "EnemyCorpse", inputValues, 40) == 40,
		"enemy corpse required an item type"
	)
	expect(
		OrganicProcessorRules.ResolveInputValue("SwordAlien", "WorldItem", inputValues, 40) == nil,
		"non-corpse input used the corpse fuel value"
	)
	expect(
		OrganicProcessorRules.ResolveInputValue("Iron_Fragment", nil, inputValues, 40) == nil,
		"unconfigured input was accepted"
	)
	expect(
		OrganicProcessorRules.ResolveInputValue("CarbonCore", nil, inputValues, 0) == 20,
		"invalid corpse configuration affected ordinary inputs"
	)
	expect(
		OrganicProcessorRules.ResolveInputValue(nil, "EnemyCorpse", inputValues, 0) == nil,
		"invalid corpse fuel value was accepted"
	)

	expect(OrganicProcessorRules.CanAcceptFuel(20, 100, 40), "valid fuel addition was rejected")
	expect(OrganicProcessorRules.CanAcceptFuel(60, 100, 40), "exact-capacity input was rejected")
	expect(not OrganicProcessorRules.CanAcceptFuel(80, 100, 40), "overflowing input was accepted")
	expect(not OrganicProcessorRules.CanAcceptFuel(100, 100, 20), "full processor accepted fuel")
	expect(not OrganicProcessorRules.CanAcceptFuel(0 / 0, 100, 20), "NaN fuel state was accepted")
	expect(not OrganicProcessorRules.CanAcceptFuel(0, 100, -1), "negative fuel value was accepted")

	expectNear(OrganicProcessorRules.ConsumeProductionFuel(60, 20) :: number, 40, "production remaining fuel")
	expect(
		OrganicProcessorRules.ConsumeProductionFuel(20, 20) == 0,
		"production consuming the exact remaining fuel failed"
	)
	expect(OrganicProcessorRules.ConsumeProductionFuel(19, 20) == nil, "underfunded production was accepted")
	expect(OrganicProcessorRules.ConsumeProductionFuel(20, -1) == nil, "invalid production cost was accepted")

	local outputOrigin = CFrame.new(4, 8, -2) * CFrame.Angles(0, 0, math.rad(90))
	local thirdSlot = OrganicProcessorRules.GetOutputCFrame(outputOrigin, 3, 0.5)
	expect(thirdSlot ~= nil, "valid output slot did not resolve")
	expectVectorNear(
		(thirdSlot :: CFrame).Position,
		(outputOrigin * CFrame.new(0, 1.5, 0)).Position,
		"output stack did not follow the attachment's local Y axis"
	)
	expect(OrganicProcessorRules.GetOutputCFrame(outputOrigin, -1, 0.5) == nil, "negative output slot resolved")
	expect(OrganicProcessorRules.GetOutputCFrame(outputOrigin, 0.5, 0.5) == nil, "fractional output slot resolved")

	local maximumCFrame = CFrame.new(10, 20, 30) * CFrame.Angles(math.rad(20), 0, math.rad(35))
	local maximumSize = Vector3.new(3, 8, 2)
	local minimumHeight = 0.02
	local emptySize, emptyCFrame = OrganicProcessorRules.ResolveFuelBar(maximumSize, maximumCFrame, 0, minimumHeight)
	expectNear(emptySize.Y, minimumHeight, "empty progress height")
	local authoredBottom = maximumCFrame.Position - maximumCFrame.UpVector * (maximumSize.Y * 0.5)
	local emptyBottom = emptyCFrame.Position - emptyCFrame.UpVector * (emptySize.Y * 0.5)
	expectVectorNear(emptyBottom, authoredBottom, "empty progress bar moved its authored bottom")

	local halfSize = OrganicProcessorRules.ResolveFuelBar(maximumSize, maximumCFrame, 0.5, minimumHeight)
	local expectedHalfHeight = minimumHeight + (maximumSize.Y - minimumHeight) * 0.5
	expectNear(halfSize.Y, expectedHalfHeight, "half-full progress height")

	local fullSize, fullCFrame = OrganicProcessorRules.ResolveFuelBar(maximumSize, maximumCFrame, 1, minimumHeight)
	expectVectorNear(fullSize, maximumSize, "full progress size")
	expectVectorNear(fullCFrame.Position, maximumCFrame.Position, "full progress center")

	local clampedSize = OrganicProcessorRules.ResolveFuelBar(maximumSize, maximumCFrame, 2, minimumHeight)
	expectVectorNear(clampedSize, maximumSize, "progress ratio above one was not clamped")

	local report = table.freeze({
		inputCasesTested = 7,
		fuelCasesTested = 10,
		geometryCasesTested = 8,
	})
	print(
		`[OrganicProcessorTests] Passed {report.inputCasesTested} input, {report.fuelCasesTested} fuel, and {report.geometryCasesTested} geometry cases`
	)
	return report
end

return table.freeze(OrganicProcessorTests)

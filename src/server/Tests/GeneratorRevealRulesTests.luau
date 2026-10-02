--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GeneratorRevealRules = require(ReplicatedStorage.Shared.Modules.GeneratorRevealRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)

export type TestReport = {
	casesTested: number,
}

local GeneratorRevealRulesTests = {}

local FIRST_LEVEL = GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local TOLERANCE = GameConfig.MAP_GENERATION.DECOR.VFX.REVEAL.REVEAL_RADIUS_TOLERANCE_STUDS

function GeneratorRevealRulesTests.Run(): TestReport
	local casesTested = 0
	local function expectEqual(actual: any, expected: any, label: string)
		if actual ~= expected then
			error(`[GeneratorRevealRulesTests] {label}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
		end
		casesTested += 1
	end
	local function expectNear(actual: number, expected: number, label: string)
		if math.abs(actual - expected) > 0.000001 then
			error(`[GeneratorRevealRulesTests] {label}: expected {expected}, got {actual}`, 2)
		end
		casesTested += 1
	end

	local levelOneRadius = WorldGeometry.GetRevealRadius(FIRST_LEVEL)
	local levelTwoRadius = WorldGeometry.GetRevealRadius(FIRST_LEVEL + 1)
	local maxRadius = WorldGeometry.GetRevealRadius(MAX_LEVEL)
	local shouldPresent = GeneratorRevealRules.ShouldPresent
	local isReady = GeneratorRevealRules.IsRevealStateReady

	expectEqual(
		shouldPresent(0, FIRST_LEVEL, FIRST_LEVEL, MAX_LEVEL, levelOneRadius, levelOneRadius),
		false,
		"startup does not replay an already visible band"
	)
	expectEqual(
		shouldPresent(FIRST_LEVEL, FIRST_LEVEL + 1, FIRST_LEVEL, MAX_LEVEL, levelOneRadius, levelTwoRadius),
		true,
		"outward level increase presents"
	)
	expectEqual(
		shouldPresent(FIRST_LEVEL, MAX_LEVEL, FIRST_LEVEL, MAX_LEVEL, levelOneRadius, maxRadius),
		true,
		"rapid upgrade to maximum presents"
	)
	expectEqual(
		shouldPresent(FIRST_LEVEL + 1, FIRST_LEVEL, FIRST_LEVEL, MAX_LEVEL, levelTwoRadius, levelOneRadius),
		false,
		"level rollback does not present"
	)
	expectEqual(
		shouldPresent(MAX_LEVEL, MAX_LEVEL, FIRST_LEVEL, MAX_LEVEL, maxRadius, maxRadius),
		false,
		"maximum level does not replay"
	)
	expectEqual(
		shouldPresent(MAX_LEVEL, MAX_LEVEL + 1, FIRST_LEVEL, MAX_LEVEL, maxRadius, maxRadius * 2),
		false,
		"out of range level does not present"
	)
	expectEqual(
		shouldPresent(FIRST_LEVEL, FIRST_LEVEL + 1, FIRST_LEVEL, MAX_LEVEL, levelOneRadius, levelOneRadius),
		false,
		"unchanged radius does not present"
	)
	expectEqual(
		shouldPresent(FIRST_LEVEL, FIRST_LEVEL + 0.5, FIRST_LEVEL, MAX_LEVEL, levelOneRadius, levelTwoRadius),
		false,
		"fractional level does not present"
	)
	expectEqual(
		shouldPresent(FIRST_LEVEL, 0 / 0, FIRST_LEVEL, MAX_LEVEL, levelOneRadius, levelTwoRadius),
		false,
		"nonfinite level does not present"
	)
	expectEqual(
		shouldPresent(FIRST_LEVEL, FIRST_LEVEL + 1, FIRST_LEVEL, MAX_LEVEL, levelOneRadius, math.huge),
		false,
		"nonfinite radius does not present"
	)

	expectEqual(isReady(true, levelTwoRadius, levelTwoRadius, TOLERANCE), true, "ready matching reveal state")
	expectEqual(isReady(false, levelTwoRadius, levelTwoRadius, TOLERANCE), false, "readiness gate")
	expectEqual(isReady(true, nil, levelTwoRadius, TOLERANCE), false, "missing replicated radius")
	expectEqual(isReady(true, levelOneRadius, levelTwoRadius, TOLERANCE), false, "radius gate")
	expectEqual(isReady(true, levelTwoRadius + TOLERANCE, levelTwoRadius, TOLERANCE), true, "radius at tolerance")
	expectEqual(isReady(true, math.huge, levelTwoRadius, TOLERANCE), false, "nonfinite replicated radius")
	expectEqual(isReady(true, levelTwoRadius, levelTwoRadius, -1), false, "negative tolerance")
	expectEqual(isReady(true, levelTwoRadius, levelTwoRadius, math.huge), false, "nonfinite tolerance")

	expectEqual(
		GeneratorRevealRules.GetSegmentChordLength(
			levelOneRadius,
			GameConfig.MAP_GENERATION.DECOR.VFX.REVEAL.ENERGY_WAVE_SEGMENT_COUNT
		) > 0,
		true,
		"valid wave chord"
	)
	expectEqual(GeneratorRevealRules.GetSegmentChordLength(levelOneRadius, 2), 0, "invalid wave segment count")

	local colliderThickness = GameConfig.MAP_REVEAL.BOUNDARY_COLLIDER.THICKNESS_STUDS
	expectNear(
		GeneratorRevealRules.GetBoundaryColliderRadius(levelOneRadius, colliderThickness) - colliderThickness * 0.5,
		levelOneRadius,
		"boundary collider inner edge"
	)
	local openingRadius = WorldGeometry.GetPhysicalShieldRadius(FIRST_LEVEL)
	local openingColliderRadius = GeneratorRevealRules.GetBoundaryColliderRadius(openingRadius, colliderThickness)
	expectNear(openingColliderRadius - colliderThickness * 0.5, openingRadius, "opening collider inner edge")
	local openingSafeInset = GameConfig.RUN_OPENING.CONFINEMENT.SAFE_INSET_STUDS
	expectEqual(openingSafeInset, 2, "opening correction safe inset")
	expectNear(openingRadius - openingSafeInset, 46, "opening correction target radius")
	expectEqual(GeneratorRevealRules.GetBoundaryColliderRadius(levelOneRadius, 0), 0, "invalid collider thickness")

	local report = table.freeze({ casesTested = casesTested })
	print(`[GeneratorRevealRulesTests] Passed {report.casesTested} reveal presentation cases`)
	return report
end

return table.freeze(GeneratorRevealRulesTests)

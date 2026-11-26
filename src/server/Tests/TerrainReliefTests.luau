--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)

-- These checks describe the Terrain sampler, so they pin Terrain mode whatever GROUND_MODE ships
-- (docs/specs/flat-ground.md); the flat ground has its own tests.
local function inTerrainMode<T>(run: () -> T): T
	TerrainHeightmap.SetGroundModeOverrideForTests("Terrain")
	local ok, result = xpcall(run, debug.traceback)
	TerrainHeightmap.SetGroundModeOverrideForTests(nil)
	if not ok then
		error(result, 0)
	end
	return result
end

type Sampler = TerrainHeightmap.Sampler

local Tests = {}
local TERRAIN = GameConfig.MAP_GENERATION.TERRAIN
local SEED = 104729
local EPSILON = 1e-5

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[TerrainReliefTests] {message}`, 2)
	end
end

local function formation(archetype: string, x: number, z: number, height: number): any
	return {
		id = `Relief_{archetype}`,
		archetype = archetype,
		scaleClass = "Major",
		x = x,
		z = z,
		yawRadians = 0,
		radius = 0,
		length = 360,
		width = 220,
		depth = 0,
		height = height,
		rimHeight = 0,
		revealLevel = 3,
		sectorId = "Sector_1",
		parentFormationId = nil,
		profileVariant = "ReliefTest",
		profileParameters = { crestPlateauRatio = 0.15 },
		materialFamily = "PaleEjecta",
		resourceSockets = {},
		decorationSockets = {},
		poiSockets = {},
		navigationTags = {},
	}
end

local function sampler(formations: { any }): Sampler
	local manifest = {
		worldSeed = SEED,
		center = Vector2.zero,
		formations = formations,
		terrainFeatures = {},
		raidDirections = {},
		raidRoutes = {},
		decorationClusters = {},
		pois = {},
	}
	return TerrainHeightmap.new(manifest :: any, false, true, false)
end

local function delta(withFormation: Sampler, withoutFormation: Sampler, x: number, z: number): number
	local formed = withFormation:GetSurfaceHeight(x, z)
	local baseline = withoutFormation:GetSurfaceHeight(x, z)
	expect(formed ~= nil and baseline ~= nil, `missing height at ({x}, {z})`)
	return (formed :: number) - (baseline :: number)
end

local function testEscarpment(base: Sampler): (number, number)
	local x, z, height = 400, 300, 20
	local shaped = sampler({ formation("MajorEscarpment", x, z, height) })
	local crest = delta(shaped, base, x, z)
	expect(math.abs(crest - height) <= 0.1, `escarpment crest {crest} did not reach authored height {height}`)
	for offset = -8, 8, 4 do
		local crossCrest = delta(shaped, base, x, z + offset)
		expect(math.abs(crossCrest - crest) <= 0.15, `escarpment crest is not a broad shelf at {offset}: {crossCrest}`)
	end
	for _, point in
		{
			Vector2.new(x - 181, z),
			Vector2.new(x + 181, z),
			Vector2.new(x, z - 111),
			Vector2.new(x, z + 111),
		}
	do
		expect(math.abs(delta(shaped, base, point.X, point.Y)) <= EPSILON, "escarpment escaped its authored envelope")
	end

	local maximumFeatureSlope = 0
	for sampleX = x - 176, x + 176, 8 do
		for sampleZ = z - 104, z + 104, 8 do
			local dx = (delta(shaped, base, sampleX + 4, sampleZ) - delta(shaped, base, sampleX - 4, sampleZ)) / 8
			local dz = (delta(shaped, base, sampleX, sampleZ + 4) - delta(shaped, base, sampleX, sampleZ - 4)) / 8
			maximumFeatureSlope = math.max(maximumFeatureSlope, math.deg(math.atan(math.sqrt(dx * dx + dz * dz))))
		end
	end
	expect(
		maximumFeatureSlope <= TERRAIN.MAX_FEATURE_SLOPE_DEGREES + EPSILON,
		`escarpment feature slope {maximumFeatureSlope} exceeds {TERRAIN.MAX_FEATURE_SLOPE_DEGREES}`
	)
	expect(maximumFeatureSlope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + EPSILON, "escarpment exceeds general slope")
	return crest, maximumFeatureSlope
end

local function testEjectaFan(base: Sampler): number
	local x, z = 400, 300
	local shaped = sampler({ formation("MajorEjectaFan", x, z, 8) })
	local along = 360 * 0.25
	local across = 220 * 0.3
	local positiveCenter = delta(shaped, base, x + along, z)
	local negativeCenter = delta(shaped, base, x - along, z)
	expect(positiveCenter > 0 and negativeCenter > 0, "ejecta fan has no central contribution")
	local positiveWidth = delta(shaped, base, x + along, z + across) / positiveCenter
	local negativeWidth = delta(shaped, base, x - along, z + across) / negativeCenter
	expect(
		positiveWidth > negativeWidth + 0.08,
		`ejecta fan does not widen toward positive local X: {positiveWidth} vs {negativeWidth}`
	)
	for _, point in
		{
			Vector2.new(x - 181, z),
			Vector2.new(x + 181, z),
			Vector2.new(x, z - 111),
			Vector2.new(x, z + 111),
		}
	do
		expect(math.abs(delta(shaped, base, point.X, point.Y)) <= EPSILON, "ejecta fan escaped its authored envelope")
	end
	return positiveWidth - negativeWidth
end

local function testCampReserve(base: Sampler)
	local protected = sampler({ formation("MajorEscarpment", 0, 0, 20) })
	for _, point in
		{
			Vector2.zero,
			Vector2.new(24, 0),
			Vector2.new(-24, 0),
			Vector2.new(0, 24),
			Vector2.new(0, -24),
		}
	do
		expect(
			math.abs(delta(protected, base, point.X, point.Y)) <= EPSILON,
			"formation changed protected camp reserve"
		)
	end
end

local function runTerrainChecks(): {
	casesTested: number,
	escarpmentCrestStuds: number,
	maximumFeatureSlopeDegrees: number,
	fanWidthDifference: number,
}
	local base = sampler({})
	local crest, slope = testEscarpment(base)
	local fanWidthDifference = testEjectaFan(base)
	testCampReserve(base)
	local report = table.freeze({
		casesTested = 23,
		escarpmentCrestStuds = crest,
		maximumFeatureSlopeDegrees = slope,
		fanWidthDifference = fanWidthDifference,
	})
	print(`[TerrainReliefTests] Passed {report.casesTested} focused checks`)
	return report
end

function Tests.Run(): {
	casesTested: number,
	escarpmentCrestStuds: number,
	maximumFeatureSlopeDegrees: number,
	fanWidthDifference: number,
}
	return inTerrainMode(runTerrainChecks)
end

return table.freeze(Tests)

--!strict

-- Disposable native-Luau tests. From a fresh Studio loadstring harness, call
-- RunLegacyRegression() for the old RED gap, then Run(freshSolver) for GREEN.
local OreGroundingTests = {}

type GroundSampler = (x: number, z: number) -> (number?, Vector3?)
type Solver = {
	Solve: (GroundSampler, CFrame, { Vector3 }, number, any) -> any,
}

local RING: { Vector3 } = {}
for index = 1, 16 do
	local angle = (index - 1) * math.pi * 2 / 16
	table.insert(RING, Vector3.new(math.cos(angle) * 3, 0, math.sin(angle) * 3))
end

local CFG = {
	maxTiltDegrees = 28,
	maxSurfaceSlopeDegrees = 60,
	maxSinkStuds = 1.3,
	minExposedHeightStuds = 0.25,
	contactToleranceStuds = 1e-4,
}

local function near(actual: number, expected: number, tolerance: number, description: string)
	assert(math.abs(actual - expected) <= tolerance, `{description}: got {actual}, expected {expected}`)
end

local function sampledGap(anchor: CFrame, sampler: GroundSampler, ring: { Vector3 }?): (number, number)
	local maxGap, maxPenetration = 0, 0
	local points = table.clone(ring or RING)
	table.insert(points, Vector3.zero)
	for _, localPoint in points do
		local world = anchor:PointToWorldSpace(localPoint)
		local ground = select(1, sampler(world.X, world.Z))
		assert(ground ~= nil, "test footprint unexpectedly missed terrain")
		maxGap = math.max(maxGap, world.Y - (ground :: number))
		maxPenetration = math.max(maxPenetration, (ground :: number) - world.Y)
	end
	return maxGap, maxPenetration
end

local function unevenHeight(x: number, z: number): number
	local dx = x - 2.7
	return 0.08 * x - 0.8 * math.exp(-(dx * dx + z * z) / 1.2)
end

local function unevenGround(x: number, z: number): (number?, Vector3?)
	-- The old recipe sees only this center normal and cannot sense the pocket.
	return unevenHeight(x, z), Vector3.new(-0.08, 1, 0).Unit
end

function OreGroundingTests.RunLegacyRegression(): { pass: boolean, maxAirGapStuds: number }
	local centerHeight, centerNormal = unevenGround(0, 0)
	assert(centerHeight ~= nil and centerNormal ~= nil)
	local up = centerNormal :: Vector3
	local forward = (Vector3.zAxis - up * Vector3.zAxis:Dot(up)).Unit
	local oldAnchor = CFrame.lookAt(
		Vector3.new(0, centerHeight :: number, 0),
		Vector3.new(0, centerHeight :: number, 0) + forward,
		up
	)
	local maxGap = sampledGap(oldAnchor, unevenGround)
	return { pass = maxGap <= CFG.contactToleranceStuds, maxAirGapStuds = maxGap }
end

function OreGroundingTests.RunUphillRimRegression(solver: Solver): boolean
	local function uphillRim(x: number, z: number): (number?, Vector3?)
		local dx = x - 3
		return 1.2 * math.exp(-(dx * dx + z * z) / 0.25), nil
	end
	local cfg = table.clone(CFG)
	cfg.maxSurfaceSlopeDegrees = 88
	cfg.maxTiltDegrees = 10
	cfg.maxSinkStuds = 3
	cfg.minExposedHeightStuds = 0.4
	local result = solver.Solve(uphillRim, CFrame.new(), RING, 1, cfg)
	assert(
		not result.supported and result.reason == "ExposureLimit",
		"uphill rim buried the host despite a small center sink"
	)
	return true
end

function OreGroundingTests.RunNativeMicrofacetRegression(solver: Solver): number
	local fineRing: { Vector3 } = {}
	for index = 1, 32 do
		local angle = (index - 1) * math.pi * 2 / 32
		table.insert(fineRing, Vector3.new(math.cos(angle) * 3, 0, math.sin(angle) * 3))
	end
	local function gentleVoxelSurface(x: number, z: number): (number?, Vector3?)
		local dx = x - 3
		local pit = 0.5 * math.exp(-(dx * dx + z * z) / 0.04)
		local normal = if dx * dx + z * z < 0.16
			then Vector3.new(-0.89234, 0.41157, -0.18533).Unit
			else Vector3.new(-0.22, 1, -0.12).Unit
		return 0.22 * x + 0.12 * z - pit, normal
	end
	local cfg = table.clone(CFG)
	cfg.maxSurfaceSlopeDegrees = 35
	local result = solver.Solve(gentleVoxelSurface, CFrame.new(), fineRing, 2, cfg)
	assert(result.supported, `gentle footprint was rejected by a voxel microfacet: {result.reason}`)
	local actualGap = sampledGap(result.anchor, gentleVoxelSurface, fineRing)
	assert(actualGap <= cfg.contactToleranceStuds, `native-like microfacet floats by {actualGap} studs`)
	return result.sinkStuds
end

function OreGroundingTests.Run(solver: Solver): { cases: number, legacyGapStuds: number, unevenSinkStuds: number }
	local legacy = OreGroundingTests.RunLegacyRegression()
	assert(not legacy.pass and legacy.maxAirGapStuds > 0.25, "old center-tangent recipe did not reproduce the air gap")
	local cases = 0
	local function supported(sampler: GroundSampler, yawFrame: CFrame, hostTopY: number, cfg: any): any
		local result = solver.Solve(sampler, yawFrame, RING, hostTopY, cfg)
		assert(result.supported, `expected support, got {result.reason}`)
		local independentGap = sampledGap(result.anchor, sampler)
		assert(independentGap <= cfg.contactToleranceStuds, `actual footprint floats by {independentGap} studs`)
		assert(result.sinkStuds <= cfg.maxSinkStuds + cfg.contactToleranceStuds, "sink exceeded caller limit")
		assert(result.exposedHeightStuds + cfg.contactToleranceStuds >= cfg.minExposedHeightStuds, "host buried")
		assert(result.sampledFootprintCount == #RING + 1, "center/contact coverage changed")
		cases += 1
		return result
	end
	local function rejected(sampler: GroundSampler, yawFrame: CFrame, hostTopY: number, cfg: any, reason: string)
		local result = solver.Solve(sampler, yawFrame, RING, hostTopY, cfg)
		assert(not result.supported and result.reason == reason, `expected {reason}, got {result.reason}`)
		cases += 1
	end

	local function flat(_x: number, _z: number): (number?, Vector3?)
		return 0, Vector3.yAxis
	end
	local flatResult = supported(flat, CFrame.new(0, 9, 0) * CFrame.Angles(0, math.rad(37), 0), 1.5, CFG)
	near(flatResult.sinkStuds, 0, 1e-5, "flat sink")
	near(flatResult.normal:Dot(Vector3.yAxis), 1, 1e-5, "flat normal")

	local planeNormal = Vector3.new(-0.15, 1, 0.08).Unit
	local function plane(x: number, z: number): (number?, Vector3?)
		return 0.15 * x - 0.08 * z, planeNormal
	end
	local yawFrame = CFrame.new(4, 11, -6) * CFrame.Angles(0, math.rad(51), 0)
	local planeResult = supported(plane, yawFrame, 2, CFG)
	near(planeResult.normal:Dot(planeNormal), 1, 1e-4, "plane normal")
	local expectedHeading = Vector3.new(yawFrame.LookVector.X, 0, yawFrame.LookVector.Z).Unit
	local actualHeading = Vector3.new(planeResult.anchor.LookVector.X, 0, planeResult.anchor.LookVector.Z).Unit
	near(actualHeading:Dot(expectedHeading), 1, 1e-5, "authored yaw")

	local uneven = supported(unevenGround, CFrame.new(0, 8, 0), 1.5, CFG)
	assert(uneven.sinkStuds > 0.1, "uneven footprint did not lower anchor")
	local repeated = solver.Solve(unevenGround, CFrame.new(0, 8, 0), RING, 1.5, CFG)
	assert(repeated.supported and repeated.anchor == uneven.anchor, "ground fit is nondeterministic")
	cases += 1

	local shiftX, shiftZ = 41, -19
	local function translated(x: number, z: number): (number?, Vector3?)
		return unevenGround(x - shiftX, z - shiftZ)
	end
	local translatedResult = supported(translated, CFrame.new(shiftX, -4, shiftZ), 1.5, CFG)
	near(translatedResult.sinkStuds, uneven.sinkStuds, 1e-5, "translation invariant sink")
	near(translatedResult.anchor.Position.Y, uneven.anchor.Position.Y, 1e-5, "translation invariant height")

	local function missing(x: number, _z: number): (number?, Vector3?)
		if x > 2 then
			return nil, nil
		end
		return 0, Vector3.yAxis
	end
	rejected(missing, CFrame.new(), 2, CFG, "MissingSurface")
	local function cliff(x: number, _z: number): (number?, Vector3?)
		return if x >= 0 then 4 else 0, nil
	end
	-- A four-stud discontinuity is still rejected, now by the unchanged sink budget.
	rejected(cliff, CFrame.new(), 3, CFG, "SinkLimit")
	local function steepPlane(x: number, _z: number): (number?, Vector3?)
		return 2 * x, Vector3.new(-2, 1, 0).Unit
	end
	rejected(steepPlane, CFrame.new(), 4, CFG, "SurfaceSlope")

	local function deepPocket(x: number, z: number): (number?, Vector3?)
		local dx = x - 3
		return -1.8 * math.exp(-(dx * dx + z * z) / 0.3), nil
	end
	local looseSlope = table.clone(CFG)
	looseSlope.maxSurfaceSlopeDegrees = 88
	looseSlope.maxTiltDegrees = 10
	looseSlope.maxSinkStuds = 0.4
	rejected(deepPocket, CFrame.new(), 4, looseSlope, "SinkLimit")

	local smallStage = table.clone(looseSlope)
	smallStage.maxSinkStuds = 3
	smallStage.minExposedHeightStuds = 0.8
	rejected(deepPocket, CFrame.new(), 1, smallStage, "ExposureLimit")
	OreGroundingTests.RunUphillRimRegression(solver)
	cases += 1
	OreGroundingTests.RunNativeMicrofacetRegression(solver)
	cases += 1

	return { cases = cases, legacyGapStuds = legacy.maxAirGapStuds, unevenSinkStuds = uneven.sinkStuds }
end

return OreGroundingTests

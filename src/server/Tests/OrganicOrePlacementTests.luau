--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage.Shared.Modules
local OreGrounding = require(Modules.OreGrounding)
local Geometry = require(Modules.OrganicOreGeometry)
local Placement = require(Modules.OrganicOrePlacement)

local OrganicOrePlacementTests = {}

local RESOURCES = { "Coal", "Iron", "Lunacite" }
local STAGES: { Geometry.NodeSize } = { "Large", "Medium", "Small" }
local LARGE: Geometry.NodeSize = "Large"
local MEDIUM: Geometry.NodeSize = "Medium"
local SMALL: Geometry.NodeSize = "Small"
local CONFIG: Placement.Config = {
	maxTiltDegrees = 18,
	maxSurfaceSlopeDegrees = 35,
	maximumSinkStuds = 1.25,
	maxSinkHeightRatio = 0.3,
	minExposedHeightRatio = 0.45,
	contactToleranceStuds = 0.015,
}
local FRAME = CFrame.new(40, 0, -25) * CFrame.Angles(0, 0.71, 0)
local PLANE_NORMAL = Vector3.new(-0.12, 1, 0.08).Unit

local function ground(x: number, z: number): (number?, Vector3?)
	return 10 + 0.12 * x - 0.08 * z, PLANE_NORMAL
end

local function horizontalHeading(frame: CFrame): Vector3
	local look = frame.LookVector
	return Vector3.new(look.X, 0, look.Z).Unit
end

local function verifyStage(resource: string, stage: string, anchor: CFrame, fit: OreGrounding.Supported)
	local geometry = assert(Geometry.Get(resource, stage), `Missing geometry for {resource} {stage}`)
	assert(geometry.colliderSize.X > 0 and geometry.colliderSize.Y > 0 and geometry.colliderSize.Z > 0)
	assert(#geometry.contactRingLocal >= 16, `Too few contacts for {resource} {stage}`)
	assert(math.abs(anchor.Position.X - FRAME.Position.X) <= 1e-6, "Authored X changed")
	assert(math.abs(anchor.Position.Z - FRAME.Position.Z) <= 1e-6, "Authored Z changed")
	assert(horizontalHeading(anchor):Dot(horizontalHeading(FRAME)) >= 1 - 1e-6, "Authored yaw changed")
	assert(anchor == fit.anchor, "Cached fit and anchor disagree")
	local maximumSink = math.min(CONFIG.maximumSinkStuds, geometry.hostTopLocalY * CONFIG.maxSinkHeightRatio)
	assert(fit.sinkStuds <= maximumSink + CONFIG.contactToleranceStuds, "Stage sink exceeds its cap")
	assert(
		fit.exposedHeightStuds + CONFIG.contactToleranceStuds >= geometry.hostTopLocalY * CONFIG.minExposedHeightRatio,
		"Stage lost its exposed height"
	)
	assert(fit.sampledFootprintCount == #geometry.contactRingLocal + 1, "Stage omitted contact samples")
	for _, localPoint in geometry.contactRingLocal do
		assert(math.abs(localPoint.Y) <= 1e-6, "Contact point is not at local ground line")
		local worldPoint = anchor:PointToWorldSpace(localPoint)
		local terrainHeight = assert(select(1, ground(worldPoint.X, worldPoint.Z)))
		assert(worldPoint.Y - terrainHeight <= CONFIG.contactToleranceStuds, `{resource} {stage} has a sampled air gap`)
	end
end

function OrganicOrePlacementTests.Run(): { cases: number, stageFits: number }
	assert(Geometry.Revision == "organic-v4-prototype")
	assert(#Geometry.SourceManifestSha256 == 64 and #Geometry.SourceBundleSha256 == 64)
	local cases, stageFits = 0, 0
	for _, resource in RESOURCES do
		local result = Placement.SolveLifecycle(ground, FRAME, resource, "Large", CONFIG)
		if not result.supported then
			error(`{resource} Large lifecycle failed: {result.reason}`)
		end
		assert(result.stageCount == 3, `{resource} Large lifecycle lost a future stage`)
		for index, _ in STAGES do
			local size: Geometry.NodeSize = if index == 1 then "Large" elseif index == 2 then "Medium" else "Small"
			verifyStage(resource, size, assert(result.anchors[size]), assert(result.fits[size]))
			stageFits += 1
		end
		cases += 1
	end

	local medium = Placement.SolveLifecycle(ground, FRAME, "Coal", "Medium", CONFIG)
	assert(medium.supported and medium.stageCount == 2 and rawget(medium.anchors, LARGE) == nil)
	verifyStage("Coal", "Medium", assert(medium.anchors[MEDIUM]), assert(medium.fits[MEDIUM]))
	verifyStage("Coal", "Small", assert(medium.anchors[SMALL]), assert(medium.fits[SMALL]))
	stageFits += 2
	cases += 1
	local small = Placement.SolveLifecycle(ground, FRAME, "Coal", "Small", CONFIG)
	assert(
		small.supported
			and small.stageCount == 1
			and rawget(small.anchors, LARGE) == nil
			and rawget(small.anchors, MEDIUM) == nil
	)
	verifyStage("Coal", "Small", assert(small.anchors[SMALL]), assert(small.fits[SMALL]))
	stageFits += 1
	cases += 1

	local unknownResource = Placement.SolveLifecycle(ground, FRAME, "Copper", "Large", CONFIG)
	assert(not unknownResource.supported and unknownResource.reason == "UnsupportedResource")
	assert((unknownResource :: any).anchors == nil, "Unsupported resource returned anchors")
	cases += 1
	local unknownStage = Placement.SolveLifecycle(ground, FRAME, "Coal", "Tiny", CONFIG)
	assert(not unknownStage.supported and unknownStage.reason == "UnsupportedStage" and unknownStage.stage == "Tiny")
	assert((unknownStage :: any).anchors == nil, "Unsupported stage returned anchors")
	cases += 1

	-- Force only Medium's yaw-only authored footprint to miss. Large can fit, but
	-- the lifecycle must reject the whole placement without returning its anchor.
	local mediumGeometry = assert(Geometry.Get("Coal", "Medium"))
	local largeGeometry = assert(Geometry.Get("Coal", "Large"))
	local missingPoint: Vector3? = nil
	local bestSeparation = 0
	for _, mediumPoint in mediumGeometry.contactRingLocal do
		local mediumWorld = FRAME:PointToWorldSpace(mediumPoint)
		local nearestLarge = math.huge
		for _, largePoint in largeGeometry.contactRingLocal do
			local largeWorld = FRAME:PointToWorldSpace(largePoint)
			nearestLarge = math.min(
				nearestLarge,
				(Vector2.new(mediumWorld.X, mediumWorld.Z) - Vector2.new(largeWorld.X, largeWorld.Z)).Magnitude
			)
		end
		if nearestLarge > bestSeparation then
			missingPoint = mediumWorld
			bestSeparation = nearestLarge
		end
	end
	assert(missingPoint ~= nil and bestSeparation > 0.05, "Medium ring lacks an independent test contact")
	local missingX, missingZ = (missingPoint :: Vector3).X, (missingPoint :: Vector3).Z
	local function missingMedium(x: number, z: number): (number?, Vector3?)
		if (Vector2.new(x, z) - Vector2.new(missingX, missingZ)).Magnitude < 0.01 then
			return nil, nil
		end
		return ground(x, z)
	end
	local failed = Placement.SolveLifecycle(missingMedium, FRAME, "Coal", "Large", CONFIG)
	assert(not failed.supported and failed.reason == "MissingSurface" and failed.stage == "Medium")
	assert((failed :: any).anchors == nil and (failed :: any).fits == nil, "Partial lifecycle leaked a cached fit")
	cases += 1

	local fallbackAnchor = CFrame.new(FRAME.Position.X, 12, FRAME.Position.Z) * CFrame.Angles(0, 0.71, 0)
	local sampleCount = 0
	local function countedMissingMedium(x: number, z: number): (number?, Vector3?)
		sampleCount += 1
		return missingMedium(x, z)
	end
	local bestEffort =
		Placement.FitLifecycleBestEffort(countedMissingMedium, FRAME, "Coal", "Large", CONFIG, fallbackAnchor)
	assert(bestEffort.supported and bestEffort.stageCount == 3, "Best effort lost a reachable stage")
	assert(bestEffort.anchors[MEDIUM] == fallbackAnchor, "Failed stage did not keep the original anchor")
	assert(bestEffort.fallbackReasons[MEDIUM] == "MissingSurface", "Failed stage omitted its reason")
	assert(rawget(bestEffort.fits, MEDIUM) == nil, "Fallback stage falsely reported a strict fit")
	assert(bestEffort.fits[LARGE] ~= nil and bestEffort.anchors[LARGE] == bestEffort.fits[LARGE].anchor)
	assert(rawget(bestEffort.anchors, SMALL) ~= nil, "Future stage was discarded after a Medium fallback")
	assert(
		bestEffort.strictFitCount + 1 == bestEffort.stageCount,
		"Strict and fallback stages do not partition lifecycle"
	)
	local samplesAfterFit = sampleCount
	for index, _ in STAGES do
		local stage: Geometry.NodeSize = if index == 1 then "Large" elseif index == 2 then "Medium" else "Small"
		assert(rawget(bestEffort.anchors, stage) ~= nil, "A cached stage anchor is missing")
	end
	assert(sampleCount == samplesAfterFit, "Reading cached mining-stage anchors resampled terrain")
	cases += 1

	local centerHeight = assert(select(1, ground(FRAME.Position.X, FRAME.Position.Z)))
	local raisedFallback = CFrame.new(FRAME.Position.X, centerHeight + 0.6, FRAME.Position.Z)
		* CFrame.Angles(0, 0.71, 0)
	local slopeLimitedConfig: Placement.Config = table.clone(CONFIG)
	slopeLimitedConfig.maxSurfaceSlopeDegrees = 1
	local seated = Placement.FitLifecycleBestEffort(ground, FRAME, "Coal", "Small", slopeLimitedConfig, raisedFallback)
	assert(seated.supported and seated.fallbackReasons[SMALL] == "SurfaceSlope")
	assert(rawget(seated.fits, SMALL) == nil, "Seated fallback was misreported as strict")
	local seatedAnchor = seated.anchors[SMALL]
	assert(seatedAnchor.Position.Y < raisedFallback.Position.Y, "Fallback gap was not reduced")
	assert(
		seatedAnchor.Position.X == raisedFallback.Position.X and seatedAnchor.Position.Z == raisedFallback.Position.Z
	)
	assert(seatedAnchor.Rotation == raisedFallback.Rotation, "Fallback changed yaw or tilt")
	local smallGeometry = assert(Geometry.Get("Coal", "Small"))
	local maxPenetration = math.max(0, centerHeight - seatedAnchor.Position.Y)
	for _, localPoint in smallGeometry.contactRingLocal do
		local worldPoint = seatedAnchor:PointToWorldSpace(localPoint)
		local terrainHeight = assert(select(1, ground(worldPoint.X, worldPoint.Z)))
		maxPenetration = math.max(maxPenetration, terrainHeight - worldPoint.Y)
	end
	local maxAllowedSink = math.min(CONFIG.maximumSinkStuds, smallGeometry.hostTopLocalY * CONFIG.maxSinkHeightRatio)
	assert(centerHeight - seatedAnchor.Position.Y <= maxAllowedSink + 1e-6, "Fallback exceeded sink budget")
	assert(
		smallGeometry.hostTopLocalY * seatedAnchor.UpVector.Y - maxPenetration + 1e-6
			>= smallGeometry.hostTopLocalY * CONFIG.minExposedHeightRatio,
		"Fallback exceeded exposure budget"
	)
	cases += 1

	local function flat(x: number, z: number): (number?, Vector3?)
		return 10, Vector3.yAxis
	end
	local overexposedConfig: Placement.Config = table.clone(CONFIG)
	overexposedConfig.minExposedHeightRatio = 1.01
	local flatFallback = CFrame.new(FRAME.Position.X, 10.5, FRAME.Position.Z) * CFrame.Angles(0, 0.71, 0)
	local flatResult = Placement.FitLifecycleBestEffort(flat, FRAME, "Coal", "Small", overexposedConfig, flatFallback)
	assert(flatResult.supported and flatResult.fallbackReasons[SMALL] == "ExposureLimit")
	assert(flatResult.anchors[SMALL] == flatFallback, "Fallback buried an already exposure-limited flat node")
	cases += 1

	local function cliff(x: number, z: number): (number?, Vector3?)
		return if x >= FRAME.Position.X then 14 else 10, Vector3.yAxis
	end
	local cliffFallback = CFrame.new(FRAME.Position.X, 14.4, FRAME.Position.Z) * CFrame.Angles(0, 0.71, 0)
	local cliffResult = Placement.FitLifecycleBestEffort(cliff, FRAME, "Coal", "Small", CONFIG, cliffFallback)
	assert(cliffResult.supported and cliffResult.fallbackReasons[SMALL] ~= nil, "Cliff was silently marked strict")
	assert(cliffResult.anchors[SMALL].Position.Y <= cliffFallback.Position.Y, "Cliff fallback was raised")
	cases += 1

	local unknownBestEffort = Placement.FitLifecycleBestEffort(ground, FRAME, "Copper", "Large", CONFIG, fallbackAnchor)
	assert(not unknownBestEffort.supported and unknownBestEffort.reason == "UnsupportedResource")
	assert((unknownBestEffort :: any).anchors == nil, "Unknown resource fabricated anchors")
	cases += 1

	return { cases = cases, stageFits = stageFits }
end

return OrganicOrePlacementTests

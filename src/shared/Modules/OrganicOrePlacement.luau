--!strict

local OreGrounding = require(script.Parent.OreGrounding)
local OrganicOreGeometry = require(script.Parent.OrganicOreGeometry)

local OrganicOrePlacement = {}
type NodeSize = OrganicOreGeometry.NodeSize

export type Config = {
	maxTiltDegrees: number,
	maxSurfaceSlopeDegrees: number,
	maximumSinkStuds: number,
	maxSinkHeightRatio: number,
	minExposedHeightRatio: number,
	contactToleranceStuds: number,
}
export type Supported = {
	supported: true,
	anchors: { [NodeSize]: CFrame },
	fits: { [NodeSize]: OreGrounding.Supported },
	stageCount: number,
}
export type Unsupported = { supported: false, reason: string, stage: string? }
export type Result = Supported | Unsupported
export type FitResult = {
	supported: true,
	anchors: { [NodeSize]: CFrame },
	fits: { [NodeSize]: OreGrounding.Supported },
	fallbackReasons: { [NodeSize]: string },
	stageCount: number,
	strictFitCount: number,
}
export type BestEffortResult = FitResult | Unsupported

local STAGES: { NodeSize } = { "Large", "Medium", "Small" }
table.freeze(STAGES)

local function finite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function validateConfig(cfg: Config)
	assert(finite(cfg.maximumSinkStuds) and cfg.maximumSinkStuds >= 0, "invalid maximumSinkStuds")
	assert(finite(cfg.maxSinkHeightRatio) and cfg.maxSinkHeightRatio >= 0, "invalid maxSinkHeightRatio")
	assert(finite(cfg.minExposedHeightRatio) and cfg.minExposedHeightRatio >= 0, "invalid minExposedHeightRatio")
end

local function validSurfaceHeight(sampleGround: OreGrounding.GroundSampler, x: number, z: number): number?
	local height, normal = sampleGround(x, z)
	if height == nil or not finite(height) then
		return nil
	end
	if normal ~= nil then
		if
			not finite(normal.X)
			or not finite(normal.Y)
			or not finite(normal.Z)
			or normal.Magnitude <= 0
			or normal.Y <= 0
		then
			return nil
		end
	end
	return height
end

local function seatFallbackAnchor(
	sampleGround: OreGrounding.GroundSampler,
	fallbackAnchor: CFrame,
	geometry: OrganicOreGeometry.Geometry,
	cfg: Config
): CFrame
	local center = fallbackAnchor.Position
	local centerHeight = validSurfaceHeight(sampleGround, center.X, center.Z)
	if centerHeight == nil then
		return fallbackAnchor
	end
	local maxGap = math.max(0, center.Y - centerHeight)
	local maxPenetration = math.max(0, centerHeight - center.Y)
	for _, localPoint in geometry.contactRingLocal do
		local worldPoint = fallbackAnchor:PointToWorldSpace(localPoint)
		local height = validSurfaceHeight(sampleGround, worldPoint.X, worldPoint.Z)
		if height == nil then
			return fallbackAnchor
		end
		maxGap = math.max(maxGap, worldPoint.Y - height)
		maxPenetration = math.max(maxPenetration, height - worldPoint.Y)
	end
	local maxSinkStuds = math.min(cfg.maximumSinkStuds, geometry.hostTopLocalY * cfg.maxSinkHeightRatio)
	local centerSink = centerHeight - center.Y
	local exposureAllowance = geometry.hostTopLocalY * fallbackAnchor.UpVector.Y
		- maxPenetration
		- geometry.hostTopLocalY * cfg.minExposedHeightRatio
	local lowerBy = math.max(0, math.min(maxGap, maxSinkStuds - centerSink, exposureAllowance))
	if lowerBy <= 0 then
		return fallbackAnchor
	end
	return CFrame.new(0, -lowerBy, 0) * fallbackAnchor
end

function OrganicOrePlacement.SolveLifecycle(
	sampleGround: OreGrounding.GroundSampler,
	yawFrame: CFrame,
	resource: string,
	initialSize: string,
	cfg: Config
): Result
	validateConfig(cfg)
	if OrganicOreGeometry.Get(resource, "Large") == nil then
		return { supported = false, reason = "UnsupportedResource" }
	end
	local firstIndex = table.find(STAGES, initialSize)
	if firstIndex == nil then
		return { supported = false, reason = "UnsupportedStage", stage = initialSize }
	end

	local anchors: { [NodeSize]: CFrame } = {}
	local fits: { [NodeSize]: OreGrounding.Supported } = {}
	local stageCount = 0
	for index = firstIndex, #STAGES do
		local stage: NodeSize = if index == 1 then "Large" elseif index == 2 then "Medium" else "Small"
		local geometry = OrganicOreGeometry.Get(resource, stage)
		if geometry == nil then
			return { supported = false, reason = "MissingGeometry", stage = tostring(stage) }
		end
		local stageConfig: OreGrounding.Config = {
			maxTiltDegrees = cfg.maxTiltDegrees,
			maxSurfaceSlopeDegrees = cfg.maxSurfaceSlopeDegrees,
			maxSinkStuds = math.min(cfg.maximumSinkStuds, geometry.hostTopLocalY * cfg.maxSinkHeightRatio),
			minExposedHeightStuds = geometry.hostTopLocalY * cfg.minExposedHeightRatio,
			contactToleranceStuds = cfg.contactToleranceStuds,
		}
		local fit =
			OreGrounding.Solve(sampleGround, yawFrame, geometry.contactRingLocal, geometry.hostTopLocalY, stageConfig)
		if not fit.supported then
			-- No partial lifecycle result: all future stages must be placeable at the
			-- authored XZ/yaw before the initial node is published.
			return { supported = false, reason = fit.reason, stage = tostring(stage) }
		end
		anchors[stage] = fit.anchor
		fits[stage] = table.freeze(fit)
		stageCount += 1
	end
	return {
		supported = true,
		anchors = table.freeze(anchors),
		fits = table.freeze(fits),
		stageCount = stageCount,
	}
end

function OrganicOrePlacement.FitLifecycleBestEffort(
	sampleGround: OreGrounding.GroundSampler,
	yawFrame: CFrame,
	resource: string,
	initialSize: string,
	cfg: Config,
	fallbackAnchor: CFrame
): BestEffortResult
	validateConfig(cfg)
	if OrganicOreGeometry.Get(resource, "Large") == nil then
		return { supported = false, reason = "UnsupportedResource" }
	end
	local firstIndex = table.find(STAGES, initialSize)
	if firstIndex == nil then
		return { supported = false, reason = "UnsupportedStage", stage = initialSize }
	end

	local anchors: { [NodeSize]: CFrame } = {}
	local fits: { [NodeSize]: OreGrounding.Supported } = {}
	local fallbackReasons: { [NodeSize]: string } = {}
	local stageCount, strictFitCount = 0, 0
	for index = firstIndex, #STAGES do
		local stage: NodeSize = if index == 1 then "Large" elseif index == 2 then "Medium" else "Small"
		local geometry = OrganicOreGeometry.Get(resource, stage)
		if geometry == nil then
			anchors[stage] = fallbackAnchor
			fallbackReasons[stage] = "MissingGeometry"
		else
			local stageConfig: OreGrounding.Config = {
				maxTiltDegrees = cfg.maxTiltDegrees,
				maxSurfaceSlopeDegrees = cfg.maxSurfaceSlopeDegrees,
				maxSinkStuds = math.min(cfg.maximumSinkStuds, geometry.hostTopLocalY * cfg.maxSinkHeightRatio),
				minExposedHeightStuds = geometry.hostTopLocalY * cfg.minExposedHeightRatio,
				contactToleranceStuds = cfg.contactToleranceStuds,
			}
			local fit = OreGrounding.Solve(
				sampleGround,
				yawFrame,
				geometry.contactRingLocal,
				geometry.hostTopLocalY,
				stageConfig
			)
			if fit.supported then
				anchors[stage] = fit.anchor
				fits[stage] = table.freeze(fit)
				strictFitCount += 1
			else
				anchors[stage] = seatFallbackAnchor(sampleGround, fallbackAnchor, geometry, cfg)
				fallbackReasons[stage] = fit.reason
			end
		end
		stageCount += 1
	end
	return {
		supported = true,
		anchors = table.freeze(anchors),
		fits = table.freeze(fits),
		fallbackReasons = table.freeze(fallbackReasons),
		stageCount = stageCount,
		strictFitCount = strictFitCount,
	}
end

return OrganicOrePlacement

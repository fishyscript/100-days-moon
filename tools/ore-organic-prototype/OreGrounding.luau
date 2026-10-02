--!strict

-- Pure sampled-footprint ground fit. The caller owns the terrain query, authored
-- contact ring, stage height, and all acceptance limits. No placement search.
local OreGrounding = {}

export type GroundSampler = (x: number, z: number) -> (number?, Vector3?)
export type Config = {
	maxTiltDegrees: number,
	maxSurfaceSlopeDegrees: number,
	maxSinkStuds: number,
	minExposedHeightStuds: number,
	contactToleranceStuds: number,
}
export type Supported = {
	supported: true,
	anchor: CFrame,
	normal: Vector3,
	sinkStuds: number,
	maxContactGapStuds: number,
	maxPenetrationStuds: number,
	exposedHeightStuds: number,
	sampledFootprintCount: number,
}
export type Unsupported = { supported: false, reason: string }
export type Result = Supported | Unsupported

type SurfacePoint = {
	x: number,
	z: number,
	height: number,
	offset: Vector3,
}

local Y_AXIS = Vector3.yAxis
local FIT_DETERMINANT_EPSILON = 1e-8 -- Numerical singularity guard, not placement tuning.
local HEADING_EPSILON = 1e-8

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function unsupported(reason: string): Unsupported
	return { supported = false, reason = reason }
end

local function validateInputs(yawFrame: CFrame, ring: { Vector3 }, hostTopLocalY: number, cfg: Config)
	assert(#ring >= 3, "OreGrounding needs at least three contact-ring points")
	assert(isFinite(hostTopLocalY) and hostTopLocalY > 0, "hostTopLocalY must be positive")
	assert(
		isFinite(cfg.maxTiltDegrees) and cfg.maxTiltDegrees >= 0 and cfg.maxTiltDegrees < 89,
		"invalid maxTiltDegrees"
	)
	assert(
		isFinite(cfg.maxSurfaceSlopeDegrees) and cfg.maxSurfaceSlopeDegrees > 0 and cfg.maxSurfaceSlopeDegrees < 89,
		"invalid maxSurfaceSlopeDegrees"
	)
	assert(isFinite(cfg.maxSinkStuds) and cfg.maxSinkStuds >= 0, "invalid maxSinkStuds")
	assert(isFinite(cfg.minExposedHeightStuds) and cfg.minExposedHeightStuds >= 0, "invalid minExposedHeightStuds")
	assert(isFinite(cfg.contactToleranceStuds) and cfg.contactToleranceStuds >= 0, "invalid contactToleranceStuds")
	assert(yawFrame.UpVector:Dot(Y_AXIS) > 1 - 1e-4, "yawFrame must be yaw-only")
	for _, point in ring do
		assert(
			isFinite(point.X)
				and isFinite(point.Y)
				and isFinite(point.Z)
				and math.abs(point.Y) <= cfg.contactToleranceStuds,
			"contact-ring points must be finite and at local Y=0"
		)
	end
end

local function samplePoint(sampler: GroundSampler, x: number, z: number): (number?, string?)
	local height, normal = sampler(x, z)
	if height == nil then
		return nil, "MissingSurface"
	end
	if not isFinite(height) then
		return nil, "InvalidSurface"
	end
	if normal ~= nil then
		if
			not isFinite(normal.X)
			or not isFinite(normal.Y)
			or not isFinite(normal.Z)
			or normal.Magnitude <= 0
			or normal.Y <= 0
		then
			return nil, "InvalidSurface"
		end
	end
	return height, nil
end

local function fitNormal(points: { SurfacePoint }, centerHeight: number, maxTiltDegrees: number): (Vector3?, number?)
	local xx, xz, zz, xHeight, zHeight = 0, 0, 0, 0, 0
	local center = points[1]
	for index = 2, #points do
		local point = points[index]
		local dx = point.x - center.x
		local dz = point.z - center.z
		local dh = point.height - centerHeight
		xx += dx * dx
		xz += dx * dz
		zz += dz * dz
		xHeight += dx * dh
		zHeight += dz * dh
	end
	local determinant = xx * zz - xz * xz
	if determinant <= FIT_DETERMINANT_EPSILON then
		return nil, nil
	end
	local gx = (xHeight * zz - zHeight * xz) / determinant
	local gz = (zHeight * xx - xHeight * xz) / determinant
	local gradient = math.sqrt(gx * gx + gz * gz)
	local broadSlopeDegrees = math.deg(math.atan(gradient))
	local maximumGradient = math.tan(math.rad(maxTiltDegrees))
	if gradient > maximumGradient then
		local scale = maximumGradient / gradient
		gx *= scale
		gz *= scale
	end
	return Vector3.new(-gx, 1, -gz).Unit, broadSlopeDegrees
end

local function orientationFor(yawFrame: CFrame, up: Vector3): CFrame?
	local look = yawFrame.LookVector
	local flatForward = Vector3.new(look.X, 0, look.Z)
	if flatForward.Magnitude <= HEADING_EPSILON then
		return nil
	end
	flatForward = flatForward.Unit
	-- Add only the vertical component required for perpendicularity. This keeps
	-- the horizontal heading exactly equal to the authored yaw.
	local vertical = -(up.X * flatForward.X + up.Z * flatForward.Z) / up.Y
	local forward = (flatForward + Y_AXIS * vertical).Unit
	local right = forward:Cross(up).Unit
	local correctedUp = right:Cross(forward).Unit
	return CFrame.fromMatrix(Vector3.zero, right, correctedUp, -forward)
end

function OreGrounding.Solve(
	sampleGround: GroundSampler,
	yawFrame: CFrame,
	contactRingLocal: { Vector3 },
	hostTopLocalY: number,
	cfg: Config
): Result
	validateInputs(yawFrame, contactRingLocal, hostTopLocalY, cfg)
	local origin = yawFrame.Position
	local centerHeight, centerReason = samplePoint(sampleGround, origin.X, origin.Z)
	if centerHeight == nil then
		return unsupported(centerReason or "MissingSurface")
	end

	local fitPoints: { SurfacePoint } = { { x = origin.X, z = origin.Z, height = centerHeight, offset = Vector3.zero } }
	for _, localPoint in contactRingLocal do
		local offset = yawFrame:VectorToWorldSpace(localPoint)
		local x, z = origin.X + offset.X, origin.Z + offset.Z
		local height, reason = samplePoint(sampleGround, x, z)
		if height == nil then
			return unsupported(reason or "MissingSurface")
		end
		table.insert(fitPoints, { x = x, z = z, height = height, offset = offset })
	end
	-- Voxel Terrain can report a steep microfacet normal on a gentle formation.
	-- The uncapped footprint fit defines the slope guard; local steps remain
	-- bounded by sink and deepest-contact exposure after the final resample.
	local normal, broadSlopeDegrees = fitNormal(fitPoints, centerHeight, cfg.maxTiltDegrees)
	if normal == nil then
		return unsupported("DegenerateFootprint")
	end
	if (broadSlopeDegrees :: number) > cfg.maxSurfaceSlopeDegrees then
		return unsupported("SurfaceSlope")
	end
	local orientation = orientationFor(yawFrame, normal)
	if orientation == nil then
		return unsupported("InvalidHeading")
	end

	-- Re-query actual footprint X/Z after tilt. A tilted local-Y=0 ring does not
	-- land at the original yaw-only X/Z, especially on larger ore stages.
	local contact: { SurfacePoint } = { { x = origin.X, z = origin.Z, height = centerHeight, offset = Vector3.zero } }
	local anchorY = centerHeight
	for _, localPoint in contactRingLocal do
		local offset = orientation:VectorToWorldSpace(localPoint)
		local x, z = origin.X + offset.X, origin.Z + offset.Z
		local height, reason = samplePoint(sampleGround, x, z)
		if height == nil then
			return unsupported(reason or "MissingSurface")
		end
		anchorY = math.min(anchorY, height - offset.Y)
		table.insert(contact, { x = x, z = z, height = height, offset = offset })
	end
	local sink = centerHeight - anchorY
	if sink > cfg.maxSinkStuds + cfg.contactToleranceStuds then
		return unsupported("SinkLimit")
	end
	local maxGap, maxPenetration = 0, 0
	for _, point in contact do
		local contactY = anchorY + point.offset.Y
		maxGap = math.max(maxGap, contactY - point.height)
		maxPenetration = math.max(maxPenetration, point.height - contactY)
	end
	if maxGap > cfg.contactToleranceStuds then
		return unsupported("ContactGap")
	end
	-- This is a sampled visible-height budget, not a proof that every mineral
	-- face remains exposed. An uphill contact can bury more than the center sink.
	local exposedHeight = hostTopLocalY * orientation.UpVector.Y - maxPenetration
	if exposedHeight + cfg.contactToleranceStuds < cfg.minExposedHeightStuds then
		return unsupported("ExposureLimit")
	end
	return {
		supported = true,
		anchor = CFrame.new(origin.X, anchorY, origin.Z) * orientation,
		normal = orientation.UpVector,
		sinkStuds = sink,
		maxContactGapStuds = maxGap,
		maxPenetrationStuds = maxPenetration,
		exposedHeightStuds = exposedHeight,
		sampledFootprintCount = #contact,
	}
end

return OreGrounding

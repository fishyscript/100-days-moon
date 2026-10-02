--!strict

local GameConfig = require(script.Parent.Parent.Config.GameConfig)
local SeedUtil = require(script.Parent.SeedUtil)
local WorldGeometry = require(script.Parent.WorldGeometry)

export type Pass = {
	angle: number,
	halfWidthRadians: number,
}

export type ArcBreak = {
	angle: number,
	coreHalfWidthRadians: number,
	featherWidthRadians: number,
}

export type Band = {
	level: number,
	boundaryRadius: number,
	crestRadius: number,
	halfWidth: number,
	height: number,
	radiusVariation: number,
	angularOffset: Vector2,
	angularZ: number,
	profileOffset: Vector2,
	profileZ: number,
	arcBreaks: { ArcBreak },
	passes: { Pass },
}

export type Layout = {
	enabled: boolean,
	center: Vector2,
	bands: { Band },
}

local ShieldBoundaryTerrain = {}

local CONFIG = GameConfig.MAP_GENERATION.SHIELD_BOUNDARY_TERRAIN
local LEVEL_COUNT = #GameConfig.GENERATOR.LEVELS
local EPSILON = 1e-6
local TAU = math.pi * 2

type BreakCandidate = {
	gapIndex: number,
	usableStartAngle: number,
	usableEndAngle: number,
	priority: number,
	jitterUnit: number,
}

local function smoothstep(value: number): number
	local clamped = math.clamp(value, 0, 1)
	return clamped * clamped * (3 - 2 * clamped)
end

local function makeNoiseState(worldSeed: number, namespace: string): (Vector2, number)
	local seed = SeedUtil.DeriveSeed(worldSeed, namespace)
	return Vector2.new((seed % 10_007) / 977, (math.floor(seed / 97) % 10_009) / 983), (seed % 10_000) / 100
end

local function angularDistance(first: number, second: number): number
	return math.abs(math.atan2(math.sin(first - second), math.cos(first - second)))
end

local function normalizeAngle(angle: number): number
	return angle % TAU
end

local function expectPositiveLevelValue(values: { number }, level: number, label: string): number
	local value = values[level]
	if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge or value <= 0 then
		error(`[ShieldBoundaryTerrain] {label}[{level}] must be positive and finite`, 3)
	end
	return value
end

local function getAngularNoise(band: Band, angle: number): number
	local frequency = CONFIG.ANGULAR_NOISE_FREQUENCY
	return math.clamp(
		math.noise(
			math.cos(angle) * frequency + band.angularOffset.X,
			math.sin(angle) * frequency + band.angularOffset.Y,
			band.angularZ
		) * 2,
		-1,
		1
	)
end

local function buildArcBreaks(
	worldSeed: number,
	level: number,
	crestRadius: number,
	passes: { Pass },
	breakCount: number,
	coreWidth: number,
	featherWidth: number,
	passClearance: number
): { ArcBreak }
	local sortedPasses = table.clone(passes)
	table.sort(sortedPasses, function(first: Pass, second: Pass): boolean
		return first.angle < second.angle
	end)

	local coreHalfWidthRadians = coreWidth * 0.5 / crestRadius
	local featherWidthRadians = featherWidth / crestRadius
	local supportHalfWidthRadians = coreHalfWidthRadians + featherWidthRadians
	local passClearanceRadians = passClearance / crestRadius
	local breakRandom = SeedUtil.NewRandom(worldSeed, `ShieldBoundary:ArcBreaks:L{level}`)
	local candidates: { BreakCandidate } = {}
	for gapIndex, leftPass in sortedPasses do
		local rightPass = sortedPasses[if gapIndex == #sortedPasses then 1 else gapIndex + 1]
		local rightAngle = rightPass.angle
		if rightAngle <= leftPass.angle then
			rightAngle += TAU
		end
		local usableStartAngle = leftPass.angle + leftPass.halfWidthRadians + passClearanceRadians
		local usableEndAngle = rightAngle - rightPass.halfWidthRadians - passClearanceRadians
		local priority = breakRandom:NextNumber()
		local jitterUnit = breakRandom:NextNumber(-1, 1)
		if usableEndAngle - usableStartAngle + EPSILON >= supportHalfWidthRadians * 2 then
			table.insert(candidates, {
				gapIndex = gapIndex,
				usableStartAngle = usableStartAngle,
				usableEndAngle = usableEndAngle,
				priority = priority,
				jitterUnit = jitterUnit,
			})
		end
	end
	if #candidates < breakCount then
		error(
			`[ShieldBoundaryTerrain] Level {level} has only {#candidates} inter-pass gaps for {breakCount} arc breaks`,
			2
		)
	end
	table.sort(candidates, function(first: BreakCandidate, second: BreakCandidate): boolean
		if first.priority ~= second.priority then
			return first.priority > second.priority
		end
		return first.gapIndex < second.gapIndex
	end)

	local arcBreaks: { ArcBreak } = table.create(breakCount)
	for breakIndex = 1, breakCount do
		local candidate = candidates[breakIndex]
		local midpoint = (candidate.usableStartAngle + candidate.usableEndAngle) * 0.5
		local maximumCenterOffset =
			math.max(0, (candidate.usableEndAngle - candidate.usableStartAngle) * 0.5 - supportHalfWidthRadians)
		local centerOffset = candidate.jitterUnit * maximumCenterOffset * CONFIG.ARC_BREAK_CENTER_JITTER_RATIO
		arcBreaks[breakIndex] = table.freeze({
			angle = normalizeAngle(midpoint + centerOffset),
			coreHalfWidthRadians = coreHalfWidthRadians,
			featherWidthRadians = featherWidthRadians,
		})
	end
	table.sort(arcBreaks, function(first: ArcBreak, second: ArcBreak): boolean
		return first.angle < second.angle
	end)
	return table.freeze(arcBreaks)
end

local function getArcHeightRatio(band: Band, angle: number): number
	local frequency = CONFIG.PROFILE_NOISE_FREQUENCY
	local noise = math.clamp(
		math.noise(
			math.cos(angle) * frequency + band.profileOffset.X,
			math.sin(angle) * frequency + band.profileOffset.Y,
			band.profileZ
		) + 0.5,
		0,
		1
	)
	local ratio = CONFIG.MINIMUM_ARC_HEIGHT_RATIO + (1 - CONFIG.MINIMUM_ARC_HEIGHT_RATIO) * smoothstep(noise)
	for _, arcBreak in band.arcBreaks do
		local distance = angularDistance(angle, arcBreak.angle)
		local supportHalfWidth = arcBreak.coreHalfWidthRadians + arcBreak.featherWidthRadians
		if distance < supportHalfWidth then
			local breakProgress = smoothstep((distance - arcBreak.coreHalfWidthRadians) / arcBreak.featherWidthRadians)
			local breakRatio = CONFIG.ARC_BREAK_MINIMUM_HEIGHT_RATIO
				+ (1 - CONFIG.ARC_BREAK_MINIMUM_HEIGHT_RATIO) * breakProgress
			ratio *= breakRatio
		end
	end
	for _, pass in band.passes do
		local distance = angularDistance(angle, pass.angle)
		if distance < pass.halfWidthRadians then
			local normalizedDistance = distance / pass.halfWidthRadians
			local passProgress =
				smoothstep((normalizedDistance - CONFIG.PASS_CORE_WIDTH_RATIO) / (1 - CONFIG.PASS_CORE_WIDTH_RATIO))
			local passRatio = CONFIG.PASS_MINIMUM_HEIGHT_RATIO + (1 - CONFIG.PASS_MINIMUM_HEIGHT_RATIO) * passProgress
			ratio *= passRatio
		end
	end
	return ratio
end

function ShieldBoundaryTerrain.Build(worldSeed: number, center: Vector2): Layout
	if type(worldSeed) ~= "number" or worldSeed ~= worldSeed or math.abs(worldSeed) == math.huge then
		error("[ShieldBoundaryTerrain] worldSeed must be finite", 2)
	elseif typeof(center) ~= "Vector2" then
		error("[ShieldBoundaryTerrain] center must be a Vector2", 2)
	end
	if not CONFIG.ENABLED then
		return table.freeze({
			enabled = false,
			center = center,
			bands = table.freeze({}),
		}) :: Layout
	end
	if
		type(CONFIG.ANGULAR_NOISE_FREQUENCY) ~= "number"
		or CONFIG.ANGULAR_NOISE_FREQUENCY <= 0
		or type(CONFIG.PROFILE_NOISE_FREQUENCY) ~= "number"
		or CONFIG.PROFILE_NOISE_FREQUENCY <= 0
		or type(CONFIG.MINIMUM_ARC_HEIGHT_RATIO) ~= "number"
		or CONFIG.MINIMUM_ARC_HEIGHT_RATIO <= 0
		or CONFIG.MINIMUM_ARC_HEIGHT_RATIO > 1
		or type(CONFIG.ARC_BREAK_MINIMUM_HEIGHT_RATIO) ~= "number"
		or CONFIG.ARC_BREAK_MINIMUM_HEIGHT_RATIO < 0
		or CONFIG.ARC_BREAK_MINIMUM_HEIGHT_RATIO >= CONFIG.MINIMUM_ARC_HEIGHT_RATIO
		or type(CONFIG.ARC_BREAK_CENTER_JITTER_RATIO) ~= "number"
		or CONFIG.ARC_BREAK_CENTER_JITTER_RATIO < 0
		or CONFIG.ARC_BREAK_CENTER_JITTER_RATIO > 1
		or type(CONFIG.PASS_MINIMUM_HEIGHT_RATIO) ~= "number"
		or CONFIG.PASS_MINIMUM_HEIGHT_RATIO < 0
		or CONFIG.PASS_MINIMUM_HEIGHT_RATIO >= 1
		or type(CONFIG.PASS_CORE_WIDTH_RATIO) ~= "number"
		or CONFIG.PASS_CORE_WIDTH_RATIO < 0
		or CONFIG.PASS_CORE_WIDTH_RATIO >= 1
		or type(CONFIG.PASS_ANGLE_JITTER_RATIO) ~= "number"
		or CONFIG.PASS_ANGLE_JITTER_RATIO < 0
		or CONFIG.PASS_ANGLE_JITTER_RATIO > 0.45
	then
		error("[ShieldBoundaryTerrain] noise and arc-height configuration is invalid", 2)
	end

	local bands: { Band } = table.create(LEVEL_COUNT)
	for level = 1, LEVEL_COUNT do
		local boundaryRadius = WorldGeometry.GetRevealRadius(level)
		local inset = expectPositiveLevelValue(CONFIG.CREST_INSET_STUDS, level, "CREST_INSET_STUDS")
		local width = expectPositiveLevelValue(CONFIG.WIDTH_STUDS, level, "WIDTH_STUDS")
		local height = expectPositiveLevelValue(CONFIG.HEIGHT_STUDS, level, "HEIGHT_STUDS")
		local radiusVariation = expectPositiveLevelValue(CONFIG.RADIUS_VARIATION_STUDS, level, "RADIUS_VARIATION_STUDS")
		if inset + radiusVariation + width * 0.5 >= boundaryRadius then
			error(`[ShieldBoundaryTerrain] Level {level} ridge reaches the world center`, 2)
		end
		local angularOffset, angularZ = makeNoiseState(worldSeed, `ShieldBoundary:Radius:L{level}`)
		local profileOffset, profileZ = makeNoiseState(worldSeed, `ShieldBoundary:Profile:L{level}`)
		local passCount = expectPositiveLevelValue(CONFIG.PASS_COUNT, level, "PASS_COUNT")
		local passWidth = expectPositiveLevelValue(CONFIG.PASS_WIDTH_STUDS, level, "PASS_WIDTH_STUDS")
		local breakCount = expectPositiveLevelValue(CONFIG.ARC_BREAK_COUNT, level, "ARC_BREAK_COUNT")
		local breakCoreWidth =
			expectPositiveLevelValue(CONFIG.ARC_BREAK_CORE_WIDTH_STUDS, level, "ARC_BREAK_CORE_WIDTH_STUDS")
		local breakFeatherWidth =
			expectPositiveLevelValue(CONFIG.ARC_BREAK_FEATHER_WIDTH_STUDS, level, "ARC_BREAK_FEATHER_WIDTH_STUDS")
		local breakPassClearance =
			expectPositiveLevelValue(CONFIG.ARC_BREAK_PASS_CLEARANCE_STUDS, level, "ARC_BREAK_PASS_CLEARANCE_STUDS")
		if passCount % 1 ~= 0 or passCount < 3 or passCount > 5 then
			error(`[ShieldBoundaryTerrain] PASS_COUNT[{level}] must be an integer from 3 through 5`, 2)
		elseif breakCount % 1 ~= 0 or breakCount > passCount then
			error(`[ShieldBoundaryTerrain] ARC_BREAK_COUNT[{level}] must be an integer from 1 through PASS_COUNT`, 2)
		end
		local passRandom = SeedUtil.NewRandom(worldSeed, `ShieldBoundary:Passes:L{level}`)
		local passOffset = passRandom:NextNumber(0, TAU)
		local passes: { Pass } = table.create(passCount)
		for passIndex = 1, passCount do
			local sectorWidth = TAU / passCount
			local jitter = passRandom:NextNumber(-1, 1) * sectorWidth * CONFIG.PASS_ANGLE_JITTER_RATIO
			passes[passIndex] = table.freeze({
				angle = (passOffset + (passIndex - 1) * sectorWidth + jitter) % TAU,
				halfWidthRadians = passWidth * 0.5 / (boundaryRadius - inset),
			})
		end
		local crestRadius = boundaryRadius - inset
		local arcBreaks = buildArcBreaks(
			worldSeed,
			level,
			crestRadius,
			passes,
			breakCount,
			breakCoreWidth,
			breakFeatherWidth,
			breakPassClearance
		)
		bands[level] = table.freeze({
			level = level,
			boundaryRadius = boundaryRadius,
			crestRadius = crestRadius,
			halfWidth = width * 0.5,
			height = height,
			radiusVariation = radiusVariation,
			angularOffset = angularOffset,
			angularZ = angularZ,
			profileOffset = profileOffset,
			profileZ = profileZ,
			arcBreaks = arcBreaks,
			passes = table.freeze(passes),
		})
	end
	return table.freeze({
		enabled = true,
		center = center,
		bands = table.freeze(bands),
	}) :: Layout
end

function ShieldBoundaryTerrain.GetBandRadiusAtAngle(layout: Layout, level: number, angle: number): number?
	local band = layout.bands[level]
	if band == nil then
		return nil
	end
	return band.crestRadius + getAngularNoise(band, angle) * band.radiusVariation
end

function ShieldBoundaryTerrain.Sample(layout: Layout, x: number, z: number): (number, number, number?)
	if not layout.enabled then
		return 0, 0, nil
	end
	local delta = Vector2.new(x, z) - layout.center
	local distance = delta.Magnitude
	if distance <= EPSILON then
		return 0, 0, nil
	end
	local angle = math.atan2(delta.Y, delta.X)
	local totalHeight = 0
	local strongestWeight = 0
	local strongestLevel: number? = nil
	for _, band in layout.bands do
		local radius = band.crestRadius + getAngularNoise(band, angle) * band.radiusVariation
		local profileDistance = math.abs(distance - radius) / band.halfWidth
		if profileDistance < 1 then
			local weight = smoothstep(1 - profileDistance) * getArcHeightRatio(band, angle)
			totalHeight += band.height * weight
			if weight > strongestWeight then
				strongestWeight = weight
				strongestLevel = band.level
			end
		end
	end
	return totalHeight, strongestWeight, strongestLevel
end

return table.freeze(ShieldBoundaryTerrain)

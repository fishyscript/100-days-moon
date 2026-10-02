--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShieldBoundaryTerrain = require(ReplicatedStorage.Shared.Modules.ShieldBoundaryTerrain)

local ShieldBoundaryTerrainTests = {}

local MAP = GameConfig.MAP_GENERATION
local CENTER = Vector2.new(13, -29)
local SEED = 104729
local EPSILON = 1e-6

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[ShieldBoundaryTerrainTests] {message}`, 2)
	end
end

local function expectNear(first: number, second: number, message: string)
	expect(math.abs(first - second) <= EPSILON, `{message}: {first} ~= {second}`)
end

local function angularDistance(first: number, second: number): number
	return math.abs(math.atan2(math.sin(first - second), math.cos(first - second)))
end

function ShieldBoundaryTerrainTests.Run()
	local first = ShieldBoundaryTerrain.Build(SEED, CENTER)
	local repeatLayout = ShieldBoundaryTerrain.Build(SEED, CENTER)
	local different = ShieldBoundaryTerrain.Build(SEED + 1, CENTER)
	local differentSeedChangedRadius = false
	local differentSeedChangedPass = false
	local differentSeedChangedBreak = false
	local maximumProfileSlope = 0
	local maximumPassSlope = 0
	local sampleCount = 0
	local brokenArcSampleCount = 0
	local nearZeroArcSampleCount = 0
	local raisedArcSampleCount = 0
	expect(table.isfrozen(first), "layout is mutable")
	expect(table.isfrozen(first.bands), "layout bands are mutable")

	for level, band in first.bands do
		expect(table.isfrozen(band), `level {level} band is mutable`)
		expect(table.isfrozen(band.passes), `level {level} passes are mutable`)
		expect(table.isfrozen(band.arcBreaks), `level {level} arc breaks are mutable`)
		expect(#band.passes == MAP.SHIELD_BOUNDARY_TERRAIN.PASS_COUNT[level], `level {level} pass count is wrong`)
		expect(
			#band.arcBreaks == MAP.SHIELD_BOUNDARY_TERRAIN.ARC_BREAK_COUNT[level],
			`level {level} arc-break count is wrong`
		)
		local passClearanceRadians = MAP.SHIELD_BOUNDARY_TERRAIN.ARC_BREAK_PASS_CLEARANCE_STUDS[level]
			/ band.crestRadius
		for breakIndex, arcBreak in band.arcBreaks do
			expect(table.isfrozen(arcBreak), `level {level} arc break {breakIndex} is mutable`)
			local repeatBreak = repeatLayout.bands[level].arcBreaks[breakIndex]
			local differentBreak = different.bands[level].arcBreaks[breakIndex]
			expectNear(arcBreak.angle, repeatBreak.angle, `level {level} arc break {breakIndex} is not deterministic`)
			expectNear(
				arcBreak.coreHalfWidthRadians,
				repeatBreak.coreHalfWidthRadians,
				`level {level} arc break {breakIndex} core width is not deterministic`
			)
			expectNear(
				arcBreak.featherWidthRadians,
				repeatBreak.featherWidthRadians,
				`level {level} arc break {breakIndex} feather width is not deterministic`
			)
			if angularDistance(arcBreak.angle, differentBreak.angle) > 0.001 then
				differentSeedChangedBreak = true
			end

			local supportHalfWidth = arcBreak.coreHalfWidthRadians + arcBreak.featherWidthRadians
			for passIndex, pass in band.passes do
				expect(
					angularDistance(arcBreak.angle, pass.angle) + EPSILON
						>= supportHalfWidth + pass.halfWidthRadians + passClearanceRadians,
					`level {level} arc break {breakIndex} intrudes on pass {passIndex}`
				)
			end

			for _, coreRatio in { -0.9, 0, 0.9 } do
				local coreAngle = arcBreak.angle + arcBreak.coreHalfWidthRadians * coreRatio
				local coreRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, coreAngle) :: number
				local coreDirection = Vector2.new(math.cos(coreAngle), math.sin(coreAngle))
				local corePoint = CENTER + coreDirection * coreRadius
				local coreHeight = ShieldBoundaryTerrain.Sample(first, corePoint.X, corePoint.Y)
				expect(
					coreHeight <= band.height * (MAP.SHIELD_BOUNDARY_TERRAIN.ARC_BREAK_MINIMUM_HEIGHT_RATIO + EPSILON),
					`level {level} arc break {breakIndex} core is not near zero`
				)
				nearZeroArcSampleCount += 1
			end
		end
		for passIndex, pass in band.passes do
			expect(table.isfrozen(pass), `level {level} pass {passIndex} is mutable`)
			local repeatPass = repeatLayout.bands[level].passes[passIndex]
			local differentPass = different.bands[level].passes[passIndex]
			expectNear(pass.angle, repeatPass.angle, `level {level} pass {passIndex} is not deterministic`)
			expectNear(
				pass.halfWidthRadians,
				repeatPass.halfWidthRadians,
				`level {level} pass {passIndex} width is not deterministic`
			)
			if math.abs(pass.angle - differentPass.angle) > 0.001 then
				differentSeedChangedPass = true
			end
			local passRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, pass.angle) :: number
			local passDirection = Vector2.new(math.cos(pass.angle), math.sin(pass.angle))
			local passPoint = CENTER + passDirection * passRadius
			local passHeight = ShieldBoundaryTerrain.Sample(first, passPoint.X, passPoint.Y)
			expect(passHeight <= EPSILON, `level {level} pass {passIndex} does not fully break the ridge`)
			local coreAngle = pass.angle
				+ pass.halfWidthRadians * MAP.SHIELD_BOUNDARY_TERRAIN.PASS_CORE_WIDTH_RATIO * 0.9
			local coreRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, coreAngle) :: number
			local coreDirection = Vector2.new(math.cos(coreAngle), math.sin(coreAngle))
			local corePoint = CENTER + coreDirection * coreRadius
			local coreHeight = ShieldBoundaryTerrain.Sample(first, corePoint.X, corePoint.Y)
			expect(coreHeight <= EPSILON, `level {level} pass {passIndex} has no flat navigable core`)
		end
		for angleIndex = 0, 47 do
			local angle = angleIndex / 48 * math.pi * 2
			local radius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, angle)
			local repeatRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(repeatLayout, level, angle)
			local differentRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(different, level, angle)
			expect(radius ~= nil and repeatRadius ~= nil and differentRadius ~= nil, `level {level} radius is missing`)
			expectNear(radius :: number, repeatRadius :: number, `level {level} radius is not deterministic`)
			if math.abs((radius :: number) - (differentRadius :: number)) > 0.001 then
				differentSeedChangedRadius = true
			end

			local direction = Vector2.new(math.cos(angle), math.sin(angle))
			local crestPoint = CENTER + direction * (radius :: number)
			local crestHeight = ShieldBoundaryTerrain.Sample(first, crestPoint.X, crestPoint.Y)
			local insideArcBreak = false
			for _, arcBreak in band.arcBreaks do
				if
					angularDistance(angle, arcBreak.angle)
					< arcBreak.coreHalfWidthRadians + arcBreak.featherWidthRadians
				then
					insideArcBreak = true
					break
				end
			end
			local insidePass = false
			for _, pass in band.passes do
				if angularDistance(angle, pass.angle) < pass.halfWidthRadians then
					insidePass = true
					break
				end
			end
			if not insideArcBreak and not insidePass then
				expect(
					crestHeight >= band.height * MAP.SHIELD_BOUNDARY_TERRAIN.MINIMUM_ARC_HEIGHT_RATIO - EPSILON,
					`level {level} raised arc is unexpectedly suppressed`
				)
			end
			if crestHeight <= EPSILON then
				brokenArcSampleCount += 1
			elseif crestHeight >= band.height * MAP.SHIELD_BOUNDARY_TERRAIN.MINIMUM_ARC_HEIGHT_RATIO - EPSILON then
				raisedArcSampleCount += 1
			end
			local previousHeight: number? = nil
			for radialOffset = -math.ceil(band.halfWidth), math.ceil(band.halfWidth), 4 do
				local point = CENTER + direction * ((radius :: number) + radialOffset)
				local height, weight, sampledLevel = ShieldBoundaryTerrain.Sample(first, point.X, point.Y)
				expect(height >= 0 and height <= band.height + EPSILON, `level {level} height is out of range`)
				expect(weight >= 0 and weight <= 1 + EPSILON, `level {level} weight is out of range`)
				if height > EPSILON then
					expect(sampledLevel == level, `level {level} sample resolved to level {tostring(sampledLevel)}`)
				end
				if previousHeight ~= nil then
					maximumProfileSlope =
						math.max(maximumProfileSlope, math.deg(math.atan(math.abs(height - previousHeight) / 4)))
				end
				previousHeight = height
				sampleCount += 1
			end
		end
		local arcStepRadians = 4 / band.crestRadius
		for angle = -math.pi, math.pi, arcStepRadians do
			local firstRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, angle) :: number
			local secondAngle = math.min(angle + arcStepRadians, math.pi)
			local secondRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, secondAngle) :: number
			local firstDirection = Vector2.new(math.cos(angle), math.sin(angle))
			local secondDirection = Vector2.new(math.cos(secondAngle), math.sin(secondAngle))
			local firstPoint = CENTER + firstDirection * firstRadius
			local secondPoint = CENTER + secondDirection * secondRadius
			local firstHeight = ShieldBoundaryTerrain.Sample(first, firstPoint.X, firstPoint.Y)
			local secondHeight = ShieldBoundaryTerrain.Sample(first, secondPoint.X, secondPoint.Y)
			maximumPassSlope = math.max(maximumPassSlope, math.deg(math.atan(math.abs(secondHeight - firstHeight) / 4)))
		end
		local negativeSeam = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, -math.pi)
		local positiveSeam = ShieldBoundaryTerrain.GetBandRadiusAtAngle(first, level, math.pi)
		expectNear(negativeSeam :: number, positiveSeam :: number, `level {level} angle seam is discontinuous`)
		local negativePoint = CENTER + Vector2.new(-1, 0) * (negativeSeam :: number)
		local positivePoint = CENTER + Vector2.new(math.cos(math.pi), math.sin(math.pi)) * (positiveSeam :: number)
		local negativeHeight = ShieldBoundaryTerrain.Sample(first, negativePoint.X, negativePoint.Y)
		local positiveHeight = ShieldBoundaryTerrain.Sample(first, positivePoint.X, positivePoint.Y)
		expectNear(negativeHeight, positiveHeight, `level {level} arc-break height seam is discontinuous`)
	end

	local centerHeight, centerWeight = ShieldBoundaryTerrain.Sample(first, CENTER.X, CENTER.Y)
	expectNear(centerHeight, 0, "center receives boundary height")
	expectNear(centerWeight, 0, "center receives boundary weight")
	expect(differentSeedChangedRadius, "different seeds did not vary any boundary radius")
	expect(differentSeedChangedPass, "different seeds did not vary any boundary pass")
	expect(differentSeedChangedBreak, "different seeds did not vary any boundary arc break")
	expect(brokenArcSampleCount > 0, "shield ridges never break into separate crescent spans")
	expect(nearZeroArcSampleCount > 0, "shield ridges contain no broad near-zero arc-break cores")
	expect(raisedArcSampleCount > brokenArcSampleCount, "shield ridges contain more gaps than raised terrain")
	expect(
		maximumProfileSlope <= MAP.TERRAIN.MAX_FEATURE_SLOPE_DEGREES + 0.25,
		`boundary-only slope {maximumProfileSlope} exceeds the feature target`
	)
	expect(
		maximumPassSlope <= MAP.TERRAIN.MAX_FEATURE_SLOPE_DEGREES + 0.25,
		`boundary-pass slope {maximumPassSlope} exceeds the feature target`
	)

	return {
		levels = #first.bands,
		samples = sampleCount,
		nearZeroArcSamples = nearZeroArcSampleCount,
		maximumProfileSlopeDegrees = maximumProfileSlope,
		maximumPassSlopeDegrees = maximumPassSlope,
	}
end

return table.freeze(ShieldBoundaryTerrainTests)

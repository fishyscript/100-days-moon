--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)
local TerrainHeightmap = require(script.Parent.TerrainHeightmap)

type POIAssetMetadata = Types.POIAssetMetadata
type POIManifestEntry = Types.POIManifestEntry
type TerrainFeature = Types.TerrainFeature
type TerrainFeatureKind = Types.TerrainFeatureKind
type OreRegionManifestEntry = Types.OreRegionManifestEntry
type WorldManifest = Types.WorldManifest
type Sampler = TerrainHeightmap.Sampler

export type BuildOptions = {
	worldSeed: number,
	center: Vector2,
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	raidDirections: { Vector2 },
}

type POIDefinition = {
	assetPrefix: string,
	enabled: boolean,
	minCount: number,
	maxCount: number,
	selectionWeight: number,
	minimumRevealLevel: number,
	maximumRevealLevel: number,
	minimumSpacingStuds: number,
	maximumSlopeDegrees: number,
	contentProfileId: string,
}

type FeatureDefinition = { [string]: any }

local MapManifestBuilder = {}

local MAP = GameConfig.MAP_GENERATION
local POIS = GameConfig.POIS
local FEATURES = MAP.FEATURES
local PLACEMENT = MAP.PLACEMENT
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local ONE_MILLION = 1_000_000
local EPSILON = 1e-6

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function requirePositiveInteger(value: any, label: string)
	if not isFinite(value) or value <= 0 or value % 1 ~= 0 then
		error(`[MapManifestBuilder] {label} must be a positive integer`, 3)
	end
end

local function requireNonnegativeInteger(value: any, label: string)
	if not isFinite(value) or value < 0 or value % 1 ~= 0 then
		error(`[MapManifestBuilder] {label} must be a nonnegative integer`, 3)
	end
end

local function requirePositiveFinite(value: any, label: string)
	if not isFinite(value) or value <= 0 then
		error(`[MapManifestBuilder] {label} must be positive and finite`, 3)
	end
end

local function requireNonemptyString(value: any, label: string): string
	if type(value) ~= "string" or value == "" then
		error(`[MapManifestBuilder] {label} must be a non-empty string`, 3)
	end
	return value
end

local function sampleAnnulus(random: Random, center: Vector2, minimumRadius: number, maximumRadius: number): Vector2
	local radiusSquared = random:NextNumber(minimumRadius * minimumRadius, maximumRadius * maximumRadius)
	local angle = random:NextNumber(0, math.pi * 2)
	local radius = math.sqrt(radiusSquared)
	return center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
end

local function distanceToSegment(point: Vector2, startPoint: Vector2, endPoint: Vector2): number
	local segment = endPoint - startPoint
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - startPoint).Magnitude
	end
	local progress = math.clamp((point - startPoint):Dot(segment) / lengthSquared, 0, 1)
	return (point - (startPoint + segment * progress)).Magnitude
end

local function intersectsRaidCorridor(
	point: Vector2,
	radius: number,
	center: Vector2,
	directions: { Vector2 },
	clearanceStuds: number
): boolean
	local halfWidth = PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5 + clearanceStuds
	for _, rawDirection in directions do
		if rawDirection.Magnitude > EPSILON then
			local direction = rawDirection.Unit
			local corridorEnd = center
				+ direction * (PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS + PLACEMENT.RAID_CORRIDOR_END_BLEND_STUDS)
			if distanceToSegment(point, center, corridorEnd) < halfWidth + radius then
				return true
			end
		end
	end
	return false
end

local function overlapsFeature(point: Vector2, radius: number, features: { TerrainFeature }): boolean
	for _, feature in features do
		local circularRadius = if feature.kind == "ShallowCrater"
			then feature.radius * (1 + MAP.TERRAIN.CRATER_RIM_BLEND_RATIO)
			else feature.radius
		local featureRadius =
			math.max(circularRadius, math.sqrt((feature.length * 0.5) ^ 2 + (feature.width * 0.5) ^ 2))
		if (point - Vector2.new(feature.x, feature.z)).Magnitude < radius + featureRadius then
			return true
		end
	end
	return false
end

local function getRange(random: Random, definition: FeatureDefinition, minimumKey: string, maximumKey: string): number
	local minimum = definition[minimumKey]
	local maximum = definition[maximumKey]
	if type(minimum) ~= "number" or type(maximum) ~= "number" or minimum <= 0 or maximum < minimum then
		error(`[MapManifestBuilder] Invalid feature range {minimumKey}/{maximumKey}`, 3)
	end
	return random:NextNumber(minimum, maximum)
end

local function buildFeature(
	kind: TerrainFeatureKind,
	index: number,
	definition: FeatureDefinition,
	point: Vector2,
	random: Random
): TerrainFeature
	local radius = 0
	local length = 0
	local width = 0
	local magnitude = 0
	local rimHeight = 0
	if kind == "FlatBasin" or kind == "ShallowCrater" then
		radius = getRange(random, definition, "minimumRadiusStuds", "maximumRadiusStuds")
	else
		length = getRange(random, definition, "minimumLengthStuds", "maximumLengthStuds")
		width = getRange(random, definition, "minimumWidthStuds", "maximumWidthStuds")
		radius = math.sqrt((length * 0.5) ^ 2 + (width * 0.5) ^ 2)
	end
	if kind ~= "FlatBasin" then
		magnitude = getRange(random, definition, "minimumMagnitudeStuds", "maximumMagnitudeStuds")
	end
	if kind == "ShallowCrater" then
		rimHeight = getRange(random, definition, "minimumRimStuds", "maximumRimStuds")
	end
	return {
		id = `{kind}_{string.format("%02d", index)}`,
		kind = kind,
		x = point.X,
		z = point.Y,
		radius = radius,
		length = length,
		width = width,
		magnitude = magnitude,
		rimHeight = rimHeight,
		yawRadians = random:NextNumber(0, math.pi * 2),
	}
end

local function buildTerrainFeatures(worldSeed: number, center: Vector2, raidDirections: { Vector2 }): { TerrainFeature }
	local features: { TerrainFeature } = {}
	local playableRadius = WorldGeometry.GetRevealRadius(MAX_LEVEL)
	local playableArea = math.pi * playableRadius * playableRadius
	for _, rawKind in FEATURES.ORDER do
		local kind: TerrainFeatureKind = rawKind :: any
		local definition: FeatureDefinition = FEATURES[kind]
		if type(definition) ~= "table" or type(definition.densityPerMillionSquareStuds) ~= "number" then
			error(`[MapManifestBuilder] Missing feature definition for {kind}`, 2)
		end
		local count =
			math.max(0, math.floor(playableArea / ONE_MILLION * definition.densityPerMillionSquareStuds + 0.5))
		local random = SeedUtil.NewRandom(worldSeed, `TerrainFeature:{kind}`)
		for index = 1, count do
			local placed = false
			for _ = 1, FEATURES.PLACEMENT_ATTEMPTS_PER_FEATURE do
				local provisional = buildFeature(kind, index, definition, center, random)
				local footprintRadius = if provisional.kind == "ShallowCrater"
					then provisional.radius * (1 + MAP.TERRAIN.CRATER_RIM_BLEND_RATIO)
					else math.max(
						provisional.radius,
						math.sqrt((provisional.length * 0.5) ^ 2 + (provisional.width * 0.5) ^ 2)
					)
				local minimumRadius = MAP.TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS
					+ MAP.TERRAIN.CENTRAL_BLEND_WIDTH_STUDS
					+ footprintRadius
				local maximumRadius = playableRadius - FEATURES.EDGE_MARGIN_STUDS - footprintRadius
				if maximumRadius <= minimumRadius then
					break
				end
				local point = sampleAnnulus(random, center, minimumRadius, maximumRadius)
				provisional.x = point.X
				provisional.z = point.Y
				if
					not intersectsRaidCorridor(
						point,
						footprintRadius,
						center,
						raidDirections,
						PLACEMENT.RAID_CORRIDOR_SHOULDER_STUDS
					) and not overlapsFeature(point, footprintRadius, features)
				then
					table.insert(features, provisional)
					placed = true
					break
				end
			end
			if not placed then
				warn(`[MapManifestBuilder] Seed {worldSeed} could not place optional terrain feature {kind} #{index}`)
			end
		end
	end
	return features
end

local function validatePOICatalog(
	assetsByPOIId: { [string]: { POIAssetMetadata } }
): ({ string }, { [string]: POIDefinition })
	local order: { string } = POIS.ORDER
	local definitions: { [string]: POIDefinition } = POIS.DEFINITIONS :: any
	requirePositiveInteger(POIS.MAX_TOTAL, "POIS.MAX_TOTAL")
	local seen: { [string]: boolean } = {}
	local minimumTotal = 0
	if type(order) ~= "table" or #order == 0 then
		error("[MapManifestBuilder] POIS.ORDER must contain at least one POI ID", 2)
	end
	for index, rawPOIId in order do
		local poiId = requireNonemptyString(rawPOIId, `POIS.ORDER[{index}]`)
		if seen[poiId] then
			error(`[MapManifestBuilder] Duplicate POI ID {poiId} in POIS.ORDER`, 2)
		end
		seen[poiId] = true
		local definition = definitions[poiId]
		if definition == nil then
			error(`[MapManifestBuilder] Missing POIS.DEFINITIONS.{poiId}`, 2)
		end
		if type(definition.enabled) ~= "boolean" then
			error(`[MapManifestBuilder] {poiId}.enabled must be a boolean`, 2)
		end
		local assetPrefix = requireNonemptyString(definition.assetPrefix, `{poiId}.assetPrefix`)
		if assetPrefix ~= `{poiId}_` then
			error(`[MapManifestBuilder] {poiId}.assetPrefix must equal {poiId}_`, 2)
		end
		requirePositiveFinite(definition.selectionWeight, `{poiId}.selectionWeight`)
		requirePositiveFinite(definition.minimumSpacingStuds, `{poiId}.minimumSpacingStuds`)
		requirePositiveFinite(definition.maximumSlopeDegrees, `{poiId}.maximumSlopeDegrees`)
		if definition.maximumSlopeDegrees > MAP.TERRAIN.MAX_GENERAL_SLOPE_DEGREES then
			error(`[MapManifestBuilder] {poiId}.maximumSlopeDegrees exceeds the general Terrain limit`, 2)
		end
		local contentProfileId = requireNonemptyString(definition.contentProfileId, `{poiId}.contentProfileId`)
		if POIS.CONTENT_PROFILES[contentProfileId] == nil then
			error(`[MapManifestBuilder] {poiId} references missing content profile {contentProfileId}`, 2)
		end
		requireNonnegativeInteger(definition.minCount, `{poiId}.minCount`)
		requireNonnegativeInteger(definition.maxCount, `{poiId}.maxCount`)
		if definition.maxCount < definition.minCount then
			error(`[MapManifestBuilder] {poiId}.maxCount cannot be below minCount`, 2)
		end
		requirePositiveInteger(definition.minimumRevealLevel, `{poiId}.minimumRevealLevel`)
		requirePositiveInteger(definition.maximumRevealLevel, `{poiId}.maximumRevealLevel`)
		if definition.minimumRevealLevel < 1 or definition.maximumRevealLevel > MAX_LEVEL then
			error(`[MapManifestBuilder] {poiId} reveal range is outside the generator levels`, 2)
		end
		if definition.maximumRevealLevel < definition.minimumRevealLevel then
			error(`[MapManifestBuilder] {poiId} reveal range is reversed`, 2)
		end
		if definition.enabled then
			if definition.maxCount == 0 then
				error(`[MapManifestBuilder] Enabled POI {poiId} must allow at least one placement`, 2)
			end
			minimumTotal += definition.minCount
			local assets = assetsByPOIId[poiId]
			if assets == nil or #assets == 0 then
				error(`[MapManifestBuilder] Enabled POI {poiId} has no validated variants`, 2)
			end
		elseif definition.minCount ~= 0 then
			error(`[MapManifestBuilder] Disabled POI {poiId} must use minCount = 0`, 2)
		end
	end
	for poiId in definitions do
		if not seen[poiId] then
			error(`[MapManifestBuilder] POIS.DEFINITIONS.{poiId} is missing from POIS.ORDER`, 2)
		end
	end
	if minimumTotal > POIS.MAX_TOTAL then
		error(`[MapManifestBuilder] Required POI minimum {minimumTotal} exceeds global maximum {POIS.MAX_TOTAL}`, 2)
	end
	return order, definitions
end

local function getMaximumRequiredContentRadius(revealLevel: number): number
	local outsideTravelStuds = GameConfig.OXYGEN.MAX
		/ (GameConfig.OXYGEN.DRAIN_PER_SECOND * GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER)
		* GameConfig.SPRINT.SPRINT_SPEED
		* 0.5
		* (1 - PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO)
	return WorldGeometry.GetPhysicalShieldRadius(revealLevel) + outsideTravelStuds
end

local function canPlacePOI(
	point: Vector2,
	yawRadians: number,
	asset: POIAssetMetadata,
	definition: POIDefinition,
	revealLevel: number,
	center: Vector2,
	raidDirections: { Vector2 },
	features: { TerrainFeature },
	placements: { POIManifestEntry },
	baseSampler: Sampler
): boolean
	local distanceFromCenter = (point - center).Magnitude
	local band = WorldGeometry.GetRevealBand(revealLevel)
	local edgeMargin = PLACEMENT.POI_EDGE_MARGIN_STUDS
	if
		distanceFromCenter - asset.footprintRadius
		< math.max(band.innerRadius, PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS) + edgeMargin
	then
		return false
	end
	if distanceFromCenter + asset.footprintRadius > band.outerRadius - edgeMargin then
		return false
	end
	if distanceFromCenter + asset.footprintRadius > getMaximumRequiredContentRadius(revealLevel) then
		return false
	end
	if
		intersectsRaidCorridor(point, asset.footprintRadius, center, raidDirections, MAP.TERRAIN.POI_PAD_BLEND_STUDS)
	then
		return false
	end
	if overlapsFeature(point, asset.footprintRadius, features) then
		return false
	end
	for _, existing in placements do
		local existingDefinition = POIS.DEFINITIONS[existing.poiId]
		local spacing = math.max(
			definition.minimumSpacingStuds,
			existingDefinition.minimumSpacingStuds,
			PLACEMENT.DEFAULT_MINIMUM_SPACING_STUDS,
			asset.footprintRadius + existing.footprintRadius + 2 * MAP.TERRAIN.POI_PAD_BLEND_STUDS
		)
		if (point - Vector2.new(existing.x, existing.z)).Magnitude < spacing then
			return false
		end
	end
	local cosine = math.cos(yawRadians)
	local sine = math.sin(yawRadians)
	local half = asset.footprintSize * 0.5
	for _, localOffset in
		{
			Vector2.zero,
			Vector2.new(half.X, half.Y),
			Vector2.new(half.X, -half.Y),
			Vector2.new(-half.X, half.Y),
			Vector2.new(-half.X, -half.Y),
		}
	do
		local worldOffset =
			Vector2.new(localOffset.X * cosine - localOffset.Y * sine, localOffset.X * sine + localOffset.Y * cosine)
		if
			baseSampler:GetSlopeDegrees(point.X + worldOffset.X, point.Y + worldOffset.Y)
			> definition.maximumSlopeDegrees
		then
			return false
		end
	end
	local rootHeight = baseSampler:GetSurfaceHeight(point.X, point.Y)
	if rootHeight == nil then
		return false
	end
	local rootCFrame = CFrame.new(point.X, rootHeight, point.Y) * CFrame.Angles(0, yawRadians, 0)
	for _, socketCFrames in asset.socketLocalCFramesByFolder do
		for _, socketLocalCFrame in socketCFrames do
			local socketPosition = (rootCFrame * socketLocalCFrame).Position
			local socketPoint = Vector2.new(socketPosition.X, socketPosition.Z)
			local socketDistance = (socketPoint - center).Magnitude
			if
				socketDistance >= band.outerRadius - edgeMargin
				or socketDistance > getMaximumRequiredContentRadius(revealLevel)
				or baseSampler:GetSurfaceHeight(socketPoint.X, socketPoint.Y) == nil
				or baseSampler:GetSlopeDegrees(socketPoint.X, socketPoint.Y) > definition.maximumSlopeDegrees
			then
				return false
			end
		end
	end
	return true
end

local function placePOI(
	worldSeed: number,
	poiId: string,
	ordinal: number,
	definition: POIDefinition,
	assets: { POIAssetMetadata },
	center: Vector2,
	raidDirections: { Vector2 },
	features: { TerrainFeature },
	placements: { POIManifestEntry },
	baseSampler: Sampler
): POIManifestEntry?
	local namespace = `POI:{poiId}:{ordinal}`
	local random = SeedUtil.NewRandom(worldSeed, namespace)
	local sortedAssets = table.clone(assets)
	table.sort(sortedAssets, function(a, b)
		return a.assetName < b.assetName
	end)
	local asset = sortedAssets[random:NextInteger(1, #sortedAssets)]
	local revealLevel = random:NextInteger(definition.minimumRevealLevel, definition.maximumRevealLevel)
	local band = WorldGeometry.GetRevealBand(revealLevel)
	local minimumRadius = math.max(band.innerRadius, PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS)
		+ asset.footprintRadius
		+ PLACEMENT.POI_EDGE_MARGIN_STUDS
	local maximumRadius = math.min(band.outerRadius, getMaximumRequiredContentRadius(revealLevel))
		- asset.footprintRadius
		- PLACEMENT.POI_EDGE_MARGIN_STUDS
	if maximumRadius <= minimumRadius then
		return nil
	end
	for _ = 1, PLACEMENT.POI_ATTEMPTS_PER_INSTANCE do
		local point = sampleAnnulus(random, center, minimumRadius, maximumRadius)
		local yawRadians = random:NextNumber(0, math.pi * 2)
		if
			canPlacePOI(
				point,
				yawRadians,
				asset,
				definition,
				revealLevel,
				center,
				raidDirections,
				features,
				placements,
				baseSampler
			)
		then
			return {
				instanceId = `{poiId}_{string.format("%02d", ordinal)}`,
				poiId = poiId,
				variantId = asset.variantId,
				assetName = asset.assetName,
				contentProfileId = definition.contentProfileId,
				revealLevel = revealLevel,
				localSeed = SeedUtil.DeriveSeed(worldSeed, namespace),
				x = point.X,
				z = point.Y,
				yawRadians = yawRadians,
				footprintSize = asset.footprintSize,
				footprintRadius = asset.footprintRadius,
			}
		end
	end
	return nil
end

local function chooseWeightedPOI(
	random: Random,
	order: { string },
	definitions: { [string]: POIDefinition },
	counts: { [string]: number }
): string?
	local totalWeight = 0
	for _, poiId in order do
		local definition = definitions[poiId]
		if definition.enabled and (counts[poiId] or 0) < definition.maxCount then
			totalWeight += definition.selectionWeight
		end
	end
	if totalWeight <= 0 then
		return nil
	end
	local roll = random:NextNumber(0, totalWeight)
	local running = 0
	for _, poiId in order do
		local definition = definitions[poiId]
		if definition.enabled and (counts[poiId] or 0) < definition.maxCount then
			running += definition.selectionWeight
			if roll <= running then
				return poiId
			end
		end
	end
	return nil
end

local function buildPOIs(
	worldSeed: number,
	center: Vector2,
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	raidDirections: { Vector2 },
	features: { TerrainFeature },
	baseSampler: Sampler
): { POIManifestEntry }
	local order, definitions = validatePOICatalog(assetsByPOIId)
	local placements: { POIManifestEntry } = {}
	local counts: { [string]: number } = {}
	for _, poiId in order do
		local definition = definitions[poiId]
		if definition.enabled then
			for ordinal = 1, definition.minCount do
				local placement = placePOI(
					worldSeed,
					poiId,
					ordinal,
					definition,
					assetsByPOIId[poiId],
					center,
					raidDirections,
					features,
					placements,
					baseSampler
				)
				if placement == nil then
					error(`[MapManifestBuilder] Seed {worldSeed} could not place required POI {poiId} #{ordinal}`, 2)
				end
				table.insert(placements, placement)
				counts[poiId] = ordinal
			end
		end
	end

	local selectionRandom = SeedUtil.NewRandom(worldSeed, "POI:OptionalSelection")
	while #placements < POIS.MAX_TOTAL do
		local poiId = chooseWeightedPOI(selectionRandom, order, definitions, counts)
		if poiId == nil then
			break
		end
		local ordinal = (counts[poiId] or 0) + 1
		local placement = placePOI(
			worldSeed,
			poiId,
			ordinal,
			definitions[poiId],
			assetsByPOIId[poiId],
			center,
			raidDirections,
			features,
			placements,
			baseSampler
		)
		counts[poiId] = ordinal
		if placement ~= nil then
			table.insert(placements, placement)
		end
	end
	table.sort(placements, function(a, b)
		return a.instanceId < b.instanceId
	end)
	return placements
end

local function findPOIById(pois: { POIManifestEntry }, poiId: string): POIManifestEntry?
	for _, poi in pois do
		if poi.poiId == poiId then
			return poi
		end
	end
	return nil
end

local function findAssetForPOI(
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	poi: POIManifestEntry
): POIAssetMetadata
	local assets = assetsByPOIId[poi.poiId]
	if assets == nil then
		error(`[MapManifestBuilder] Missing asset list for POI {poi.poiId}`, 3)
	end
	for _, asset in assets do
		if asset.assetName == poi.assetName then
			return asset
		end
	end
	error(`[MapManifestBuilder] Missing metadata for POI asset {poi.assetName}`, 3)
end

local function getRegionRadius(size: Vector3): number
	return math.sqrt((size.X * 0.5) ^ 2 + (size.Z * 0.5) ^ 2)
end

local function overlapsPlacedOreRegion(
	point: Vector2,
	radius: number,
	placedRegions: { OreRegionManifestEntry }
): boolean
	for _, placed in placedRegions do
		local placedRadius = getRegionRadius(placed.size)
		if
			(point - Vector2.new(placed.x, placed.z)).Magnitude
			< radius + placedRadius + PLACEMENT.ORE_REGION_CLEARANCE_STUDS
		then
			return true
		end
	end
	return false
end

local function overlapsPOIForOre(
	point: Vector2,
	radius: number,
	pois: { POIManifestEntry },
	ignoredPOIInstanceId: string?
): boolean
	for _, poi in pois do
		if
			poi.instanceId ~= ignoredPOIInstanceId
			and (point - Vector2.new(poi.x, poi.z)).Magnitude
				< radius + poi.footprintRadius + MAP.TERRAIN.POI_PAD_BLEND_STUDS
		then
			return true
		end
	end
	return false
end

local function buildOreRegions(
	worldSeed: number,
	center: Vector2,
	raidDirections: { Vector2 },
	pois: { POIManifestEntry },
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	features: { TerrainFeature }
): { OreRegionManifestEntry }
	local result: { OreRegionManifestEntry } = {}
	for _, rawDefinition in MAP.ORE_REGIONS do
		local definition: any = rawDefinition
		local band = WorldGeometry.GetRevealBand(definition.requiredLevel)
		local radius = getRegionRadius(definition.size)
		local minimumRadius = math.max(band.innerRadius, MAP.TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS) + radius * 0.25
		local maximumRadius = band.outerRadius - radius - PLACEMENT.POI_EDGE_MARGIN_STUDS
		if definition.requiredLevel == 1 then
			minimumRadius = math.max(0, MAP.TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS - radius * 0.5)
		end
		if maximumRadius <= minimumRadius then
			error(
				`[MapManifestBuilder] Ore region {definition.id} cannot fit in reveal level {definition.requiredLevel}`,
				2
			)
		end

		local random = SeedUtil.NewRandom(worldSeed, `OreRegion:{definition.id}`)
		local preferredPOI = if type(definition.preferredPOIId) == "string"
			then findPOIById(pois, definition.preferredPOIId)
			else nil
		local point: Vector2? = nil
		local yawRadians = random:NextNumber(0, math.pi * 2)
		if preferredPOI ~= nil then
			local asset = findAssetForPOI(assetsByPOIId, preferredPOI)
			local socketName = definition.preferredSocketName
			if type(socketName) ~= "string" or socketName == "" then
				error(`[MapManifestBuilder] Ore region {definition.id} has no preferred socket name`, 2)
			end
			local localSocket = asset.socketLocalCFramesByFolder.OreRegions[socketName]
			if localSocket == nil then
				error(
					`[MapManifestBuilder] Missing preferred ore socket {asset.assetName}.Sockets.OreRegions.{socketName}`,
					2
				)
			end
			local rootCFrame = CFrame.new(preferredPOI.x, 0, preferredPOI.z)
				* CFrame.Angles(0, preferredPOI.yawRadians, 0)
			local worldSocket = rootCFrame * localSocket
			local preferredPoint = Vector2.new(worldSocket.Position.X, worldSocket.Position.Z)
			point = preferredPoint
			local _, socketYaw, _ = worldSocket:ToOrientation()
			yawRadians = socketYaw
			local distance = (preferredPoint - center).Magnitude
			if distance + radius > band.outerRadius - PLACEMENT.POI_EDGE_MARGIN_STUDS then
				error(
					`[MapManifestBuilder] Preferred ore socket for {definition.id} exceeds reveal level {definition.requiredLevel}`,
					2
				)
			end
			if overlapsPlacedOreRegion(preferredPoint, radius, result) then
				error(`[MapManifestBuilder] Preferred ore socket for {definition.id} overlaps another ore region`, 2)
			end
			if overlapsPOIForOre(preferredPoint, radius, pois, preferredPOI.instanceId) then
				error(`[MapManifestBuilder] Preferred ore socket for {definition.id} overlaps another POI`, 2)
			end
			if
				definition.requiredLevel > 1
				and intersectsRaidCorridor(preferredPoint, radius, center, raidDirections, 0)
			then
				error(`[MapManifestBuilder] Preferred ore socket for {definition.id} intrudes a raid corridor`, 2)
			end
		else
			local needsFallbackBasin = type(definition.preferredPOIId) == "string"
			local fallbackRadius =
				math.max(radius + PLACEMENT.ORE_FALLBACK_BASIN_PADDING_STUDS, MAP.FEATURES.FlatBasin.minimumRadiusStuds)
			for _ = 1, PLACEMENT.ORE_REGION_PLACEMENT_ATTEMPTS do
				local candidate = sampleAnnulus(random, center, minimumRadius, maximumRadius)
				local corridorRadius = if needsFallbackBasin then fallbackRadius else radius
				if
					not overlapsPlacedOreRegion(candidate, radius, result)
					and not overlapsPOIForOre(candidate, radius, pois, nil)
					and (definition.requiredLevel == 1 or not intersectsRaidCorridor(
						candidate,
						corridorRadius,
						center,
						raidDirections,
						0
					))
					and (not needsFallbackBasin or not overlapsFeature(candidate, fallbackRadius, features))
				then
					point = candidate
					yawRadians = random:NextNumber(0, math.pi * 2)
					if needsFallbackBasin then
						table.insert(features, {
							id = `OreFallback_{definition.id}`,
							kind = "FlatBasin",
							x = candidate.X,
							z = candidate.Y,
							radius = fallbackRadius,
							length = 0,
							width = 0,
							magnitude = 0,
							rimHeight = 0,
							yawRadians = yawRadians,
						})
					end
					break
				end
			end
		end
		if point == nil then
			error(`[MapManifestBuilder] Seed {worldSeed} could not place ore region {definition.id}`, 2)
		end
		table.insert(result, {
			id = definition.id,
			regionType = definition.regionType,
			requiredLevel = definition.requiredLevel,
			x = point.X,
			z = point.Y,
			yawRadians = yawRadians,
			size = definition.size,
			preferredPOIInstanceId = if preferredPOI then preferredPOI.instanceId else nil,
			preferredSocketName = if preferredPOI then definition.preferredSocketName else nil,
		})
	end
	return result
end

local function rounded(value: number): string
	return string.format("%.3f", value)
end

local function buildDigestParts(
	worldSeed: number,
	center: Vector2,
	raidDirections: { Vector2 },
	features: { TerrainFeature },
	pois: { POIManifestEntry },
	oreRegions: { OreRegionManifestEntry }
): { string }
	local parts = {
		`seed={worldSeed}`,
		`generation={MAP.GENERATION_VERSION}`,
		`assets={MAP.ASSET_SET_VERSION}`,
		`center={rounded(center.X)},{rounded(center.Y)}`,
	}
	for index, direction in raidDirections do
		table.insert(parts, `r:{index}:{rounded(direction.X)}:{rounded(direction.Y)}`)
	end
	for _, feature in features do
		table.insert(
			parts,
			`f:{feature.id}:{feature.kind}:{rounded(feature.x)}:{rounded(feature.z)}:{rounded(feature.radius)}:{rounded(
				feature.length
			)}:{rounded(feature.width)}:{rounded(feature.magnitude)}:{rounded(feature.rimHeight)}:{rounded(
				feature.yawRadians
			)}`
		)
	end
	for _, poi in pois do
		table.insert(
			parts,
			`p:{poi.instanceId}:{poi.poiId}:{poi.variantId}:{poi.assetName}:{poi.contentProfileId}:{poi.revealLevel}:{poi.localSeed}:{rounded(
				poi.x
			)}:{rounded(poi.z)}:{rounded(poi.yawRadians)}:{rounded(poi.footprintSize.X)}:{rounded(
				poi.footprintSize.Y
			)}:{rounded(poi.footprintRadius)}`
		)
	end
	for _, region in oreRegions do
		table.insert(
			parts,
			`o:{region.id}:{region.regionType}:{region.requiredLevel}:{rounded(region.x)}:{rounded(region.z)}:{rounded(
				region.yawRadians
			)}:{rounded(region.size.X)}:{rounded(region.size.Y)}:{rounded(region.size.Z)}:{region.preferredPOIInstanceId or ""}:{region.preferredSocketName or ""}`
		)
	end
	return parts
end

function MapManifestBuilder.Build(options: BuildOptions): WorldManifest
	local worldSeed = SeedUtil.NormalizeSeed(options.worldSeed)
	if #options.raidDirections ~= GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT then
		error(`[MapManifestBuilder] Expected {GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT} raid directions`, 2)
	end
	local features = buildTerrainFeatures(worldSeed, options.center, options.raidDirections)
	local provisionalManifest: any = {
		worldSeed = worldSeed,
		generationVersion = MAP.GENERATION_VERSION,
		assetSetVersion = MAP.ASSET_SET_VERSION,
		center = options.center,
		raidDirections = options.raidDirections,
		digest = "",
		terrainFeatures = features,
		pois = {},
		oreRegions = {},
	}
	local baseSampler = TerrainHeightmap.new(provisionalManifest, false)
	local pois =
		buildPOIs(worldSeed, options.center, options.assetsByPOIId, options.raidDirections, features, baseSampler)
	local oreRegions =
		buildOreRegions(worldSeed, options.center, options.raidDirections, pois, options.assetsByPOIId, features)
	local digest = SeedUtil.MakeDigest(
		buildDigestParts(worldSeed, options.center, options.raidDirections, features, pois, oreRegions)
	)
	for _, feature in features do
		table.freeze(feature)
	end
	for _, poi in pois do
		table.freeze(poi)
	end
	for _, oreRegion in oreRegions do
		table.freeze(oreRegion)
	end
	local raidDirections = table.clone(options.raidDirections)
	table.freeze(features)
	table.freeze(pois)
	table.freeze(oreRegions)
	table.freeze(raidDirections)
	return table.freeze({
		worldSeed = worldSeed,
		generationVersion = MAP.GENERATION_VERSION,
		assetSetVersion = MAP.ASSET_SET_VERSION,
		center = options.center,
		raidDirections = raidDirections,
		digest = digest,
		terrainFeatures = features,
		pois = pois,
		oreRegions = oreRegions,
	})
end

return table.freeze(MapManifestBuilder)

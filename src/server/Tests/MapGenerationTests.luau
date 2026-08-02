--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)
local CentralCampGrounding = require(script.Parent.Parent.Modules.CentralCampGrounding)
local MapGenerationValidator = require(script.Parent.Parent.Modules.MapGenerationValidator)
local MapManifestBuilder = require(script.Parent.Parent.Modules.MapManifestBuilder)
local POIAssetRegistry = require(script.Parent.Parent.Modules.POIAssetRegistry)
local POIContentValidator = require(script.Parent.Parent.Modules.POIContentValidator)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)

type WorldManifest = Types.WorldManifest
type Sampler = TerrainHeightmap.Sampler

export type RunOptions = {
	seedCount: number?,
}

export type TestReport = {
	seedsTested: number,
	uniqueDigests: number,
	terrainSamples: number,
	elapsedSeconds: number,
}

local MapGenerationTests = {}

local MAP = GameConfig.MAP_GENERATION
local CAMP: any = MAP.CENTRAL_CAMP
local TERRAIN = MAP.TERRAIN
local PLACEMENT = MAP.PLACEMENT
local POIS: any = GameConfig.POIS
local EPSILON = 1e-5

local function fail(message: string): never
	error(`[MapGenerationTests] {message}`, 3)
end

local function expect(condition: boolean, message: string)
	if not condition then
		fail(message)
	end
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function expectNear(actual: number, expected: number, tolerance: number, label: string)
	if not isFinite(actual) or math.abs(actual - expected) > tolerance then
		fail(`{label}: expected {expected}, got {actual}`)
	end
end

local function expectCFrameNear(actual: CFrame, expected: CFrame, tolerance: number, label: string)
	expectNear((actual.Position - expected.Position).Magnitude, 0, tolerance, `{label} position`)
	expectNear(actual.RightVector:Dot(expected.RightVector), 1, tolerance, `{label} right vector`)
	expectNear(actual.UpVector:Dot(expected.UpVector), 1, tolerance, `{label} up vector`)
	expectNear(actual.LookVector:Dot(expected.LookVector), 1, tolerance, `{label} look vector`)
end

local function expectFailure(label: string, callback: () -> (), expectedText: string)
	local failure: string? = nil
	local ok = xpcall(callback, function(message)
		failure = tostring(message)
	end)
	if ok then
		fail(`{label} did not fail`)
	end
	if failure == nil or string.find(failure, expectedText, 1, true) == nil then
		fail(`{label} failed for the wrong reason: {failure or "unknown"}`)
	end
end

local function validateCurves()
	local levelCount = #GameConfig.GENERATOR.LEVELS
	local revealStartRadius = GameConfig.MAP_REVEAL.START_DIAMETER_STUDS * 0.5
	local revealEndRadius = GameConfig.MAP_REVEAL.END_DIAMETER_STUDS * 0.5
	local previousPhysical = 0
	local previousReveal = 0
	for level = 1, levelCount do
		local progress = (level - 1) / (levelCount - 1)
		local physical = WorldGeometry.GetPhysicalShieldRadius(level)
		local reveal = WorldGeometry.GetRevealRadius(level)
		local expectedPhysical = GameConfig.PHYSICAL_SHIELD.START_RADIUS_STUDS
			* (GameConfig.PHYSICAL_SHIELD.END_RADIUS_STUDS / GameConfig.PHYSICAL_SHIELD.START_RADIUS_STUDS)
				^ progress
		local expectedReveal = revealStartRadius * (revealEndRadius / revealStartRadius) ^ progress
		local physicalOverride = GameConfig.PHYSICAL_SHIELD.INTERMEDIATE_LEVEL_OVERRIDES[level]
		local revealOverride = GameConfig.MAP_REVEAL.INTERMEDIATE_LEVEL_OVERRIDES[level]
		expectNear(physical, physicalOverride or expectedPhysical, EPSILON, `physical radius level {level}`)
		local expectedRaidCenter = physical
			+ GameConfig.RAIDS.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS
			+ GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS
			+ GameConfig.RAIDS.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS
		expectNear(
			WorldGeometry.GetRaidSpawnCenterDistance(level),
			expectedRaidCenter,
			EPSILON,
			`raid spawn center level {level}`
		)
		expectNear(
			WorldGeometry.GetRaidFurthestSpawnDistance(level),
			expectedRaidCenter + GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS,
			EPSILON,
			`furthest raid spawn level {level}`
		)
		expectNear(
			reveal,
			(revealOverride and revealOverride * 0.5) or expectedReveal,
			EPSILON,
			`reveal radius level {level}`
		)
		expect(physical > previousPhysical, `physical radius did not increase at level {level}`)
		expect(reveal > previousReveal, `reveal radius did not increase at level {level}`)
		local band = WorldGeometry.GetRevealBand(level)
		expectNear(band.innerRadius, if level == 1 then 0 else previousReveal, EPSILON, `reveal band inner {level}`)
		expectNear(band.outerRadius, reveal, EPSILON, `reveal band outer {level}`)
		previousPhysical = physical
		previousReveal = reveal
	end
	expectNear(previousPhysical, GameConfig.PHYSICAL_SHIELD.END_RADIUS_STUDS, EPSILON, "physical endpoint")
	expectNear(previousReveal * 2, GameConfig.MAP_REVEAL.END_DIAMETER_STUDS, EPSILON, "reveal endpoint")
end

local function validateCentralCampGroundingTransaction()
	local syntheticWorkspace = Instance.new("Folder")
	syntheticWorkspace.Name = "Workspace"
	local gameMap = Instance.new("Folder")
	gameMap.Name = "GameMap"
	gameMap.Parent = syntheticWorkspace
	local originalCFrames: { [BasePart]: CFrame } = {}
	local orderedParts: { BasePart } = {}

	for index, rawDefinition in CAMP.ROOTS do
		local definition: any = rawDefinition
		local parent = if definition.parent == "GameMap" then gameMap else syntheticWorkspace
		local root: Instance
		local part: BasePart
		if definition.expectedClass == "BasePart" then
			local createdPart = Instance.new("Part")
			root = createdPart
			part = createdPart
		elseif definition.expectedClass == "Model" then
			root = Instance.new("Model")
			local createdPart = Instance.new("Part")
			createdPart.Name = "Root"
			createdPart.Parent = root
			part = createdPart
		else
			root = Instance.new("Folder")
			local createdPart = Instance.new("Part")
			createdPart.Name = "Marker"
			createdPart.Parent = root
			part = createdPart
		end
		root.Name = definition.name
		root.Parent = parent
		part.Anchored = true
		part.Size = Vector3.new(1, 1, 1)
		part.CFrame = CFrame.new(index * 2, CAMP.AUTHORED_GROUND_Y + index * 0.25, -index)
			* CFrame.Angles(index * 0.01, index * 0.02, -index * 0.015)
		originalCFrames[part] = part.CFrame
		table.insert(orderedParts, part)
	end

	local firstPart = orderedParts[1]
	local lastPart = orderedParts[#orderedParts]
	local originalRelative = firstPart.CFrame:ToObjectSpace(lastPart.CFrame)
	local transaction = CentralCampGrounding.Prepare(gameMap, Vector2.zero, TERRAIN.BASE_SURFACE_Y, syntheticWorkspace)
	local expectedOffset = TERRAIN.BASE_SURFACE_Y - CAMP.AUTHORED_GROUND_Y
	expectNear(transaction:GetVerticalOffset(), expectedOffset, EPSILON, "central camp vertical offset")
	transaction:Apply()
	for part, originalCFrame in originalCFrames do
		expectCFrameNear(
			part.CFrame,
			CFrame.new(0, expectedOffset, 0) * originalCFrame,
			EPSILON,
			`grounded {part:GetFullName()}`
		)
	end
	expectCFrameNear(
		firstPart.CFrame:ToObjectSpace(lastPart.CFrame),
		originalRelative,
		EPSILON,
		"central camp relative layout"
	)
	transaction:Rollback()
	for part, originalCFrame in originalCFrames do
		expectCFrameNear(part.CFrame, originalCFrame, EPSILON, `rolled back {part:GetFullName()}`)
	end
	syntheticWorkspace:Destroy()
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

local function intrudesCorridor(
	point: Vector2,
	radius: number,
	center: Vector2,
	directions: { Vector2 },
	clearance: number
): boolean
	local halfWidth = PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5 + clearance
	local length = PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS + PLACEMENT.RAID_CORRIDOR_END_BLEND_STUDS
	for _, rawDirection in directions do
		local direction = rawDirection.Unit
		if distanceToSegment(point, center, center + direction * length) < halfWidth + radius then
			return true
		end
	end
	return false
end

local function getAssetMetadataByName(registry: POIAssetRegistry.Registry): { [string]: Types.POIAssetMetadata }
	local result: { [string]: Types.POIAssetMetadata } = {}
	for _, assets in registry.assetsByPOIId do
		for _, asset in assets do
			result[asset.assetName] = asset
		end
	end
	return result
end

local function getMaximumRequiredContentRadius(revealLevel: number): number
	local outsideTravelStuds = GameConfig.OXYGEN.MAX
		/ (GameConfig.OXYGEN.DRAIN_PER_SECOND * GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER)
		* GameConfig.SPRINT.SPRINT_SPEED
		* 0.5
		* (1 - PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO)
	return WorldGeometry.GetPhysicalShieldRadius(revealLevel) + outsideTravelStuds
end

local function validatePOIs(manifest: WorldManifest, registry: POIAssetRegistry.Registry, baseSampler: Sampler)
	expect(#manifest.pois == POIS.MAX_TOTAL, `seed {manifest.worldSeed} produced {#manifest.pois} POIs`)
	local metadataByName = getAssetMetadataByName(registry)
	local counts: { [string]: number } = {}
	for index, poi in manifest.pois do
		counts[poi.poiId] = (counts[poi.poiId] or 0) + 1
		local definition = POIS.DEFINITIONS[poi.poiId]
		local metadata = metadataByName[poi.assetName]
		expect(metadata ~= nil, `seed {manifest.worldSeed} POI {poi.instanceId} has no asset metadata`)
		local band = WorldGeometry.GetRevealBand(poi.revealLevel)
		local distance = (Vector2.new(poi.x, poi.z) - manifest.center).Magnitude
		expect(
			distance + poi.footprintRadius <= band.outerRadius - PLACEMENT.POI_EDGE_MARGIN_STUDS + EPSILON,
			`seed {manifest.worldSeed} POI {poi.instanceId} exceeds its reveal edge`
		)
		expect(
			distance - poi.footprintRadius
				>= math.max(band.innerRadius, PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS)
					+ PLACEMENT.POI_EDGE_MARGIN_STUDS
					- EPSILON,
			`seed {manifest.worldSeed} POI {poi.instanceId} crosses its inner reserve`
		)
		expect(
			distance + poi.footprintRadius <= getMaximumRequiredContentRadius(poi.revealLevel) + EPSILON,
			`seed {manifest.worldSeed} POI {poi.instanceId} exceeds its oxygen budget`
		)
		expect(
			not intrudesCorridor(
				Vector2.new(poi.x, poi.z),
				poi.footprintRadius,
				manifest.center,
				manifest.raidDirections,
				TERRAIN.POI_PAD_BLEND_STUDS
			),
			`seed {manifest.worldSeed} POI {poi.instanceId} intrudes a raid corridor`
		)
		local slope = baseSampler:GetSlopeDegrees(poi.x, poi.z)
		expect(
			isFinite(slope) and slope <= definition.maximumSlopeDegrees + EPSILON,
			`seed {manifest.worldSeed} POI {poi.instanceId} has slope {slope}`
		)
		for priorIndex = 1, index - 1 do
			local prior = manifest.pois[priorIndex]
			local priorDefinition = POIS.DEFINITIONS[prior.poiId]
			local requiredSpacing = math.max(
				PLACEMENT.DEFAULT_MINIMUM_SPACING_STUDS,
				definition.minimumSpacingStuds,
				priorDefinition.minimumSpacingStuds,
				poi.footprintRadius + prior.footprintRadius + 2 * TERRAIN.POI_PAD_BLEND_STUDS
			)
			local separation = (Vector2.new(poi.x, poi.z) - Vector2.new(prior.x, prior.z)).Magnitude
			expect(
				separation >= requiredSpacing - EPSILON,
				`seed {manifest.worldSeed} POIs {poi.instanceId}/{prior.instanceId} overlap spacing`
			)
		end
	end
	for _, poiId in POIS.ORDER do
		local definition = POIS.DEFINITIONS[poiId]
		if definition.enabled then
			local count = counts[poiId] or 0
			expect(
				count >= definition.minCount and count <= definition.maxCount,
				`seed {manifest.worldSeed} POI count for {poiId} is {count}`
			)
		end
	end
end

local function getRegionRadius(size: Vector3): number
	return Vector2.new(size.X, size.Z).Magnitude * 0.5
end

local function validateOreRegions(manifest: WorldManifest, registry: POIAssetRegistry.Registry)
	expect(#manifest.oreRegions == #MAP.ORE_REGIONS, `seed {manifest.worldSeed} ore-region count changed`)
	local metadataByName = getAssetMetadataByName(registry)
	local seen: { [string]: boolean } = {}
	for index, region in manifest.oreRegions do
		expect(not seen[region.id], `seed {manifest.worldSeed} duplicate ore region {region.id}`)
		seen[region.id] = true
		local radius = getRegionRadius(region.size)
		local distance = (Vector2.new(region.x, region.z) - manifest.center).Magnitude
		local band = WorldGeometry.GetRevealBand(region.requiredLevel)
		expect(
			distance + radius <= band.outerRadius - PLACEMENT.POI_EDGE_MARGIN_STUDS + EPSILON,
			`seed {manifest.worldSeed} ore region {region.id} exceeds reveal edge`
		)
		for priorIndex = 1, index - 1 do
			local prior = manifest.oreRegions[priorIndex]
			local gap = (Vector2.new(region.x, region.z) - Vector2.new(prior.x, prior.z)).Magnitude
				- radius
				- getRegionRadius(prior.size)
			expect(
				gap >= PLACEMENT.ORE_REGION_CLEARANCE_STUDS - EPSILON,
				`seed {manifest.worldSeed} ore regions {region.id}/{prior.id} overlap by {-gap}`
			)
		end
		if region.preferredPOIInstanceId == nil then
			for _, poi in manifest.pois do
				local gap = (Vector2.new(region.x, region.z) - Vector2.new(poi.x, poi.z)).Magnitude
					- radius
					- poi.footprintRadius
				expect(
					gap >= TERRAIN.POI_PAD_BLEND_STUDS - EPSILON,
					`seed {manifest.worldSeed} ore region {region.id} overlaps POI {poi.instanceId}`
				)
			end
			if region.requiredLevel > 1 then
				expect(
					not intrudesCorridor(
						Vector2.new(region.x, region.z),
						radius,
						manifest.center,
						manifest.raidDirections,
						0
					),
					`seed {manifest.worldSeed} ore region {region.id} intrudes a raid corridor`
				)
			end
		else
			local matchedPOI: Types.POIManifestEntry? = nil
			for _, poi in manifest.pois do
				if poi.instanceId == region.preferredPOIInstanceId then
					matchedPOI = poi
					break
				end
			end
			expect(matchedPOI ~= nil, `seed {manifest.worldSeed} preferred ore POI is missing`)
			expect(region.preferredSocketName ~= nil, `seed {manifest.worldSeed} preferred ore socket is missing`)
			local poi = matchedPOI :: Types.POIManifestEntry
			local metadata = metadataByName[poi.assetName]
			expect(metadata ~= nil, `seed {manifest.worldSeed} preferred ore asset metadata is missing`)
			local socketName = region.preferredSocketName :: string
			local localSocket = metadata.socketLocalCFramesByFolder.OreRegions[socketName]
			expect(localSocket ~= nil, `seed {manifest.worldSeed} preferred ore socket metadata is missing`)
			local expectedCFrame = CFrame.new(poi.x, 0, poi.z) * CFrame.Angles(0, poi.yawRadians, 0) * localSocket
			local _, expectedYaw, _ = expectedCFrame:ToOrientation()
			expectNear(region.x, expectedCFrame.Position.X, EPSILON, `seed {manifest.worldSeed} preferred ore x`)
			expectNear(region.z, expectedCFrame.Position.Z, EPSILON, `seed {manifest.worldSeed} preferred ore z`)
			local yawDelta =
				math.atan2(math.sin(region.yawRadians - expectedYaw), math.cos(region.yawRadians - expectedYaw))
			expect(math.abs(yawDelta) <= EPSILON, `seed {manifest.worldSeed} preferred ore orientation changed`)
		end
	end
end

local function validateTerrainSamples(manifest: WorldManifest, sampler: Sampler): number
	local sampleCount = MAP.TESTS.RANDOM_TERRAIN_SAMPLES_PER_SEED
	local validatedSamples = 0
	local random = SeedUtil.NewRandom(manifest.worldSeed, "Tests:TerrainSamples")
	local playableRadius = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS)
	local minimumRadius = TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.VOXEL_RESOLUTION_STUDS
	local maximumRadius = playableRadius - TERRAIN.VOXEL_RESOLUTION_STUDS
	for sampleIndex = 1, sampleCount do
		local radius = math.sqrt(random:NextNumber(minimumRadius ^ 2, maximumRadius ^ 2))
		local angle = random:NextNumber(0, math.pi * 2)
		local point = manifest.center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
		local height = sampler:GetSurfaceHeight(point.X, point.Y)
		expect(
			height ~= nil and isFinite(height) and height >= TERRAIN.MIN_SURFACE_Y and height <= TERRAIN.MAX_SURFACE_Y,
			`seed {manifest.worldSeed} invalid Terrain height at sample {sampleIndex}`
		)
		local slope = sampler:GetSlopeDegrees(point.X, point.Y, TERRAIN.VOXEL_RESOLUTION_STUDS)
		expect(
			isFinite(slope) and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + EPSILON,
			`seed {manifest.worldSeed} Terrain slope {slope} exceeds limit at ({point.X}, {point.Y})`
		)
		validatedSamples += 1
	end
	local plateauRadii = {
		0,
		TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS * 0.5,
		TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS - 2 * TERRAIN.VOXEL_RESOLUTION_STUDS,
	}
	for _, radius in plateauRadii do
		local angleCount = if radius == 0 then 1 else 8
		for angleIndex = 1, angleCount do
			local angle = (angleIndex - 1) / angleCount * math.pi * 2
			local point = manifest.center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
			local height = sampler:GetSurfaceHeight(point.X, point.Y)
			expectNear(
				height or math.huge,
				TERRAIN.BASE_SURFACE_Y,
				EPSILON,
				`seed {manifest.worldSeed} camp plateau height`
			)
			expectNear(
				sampler:GetSlopeDegrees(point.X, point.Y, TERRAIN.VOXEL_RESOLUTION_STUDS),
				0,
				EPSILON,
				`seed {manifest.worldSeed} camp plateau slope`
			)
			validatedSamples += 1
		end
	end
	for blendStep = 1, 3 do
		local radius = TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.CENTRAL_BLEND_WIDTH_STUDS * blendStep / 4
		for angleIndex = 1, 8 do
			local angle = (angleIndex - 1) / 8 * math.pi * 2
			local point = manifest.center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
			local height = sampler:GetSurfaceHeight(point.X, point.Y)
			expect(
				height ~= nil and isFinite(height :: number),
				`seed {manifest.worldSeed} camp blend has no Terrain surface`
			)
			local slope = sampler:GetSlopeDegrees(point.X, point.Y, TERRAIN.VOXEL_RESOLUTION_STUDS)
			expect(
				isFinite(slope) and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + EPSILON,
				`seed {manifest.worldSeed} camp blend slope {slope} exceeds limit`
			)
			validatedSamples += 1
		end
	end
	local outsideRadius = playableRadius + TERRAIN.BACKING_MARGIN_STUDS + TERRAIN.VOXEL_RESOLUTION_STUDS
	expect(
		sampler:GetSurfaceHeight(manifest.center.X + outsideRadius, manifest.center.Y) == nil,
		`seed {manifest.worldSeed} generated Terrain outside the backing radius`
	)
	return validatedSamples
end

local function compareRepeat(first: WorldManifest, second: WorldManifest)
	expect(first.digest == second.digest, `seed {first.worldSeed} repeat digest changed`)
	expect(#first.terrainFeatures == #second.terrainFeatures, `seed {first.worldSeed} repeat feature count changed`)
	expect(#first.pois == #second.pois, `seed {first.worldSeed} repeat POI count changed`)
	expect(#first.oreRegions == #second.oreRegions, `seed {first.worldSeed} repeat ore count changed`)
	for index, firstPOI in first.pois do
		local secondPOI = second.pois[index]
		expect(
			firstPOI.instanceId == secondPOI.instanceId
				and firstPOI.assetName == secondPOI.assetName
				and firstPOI.x == secondPOI.x
				and firstPOI.z == secondPOI.z
				and firstPOI.yawRadians == secondPOI.yawRadians,
			`seed {first.worldSeed} repeat POI transform changed`
		)
	end
end

local function buildSeeds(seedCount: number): ({ number }, { [number]: boolean })
	local seeds: { number } = {}
	local seen: { [number]: boolean } = {}
	local representative: { [number]: boolean } = {}
	for _, rawSeed in MAP.TESTS.REPRESENTATIVE_SEEDS do
		local seed = SeedUtil.NormalizeSeed(rawSeed)
		representative[seed] = true
		if not seen[seed] and #seeds < seedCount then
			seen[seed] = true
			table.insert(seeds, seed)
		end
	end
	local candidate = 1
	while #seeds < seedCount do
		local seed = SeedUtil.NormalizeSeed(candidate)
		if not seen[seed] then
			seen[seed] = true
			table.insert(seeds, seed)
		end
		candidate += 1
	end
	return seeds, representative
end

local function cloneManifestWithPOIs(manifest: WorldManifest, pois: { any }): any
	return {
		worldSeed = manifest.worldSeed,
		generationVersion = manifest.generationVersion,
		assetSetVersion = manifest.assetSetVersion,
		center = manifest.center,
		raidDirections = manifest.raidDirections,
		digest = manifest.digest,
		terrainFeatures = manifest.terrainFeatures,
		pois = pois,
		oreRegions = manifest.oreRegions,
	}
end

local function validateFailureCases(
	manifest: WorldManifest,
	registry: POIAssetRegistry.Registry,
	center: Vector2,
	directions: { Vector2 }
)
	local missingAssets: any = table.clone(registry.assetsByPOIId)
	missingAssets[POIS.ORDER[1]] = {}
	expectFailure("missing POI asset", function()
		MapManifestBuilder.Build({
			worldSeed = manifest.worldSeed,
			center = center,
			assetsByPOIId = missingAssets,
			raidDirections = directions,
		})
	end, "has no validated variants")

	expectFailure("invalid POI count", function()
		POIContentValidator.ValidateManifest(cloneManifestWithPOIs(manifest, {}))
	end, "astronauts")

	local invalidPOI: any = table.clone(manifest.pois[1] :: any)
	invalidPOI.contentProfileId = "MissingContentProfile"
	local invalidPOIs: { any } = table.clone(manifest.pois :: any)
	invalidPOIs[1] = invalidPOI
	expectFailure("invalid content ID", function()
		POIContentValidator.ValidateManifest(cloneManifestWithPOIs(manifest, invalidPOIs))
	end, "unknown profile")

	local badRegistry: any = {
		assetsByPOIId = {},
		templatesByAssetName = registry.templatesByAssetName,
	}
	for poiId, variants in registry.assetsByPOIId do
		local clonedVariants: { any } = {}
		for _, metadata in variants do
			local cloned: any = table.clone(metadata :: any)
			cloned.socketNamesByFolder = table.clone(metadata.socketNamesByFolder)
			if poiId == POIS.ORDER[1] then
				cloned.socketNamesByFolder.EnemySpawns = {}
			end
			table.insert(clonedVariants, cloned)
		end
		badRegistry.assetsByPOIId[poiId] = clonedVariants
	end
	expectFailure("insufficient POI sockets", function()
		POIContentValidator.ValidateRegistry(badRegistry)
	end, "missing socket")

	local firstPOIId = POIS.ORDER[1]
	local firstAsset = registry.assetsByPOIId[firstPOIId][1]
	local template = registry.templatesByAssetName[firstAsset.assetName]
	expect(template ~= nil, "valid POI template is missing from the registry")
	local function expectInvalidTemplate(label: string, mutate: (Model) -> (), expectedText: string)
		local clone = (template :: Model):Clone()
		mutate(clone)
		expectFailure(label, function()
			POIAssetRegistry.ValidateTemplate(firstPOIId, clone)
		end, expectedText)
		clone:Destroy()
	end
	expectInvalidTemplate("invalid POI model name", function(clone)
		clone.Name ..= "_Copy"
	end, "must be named")
	expectInvalidTemplate("invalid POI variant ID", function(clone)
		clone:SetAttribute("VariantId", "Bad Variant")
	end, "may contain only")
	expectInvalidTemplate("offset POI footprint", function(clone)
		local footprint = clone:FindFirstChild(MAP.ASSETS.FOOTPRINT_NAME) :: BasePart
		footprint.CFrame += Vector3.new(MAP.ASSETS.POSITION_TOLERANCE_STUDS * 2, 0, 0)
	end, "centered horizontally")
	expectInvalidTemplate("out-of-bounds POI socket", function(clone)
		local root = clone:FindFirstChild(MAP.ASSETS.PLACEMENT_ROOT_NAME) :: BasePart
		local sockets = clone:FindFirstChild(MAP.ASSETS.SOCKETS_FOLDER_NAME) :: Folder
		local entrances = sockets:FindFirstChild("Entrances") :: Folder
		local entrance = entrances:GetChildren()[1] :: BasePart
		entrance.CFrame = root.CFrame * CFrame.new(firstAsset.footprintRadius + TERRAIN.POI_PAD_BLEND_STUDS + 1, 0, 0)
	end, "outside")
end

function MapGenerationTests.Run(options: RunOptions?): TestReport
	local startedAt = os.clock()
	local seedCount = if options and options.seedCount then options.seedCount else MAP.TESTS.SEED_SWEEP_COUNT
	if not isFinite(seedCount) or seedCount < MAP.TESTS.SEED_SWEEP_COUNT or seedCount % 1 ~= 0 then
		fail(`seedCount must be an integer at least {MAP.TESTS.SEED_SWEEP_COUNT}`)
	end

	MapGenerationValidator.ValidateConfig()
	validateCurves()
	validateCentralCampGroundingTransaction()
	local gameMap = Workspace:FindFirstChild("GameMap")
	expect(gameMap ~= nil, "Workspace.GameMap is missing")
	local context = MapGenerationValidator.ResolveWorld(gameMap :: Instance)
	local registry = POIAssetRegistry.Build()
	POIContentValidator.ValidateRegistry(registry)

	local terrainCellsBefore = Workspace.Terrain:CountCells()
	local generatedBefore = (gameMap :: Instance):FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	local markerCountsBefore: { [string]: number } = {}
	for _, folderName in { "OreRegions", "AstronautSpawns", "ConsumableSpawns" } do
		local folder = (gameMap :: Instance):FindFirstChild(folderName)
		markerCountsBefore[folderName] = if folder then #folder:GetChildren() else -1
	end

	local seeds, representativeSeeds = buildSeeds(seedCount)
	local digests: { [string]: boolean } = {}
	local terrainSamples = 0
	local firstFeatureSignature: string? = nil
	local firstPOISignature: string? = nil
	local terrainVaried = false
	local poiVaried = false
	local firstManifest: WorldManifest? = nil
	for _, seed in seeds do
		local manifest = MapManifestBuilder.Build({
			worldSeed = seed,
			center = context.center,
			assetsByPOIId = registry.assetsByPOIId,
			raidDirections = context.raidDirections,
		})
		local repeatManifest = MapManifestBuilder.Build({
			worldSeed = seed,
			center = context.center,
			assetsByPOIId = registry.assetsByPOIId,
			raidDirections = context.raidDirections,
		})
		POIContentValidator.ValidateManifest(manifest)
		compareRepeat(manifest, repeatManifest)
		expect(table.isfrozen(manifest), `seed {seed} manifest is mutable`)
		expect(table.isfrozen(manifest.pois), `seed {seed} POI array is mutable`)
		expect(table.isfrozen(manifest.terrainFeatures), `seed {seed} feature array is mutable`)
		expect(not digests[manifest.digest], `seed {seed} collided on digest {manifest.digest}`)
		digests[manifest.digest] = true

		local baseSampler = TerrainHeightmap.new(manifest, false)
		local sampler = TerrainHeightmap.new(manifest, true)
		validatePOIs(manifest, registry, baseSampler)
		validateOreRegions(manifest, registry)
		terrainSamples += validateTerrainSamples(manifest, sampler)
		if representativeSeeds[seed] then
			MapGenerationValidator.ValidateSampler(
				manifest,
				registry,
				baseSampler,
				sampler,
				MAP.TESTS.REPRESENTATIVE_GRID_STEP_STUDS
			)
		end

		local firstFeature = manifest.terrainFeatures[1]
		local featureSignature = if firstFeature
			then `{firstFeature.kind}:{firstFeature.x}:{firstFeature.z}:{firstFeature.magnitude}`
			else "none"
		local firstPOI = manifest.pois[1]
		local poiSignature = `{firstPOI.assetName}:{firstPOI.x}:{firstPOI.z}:{firstPOI.yawRadians}`
		if firstFeatureSignature == nil then
			firstFeatureSignature = featureSignature
			firstPOISignature = poiSignature
		else
			terrainVaried = terrainVaried or firstFeatureSignature ~= featureSignature
			poiVaried = poiVaried or firstPOISignature ~= poiSignature
		end
		firstManifest = firstManifest or manifest
	end
	expect(terrainVaried, "terrain features did not vary across seeds")
	expect(poiVaried, "POI transforms did not vary across seeds")
	expect(firstManifest ~= nil, "seed sweep produced no manifests")
	validateFailureCases(firstManifest :: WorldManifest, registry, context.center, context.raidDirections)

	expect(Workspace.Terrain:CountCells() == terrainCellsBefore, "pure tests mutated Terrain")
	expect(
		(gameMap :: Instance):FindFirstChild(MAP.RUNTIME_FOLDER_NAME) == generatedBefore,
		"pure tests replaced Workspace.GameMap.Generated"
	)
	for folderName, count in markerCountsBefore do
		local folder = (gameMap :: Instance):FindFirstChild(folderName)
		expect(folder ~= nil and #folder:GetChildren() == count, `pure tests mutated {folderName}`)
	end

	local uniqueDigests = 0
	for _ in digests do
		uniqueDigests += 1
	end
	local report = table.freeze({
		seedsTested = #seeds,
		uniqueDigests = uniqueDigests,
		terrainSamples = terrainSamples,
		elapsedSeconds = os.clock() - startedAt,
	})
	print(
		`[MapGenerationTests] Passed {report.seedsTested} seeds, {report.uniqueDigests} unique digests, {report.terrainSamples} terrain samples in {string.format(
			"%.2f",
			report.elapsedSeconds
		)}s`
	)
	return report
end

return table.freeze(MapGenerationTests)

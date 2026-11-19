--!strict

-- Crashed Probe placement (docs/specs/exploration-content.md, phase 1). The Probe is the one POI
-- that no formation hosts (POICatalog placementRule "CampRing"). WorldManifestBuilderV3 places it
-- once the deposits are fixed and before decor and buried supplies, on a seeded lattice over the
-- level-1 ring 80-110 studs from the generator, in a spot the formations, raid corridors, raid
-- landings, other sites and deposits leave clear. Decor and supplies then keep clear of it like
-- any site. Level 1's starter rock core is pinned first and passed in as decor, so the Probe can
-- never take it. It sits on natural ground (no graded pad, POIManifestEntry.gradesTerrain =
-- false), so no height changes.
-- MapGenerationValidator re-checks the hard rules with CheckGeometry.
-- Numbers: CrashedProbeConfig.PLACEMENT.
--
-- Everything here works on plain numbers and injected terrain callbacks, so the offline tests run
-- the real rules without a heightmap.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CrashedProbeConfig = require(ReplicatedStorage.Shared.Config.CrashedProbeConfig)
local OutcropFootprints = require(ReplicatedStorage.Shared.Config.OutcropFootprints)
local FormationGeometry = require(ReplicatedStorage.Shared.Modules.FormationGeometry)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)

export type Circle = { x: number, z: number, radius: number, kind: string }
export type Segment = { ax: number, az: number, bx: number, bz: number, kind: string }
export type Route = Types.RaidRoute
export type Site = {
	x: number,
	z: number,
	yawRadians: number,
	footprintSize: Vector2,
	footprintRadius: number,
}
-- What the Probe must keep clear of. Build it with BuildContext.
export type Context = {
	worldSeed: number,
	center: Vector2,
	footprintSize: Vector2,
	footprintRadius: number,
	-- The loot socket's horizontal distance from the site centre (the walk to the cache).
	lootOffsetStuds: number,
	-- Local offsets of the site's sockets (slope and entrance checks).
	socketOffsets: { { x: number, y: number, z: number, folder: string } },
	routes: { Route },
	-- Kept beyond the validator's corridor rule, a preference (none when validating).
	routeMarginStuds: number,
	-- Footprint circle must not reach into any circle: distance >= radius + footprintRadius.
	circles: { Circle },
	-- Footprint circle must stay `clearance` (plus `margin`, a preference) from each segment.
	segments: { { segment: Segment, clearance: number, margin: number } },
	-- Formations whose decor habitat a POI may not blanket (MapGenerationValidator rule).
	habitatFormations: { any },
}
-- Terrain the surface checks read. The Probe grades nothing, so "final" is the finished ground.
export type Surface = {
	-- No POI pads and no terrain stamps: the validator's base sampler.
	baseSlope: (x: number, z: number) -> number,
	baseHeight: (x: number, z: number) -> number?,
	finalHeight: (x: number, z: number) -> number?,
	finalSlope: (x: number, z: number) -> number,
	-- Visits the terrain-writer lattice around the footprint (TerrainHeightmap's apron sweep).
	visitApron: (site: Site, visitor: (x: number, z: number) -> boolean) -> boolean,
	-- Optional cheap gate before any terrain is sampled, and the last word on a site that passed
	-- every other rule (the builder proves the deposit allocation is unchanged with the site in
	-- place; see NewSiteConfirmer). False from either refuses the site as "Allocation".
	admit: ((site: Site) -> boolean)?,
	confirm: ((site: Site) -> boolean)?,
}
-- The builder's gate for sites inside an unused resource socket's clearance (NewSiteConfirmer).
export type SiteConfirmer = {
	admit: (site: Site) -> boolean,
	confirm: (site: Site) -> boolean,
	-- Allocation runs so far.
	getChecks: () -> number,
}
-- How the builder fits the starter rock core and the camp-ring sites together (PlanStarterCore).
export type StarterCorePlan = "Natural" | "CoreFirst" | "ProbeFirst" | "Repair"
export type Report = {
	candidates: number,
	surfaceChecks: number,
	rejections: { [string]: number },
	reason: string?,
	-- The site was found only once the preferences (SOFT_RULES) were dropped.
	relaxed: boolean,
}
-- `forValidation`: the validator's re-check of a finished manifest. It keeps the hard rules with
-- no extra margins and leaves out what the generic validator already checks exactly (decor) and
-- the placement preferences (the lesson walk, whose nearest Coal can differ by party size).
export type ContextOptions = { forValidation: boolean? }
export type ManifestInputs = {
	worldSeed: number,
	center: Vector2,
	raidDirections: { Vector2 },
	routes: { Route },
	formations: { any },
	pois: { any },
	resources: { any },
	protectedSockets: { any },
	outcrops: { any },
	decorationClusters: { any },
}

local PLACEMENT = CrashedProbeConfig.PLACEMENT
local MAP = GameConfig.MAP_GENERATION
local TERRAIN = MAP.TERRAIN
local DECOR = MAP.DECOR
local RESOURCES = MAP.RESOURCES
local RAIDS = GameConfig.RAIDS
local LEVEL_COUNT = #GameConfig.GENERATOR.LEVELS
local EPSILON = 1e-6

local CrashedProbePlacement = {}

-- Placement preferences, not world rules: the lesson walk, clearance from unused resource sockets
-- and the extra margins from corridors and raid landings. Find drops them only when no lattice
-- site passes with them. A relaxed site near a resource socket still needs Surface.confirm.
local SOFT_RULES = { LessonPath = true, ResourceSocket = true }
CrashedProbePlacement.SOFT_RULES = table.freeze(SOFT_RULES)

local function distance(ax: number, az: number, bx: number, bz: number): number
	local dx, dz = ax - bx, az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function segmentDistance(x: number, z: number, ax: number, az: number, bx: number, bz: number): number
	local dx, dz = bx - ax, bz - az
	local lengthSquared = dx * dx + dz * dz
	local t = if lengthSquared <= EPSILON then 0 else math.clamp(((x - ax) * dx + (z - az) * dz) / lengthSquared, 0, 1)
	return distance(x, z, ax + dx * t, az + dz * t)
end

-- Distance to the nearest raid corridor centreline (MapGenerationValidator.distanceToRaidRoutes).
function CrashedProbePlacement.GetRouteDistance(routes: { Route }, x: number, z: number): (number, Route?)
	local best, bestRoute = math.huge, nil
	for _, route in routes do
		for index = 2, #route.points do
			local a, b = route.points[index - 1], route.points[index]
			local d = segmentDistance(x, z, a.x, a.z, b.x, b.z)
			if d < best then
				best, bestRoute = d, route
			end
		end
	end
	return best, bestRoute
end

-- The ring the centre may use: the configured 80-110 studs, narrowed so the footprint stays inside
-- the level-1 reveal boundary and outside First Contact's deployment ring.
function CrashedProbePlacement.GetDistanceBand(footprintRadius: number): (number, number)
	local revealRadius = WorldGeometry.GetRevealRadius(PLACEMENT.REVEAL_LEVEL)
	local firstContact = RAIDS.FIRST_CONTACT.COMBAT.SPAWN_MAX_DISTANCE_STUDS
	local minimum = math.max(
		PLACEMENT.MINIMUM_DISTANCE_STUDS,
		firstContact + PLACEMENT.FIRST_CONTACT_MARGIN_STUDS + footprintRadius
	)
	local maximum = math.min(
		PLACEMENT.MAXIMUM_DISTANCE_STUDS,
		revealRadius - PLACEMENT.REVEAL_BOUNDARY_MARGIN_STUDS - footprintRadius
	)
	return minimum, maximum
end

-- Seconds of air a base-tank player spends walking from the air's edge to the cache and back.
function CrashedProbePlacement.GetRoundTripAirSeconds(centreDistance: number, lootOffsetStuds: number): number
	local outside = math.max(0, centreDistance + lootOffsetStuds - WorldGeometry.GetPhysicalShieldRadius(1))
	return 2 * outside / GameConfig.SPRINT.WALK_SPEED * GameConfig.OXYGEN.DRAIN_PER_SECOND
end

function CrashedProbePlacement.GetAirBudgetSeconds(): number
	return GameConfig.OXYGEN.MAX * (1 - PLACEMENT.BASE_TANK_RESERVE_RATIO)
end

-- The cache side (local -Z) faces camp, turned by a seeded jitter.
function CrashedProbePlacement.GetYaw(worldSeed: number, center: Vector2, x: number, z: number): number
	local random = SeedUtil.NewRandom(worldSeed, `{PLACEMENT.SEED_NAMESPACE}:Yaw`)
	local jitter = math.rad(PLACEMENT.YAW_JITTER_DEGREES)
	return math.atan2(-(center.X - x), -(center.Y - z)) + random:NextNumber(-jitter, jitter)
end

-- Every lattice point of the ring, in an order seeded by the world seed.
function CrashedProbePlacement.GetCandidates(
	worldSeed: number,
	center: Vector2,
	footprintRadius: number
): { { x: number, z: number, radius: number } }
	local minimum, maximum = CrashedProbePlacement.GetDistanceBand(footprintRadius)
	local result: { { x: number, z: number, radius: number } } = {}
	if maximum < minimum then
		return result
	end
	local random = SeedUtil.NewRandom(worldSeed, PLACEMENT.SEED_NAMESPACE)
	local angleOffset = random:NextNumber(0, math.pi * 2)
	-- The first and last rings sit just inside the band: MapGenerationValidator re-measures the
	-- site with single-precision Vector2s, which can read a centre exactly on the edge as past it.
	local inset = math.min(PLACEMENT.RING_EDGE_INSET_STUDS, (maximum - minimum) * 0.5)
	for ring = 0, PLACEMENT.RADIAL_STEPS - 1 do
		local radius = if PLACEMENT.RADIAL_STEPS == 1
			then (minimum + maximum) * 0.5
			else minimum + (maximum - minimum) * ring / (PLACEMENT.RADIAL_STEPS - 1)
		radius = math.clamp(radius, minimum + inset, maximum - inset)
		for step = 0, PLACEMENT.ANGLE_STEPS - 1 do
			local angle = angleOffset + step * math.pi * 2 / PLACEMENT.ANGLE_STEPS
			table.insert(result, {
				x = center.X + math.cos(angle) * radius,
				z = center.Y + math.sin(angle) * radius,
				radius = radius,
			})
		end
	end
	for index = #result, 2, -1 do
		local swap = random:NextInteger(1, index)
		result[index], result[swap] = result[swap], result[index]
	end
	return result
end

local function formationHasPhysicalDecor(formation: any): boolean
	local definition = MAP.FORMATIONS.ARCHETYPES[formation.archetype]
	if definition == nil then
		return false
	end
	for _, familyId in definition.decorFamilies do
		local familyDefinition = DECOR.FAMILIES[familyId]
		if familyDefinition.primitivePartBudget > 0 and type(familyDefinition.terrainStamp) ~= "table" then
			return true
		end
	end
	return false
end

-- A decoration's footprint radius, as MapGenerationValidator reads it: its rock category's
-- radius, a terrain stamp's blended radius, or the family's largest footprint otherwise.
local function getDecorRadius(cluster: any, placement: any): (number, boolean)
	local familyDefinition = DECOR.FAMILIES[cluster.assetFamily]
	local terrainStamp = if familyDefinition ~= nil then familyDefinition.terrainStamp else nil
	if type(terrainStamp) == "table" then
		local templateName = familyDefinition.templateNames[placement.variantIndex]
		local profile = terrainStamp.profilesByTemplate[templateName]
		if type(profile) == "table" then
			return profile.radiusStuds * placement.scale * (1 + profile.rimBlendRatio), true
		end
	end
	if placement.rockCategory ~= nil and DECOR.ROCK_ASSETS.CATEGORIES[placement.rockCategory] ~= nil then
		return DECOR.ROCK_ASSETS.CATEGORIES[placement.rockCategory].maximumPlacementFootprintRadiusStuds, false
	end
	local radius = DECOR.GetMaximumImportedRockFootprintRadiusStuds(cluster.assetFamily)
	if familyDefinition ~= nil then
		radius *= familyDefinition.cluster.scale.maximum
	end
	return radius, false
end

local function getOutcropRadius(outcrop: any): number
	local contacts = (OutcropFootprints :: any)[outcrop.biome]
	local radius = 0
	if contacts ~= nil then
		for _, point in contacts do
			radius = math.max(radius, math.sqrt(point.X * point.X + point.Z * point.Z))
		end
	end
	return radius
end

-- Collects what the Probe must avoid from manifest-shaped data. The builder passes the six-crew
-- allocation, so the Probe lands in the same place for every party size.
function CrashedProbePlacement.BuildContext(inputs: ManifestInputs, asset: any, options: ContextOptions?): Context
	local forValidation = options ~= nil and options.forValidation == true
	local ruleMargin = if forValidation then 0 else PLACEMENT.RULE_MARGIN_STUDS
	local center = inputs.center
	local footprintRadius: number = asset.footprintRadius
	local lootOffset = 0
	local socketOffsets: { { x: number, y: number, z: number, folder: string } } = {}
	for folderName, cframes in asset.socketLocalCFramesByFolder do
		for _, localCFrame in cframes do
			local position = localCFrame.Position
			table.insert(socketOffsets, { x = position.X, y = position.Y, z = position.Z, folder = folderName })
			if folderName == "LootSpawns" then
				lootOffset = math.max(lootOffset, math.sqrt(position.X * position.X + position.Z * position.Z))
			end
		end
	end
	local _, maximumRadius = CrashedProbePlacement.GetDistanceBand(footprintRadius)
	-- Only things that can reach the ring matter; the rest of the map is skipped once here.
	local reach = maximumRadius + footprintRadius + 64
	local circles: { Circle } = {}
	local function add(x: number, z: number, radius: number, kind: string)
		if distance(x, z, center.X, center.Y) - radius <= reach then
			table.insert(circles, { x = x, z = z, radius = radius, kind = kind })
		end
	end
	local pad = TERRAIN.POI_PAD_BLEND_STUDS
	local voxel = TERRAIN.VOXEL_RESOLUTION_STUDS
	local accessibility = RESOURCES.ACCESSIBILITY
	-- MapGenerationValidator's POI rule for deposits, and the allocator's for protected sockets.
	local depositClearance = accessibility.POI_CLEARANCE_STUDS + ruleMargin
	for _, resource in inputs.resources do
		if resource.placementMode == "Surface" then
			add(resource.x, resource.z, depositClearance, "Resource")
		end
	end
	for _, socket in inputs.protectedSockets do
		add(socket.x, socket.z, depositClearance, "ProtectedSocket")
	end
	-- Every formation resource socket, allocated or not (a preference). ResourceAllocator drops any
	-- socket within a POI's clearance from its pool, so a Probe near an unused socket can change
	-- the allocation the validator re-runs with the Probe in place (buildMaximumPartyDecorBlockers);
	-- a relaxed site there needs Surface.confirm. The validator checks that allocation itself.
	if not forValidation then
		for _, formation in inputs.formations do
			for _, socket in formation.resourceSockets or {} do
				add(socket.x, socket.z, depositClearance, "ResourceSocket")
			end
		end
	end
	for _, outcrop in inputs.outcrops do
		add(outcrop.x, outcrop.z, getOutcropRadius(outcrop) + PLACEMENT.OUTCROP_CLEARANCE_STUDS, "Outcrop")
	end
	local clusters: { any } = if forValidation then {} else inputs.decorationClusters
	-- A formation whose surface decor was omitted certifies witness rocks; POIs keep clear of
	-- them like real decor (MapGenerationValidator.validateSurfaceDecorOmissionCertificate).
	if not forValidation then
		for _, formation in inputs.formations do
			local omission = formation.surfaceDecorOmission
			if omission ~= nil and type(omission.witnessPlacements) == "table" then
				clusters = table.clone(clusters)
				table.insert(
					clusters,
					{ assetFamily = omission.witnessFamily, placements = omission.witnessPlacements }
				)
			end
		end
	end
	for _, cluster in clusters do
		for _, placement in cluster.placements do
			if placement.placementMode ~= "Surface" then
				continue
			end
			local radius, isStamp = getDecorRadius(cluster, placement)
			if isStamp then
				-- Conservative form of the validator's stamp rule
				-- (TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil).
				add(placement.x, placement.z, radius + pad + voxel * 2, "TerrainStamp")
			else
				add(placement.x, placement.z, radius + DECOR.PLACEMENT.POI_CLEARANCE_STUDS + ruleMargin, "Decor")
			end
		end
	end
	-- The validator re-measures this spacing with single-precision Vector2s and a 1e-6 epsilon.
	for _, poi in inputs.pois do
		add(poi.x, poi.z, poi.footprintRadius + pad * 2 + ruleMargin, "POI")
	end
	-- Raid groups land within SPAWN_OFFSET_MAX of their front, projected along the marker
	-- direction to each level's spawn distance (RaidDirector).
	local segments: { { segment: Segment, clearance: number, margin: number } } = {}
	local spawnMargin = if forValidation then 0 else PLACEMENT.RAID_SPAWN_MARGIN_STUDS
	for _, direction in inputs.raidDirections do
		local unit = direction.Unit
		local near = WorldGeometry.GetRaidSpawnCenterDistance(1)
		local far = WorldGeometry.GetRaidSpawnCenterDistance(LEVEL_COUNT)
		table.insert(segments, {
			segment = {
				ax = center.X + unit.X * near,
				az = center.Y + unit.Y * near,
				bx = center.X + unit.X * far,
				bz = center.Y + unit.Y * far,
				kind = "RaidSpawn",
			},
			clearance = RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS,
			margin = spawnMargin,
		})
	end
	-- The bracelet lesson walks a new player from the air to the nearest Coal; keep that line open.
	-- A smaller crew's deposits are a prefix of the six-crew list, so every crew's nearest Coal
	-- is a record-nearest Coal scanning the list in order: keep the walk to each of them open.
	if not forValidation then
		local shield = WorldGeometry.GetPhysicalShieldRadius(1)
		local nearestDistance = math.huge
		for _, resource in inputs.resources do
			if resource.placementMode ~= "Surface" or resource.resourceType ~= "Coal" then
				continue
			end
			local d = distance(resource.x, resource.z, center.X, center.Y)
			if d >= nearestDistance or d <= EPSILON then
				continue
			end
			nearestDistance = d
			local ux, uz = (resource.x - center.X) / d, (resource.z - center.Y) / d
			table.insert(segments, {
				segment = {
					ax = center.X + ux * math.min(shield, d),
					az = center.Y + uz * math.min(shield, d),
					bx = resource.x,
					bz = resource.z,
					kind = "LessonPath",
				},
				clearance = PLACEMENT.LESSON_PATH_CLEARANCE_STUDS,
				margin = 0,
			})
		end
	end
	local habitatFormations = {}
	for _, formation in inputs.formations do
		if formation.surfaceDecorOmission == nil and formationHasPhysicalDecor(formation) then
			table.insert(habitatFormations, formation)
		end
	end
	return {
		worldSeed = inputs.worldSeed,
		center = center,
		footprintSize = asset.footprintSize,
		footprintRadius = footprintRadius,
		lootOffsetStuds = lootOffset,
		socketOffsets = socketOffsets,
		routes = inputs.routes,
		routeMarginStuds = if forValidation then 0 else PLACEMENT.ROUTE_MARGIN_STUDS,
		circles = circles,
		segments = segments,
		habitatFormations = habitatFormations,
	}
end

-- The cheap, terrain-free rules for a centre. Returns false and the first rule it breaks.
-- `relaxed` skips the preferences in SOFT_RULES.
function CrashedProbePlacement.CheckGeometry(
	context: Context,
	x: number,
	z: number,
	relaxed: boolean?
): (boolean, string?)
	local center = context.center
	local footprintRadius = context.footprintRadius
	local fromCenter = distance(x, z, center.X, center.Y)
	local minimum, maximum = CrashedProbePlacement.GetDistanceBand(footprintRadius)
	if fromCenter < minimum - EPSILON or fromCenter > maximum + EPSILON then
		return false, "DistanceBand"
	end
	local routeDistance, route = CrashedProbePlacement.GetRouteDistance(context.routes, x, z)
	-- The validator's rule for an ungraded site (no terrain apron), plus a margin.
	local routeMargin = if relaxed == true then 0 else context.routeMarginStuds
	if route ~= nil and routeDistance < footprintRadius + route.widthStuds * 0.5 + routeMargin then
		return false, "RaidRoute"
	end
	for _, entry in context.segments do
		local s = entry.segment
		if relaxed == true and SOFT_RULES[s.kind] then
			continue
		end
		local margin = if relaxed == true then 0 else entry.margin
		if segmentDistance(x, z, s.ax, s.az, s.bx, s.bz) < footprintRadius + entry.clearance + margin then
			return false, s.kind
		end
	end
	for _, circle in context.circles do
		if relaxed == true and SOFT_RULES[circle.kind] then
			continue
		end
		if distance(x, z, circle.x, circle.z) < circle.radius + footprintRadius then
			return false, circle.kind
		end
	end
	local point = Vector2.new(x, z)
	local habitatClearance = footprintRadius + DECOR.PLACEMENT.POI_CLEARANCE_STUDS
	for _, formation in context.habitatFormations do
		if
			FormationGeometry.GetFarthestInfluenceDistance(
					formation,
					point,
					DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO
				)
				+ EPSILON
			< habitatClearance
		then
			return false, "DecorHabitat"
		end
	end
	if
		CrashedProbePlacement.GetRoundTripAirSeconds(fromCenter, context.lootOffsetStuds)
		> CrashedProbePlacement.GetAirBudgetSeconds()
	then
		return false, "BaseTank"
	end
	return true, nil
end

-- The footprint's own slope at its centre and corners (MapGenerationValidator.validatePOISlopes):
-- five samples, cheap enough to try on every candidate before the capped terrain sweep.
function CrashedProbePlacement.CheckFootprint(site: Site, surface: Surface): boolean
	local maximumSlope = GameConfig.POIS.DEFINITIONS[CrashedProbeConfig.POI_ID].maximumSlopeDegrees
	local half = site.footprintSize * 0.5
	local cosine, sine = math.cos(site.yawRadians), math.sin(site.yawRadians)
	for _, offset in { { 0, 0 }, { half.X, half.Y }, { half.X, -half.Y }, { -half.X, half.Y }, { -half.X, -half.Y } } do
		-- The validator's corner rotation.
		local x = site.x + offset[1] * cosine - offset[2] * sine
		local z = site.z + offset[1] * sine + offset[2] * cosine
		local slope = surface.baseSlope(x, z)
		if slope ~= slope or slope > maximumSlope then
			return false
		end
	end
	return true
end

-- The terrain rules for a candidate site, as MapGenerationValidator.validatePOISlopes reads them:
-- a gentle footprint and sockets, an entrance near the ground, a writable ring around it, and a
-- walk from the air that never climbs steeper than a deposit's standing slope.
function CrashedProbePlacement.CheckSurface(context: Context, site: Site, surface: Surface): (boolean, string?)
	local maximumSlope = GameConfig.POIS.DEFINITIONS[CrashedProbeConfig.POI_ID].maximumSlopeDegrees
	local cosine, sine = math.cos(site.yawRadians), math.sin(site.yawRadians)
	if not CrashedProbePlacement.CheckFootprint(site, surface) then
		return false, "FootprintSlope"
	end
	local rootHeight = surface.baseHeight(site.x, site.z)
	if rootHeight == nil then
		return false, "NoGround"
	end
	for _, socket in context.socketOffsets do
		-- CFrame.Angles(0, yaw, 0): the placed model's own rotation.
		local x = site.x + socket.x * cosine + socket.z * sine
		local z = site.z - socket.x * sine + socket.z * cosine
		local ground = surface.finalHeight(x, z)
		local slope = surface.finalSlope(x, z)
		if ground == nil or slope ~= slope or slope > maximumSlope then
			return false, "SocketSlope"
		end
		if
			socket.folder == "Entrances"
			and math.abs((rootHeight :: number) + socket.y - (ground :: number))
				> MAP.PLACEMENT.MAX_ENTRANCE_GROUND_OFFSET_STUDS
		then
			return false, "EntranceHeight"
		end
	end
	local apronOk = surface.visitApron(site, function(x: number, z: number): boolean
		local slope = surface.finalSlope(x, z)
		return slope == slope and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES
	end)
	if not apronOk then
		return false, "ApronSlope"
	end
	-- Walk from the air's edge straight to the footprint's near side.
	local center = context.center
	local fromCenter = distance(site.x, site.z, center.X, center.Y)
	local ux, uz = (site.x - center.X) / fromCenter, (site.z - center.Y) / fromCenter
	local startDistance = WorldGeometry.GetPhysicalShieldRadius(1)
	local endDistance = fromCenter - context.footprintRadius
	local walkSlope = RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES
	local along = startDistance
	while along <= endDistance + EPSILON do
		local x, z = center.X + ux * along, center.Y + uz * along
		local height = surface.finalHeight(x, z)
		local slope = surface.finalSlope(x, z)
		if height == nil or height ~= height or slope ~= slope or slope > walkSlope then
			return false, "WalkSlope"
		end
		along += PLACEMENT.WALK_SAMPLE_SPACING_STUDS
	end
	return true, nil
end

-- Searches the ring and returns the first lattice site that passes every rule, or nil. A
-- second pass drops the preferences (SOFT_RULES) if the first finds nothing.
function CrashedProbePlacement.Find(context: Context, surface: Surface): (Site?, Report)
	local report: Report = { candidates = 0, surfaceChecks = 0, rejections = {}, reason = nil, relaxed = false }
	local function reject(reason: string)
		report.rejections[reason] = (report.rejections[reason] or 0) + 1
	end
	local candidates = CrashedProbePlacement.GetCandidates(context.worldSeed, context.center, context.footprintRadius)
	-- A candidate whose terrain was already refused is not swept twice.
	local surfaceRefused: { [number]: boolean } = {}
	for pass = 1, 2 do
		local relaxed = pass == 2
		for index, candidate in candidates do
			if surfaceRefused[index] then
				continue
			end
			report.candidates += 1
			local ok, reason = CrashedProbePlacement.CheckGeometry(context, candidate.x, candidate.z, relaxed)
			if not ok then
				reject(reason :: string)
				continue
			end
			local site: Site = {
				x = candidate.x,
				z = candidate.z,
				yawRadians = CrashedProbePlacement.GetYaw(context.worldSeed, context.center, candidate.x, candidate.z),
				footprintSize = context.footprintSize,
				footprintRadius = context.footprintRadius,
			}
			-- A site the builder can no longer afford to confirm is refused before its terrain
			-- is sampled, so it does not use up the terrain-sweep cap.
			if surface.admit ~= nil and not surface.admit(site) then
				reject("Allocation")
				continue
			end
			-- Steep ground is common on the ring; refusing it costs five samples, so only sites
			-- with a gentle footprint count toward the terrain-sweep cap.
			if not CrashedProbePlacement.CheckFootprint(site, surface) then
				surfaceRefused[index] = true
				reject("FootprintSlope")
				continue
			end
			if report.surfaceChecks >= PLACEMENT.MAXIMUM_SURFACE_CHECKS then
				reject("SurfaceCheckCap")
				continue
			end
			report.surfaceChecks += 1
			local surfaceOk, surfaceReason = CrashedProbePlacement.CheckSurface(context, site, surface)
			if surfaceOk and surface.confirm ~= nil and not surface.confirm(site) then
				surfaceOk, surfaceReason = false, "Allocation"
			end
			if surfaceOk then
				report.relaxed = relaxed
				return site, report
			end
			surfaceRefused[index] = true
			reject(surfaceReason :: string)
		end
	end
	local worst, worstCount = "NoCandidate", 0
	for reason, count in report.rejections do
		if count > worstCount or (count == worstCount and reason < worst) then
			worst, worstCount = reason, count
		end
	end
	report.reason = worst
	return nil, report
end

-- The builder's gate for a site inside an unused resource socket's clearance: such a site stands
-- only if `allocationUnchanged(site)` holds (the deposit allocation re-run with the site in place
-- keeps every deposit). Results are cached by site for the whole build, at most `maximumChecks`
-- allocations run, and once they are used up `admit` refuses uncached sites near a socket before
-- their terrain is sampled. `beforeAllocation` runs before each allocation (the build's yield).
function CrashedProbePlacement.NewSiteConfirmer(
	maximumChecks: number,
	isNearSocket: (site: Site) -> boolean,
	allocationUnchanged: (site: Site) -> boolean,
	beforeAllocation: (() -> ())?
): SiteConfirmer
	local results: { [string]: boolean } = {}
	local checks = 0
	local function key(site: Site): string
		return string.format("%.17g,%.17g", site.x, site.z)
	end
	local function admit(site: Site): boolean
		if not isNearSocket(site) then
			return true
		end
		local known = results[key(site)]
		if known ~= nil then
			return known
		end
		return checks < maximumChecks
	end
	local function confirm(site: Site): boolean
		if not isNearSocket(site) then
			return true
		end
		local siteKey = key(site)
		local known = results[siteKey]
		if known ~= nil then
			return known
		end
		if checks >= maximumChecks then
			return false
		end
		checks += 1
		if beforeAllocation ~= nil then
			beforeAllocation()
		end
		local unchanged = allocationUnchanged(site)
		results[siteKey] = unchanged
		return unchanged
	end
	return {
		admit = admit,
		confirm = confirm,
		getChecks = function(): number
			return checks
		end,
	}
end

-- Fits level 1's starter rock core and the camp-ring sites together, in this order:
-- "Natural": `placeAround(cores)` keeps the sites clear of every complete core, so decor can be
--   built as usual around them (the builder pins a core only if that decor ends up without one).
-- "CoreFirst": the first core `placeAround({ core })` leaves a site for; that core is pinned.
-- "ProbeFirst": the sites on their own (`placeAround({})`), then `buildCoreAroundSites()` must
--   give a complete core around them (pinned); if it cannot, `removeSites()` undoes the sites.
-- "Repair": no complete core clears the deposits (none tried), or nothing above worked; the
--   builder pins a core the starter-core repair's way and places the sites around it.
-- Returns the plan and, for CoreFirst and ProbeFirst, the core to pin.
function CrashedProbePlacement.PlanStarterCore<Core>(
	cores: { Core },
	placeAround: (reserved: { Core }) -> boolean,
	buildCoreAroundSites: () -> Core?,
	removeSites: () -> ()
): (StarterCorePlan, Core?)
	if #cores == 0 then
		return "Repair" :: StarterCorePlan, nil
	end
	if placeAround(cores) then
		return "Natural" :: StarterCorePlan, nil
	end
	if #cores > 1 then
		for _, core in cores do
			if placeAround({ core }) then
				return "CoreFirst" :: StarterCorePlan, core
			end
		end
	end
	if placeAround({}) then
		local core = buildCoreAroundSites()
		if core ~= nil then
			return "ProbeFirst" :: StarterCorePlan, core
		end
		removeSites()
	end
	return "Repair" :: StarterCorePlan, nil
end

return table.freeze(CrashedProbePlacement)

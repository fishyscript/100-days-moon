--!strict

-- The Crashed Probe (docs/specs/exploration-content.md, phase 1): its catalog entry, placement
-- rules (ring, corridors, raid landings, deposits, the lesson walk, decor, the reveal boundary),
-- the code-built placeholder's sockets, the Flare blueprint and recipe level, the guaranteed
-- Rosalite in its cache only, the ninth Data Tape, and SiteVisited once per site per run.
-- Pure rules with doubles for the terrain; the world itself is covered by
-- tools/world-generation/manifest-sweep.mjs and MapGenerationTests in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local BlueprintRules = require(ReplicatedStorage.Shared.Modules.BlueprintRules)
local CacheLootRules = require(ReplicatedStorage.Shared.Modules.CacheLootRules)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local CrashedProbeLayout = require(ReplicatedStorage.Shared.Modules.CrashedProbeLayout)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local SiteVisitRules = require(ReplicatedStorage.Shared.Modules.SiteVisitRules)
local TapeRules = require(ReplicatedStorage.Shared.Modules.TapeRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local CrashedProbePlacement = require(script.Parent.Parent.Modules.CrashedProbePlacement)
local ResourceAllocator = require(script.Parent.Parent.Modules.ResourceAllocator)

local CrashedProbeTests = {}

local POIS: any = GameConfig.POIS
local CACHES: any = GameConfig.CACHES
local PROBE = GameConfig.CRASHED_PROBE
local PLACEMENT = PROBE.PLACEMENT
local POI_ID = PROBE.POI_ID
local ROUTE_WIDTH = GameConfig.MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS
local RAID_DIRECTION_DEGREES = { 30, 90, 150, 210, 270, 330 }

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, inner in value do
		result[key] = copy(inner)
	end
	return result
end

local function countItem(items: { any }, itemType: string): number
	local count = 0
	for _, item in items do
		if item.itemType == itemType then
			count += 1
		end
	end
	return count
end

-- A world with six straight raid corridors 60 degrees apart (none along +X), and nothing else.
local function makeInputs(): CrashedProbePlacement.ManifestInputs
	local directions = {}
	local routes = {}
	for _, degrees in RAID_DIRECTION_DEGREES do
		local angle = math.rad(degrees)
		local direction = Vector2.new(math.cos(angle), math.sin(angle))
		table.insert(directions, direction)
		local points = {}
		for step = 0, 6 do
			table.insert(points, { x = direction.X * 30 * step, z = direction.Y * 30 * step })
		end
		-- Only the fields the placement reads; RaidRoute's others are not needed here.
		table.insert(routes, ({ widthStuds = ROUTE_WIDTH, points = points } :: any) :: CrashedProbePlacement.Route)
	end
	return {
		worldSeed = 104729,
		center = Vector2.new(0, 0),
		raidDirections = directions,
		routes = routes,
		formations = {},
		pois = {},
		resources = {},
		protectedSockets = {},
		outcrops = {},
		decorationClusters = {},
	}
end

local function flatSurface(): CrashedProbePlacement.Surface
	return {
		baseSlope = function(): number
			return 0
		end,
		baseHeight = function(): number?
			return 32
		end,
		finalHeight = function(): number?
			return 32
		end,
		finalSlope = function(): number
			return 0
		end,
		visitApron = function(site: CrashedProbePlacement.Site, visitor: (number, number) -> boolean): boolean
			for dx = -12, 12, 4 do
				for dz = -12, 12, 4 do
					if not visitor(site.x + dx, site.z + dz) then
						return false
					end
				end
			end
			return true
		end,
	}
end

function CrashedProbeTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		cases += 1
	end

	-- Catalog: one unhosted level-1 site with a cache and nothing else, switched by one flag.
	local enabled = PROBE.ENABLED
	local definition = POIS.DEFINITIONS[POI_ID]
	check(definition ~= nil and definition.enabled == enabled, "CRASHED_PROBE.ENABLED switches the POI type")
	check(POIS.ORDER[1] == POI_ID, "the Probe is first in POI order (the nearest site)")
	check(POIAllocationRules.GetPlacementRule(POI_ID) == "CampRing", "the Probe has no host formation")
	check(POIAllocationRules.GetPlacementRule("CrashedCargoLander") == "Formation", "the lander keeps its host")
	check(#definition.hostFormationIdsByOrdinal == 0, "no host formations are listed")
	local probeCount = if enabled then 1 else 0
	check(definition.minCount == probeCount and definition.maxCount == probeCount, "exactly one Probe per run when on")
	check(definition.minimumRevealLevel == 1 and definition.maximumRevealLevel == 1, "the Probe is in the first region")
	check(definition.rescueSiteCount == 0 and definition.codeBuiltPlaceholder == true, "no astronaut; placeholder art")
	if enabled then
		check(POIAllocationRules.GetCaveId(POI_ID, 1) == nil, "the Probe has no cave")
		check(POIAllocationRules.GetContentProfileId(POI_ID, 1, nil) == definition.contentProfileId, "content profile")
	end
	local profile = POIS.CONTENT_PROFILES[definition.contentProfileId]
	check(
		#profile.enemies == 0 and #profile.consumables == 0 and #profile.astronauts == 0,
		"no guards, food or astronaut"
	)
	check(#profile.lootProfileIds == 1 and profile.lootProfileIds[1] == PROBE.CACHE_ID, "one Probe cache")
	local required, astronauts = 0, 0
	for _, poiId in POIS.ORDER do
		local site = POIS.DEFINITIONS[poiId]
		if site.enabled then
			required += site.minCount
			local siteProfile = POIS.CONTENT_PROFILES[site.contentProfileId]
			astronauts += #siteProfile.astronauts * (if site.rescueSiteCount > 0
				then site.rescueSiteCount
				else site.minCount)
		end
	end
	-- The phase-2 sites (ExplorationPhase2Config) add two when they are on.
	local phase2Count = if GameConfig.EXPLORATION_PHASE_2.SITES_ENABLED then 2 else 0
	check(
		required == 16 + probeCount + phase2Count and required <= POIS.MAX_TOTAL,
		"the required sites fit MAX_TOTAL (17, or 19 with the phase-2 sites)"
	)
	check(astronauts == GameConfig.MAP_GENERATION.CONTENT.ASTRONAUT_COUNT, "the astronaut total is unchanged")

	-- The Probe's cache: the field tier plus one Rosalite Fragment, and only there.
	local probeCache = CACHES.DEFINITIONS[PROBE.CACHE_ID]
	local fieldCache = CACHES.DEFINITIONS.FieldCache
	check(POIS.LOOT_PROFILES[PROBE.CACHE_ID].cacheId == PROBE.CACHE_ID, "the loot profile names the cache")
	check(POIS.LOOT_PROFILES[PROBE.CACHE_ID].socketNames[1] == "Loot_01", "the cache stands at Loot_01")
	check(probeCache.starDust == 8 and probeCache.starDust == fieldCache.starDust, "8 Coins, as the lander's")
	check(probeCache.rolls == fieldCache.rolls, "the Probe's cache draws from the field pool")
	check(countItem(probeCache.guaranteed, "Rosalite_Fragment") == 1, "one guaranteed Rosalite Fragment")
	check(countItem(probeCache.guaranteed, "RationBar") == 1, "the field cache's ration is kept")
	for cacheId, cache in CACHES.DEFINITIONS do
		if cacheId ~= PROBE.CACHE_ID then
			check(countItem(cache.guaranteed, "Rosalite_Fragment") == 0, `{cacheId} has no guaranteed Rosalite`)
			check(countItem(cache.rolls.pool, "Rosalite_Fragment") == 0, `{cacheId} cannot roll Rosalite`)
		end
	end
	for profileId, contentProfile in POIS.CONTENT_PROFILES do
		if profileId ~= definition.contentProfileId then
			check(table.find(contentProfile.lootProfileIds, PROBE.CACHE_ID) == nil, `{profileId} has no Probe cache`)
		end
	end
	local isRegistered = function(kind: string, itemType: string): boolean
		if kind == "Consumable" then
			return (GameConfig.CONSUMABLES :: any)[itemType] ~= nil
		end
		if (GameConfig.WORLD_ITEMS.DEFINITIONS :: any)[itemType] ~= nil then
			return true
		end
		for _, resource in GameConfig.MINING.RESOURCES :: any do
			for _, pickup in resource.pickupItemTypes do
				if pickup == itemType then
					return true
				end
			end
		end
		return false
	end
	check(pcall(CacheLootRules.ValidateDefinition, probeCache, isRegistered), "the Probe cache is a valid cache")
	for seed = 1, 12 do
		local rolled = CacheLootRules.Roll(probeCache :: any, Random.new(seed), 1)
		check(countItem(rolled, "Rosalite_Fragment") == 1, `seed {seed}: the Probe cache always holds Rosalite`)
		check(#rolled == #probeCache.guaranteed + probeCache.rolls.count, `seed {seed}: guaranteed plus two draws`)
		check(
			countItem(CacheLootRules.Roll(fieldCache :: any, Random.new(seed), 1), "Rosalite_Fragment") == 0,
			`seed {seed}: a field cache holds no Rosalite`
		)
	end

	-- The Flare's blueprint is at the Probe, so the recipe is level 1 and still costs 1 Rosalite.
	-- With the Probe off, both stay where they were: the cargo lander and level 2.
	local flare = assert(BlueprintRules.Get("Flare"))
	local flareRecipe = assert(CraftingCatalog.GetRecipe("Flare"))
	check(flareRecipe.costs.Rosalite == 1, "a Flare costs 1 Rosalite")
	local demand = ResourceAllocator.BuildDemandModel(GameConfig, 1)
	check(demand.perPlayerRecipeDemand.Rosalite == 1, "per-player Rosalite demand is unchanged")
	local tapes = TapeRules.GetOrdered()
	if enabled then
		check(flare.siteType == POI_ID, "the Flare's blueprint is at the Crashed Probe")
		check(assert(BlueprintRules.GetForSite(POI_ID)).id == "Flare", "the Probe's cache grants the Flare blueprint")
		local state = BlueprintRules.NewState()
		check(assert(BlueprintRules.Grant(state, POI_ID)).id == "Flare", "opening the Probe's cache grants it")
		check(BlueprintRules.Grant(state, POI_ID) == nil, "a second cache there grants nothing")
		check(BlueprintRules.IsRecipeUnlocked(state, "Flare"), "the Flare is unlocked for the crew")
		check(
			BlueprintRules.Grant(BlueprintRules.NewState(), "CrashedCargoLander") == nil,
			"the lander holds no blueprint"
		)
		check(flareRecipe.requiredShieldLevel == 1, "the Flare is a level-1 recipe")
		check(flareRecipe.requiredShieldLevel == definition.minimumRevealLevel, "its level is the Probe's level")
		check(
			countItem(probeCache.guaranteed, "Rosalite_Fragment") >= flareRecipe.costs.Rosalite,
			"the Probe's Rosalite pays for the first Flare (a Fragment refines to one unit)"
		)

		-- The probe's report, first in story order (nine tapes, eleven with the phase-2 sites).
		check(#tapes == 9 + phase2Count, "nine Data Tapes, plus the phase-2 sites' two")
		local tape = tapes[1]
		check(tape.id == "TapeCrashedProbe" and tape.siteType == POI_ID, "the Probe's tape comes first")
		check(tape.level == 1, "it comes into range at Shield Level 1")
		check(#tape.title <= GameConfig.TAPES.MAX_TITLE_LENGTH, "its title fits the Index card")
		check(#tape.text <= GameConfig.TAPES.MAX_TEXT_LENGTH, "its text fits the entry panel")
		check(string.find(tape.text, "Selene", 1, true) == nil, "the probe's log is not a Selene 11 log")
		check(tapes[2].id == "TapeCargoLander", "the lander's tape is still log 1 of Selene 11")
		local tapeState = TapeRules.NewState()
		check(assert(TapeRules.Grant(tapeState, POI_ID)).id == tape.id, "the Probe's cache grants its tape")
		check(TapeRules.Grant(tapeState, POI_ID) == nil, "once per run")
		local noProbeTape = copy(GameConfig.TAPES)
		table.remove(noProbeTape.ORDER, 1)
		noProbeTape.DEFINITIONS.TapeCrashedProbe = nil
		check(
			not pcall(TapeRules.ValidateConfig, noProbeTape, POIS.ORDER, POIS.DEFINITIONS),
			"the Probe cannot ship without its tape"
		)
	else
		check(flare.siteType == "CrashedCargoLander", "with the Probe off, the Flare's blueprint stays at the lander")
		check(flareRecipe.requiredShieldLevel == 2, "and the Flare stays a level-2 recipe")
		check(BlueprintRules.GetForSite(POI_ID) == nil, "a disabled Probe holds no blueprint")
		check(
			#tapes == 8 + phase2Count and TapeRules.GetForSite(POI_ID) == nil,
			"and no tape: eight tapes, plus phase 2's"
		)
		check(
			GameConfig.MAP_GENERATION.GENERATION_VERSION
				== (if GameConfig.EXPLORATION_PHASE_2.SITES_ENABLED then 17 else 15)
					+ (if GameConfig.MAP_GENERATION.GROUND_MODE == "FlatParts"
						then GameConfig.MAP_GENERATION.FLAT_GROUND_VERSION_OFFSET
						else 0),
			"the world stays generation 15 (17 with the phase-2 sites; +10 on flat ground)"
		)
	end
	check(pcall(TapeRules.ValidateConfig, GameConfig.TAPES, POIS.ORDER, POIS.DEFINITIONS), "the tape config is valid")
	-- Switching the Probe on adds exactly one site with its tape, which validates.
	local onSites = copy(POIS.DEFINITIONS)
	onSites[POI_ID].enabled = true
	onSites[POI_ID].minCount = 1
	onSites[POI_ID].maxCount = 1
	local onTapes = copy(GameConfig.TAPES)
	if onTapes.DEFINITIONS.TapeCrashedProbe == nil then
		table.insert(onTapes.ORDER, 1, "TapeCrashedProbe")
		onTapes.DEFINITIONS.TapeCrashedProbe = {
			siteType = POI_ID,
			siteName = "the Crashed Probe",
			title = "Probe Report",
			text = "Test entry.",
		}
	end
	check(pcall(TapeRules.ValidateConfig, onTapes, POIS.ORDER, onSites), "turned on, the Probe and its tape validate")

	-- The placeholder model: sockets, bounds, the cache's clear space and the part budget.
	check(
		#CrashedProbeLayout.Check() == 0,
		`the placeholder layout is valid: {table.concat(CrashedProbeLayout.Check(), "; ")}`
	)
	local metadata = CrashedProbeLayout.GetAssetMetadata()
	check(metadata.assetName == "CrashedProbe_Placeholder" and metadata.poiId == POI_ID, "placeholder asset name")
	check(
		string.find(string.lower(metadata.variantId), "v3", 1, true) == nil,
		"an installed CrashedProbe_V3 model would sort first if both existed"
	)
	check(metadata.footprintSize.X == 10 and metadata.footprintSize.Y == 10, "a 10 x 10 footprint")
	check(math.abs(metadata.footprintRadius - math.sqrt(200) * 0.5) < 1e-6, "footprint radius is half the diagonal")
	for _, folderName in GameConfig.MAP_GENERATION.ASSETS.SOCKET_FOLDER_NAMES do
		check(metadata.socketNamesByFolder[folderName] ~= nil, `socket folder {folderName}`)
	end
	check(metadata.socketNamesByFolder.LootSpawns[1] == "Loot_01", "Loot_01 for the cache")
	check(#metadata.socketNamesByFolder.Entrances == 1, "one entrance marker")
	check(
		#metadata.socketNamesByFolder.EnemySpawns == 0 and #metadata.socketNamesByFolder.AstronautSpawns == 0,
		"no guard or astronaut sockets"
	)
	local loot = metadata.socketLocalCFramesByFolder.LootSpawns.Loot_01.Position
	check(Vector2.new(loot.X, loot.Z).Magnitude <= metadata.footprintRadius, "Loot_01 is inside the placement radius")
	check(CrashedProbeLayout.CountBaseParts() <= PROBE.PLACEHOLDER.MAXIMUM_BASE_PARTS, "under the 40-part budget")
	local keepOut = CrashedProbeLayout.GetCacheKeepOut()
	for _, collider in PROBE.PLACEHOLDER.COLLIDERS do
		check(not CrashedProbeLayout.PartOverlapsRect(collider, keepOut), `{collider.name} leaves the cache clear`)
	end
	local blocker = {
		name = "TestBlocker",
		shape = "Block",
		size = { 1, 1, 1 },
		position = { loot.X, 1, loot.Z - 4 },
		palette = "Scorch",
	}
	table.insert(PROBE.PLACEHOLDER.COLLIDERS, blocker :: any)
	local problems = CrashedProbeLayout.Check()
	table.remove(PROBE.PLACEHOLDER.COLLIDERS)
	check(#problems > 0, "a collider in front of the cache is refused")
	check(#CrashedProbeLayout.Check() == 0, "the test blocker is gone again")

	-- Placement: the ring, the corridors and raid landings, and a site found on an empty world.
	local radius = metadata.footprintRadius
	local minimum, maximum = CrashedProbePlacement.GetDistanceBand(radius)
	check(
		minimum >= PLACEMENT.MINIMUM_DISTANCE_STUDS and maximum <= PLACEMENT.MAXIMUM_DISTANCE_STUDS,
		"the ring stays within 80-110 studs"
	)
	check(
		maximum + radius <= WorldGeometry.GetRevealRadius(1) - PLACEMENT.REVEAL_BOUNDARY_MARGIN_STUDS + 1e-6,
		"the footprint stays inside the level-1 reveal boundary with its margin"
	)
	check(
		minimum - radius >= GameConfig.RAIDS.FIRST_CONTACT.COMBAT.SPAWN_MAX_DISTANCE_STUDS,
		"the footprint stays outside First Contact's deployment ring"
	)
	-- The lattice's edge rings sit RING_EDGE_INSET_STUDS inside the band, so the validator's
	-- single-precision Vector2 distance (Roblox reads a centre exactly 110 out as 110.0000076)
	-- never falls outside it. Single precision is emulated with string.pack.
	local function single(value: number): number
		return (string.unpack("f", string.pack("f", value)))
	end
	local latticeCenter = Vector2.new(-24.5, 0)
	local innermost, outermost, singleWorst = math.huge, 0, -math.huge
	for _, candidate in CrashedProbePlacement.GetCandidates(46, latticeCenter, radius) do
		innermost = math.min(innermost, candidate.radius)
		outermost = math.max(outermost, candidate.radius)
		local dx = single(single(candidate.x) - single(latticeCenter.X))
		local dz = single(single(candidate.z) - single(latticeCenter.Y))
		local distance = single(math.sqrt(single(single(dx * dx) + single(dz * dz))))
		singleWorst = math.max(singleWorst, distance - maximum, minimum - distance)
	end
	check(
		math.abs(innermost - (minimum + PLACEMENT.RING_EDGE_INSET_STUDS)) < 1e-9
			and math.abs(outermost - (maximum - PLACEMENT.RING_EDGE_INSET_STUDS)) < 1e-9,
		"the lattice's edge rings sit just inside the band"
	)
	check(singleWorst < -0.01, "every candidate stays inside the band in single precision")
	check(
		CrashedProbePlacement.GetRoundTripAirSeconds(maximum, radius) <= CrashedProbePlacement.GetAirBudgetSeconds(),
		"a base tank reaches the farthest cache and back with half its air left"
	)
	check(
		CrashedProbePlacement.GetRoundTripAirSeconds(GameConfig.OXYGEN.MAX * 10, 0)
			> CrashedProbePlacement.GetAirBudgetSeconds(),
		"the air budget rule can refuse a far site"
	)
	local inputs = makeInputs()
	local context = CrashedProbePlacement.BuildContext(inputs, metadata)
	local site, report = CrashedProbePlacement.Find(context, flatSurface())
	check(site ~= nil, "an empty world has room for the Probe")
	local placed = site :: CrashedProbePlacement.Site
	local distance = Vector2.new(placed.x, placed.z).Magnitude
	check(distance >= minimum - 1e-6 and distance <= maximum + 1e-6, "the site is inside the ring")
	local routeDistance = CrashedProbePlacement.GetRouteDistance(inputs.routes, placed.x, placed.z)
	check(routeDistance >= radius + ROUTE_WIDTH * 0.5 + PLACEMENT.ROUTE_MARGIN_STUDS, "clear of every corridor")
	check(report.surfaceChecks == 1, "the first geometry-safe site on flat ground is taken")
	local again = CrashedProbePlacement.Find(CrashedProbePlacement.BuildContext(makeInputs(), metadata), flatSurface())
	check(again ~= nil and again.x == placed.x and again.z == placed.z, "the same seed places it in the same spot")
	local otherInputs = makeInputs()
	otherInputs.worldSeed = 8675309
	local other = CrashedProbePlacement.Find(CrashedProbePlacement.BuildContext(otherInputs, metadata), flatSurface())
	check(other ~= nil and (other.x ~= placed.x or other.z ~= placed.z), "another seed places it elsewhere")
	-- The cache side faces camp (local -Z toward the centre), within the jitter.
	local look = Vector2.new(-math.sin(placed.yawRadians), -math.cos(placed.yawRadians))
	local toCamp = Vector2.new(-placed.x, -placed.z).Unit
	check(
		look.X * toCamp.X + look.Y * toCamp.Y >= math.cos(math.rad(PLACEMENT.YAW_JITTER_DEGREES)) - 1e-6,
		"the cache side faces camp"
	)
	-- Each rule refuses its own case. Along +X sits mid-way between two corridors.
	local probeX = (minimum + maximum) * 0.5
	check(CrashedProbePlacement.CheckGeometry(context, probeX, 0), "mid-wedge on the ring is clear")
	local ok, reason = CrashedProbePlacement.CheckGeometry(context, minimum - 1, 0)
	check(not ok and reason == "DistanceBand", "closer than the ring is refused")
	ok, reason = CrashedProbePlacement.CheckGeometry(context, maximum + 1, 0)
	check(not ok and reason == "DistanceBand", "past the ring (toward the reveal boundary) is refused")
	local alongRoute = math.rad(30)
	ok, reason =
		CrashedProbePlacement.CheckGeometry(context, math.cos(alongRoute) * probeX + 6, math.sin(alongRoute) * probeX)
	check(not ok and reason == "RaidRoute", "next to a corridor is refused")
	local spawnContext = CrashedProbePlacement.BuildContext(makeInputs(), metadata)
	spawnContext.routes = {}
	ok, reason =
		CrashedProbePlacement.CheckGeometry(spawnContext, math.cos(alongRoute) * probeX, math.sin(alongRoute) * probeX)
	check(not ok and reason == "RaidSpawn", "a raid group's landing lane is refused")
	check(#spawnContext.segments == #RAID_DIRECTION_DEGREES, "one landing lane per raid direction")
	-- Margins are preferences: a relaxed check keeps only the validator's rules.
	local laneClearance = radius + GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS
	local laneDirection = Vector2.new(math.cos(alongRoute), math.sin(alongRoute))
	local acrossLane = Vector2.new(-laneDirection.Y, laneDirection.X)
	local nearLane = laneDirection * probeX + acrossLane * (laneClearance + PLACEMENT.RAID_SPAWN_MARGIN_STUDS * 0.5)
	ok, reason = CrashedProbePlacement.CheckGeometry(spawnContext, nearLane.X, nearLane.Y)
	check(not ok and reason == "RaidSpawn", "inside the landing lane's margin is refused first")
	check(
		CrashedProbePlacement.CheckGeometry(spawnContext, nearLane.X, nearLane.Y, true),
		"the relaxed pass drops the margin"
	)
	local laneEdge = laneDirection * probeX + acrossLane * (laneClearance - 0.5)
	check(
		not CrashedProbePlacement.CheckGeometry(spawnContext, laneEdge.X, laneEdge.Y, true),
		"the relaxed pass still keeps the landing lane itself"
	)
	local routeEdge = laneDirection * probeX
		+ acrossLane * (radius + ROUTE_WIDTH * 0.5 + PLACEMENT.ROUTE_MARGIN_STUDS * 0.5)
	check(
		not CrashedProbePlacement.CheckGeometry(context, routeEdge.X, routeEdge.Y),
		"inside the corridor margin is refused"
	)
	local routeContext = CrashedProbePlacement.BuildContext(makeInputs(), metadata)
	routeContext.segments = {}
	check(
		CrashedProbePlacement.CheckGeometry(routeContext, routeEdge.X, routeEdge.Y, true),
		"the relaxed pass keeps only the validator's corridor rule"
	)
	-- When only a preference blocks every site, the relaxed pass still places it.
	local lessonOnly = makeInputs()
	lessonOnly.routes = {}
	lessonOnly.raidDirections = {}
	local lessonOnlyContext = CrashedProbePlacement.BuildContext(lessonOnly, metadata)
	lessonOnlyContext.segments = {
		{
			segment = { ax = -200, az = 0, bx = 200, bz = 0, kind = "LessonPath" },
			clearance = 500,
			margin = 0,
		},
	}
	local lessonSite, lessonReport = CrashedProbePlacement.Find(lessonOnlyContext, flatSurface())
	check(lessonSite ~= nil and lessonReport.relaxed, "with nowhere else, the relaxed pass places it")
	check(not report.relaxed, "an empty world never needs the relaxed pass")

	-- Deposits, buried supplies, decor, other sites and the bracelet lesson's coal walk.
	local depositClearance = GameConfig.MAP_GENERATION.RESOURCES.ACCESSIBILITY.POI_CLEARANCE_STUDS
		+ PLACEMENT.RULE_MARGIN_STUDS
	local crowded = makeInputs()
	crowded.resources = {
		{ placementMode = "Surface", resourceType = "Iron", x = probeX + radius + depositClearance - 0.5, z = 0 },
		{ placementMode = "Chamber", resourceType = "Iron", x = probeX, z = 0 },
	}
	local crowdedContext = CrashedProbePlacement.BuildContext(crowded, metadata)
	ok, reason = CrashedProbePlacement.CheckGeometry(crowdedContext, probeX, 0)
	check(not ok and reason == "Resource", "a deposit inside its clearance is refused")
	crowded.resources[1].x = probeX + radius + depositClearance + 0.5
	ok = CrashedProbePlacement.CheckGeometry(CrashedProbePlacement.BuildContext(crowded, metadata), probeX, 0)
	check(ok, "a deposit just outside its clearance is fine; chamber deposits are ignored")
	local function refusedBy(mutate: (CrashedProbePlacement.ManifestInputs) -> (), expected: string, label: string)
		local world = makeInputs()
		mutate(world)
		local refused, why =
			CrashedProbePlacement.CheckGeometry(CrashedProbePlacement.BuildContext(world, metadata), probeX, 0)
		check(not refused and why == expected, label)
	end
	refusedBy(function(world)
		world.protectedSockets = { { x = probeX, z = 10 } }
	end, "ProtectedSocket", "a protected recovery socket is refused")
	refusedBy(function(world)
		world.formations = { { x = 900, z = 0, resourceSockets = { { x = probeX, z = 10 } } } }
	end, "ResourceSocket", "an unused resource socket is refused (the allocator would drop it from its pool)")
	-- That clearance is a preference: the relaxed pass may stand there if the builder confirms the
	-- deposit allocation is unchanged, and the validator checks that allocation itself.
	local socketWorld = makeInputs()
	socketWorld.formations = { { x = 900, z = 0, resourceSockets = { { x = probeX, z = 10 } } } }
	local relaxedOk, relaxedWhy =
		CrashedProbePlacement.CheckGeometry(CrashedProbePlacement.BuildContext(socketWorld, metadata), probeX, 0, true)
	check(relaxedOk == true and relaxedWhy == nil, "the relaxed pass may stand near an unused socket")
	check(
		#CrashedProbePlacement.BuildContext(socketWorld, metadata, { forValidation = true }).circles == 0,
		"the validator leaves unused sockets to its allocation check"
	)
	local openWorld = makeInputs()
	openWorld.routes = {}
	openWorld.raidDirections = {}
	local confirmCalls = 0
	local confirmingSurface = flatSurface()
	confirmingSurface.confirm = function(): boolean
		confirmCalls += 1
		return confirmCalls > 1
	end
	local confirmed, confirmReport =
		CrashedProbePlacement.Find(CrashedProbePlacement.BuildContext(openWorld, metadata), confirmingSurface)
	check(
		confirmed ~= nil and confirmCalls == 2 and confirmReport.rejections.Allocation == 1,
		"a site the builder cannot confirm is refused and the search moves on"
	)
	local admitCalls, admitConfirms = 0, 0
	local admittingSurface = flatSurface()
	admittingSurface.admit = function(): boolean
		admitCalls += 1
		return admitCalls > 3
	end
	admittingSurface.confirm = function(): boolean
		admitConfirms += 1
		return true
	end
	local admitted, admitReport =
		CrashedProbePlacement.Find(CrashedProbePlacement.BuildContext(openWorld, metadata), admittingSurface)
	check(
		admitted ~= nil and admitReport.rejections.Allocation == 3 and admitReport.surfaceChecks == 1,
		"sites the builder will not admit are refused before any terrain sweep"
	)
	check(admitConfirms == 1, "only the admitted site is confirmed")

	-- The builder's gate (NewSiteConfirmer): a cache per site for the whole build and a cap on
	-- allocation runs; once the cap is spent, uncached sites near a socket are not admitted.
	local function siteAt(x: number): CrashedProbePlacement.Site
		return { x = x, z = 0, yawRadians = 0, footprintSize = metadata.footprintSize, footprintRadius = radius }
	end
	local allocations, yields = 0, 0
	local confirmer = CrashedProbePlacement.NewSiteConfirmer(2, function(candidate): boolean
		return candidate.x >= 100
	end, function(candidate): boolean
		allocations += 1
		return candidate.x == 101
	end, function()
		yields += 1
	end)
	check(confirmer.admit(siteAt(50)) and confirmer.confirm(siteAt(50)), "a site clear of sockets needs no allocation")
	check(allocations == 0 and yields == 0, "and runs none")
	check(confirmer.admit(siteAt(100)) and not confirmer.confirm(siteAt(100)), "a changed allocation refuses the site")
	check(confirmer.confirm(siteAt(101)), "an unchanged allocation keeps it")
	check(allocations == 2 and yields == 2 and confirmer.getChecks() == 2, "one allocation per site, after a yield")
	check(not confirmer.confirm(siteAt(100)) and confirmer.confirm(siteAt(101)), "results are cached")
	check(allocations == 2, "cached results run no allocation")
	check(
		not confirmer.admit(siteAt(102)) and not confirmer.confirm(siteAt(102)),
		"past the cap, new sites are refused"
	)
	check(confirmer.admit(siteAt(101)) and confirmer.admit(siteAt(60)), "cached and socket-free sites still pass")
	check(allocations == 2, "the cap holds for the whole build")

	-- PlanStarterCore: natural decor around every core, then one core, then the Probe first, then
	-- the repair; the Probe-first and repair steps only when they can help.
	local function plan(
		coreCount: number,
		fits: (reserved: { number }) -> boolean,
		aroundSites: number?
	): (string, number?, number, boolean)
		local cores: { number } = {}
		for index = 1, coreCount do
			table.insert(cores, index)
		end
		local removed, attempts = false, 0
		local kind, core = CrashedProbePlacement.PlanStarterCore(cores, function(reserved: { number }): boolean
			attempts += 1
			return fits(reserved)
		end, function(): number?
			return aroundSites
		end, function()
			removed = true
		end)
		return kind, core, attempts, removed
	end
	local function always(): boolean
		return true
	end
	local function never(): boolean
		return false
	end
	local function onlyAlone(reserved: { number }): boolean
		return #reserved == 0
	end
	local kind, chosen, attempts, removed = plan(0, always, nil)
	check(kind == "Repair" and attempts == 0, "no complete core: straight to the repair, no search")
	kind, chosen, attempts = plan(3, always, nil)
	check(kind == "Natural" and chosen == nil and attempts == 1, "room around every core: natural decor")
	kind, chosen, attempts = plan(3, function(reserved: { number }): boolean
		return #reserved == 1 and reserved[1] == 2
	end, nil)
	check(kind == "CoreFirst" and chosen == 2 and attempts == 3, "else the first core that leaves room")
	kind, chosen, attempts = plan(1, onlyAlone, 7)
	check(kind == "ProbeFirst" and chosen == 7 and attempts == 2, "else the Probe first, then a core around it")
	kind, chosen, attempts, removed = plan(2, onlyAlone, nil)
	check(kind == "Repair" and removed and attempts == 4, "no core around the Probe: it is removed for the repair")
	kind, chosen, attempts, removed = plan(2, never, 7)
	check(kind == "Repair" and not removed and attempts == 4, "no room at all: the repair")
	refusedBy(function(world)
		world.outcrops = { { biome = "LandingBasin", x = probeX, z = 14 } }
	end, "Outcrop", "buried supplies are refused")
	refusedBy(function(world)
		world.decorationClusters = {
			{
				assetFamily = "RegolithBoulders",
				placements = { { placementMode = "Surface", x = probeX, z = 12, scale = 1, variantIndex = 1 } },
			},
		}
	end, "Decor", "a boulder is refused")
	-- The builder passes level 1's starter rock core in as decor, each rock with the recipe
	-- category it will publish with, so it keeps the POI decor rule with that footprint.
	local rockAssets: any = GameConfig.MAP_GENERATION.DECOR.ROCK_ASSETS
	local coreCategory: string = rockAssets.ASSEMBLIES.DEFINITIONS.CompactRidge[1].category
	local coreRock = rockAssets.CATEGORIES[coreCategory]
	local coreReach = radius
		+ GameConfig.MAP_GENERATION.DECOR.PLACEMENT.POI_CLEARANCE_STUDS
		+ coreRock.maximumPlacementFootprintRadiusStuds
		+ PLACEMENT.RULE_MARGIN_STUDS
	for _, offset in { -0.5, 0.5 } do
		local coreWorld = makeInputs()
		coreWorld.decorationClusters = {
			{
				assetFamily = "RegolithBoulders",
				placements = {
					{
						placementMode = "Surface",
						x = probeX + coreReach + offset,
						z = 0,
						scale = 1,
						variantIndex = 1,
						rockCategory = coreCategory,
					},
				},
			},
		}
		local _, why =
			CrashedProbePlacement.CheckGeometry(CrashedProbePlacement.BuildContext(coreWorld, metadata), probeX, 0)
		check(
			(why == "Decor") == (offset < 0),
			`a pinned core rock {if offset < 0 then "inside" else "just outside"} its decor clearance`
		)
	end
	refusedBy(function(world)
		world.pois = { { x = probeX + 30, z = 0, footprintRadius = 20 } }
	end, "POI", "another site's apron is refused")
	-- Spacing keeps a margin, since the validator re-measures it in single precision.
	local apronSpacing = radius + 20 + GameConfig.MAP_GENERATION.TERRAIN.POI_PAD_BLEND_STUDS * 2
	for _, extra in { 0, PLACEMENT.RULE_MARGIN_STUDS + 0.01 } do
		local spaced = makeInputs()
		spaced.pois = { { x = probeX + apronSpacing + extra, z = 0, footprintRadius = 20 } }
		local _, why =
			CrashedProbePlacement.CheckGeometry(CrashedProbePlacement.BuildContext(spaced, metadata), probeX, 0)
		check(
			(why == "POI") == (extra == 0),
			`a site exactly at the apron spacing {if extra == 0 then "is" else "past the margin is not"} refused`
		)
	end
	local habitatArchetype: string? = nil
	for archetypeId, archetype in GameConfig.MAP_GENERATION.FORMATIONS.ARCHETYPES :: any do
		if string.find(string.lower(archetypeId), "crater", 1, true) ~= nil then
			for _, familyId in archetype.decorFamilies do
				local family = GameConfig.MAP_GENERATION.DECOR.FAMILIES[familyId]
				if family.primitivePartBudget > 0 and type(family.terrainStamp) ~= "table" then
					habitatArchetype = archetypeId
				end
			end
		end
	end
	check(habitatArchetype ~= nil, "a crater archetype has physical decor")
	refusedBy(function(world)
		world.formations = {
			{
				archetype = habitatArchetype :: string,
				x = probeX,
				z = 0,
				yawRadians = 0,
				radius = 6,
				length = 0,
				width = 0,
				profileParameters = { rimBlendRatio = 0 },
			},
		}
	end, "DecorHabitat", "blanketing a small formation's decor is refused")
	-- The lesson walk: each crew size's nearest Coal, as record-nearest Coal in list order.
	local lesson = makeInputs()
	lesson.resources = {
		{ placementMode = "Surface", resourceType = "Coal", x = 0, z = -125 },
		{ placementMode = "Surface", resourceType = "Iron", x = 0, z = 95 },
		{ placementMode = "Surface", resourceType = "Coal", x = 124, z = 0 },
		{ placementMode = "Surface", resourceType = "Coal", x = -126, z = 0 },
	}
	local lessonContext = CrashedProbePlacement.BuildContext(lesson, metadata)
	local lessonPaths = 0
	for _, entry in lessonContext.segments do
		if entry.segment.kind == "LessonPath" then
			lessonPaths += 1
		end
	end
	check(lessonPaths == 2, "two record-nearest Coal walks (the later, farther Coal is not one)")
	ok, reason = CrashedProbePlacement.CheckGeometry(lessonContext, probeX, 0)
	check(not ok and reason == "LessonPath", "standing in the lesson's walk to its Coal is refused")
	local validation = CrashedProbePlacement.BuildContext(lesson, metadata, { forValidation = true })
	check(#validation.segments == #RAID_DIRECTION_DEGREES, "the validator's context leaves the lesson walk out")
	check(validation.routeMarginStuds == 0, "the validator's corridor rule has no extra margin")
	local decorWorld = makeInputs()
	decorWorld.decorationClusters = {
		{
			assetFamily = "RegolithBoulders",
			placements = { { placementMode = "Surface", x = probeX, z = 12, scale = 1, variantIndex = 1 } },
		},
	}
	check(
		#CrashedProbePlacement.BuildContext(decorWorld, metadata, { forValidation = true }).circles == 0,
		"the validator leaves decor to its exact generic check"
	)
	local far = makeInputs()
	far.resources = { { placementMode = "Surface", resourceType = "Iron", x = 900, z = 0 } }
	check(#CrashedProbePlacement.BuildContext(far, metadata).circles == 0, "far-away things are skipped")
	local blocked = makeInputs()
	blocked.routes = {}
	blocked.raidDirections = {}
	blocked.pois = { { x = 0, z = 0, footprintRadius = 200 } }
	local none, failure =
		CrashedProbePlacement.Find(CrashedProbePlacement.BuildContext(blocked, metadata), flatSurface())
	check(none == nil and failure.reason == "POI", "no room anywhere returns nothing and the main reason")
	check(
		failure.candidates == 2 * PLACEMENT.RADIAL_STEPS * PLACEMENT.ANGLE_STEPS,
		"the search is two bounded passes over the lattice"
	)

	-- Terrain: footprint and sockets, the entrance, the ring around it and the walk from the air.
	local surfaceSite: CrashedProbePlacement.Site = {
		x = probeX,
		z = 0,
		yawRadians = CrashedProbePlacement.GetYaw(inputs.worldSeed, inputs.center, probeX, 0),
		footprintSize = metadata.footprintSize,
		footprintRadius = radius,
	}
	check(CrashedProbePlacement.CheckSurface(context, surfaceSite, flatSurface()), "flat ground is fine")
	local function surfaceRefuses(mutate: (CrashedProbePlacement.Surface) -> (), expected: string, label: string)
		local surface = flatSurface()
		mutate(surface)
		local accepted, why = CrashedProbePlacement.CheckSurface(context, surfaceSite, surface)
		check(not accepted and why == expected, label)
	end
	surfaceRefuses(function(surface)
		surface.baseSlope = function(): number
			return definition.maximumSlopeDegrees + 1
		end
	end, "FootprintSlope", "a steep footprint is refused")
	surfaceRefuses(function(surface)
		surface.finalSlope = function(x: number): number
			return if math.abs(x - probeX) < radius then definition.maximumSlopeDegrees + 1 else 0
		end
	end, "SocketSlope", "steep ground under a socket is refused")
	surfaceRefuses(function(surface)
		surface.finalHeight = function(x: number, z: number): number?
			return if (Vector2.new(x - probeX, z)).Magnitude > 3 then 40 else 32
		end
	end, "EntranceHeight", "an entrance far above or below the ground is refused")
	surfaceRefuses(function(surface)
		surface.finalSlope = function(x: number): number
			return if x > probeX + radius then 40 else 0
		end
	end, "ApronSlope", "a cliff beside the wreck is refused")
	surfaceRefuses(function(surface)
		surface.finalSlope = function(x: number): number
			return if x > 55 and x < 60 then 30 else 0
		end
	end, "WalkSlope", "a crater wall between the air and the wreck is refused")

	-- SiteVisited: once per site instance per run, for every site type.
	local visits = SiteVisitRules.NewState()
	local sites: { SiteVisitRules.Site } = {
		{ instanceId = "CrashedProbe_01", poiId = POI_ID, x = 100, z = 0, footprintRadius = radius, reachable = true },
		{
			instanceId = "CrashedCargoLander_01",
			poiId = "CrashedCargoLander",
			x = 0,
			z = 200,
			footprintRadius = 51,
			reachable = true,
		},
		{
			instanceId = "RoverConvoyWreck_01",
			poiId = "RoverConvoyWreck",
			x = 0,
			z = -500,
			footprintRadius = 64,
			reachable = false,
		},
	}
	local visitRadius = SiteVisitRules.GetVisitRadius(radius)
	check(visitRadius == radius + POIS.SITE_VISIT.RADIUS_MARGIN_STUDS, "visit radius is the footprint plus a margin")
	check(SiteVisitRules.GetVisitRadius(0 / 0) == 0, "a broken footprint never counts a visit")
	local nobody = SiteVisitRules.Scan(visits, sites, { { player = "camp", x = 0, z = 0 } })
	check(#nobody == 0, "standing in camp visits nothing")
	local first = SiteVisitRules.Scan(visits, sites, {
		{ player = "far", x = 0, z = 0 },
		{ player = "a", x = 100 + visitRadius - 0.5, z = 0 },
		{ player = "b", x = 100, z = 1 },
	})
	check(#first == 1 and first[1].site.instanceId == "CrashedProbe_01", "the Probe is visited once")
	check(first[1].player == "a", "against the first crew member found in range")
	check(
		#SiteVisitRules.Scan(visits, sites, { { player = "b", x = 100, z = 0 } }) == 0,
		"a second visit in the same run logs nothing"
	)
	local both = SiteVisitRules.Scan(visits, sites, {
		{ player = "c", x = 0, z = 200 },
		{ player = "d", x = 0, z = -500 },
	})
	check(#both == 1 and both[1].site.poiId == "CrashedCargoLander", "every site type counts; an unrevealed one waits")
	check(not SiteVisitRules.HasVisited(visits, "RoverConvoyWreck_01"), "the unrevealed site is not marked")
	SiteVisitRules.Reset(visits)
	check(
		#SiteVisitRules.Scan(visits, sites, { { player = "e", x = 100, z = 0 } }) == 1,
		"the next run visits it again"
	)
	check(not SiteVisitRules.MarkVisited(visits, ""), "an empty instance id is never marked")
	local fields = SiteVisitRules.GetAnalyticsFields(POI_ID, 3)
	check(#fields == 2 and fields[1] == POI_ID and fields[2] == AnalyticsBuckets.DayBand(3), "site type and day band")
	check(AnalyticsConfig.EVENTS.SiteVisited == "SiteVisited", "SiteVisited is a configured analytics event")

	return { casesTested = cases }
end

return table.freeze(CrashedProbeTests)

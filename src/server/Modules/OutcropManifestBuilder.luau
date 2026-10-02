--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config.OutcropConfig)
local Footprints = require(ReplicatedStorage.Shared.Config.OutcropFootprints)
local Placement = require(ReplicatedStorage.Shared.Modules.OutcropPlacement)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)
type Entry = Types.OutcropManifestEntry
type Sampler = {
	GetSurfaceHeight: (any, number, number) -> number?,
	GetSurfaceNormal: (any, number, number) -> Vector3,
}
local Builder = {}

local function distance(x: number, z: number, otherX: number, otherZ: number): number
	return math.sqrt((x - otherX) ^ 2 + (z - otherZ) ^ 2)
end

local function segmentDistance(x: number, z: number, a: Types.RaidRoutePoint, b: Types.RaidRoutePoint): number
	local dx, dz = b.x - a.x, b.z - a.z
	local squared = dx * dx + dz * dz
	local t = if squared == 0 then 0 else math.clamp(((x - a.x) * dx + (z - a.z) * dz) / squared, 0, 1)
	return distance(x, z, a.x + t * dx, a.z + t * dz)
end

function Builder.Build(
	worldSeed: number,
	center: Vector2,
	sampler: Sampler,
	pois: { Types.POIManifestEntry },
	resources: { Types.ResourceEntry },
	routes: { Types.RaidRoute },
	decoration: { Types.DecorationCluster }
): { Entry }
	local result: { Entry } = {}
	for level, count in Config.COUNT_BY_LEVEL do
		local biome = Config.ASSET_BY_LEVEL[level]
		local contacts = (Footprints :: { [string]: { Vector3 } })[biome]
		local footprintRadius = 0
		for _, point in contacts do
			footprintRadius = math.max(footprintRadius, math.sqrt(point.X ^ 2 + point.Z ^ 2))
		end
		local band = WorldGeometry.GetRevealBand(level)
		local minimumRadius =
			math.max(Config.CAMP_CLEARANCE_STUDS, band.innerRadius + Config.BOUNDARY_CLEARANCE_STUDS + footprintRadius)
		local maximumRadius = band.outerRadius - Config.BOUNDARY_CLEARANCE_STUDS - footprintRadius
		assert(maximumRadius > minimumRadius, "Outcrop reveal band is too narrow")
		local regionalPOIs: { Types.POIManifestEntry } = {}
		for _, poi in pois do
			if poi.revealLevel == level then
				table.insert(regionalPOIs, poi)
			end
		end
		table.sort(regionalPOIs, function(a, b)
			return a.instanceId < b.instanceId
		end)
		local function clear(x: number, z: number): boolean
			local radius = distance(x, z, center.X, center.Y)
			if radius < minimumRadius or radius > maximumRadius then
				return false
			end
			for _, entry in result do
				if distance(x, z, entry.x, entry.z) < Config.MINIMUM_SPACING_STUDS then
					return false
				end
			end
			for _, poi in pois do
				if
					distance(x, z, poi.x, poi.z)
					< poi.footprintRadius + footprintRadius + Config.POI_CLEARANCE_STUDS
				then
					return false
				end
			end
			for _, resource in resources do
				if
					resource.placementMode == "Surface"
					and distance(x, z, resource.x, resource.z)
						< resource.standingRadiusStuds + footprintRadius + Config.RESOURCE_CLEARANCE_STUDS
				then
					return false
				end
			end
			for _, route in routes do
				for i = 2, #route.points do
					if
						segmentDistance(x, z, route.points[i - 1], route.points[i])
						< route.widthStuds * 0.5 + footprintRadius
					then
						return false
					end
				end
			end
			for _, cluster in decoration do
				if cluster.revealLevel ~= level then
					continue
				end
				for _, point in cluster.placements do
					if
						point.placementMode == "Surface"
						and distance(x, z, point.x, point.z)
							< Config.DECOR_CLEARANCE_STUDS * point.scale + footprintRadius
					then
						return false
					end
				end
			end
			return true
		end
		for ordinal = 1, count do
			local id = string.format("Outcrop_L%d_%02d", level, ordinal)
			local seed = SeedUtil.DeriveSeed(worldSeed, id)
			local random = SeedUtil.NewRandom(seed, "Placement")
			local preferred = regionalPOIs[math.ceil(ordinal / Config.PREFERRED_OUTCROPS_PER_POI)]
			local placed: Entry? = nil
			for attempt = 1, Config.PLACEMENT_ATTEMPTS_PER_NODE do
				local angle = random:NextNumber(0, math.pi * 2)
				local radius = random:NextNumber(minimumRadius, maximumRadius)
				local x, z = center.X + math.cos(angle) * radius, center.Y + math.sin(angle) * radius
				-- Reserve half the attempts for the host POI, then allow regional fallback.
				if preferred and attempt <= Config.PLACEMENT_ATTEMPTS_PER_NODE / 2 then
					radius = preferred.footprintRadius
						+ footprintRadius
						+ Config.POI_CLEARANCE_STUDS
						+ random:NextNumber(0, Config.POI_SEARCH_WIDTH_STUDS)
					x, z = preferred.x + math.cos(angle) * radius, preferred.z + math.sin(angle) * radius
				end
				if not clear(x, z) then
					continue
				end
				local fit = Placement.FitSurface(
					x,
					z,
					sampler:GetSurfaceNormal(x, z),
					random:NextNumber(0, math.pi * 2),
					contacts,
					function(sampleX, sampleZ)
						return sampler:GetSurfaceHeight(sampleX, sampleZ)
					end
				)
				if fit then
					placed = {
						id = id,
						biome = biome,
						revealLevel = level,
						localSeed = seed,
						x = x,
						y = fit.y,
						z = z,
						normal = fit.normal,
						yawRadians = fit.yawRadians,
					}
					break
				end
			end
			if placed == nil then
				-- Supplies are optional rewards. Preserve terrain/route clearance rather than
				-- aborting the required world; the runtime publisher reports regional shortfalls.
				break
			end
			table.insert(result, placed)
		end
	end
	return result
end
return table.freeze(Builder)

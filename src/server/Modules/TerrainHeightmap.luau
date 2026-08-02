--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)

type TerrainFeature = Types.TerrainFeature
type POIManifestEntry = Types.POIManifestEntry
type WorldManifest = Types.WorldManifest

export type Sampler = {
	GetSurfaceHeight: (self: Sampler, x: number, z: number) -> number?,
	GetMaterial: (self: Sampler, x: number, z: number) -> Enum.Material,
	GetSlopeDegrees: (self: Sampler, x: number, z: number, sampleDistance: number?) -> number,
}

type Pad = {
	poi: POIManifestEntry,
	targetHeight: number,
}

local TerrainHeightmap = {}
local SamplerMethods = {}

local MAP = GameConfig.MAP_GENERATION
local TERRAIN = MAP.TERRAIN
local PLACEMENT = MAP.PLACEMENT
local EPSILON = 1e-6
local PLAYABLE_RADIUS = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS)
local TERRAIN_RADIUS = PLAYABLE_RADIUS + TERRAIN.BACKING_MARGIN_STUDS

local function smoothstep(value: number): number
	local clamped = math.clamp(value, 0, 1)
	return clamped * clamped * (3 - 2 * clamped)
end

local function rotateIntoLocal(delta: Vector2, yawRadians: number): Vector2
	local cosine = math.cos(yawRadians)
	local sine = math.sin(yawRadians)
	return Vector2.new(delta.X * cosine + delta.Y * sine, -delta.X * sine + delta.Y * cosine)
end

local function distanceToOrientedSegment(point: Vector2, feature: TerrainFeature): number
	local direction = Vector2.new(math.cos(feature.yawRadians), math.sin(feature.yawRadians))
	local center = Vector2.new(feature.x, feature.z)
	local halfLength = feature.length * 0.5
	local startPoint = center - direction * halfLength
	local endPoint = center + direction * halfLength
	local segment = endPoint - startPoint
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - center).Magnitude
	end
	local progress = math.clamp((point - startPoint):Dot(segment) / lengthSquared, 0, 1)
	return (point - (startPoint + segment * progress)).Magnitude
end

local function distanceToBox(point: Vector2, poi: POIManifestEntry): number
	local localPoint = rotateIntoLocal(point - Vector2.new(poi.x, poi.z), poi.yawRadians)
	local half = poi.footprintSize * 0.5
	local outside =
		Vector2.new(math.max(math.abs(localPoint.X) - half.X, 0), math.max(math.abs(localPoint.Y) - half.Y, 0))
	return outside.Magnitude
end

local function getCorridorWeight(point: Vector2, manifest: WorldManifest): number
	local center = manifest.center
	local halfWidth = PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5 + PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
	local shoulder = PLACEMENT.RAID_CORRIDOR_SHOULDER_STUDS
	local bestWeight = 0
	for _, rawDirection in manifest.raidDirections do
		if rawDirection.Magnitude > EPSILON then
			local direction = rawDirection.Unit
			local delta = point - center
			local along = delta:Dot(direction)
			local endBlend = PLACEMENT.RAID_CORRIDOR_END_BLEND_STUDS
			if along >= 0 and along <= PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS + endBlend then
				local perpendicular = math.abs(delta:Dot(Vector2.new(-direction.Y, direction.X)))
				local lateralWeight = 1 - smoothstep((perpendicular - halfWidth) / shoulder)
				local endWeight = 1 - smoothstep((along - PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS) / endBlend)
				local weight = lateralWeight * endWeight
				bestWeight = math.max(bestWeight, weight)
			end
		end
	end
	return bestWeight
end

local function applyFeature(height: number, point: Vector2, feature: TerrainFeature): number
	local center = Vector2.new(feature.x, feature.z)
	if feature.kind == "FlatBasin" then
		local ratio = (point - center).Magnitude / feature.radius
		if ratio < 1 then
			local weight = 1 - smoothstep(ratio)
			return height + (TERRAIN.BASE_SURFACE_Y - height) * weight
		end
		return height
	elseif feature.kind == "ShallowCrater" then
		local ratio = (point - center).Magnitude / feature.radius
		local rimBlendRatio = TERRAIN.CRATER_RIM_BLEND_RATIO
		if ratio > 1 + rimBlendRatio then
			return height
		end
		local componentSlope = math.tan(math.rad(TERRAIN.MAX_FEATURE_SLOPE_DEGREES * 0.5))
		local bowlMagnitude = math.min(feature.magnitude, componentSlope * feature.radius / 1.5)
		local bowl = if ratio < 1 then -bowlMagnitude * (1 - smoothstep(ratio)) else 0
		local rimMagnitude = math.min(feature.rimHeight, componentSlope * (rimBlendRatio * feature.radius) / 1.5)
		local rim = rimMagnitude * (1 - smoothstep(math.abs(ratio - 1) / rimBlendRatio))
		return height + bowl + rim
	elseif feature.kind == "LowRidge" or feature.kind == "ShallowTrench" then
		local halfWidth = feature.width * 0.5
		local distance = distanceToOrientedSegment(point, feature)
		if distance >= halfWidth then
			return height
		end
		local weight = smoothstep(1 - distance / halfWidth)
		local maximumMagnitude = math.tan(math.rad(TERRAIN.MAX_FEATURE_SLOPE_DEGREES)) * halfWidth / 1.5
		local magnitude = math.min(feature.magnitude, maximumMagnitude)
		local signedMagnitude = if feature.kind == "LowRidge" then magnitude else -magnitude
		return height + signedMagnitude * weight
	end
	return height
end

local function sampleUnpadded(self: any, x: number, z: number): number?
	local point = Vector2.new(x, z)
	local distanceFromCenter = (point - self.manifest.center).Magnitude
	if distanceFromCenter > TERRAIN_RADIUS then
		return nil
	end
	if distanceFromCenter <= TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS then
		return TERRAIN.BASE_SURFACE_Y
	end
	local macro = math.noise(
		(x + self.macroOffset.X) / TERRAIN.MACRO_WAVELENGTH_STUDS,
		(z + self.macroOffset.Y) / TERRAIN.MACRO_WAVELENGTH_STUDS,
		self.macroZ
	)
	local detail = math.noise(
		(x + self.detailOffset.X) / TERRAIN.DETAIL_WAVELENGTH_STUDS,
		(z + self.detailOffset.Y) / TERRAIN.DETAIL_WAVELENGTH_STUDS,
		self.detailZ
	)
	local height = TERRAIN.BASE_SURFACE_Y
		+ macro * TERRAIN.MACRO_AMPLITUDE_STUDS
		+ detail * TERRAIN.DETAIL_AMPLITUDE_STUDS
	for _, feature in self.manifest.terrainFeatures do
		height = applyFeature(height, point, feature)
	end
	local blendProgress = (distanceFromCenter - TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS)
		/ TERRAIN.CENTRAL_BLEND_WIDTH_STUDS
	if blendProgress < 1 then
		height = TERRAIN.BASE_SURFACE_Y + (height - TERRAIN.BASE_SURFACE_Y) * smoothstep(blendProgress)
	end
	local corridorWeight = getCorridorWeight(point, self.manifest)
	if corridorWeight > 0 then
		height += (TERRAIN.BASE_SURFACE_Y - height) * corridorWeight
	end
	return math.clamp(height, TERRAIN.MIN_SURFACE_Y, TERRAIN.MAX_SURFACE_Y)
end

function SamplerMethods.GetSurfaceHeight(self: any, x: number, z: number): number?
	local height = sampleUnpadded(self, x, z)
	if height == nil then
		return nil
	end
	local point = Vector2.new(x, z)
	for _, pad in self.pads do
		local distance = distanceToBox(point, pad.poi)
		if distance <= TERRAIN.POI_PAD_BLEND_STUDS then
			local weight = 1 - smoothstep(distance / TERRAIN.POI_PAD_BLEND_STUDS)
			height += (pad.targetHeight - height) * weight
		end
	end
	return math.clamp(height, TERRAIN.MIN_SURFACE_Y, TERRAIN.MAX_SURFACE_Y)
end

function SamplerMethods.GetMaterial(self: any, x: number, z: number): Enum.Material
	local point = Vector2.new(x, z)
	for _, feature in self.manifest.terrainFeatures do
		if
			feature.kind == "ShallowCrater"
			and (point - Vector2.new(feature.x, feature.z)).Magnitude <= feature.radius
		then
			return TERRAIN.CRATER_MATERIAL
		elseif feature.kind == "LowRidge" and distanceToOrientedSegment(point, feature) <= feature.width * 0.5 then
			return TERRAIN.RIDGE_MATERIAL
		end
	end
	return TERRAIN.PRIMARY_MATERIAL
end

function SamplerMethods.GetSlopeDegrees(self: any, x: number, z: number, sampleDistance: number?): number
	local distance = sampleDistance or TERRAIN.VOXEL_RESOLUTION_STUDS
	local centerHeight = self:GetSurfaceHeight(x, z)
	if centerHeight == nil then
		return 0
	end
	local maximumGrade = 0
	for _, offset in
		{
			Vector2.new(distance, 0),
			Vector2.new(-distance, 0),
			Vector2.new(0, distance),
			Vector2.new(0, -distance),
			Vector2.new(distance, distance),
			Vector2.new(distance, -distance),
			Vector2.new(-distance, distance),
			Vector2.new(-distance, -distance),
		}
	do
		local neighbor = self:GetSurfaceHeight(x + offset.X, z + offset.Y)
		if neighbor ~= nil then
			maximumGrade = math.max(maximumGrade, math.abs(neighbor - centerHeight) / offset.Magnitude)
		end
	end
	return math.deg(math.atan(maximumGrade))
end

function TerrainHeightmap.new(manifest: WorldManifest, includePOIPads: boolean?): Sampler
	local macroSeed = SeedUtil.DeriveSeed(manifest.worldSeed, "Terrain:Macro")
	local detailSeed = SeedUtil.DeriveSeed(manifest.worldSeed, "Terrain:Detail")
	local self: any = setmetatable({
		manifest = manifest,
		macroOffset = Vector2.new(macroSeed % 100_003, math.floor(macroSeed / 97) % 100_019),
		detailOffset = Vector2.new(detailSeed % 100_043, math.floor(detailSeed / 89) % 100_049),
		macroZ = (macroSeed % 10_000) / 100,
		detailZ = (detailSeed % 10_000) / 100,
		pads = {},
	}, { __index = SamplerMethods })
	local pads: { Pad } = self.pads
	if includePOIPads ~= false then
		for _, poi in manifest.pois do
			local targetHeight = sampleUnpadded(self, poi.x, poi.z)
			if targetHeight == nil then
				error(`[TerrainHeightmap] POI {poi.instanceId} has no Terrain surface`, 2)
			end
			table.insert(pads, {
				poi = poi,
				targetHeight = targetHeight,
			})
		end
	end
	return self :: Sampler
end

return table.freeze(TerrainHeightmap)

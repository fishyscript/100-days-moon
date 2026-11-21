--!strict

local GameConfig = require(script.Parent.Parent.Config.GameConfig)

export type RevealBand = {
	level: number,
	innerRadius: number,
	outerRadius: number,
}

type CurveConfig = {
	startValue: number,
	endValue: number,
	overrides: { [number]: number },
	label: string,
}

local WorldGeometry = {}

local LEVEL_COUNT = #GameConfig.GENERATOR.LEVELS
local physicalShieldRadii: { number } = {}
local revealRadii: { number } = {}
local revealBands: { RevealBand } = {}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function validateLevel(level: number)
	if not isFinite(level) or level % 1 ~= 0 or level < 1 or level > LEVEL_COUNT then
		error(`[WorldGeometry] Generator level must be an integer from 1 through {LEVEL_COUNT}; received {level}`, 3)
	end
end

local function getNonnegativeRaidValue(key: string): number
	local value = (GameConfig.RAIDS :: any)[key]
	if type(value) ~= "number" or not isFinite(value) or value < 0 then
		error(`[WorldGeometry] RAIDS.{key} must be finite and non-negative`, 3)
	end
	return value
end

local function buildCurve(config: CurveConfig): { number }
	if LEVEL_COUNT < 2 then
		error("[WorldGeometry] At least two generator levels are required to define a growth curve", 3)
	end
	if
		not isFinite(config.startValue)
		or config.startValue <= 0
		or not isFinite(config.endValue)
		or config.endValue <= config.startValue
	then
		error(`[WorldGeometry] {config.label} endpoints must be finite, positive, and increasing`, 3)
	end

	for level, overrideValue in config.overrides do
		if
			type(level) ~= "number"
			or not isFinite(level)
			or level % 1 ~= 0
			or level <= 1
			or level >= LEVEL_COUNT
			or type(overrideValue) ~= "number"
			or not isFinite(overrideValue)
			or overrideValue <= 0
		then
			error(
				`[WorldGeometry] {config.label} overrides must map intermediate integer levels to positive finite values`,
				3
			)
		end
	end

	local values: { number } = table.create(LEVEL_COUNT)
	local growthFactor = (config.endValue / config.startValue) ^ (1 / (LEVEL_COUNT - 1))
	for level = 1, LEVEL_COUNT do
		local value = config.startValue * growthFactor ^ (level - 1)
		if level == LEVEL_COUNT then
			-- Preserve the configured endpoint exactly instead of accumulating floating-point drift.
			value = config.endValue
		end
		local overrideValue = config.overrides[level]
		if overrideValue ~= nil then
			value = overrideValue
		end
		values[level] = value

		local previousValue = values[level - 1]
		if previousValue ~= nil and value <= previousValue then
			error(`[WorldGeometry] {config.label} must increase at every generator level`, 3)
		end
	end

	return values
end

local physicalShieldConfig: any = GameConfig.PHYSICAL_SHIELD
local mapRevealConfig: any = GameConfig.MAP_REVEAL
if type(physicalShieldConfig) ~= "table" then
	error("[WorldGeometry] GameConfig.PHYSICAL_SHIELD must be a table", 2)
end
if type(mapRevealConfig) ~= "table" then
	error("[WorldGeometry] GameConfig.MAP_REVEAL must be a table", 2)
end
if type(physicalShieldConfig.INTERMEDIATE_LEVEL_OVERRIDES) ~= "table" then
	error("[WorldGeometry] PHYSICAL_SHIELD.INTERMEDIATE_LEVEL_OVERRIDES must be a table", 2)
end
if type(mapRevealConfig.INTERMEDIATE_LEVEL_OVERRIDES) ~= "table" then
	error("[WorldGeometry] MAP_REVEAL.INTERMEDIATE_LEVEL_OVERRIDES must be a table", 2)
end

physicalShieldRadii = buildCurve({
	startValue = physicalShieldConfig.START_RADIUS_STUDS,
	endValue = physicalShieldConfig.END_RADIUS_STUDS,
	overrides = physicalShieldConfig.INTERMEDIATE_LEVEL_OVERRIDES,
	label = "physical shield radius",
})

local revealDiameters = buildCurve({
	startValue = mapRevealConfig.START_DIAMETER_STUDS,
	endValue = mapRevealConfig.END_DIAMETER_STUDS,
	overrides = mapRevealConfig.INTERMEDIATE_LEVEL_OVERRIDES,
	label = "map reveal diameter",
})

for level = 1, LEVEL_COUNT do
	local outerRadius = revealDiameters[level] * 0.5
	revealRadii[level] = outerRadius
	revealBands[level] = table.freeze({
		level = level,
		innerRadius = if level == 1 then 0 else revealRadii[level - 1],
		outerRadius = outerRadius,
	})
end

table.freeze(physicalShieldRadii)
table.freeze(revealRadii)
table.freeze(revealBands)

function WorldGeometry.GetPhysicalShieldRadius(level: number): number
	validateLevel(level)
	return physicalShieldRadii[level]
end

function WorldGeometry.GetMaximumRequiredContentRadius(level: number): number
	validateLevel(level)
	local oxygen: any = GameConfig.OXYGEN
	local sprint: any = GameConfig.SPRINT
	local placement: any = GameConfig.MAP_GENERATION.PLACEMENT
	local outsideTravelStuds = oxygen.PLANNED_CRAFTED_TANK_MAX
		/ (oxygen.DRAIN_PER_SECOND * oxygen.PLANNING_SPRINT_DRAIN_MULTIPLIER)
		* sprint.SPRINT_SPEED
		* 0.5
		* (1 - placement.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO)
	return physicalShieldRadii[level] + outsideTravelStuds
end

function WorldGeometry.GetRevealRadius(level: number): number
	validateLevel(level)
	return revealRadii[level]
end

function WorldGeometry.GetRevealBand(level: number): RevealBand
	validateLevel(level)
	return revealBands[level]
end

function WorldGeometry.IsRequiredContentPointWithinDomain(point: Vector2, center: Vector2, level: number): boolean
	local distanceFromCenter = (point - center).Magnitude
	local band = WorldGeometry.GetRevealBand(level)
	return distanceFromCenter >= band.innerRadius
		and distanceFromCenter <= band.outerRadius
		and distanceFromCenter <= WorldGeometry.GetMaximumRequiredContentRadius(level)
end

function WorldGeometry.GetRaidSpawnCenterDistance(level: number): number
	validateLevel(level)
	return physicalShieldRadii[level]
		+ getNonnegativeRaidValue("SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS")
		+ getNonnegativeRaidValue("SPAWN_OFFSET_MAX_RADIUS_STUDS")
		+ getNonnegativeRaidValue("SPAWN_CENTER_EXTRA_CLEARANCE_STUDS")
end

function WorldGeometry.GetRaidFurthestSpawnDistance(level: number): number
	return WorldGeometry.GetRaidSpawnCenterDistance(level) + getNonnegativeRaidValue("SPAWN_OFFSET_MAX_RADIUS_STUDS")
end

function WorldGeometry.IsPOIRouteClearanceSafe(
	routeDistanceStuds: number,
	footprintRadiusStuds: number,
	terrainAdjustmentRadiusStuds: number,
	routeWidthStuds: number,
	positionToleranceStuds: number
): boolean
	return routeDistanceStuds + positionToleranceStuds
		>= footprintRadiusStuds + terrainAdjustmentRadiusStuds + routeWidthStuds * 0.5
end

return table.freeze(WorldGeometry)

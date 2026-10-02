--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config.OutcropConfig)
local Footprints = require(ReplicatedStorage.Shared.Config.OutcropFootprints)
local Placement = require(ReplicatedStorage.Shared.Modules.OutcropPlacement)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)
local Validator = {}

local function finite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

function Validator.Validate(
	worldSeed: number,
	center: Vector2,
	entries: { Types.OutcropManifestEntry },
	heightAt: ((number, number) -> number?)?
)
	local counts: { [number]: number } = {}
	local ids: { [string]: boolean } = {}
	for index, entry in entries do
		local level = entry.revealLevel
		assert(Config.COUNT_BY_LEVEL[level] ~= nil, `Invalid outcrop level: {entry.id}`)
		assert(entry.biome == Config.ASSET_BY_LEVEL[level], `Wrong outcrop biome: {entry.id}`)
		assert(not ids[entry.id], `Duplicate outcrop: {entry.id}`)
		ids[entry.id] = true
		counts[level] = (counts[level] or 0) + 1
		assert(entry.localSeed == SeedUtil.DeriveSeed(worldSeed, entry.id), `Invalid outcrop seed: {entry.id}`)
		assert(
			finite(entry.x) and finite(entry.y) and finite(entry.z) and finite(entry.yawRadians),
			`Invalid outcrop position: {entry.id}`
		)
		assert(
			finite(entry.normal.Magnitude)
				and math.abs(entry.normal.Magnitude - 1) < 1e-5
				and entry.normal.Y >= math.cos(math.rad(Config.MAXIMUM_SLOPE_DEGREES)),
			`Invalid outcrop normal: {entry.id}`
		)
		local contacts = (Footprints :: { [string]: { Vector3 } })[entry.biome]
		local footprintRadius = 0
		for _, point in contacts do
			footprintRadius = math.max(footprintRadius, math.sqrt(point.X ^ 2 + point.Z ^ 2))
		end
		local band = WorldGeometry.GetRevealBand(level)
		local radius = Vector2.new(entry.x - center.X, entry.z - center.Y).Magnitude
		assert(
			radius
					>= math.max(
						Config.CAMP_CLEARANCE_STUDS,
						band.innerRadius + Config.BOUNDARY_CLEARANCE_STUDS + footprintRadius
					)
				and radius <= band.outerRadius - Config.BOUNDARY_CLEARANCE_STUDS - footprintRadius,
			`Outcrop outside its band: {entry.id}`
		)
		for earlier = 1, index - 1 do
			local other = entries[earlier]
			assert(
				Vector2.new(entry.x - other.x, entry.z - other.z).Magnitude >= Config.MINIMUM_SPACING_STUDS,
				`Outcrop overlap: {entry.id}`
			)
		end
		if heightAt then
			local fit = Placement.FitSurface(entry.x, entry.z, entry.normal, entry.yawRadians, contacts, heightAt)
			assert(fit and math.abs(fit.y - entry.y) < 1e-4, `Outcrop ground contact mismatch: {entry.id}`)
		end
	end
	for level, expected in Config.COUNT_BY_LEVEL do
		local actual = counts[level] or 0
		assert(actual <= expected, `Too many outcrops at level {level}: {actual} exceeds {expected}`)
		for ordinal = 1, actual do
			assert(ids[string.format("Outcrop_L%d_%02d", level, ordinal)], "Missing stable outcrop identity")
		end
	end
end

return table.freeze(Validator)

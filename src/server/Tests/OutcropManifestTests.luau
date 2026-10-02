--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Builder = require(script.Parent.Parent.Modules.OutcropManifestBuilder)
local Validator = require(script.Parent.Parent.Modules.OutcropManifestValidator)
local Config = require(ReplicatedStorage.Shared.Config.OutcropConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local sampler = {
		GetSurfaceHeight = function(_self: any, _x: number, _z: number): number
			return 10
		end,
		GetSurfaceNormal = function(_self: any, _x: number, _z: number): Vector3
			return Vector3.new(0, 1, 0)
		end,
	}
	local cases = 0
	local blocked = Builder.Build(104729, Vector2.new(0, 0), {
		GetSurfaceHeight = function(): number?
			return nil
		end,
		GetSurfaceNormal = function(): Vector3
			return Vector3.new(0, 1, 0)
		end,
	}, {}, {}, {}, {})
	assert(#blocked == 0, "Optional buried supplies must not prevent a world from loading when no safe surface exists")
	Validator.Validate(104729, Vector2.new(0, 0), blocked)
	cases += 1
	for _, seed in { 104729, 151091449, 9302026 } do
		local a = Builder.Build(seed, Vector2.new(0, 0), sampler, {}, {}, {}, {})
		local b = Builder.Build(seed, Vector2.new(0, 0), sampler, {}, {}, {}, {})
		assert(#a == 50, "Expected fifty outcrops on unobstructed terrain")
		Validator.Validate(seed, Vector2.new(0, 0), a, function()
			return 10
		end)
		for field, invalid in { x = math.huge, y = 40, revealLevel = 6, localSeed = 0, biome = "Unknown" } do
			local corrupted = table.clone(a)
			local entry: any = table.clone(a[1])
			entry[field] = invalid
			corrupted[1] = entry
			assert(not pcall(Validator.Validate, seed, Vector2.new(0, 0), corrupted, function()
				return 10
			end), `Accepted corrupt outcrop {field}`)
			cases += 1
		end
		cases += 1
		local levels = { 0, 0, 0, 0, 0 }
		for index, entry in a do
			levels[entry.revealLevel] += 1
			assert(entry.id == b[index].id and entry.x == b[index].x and entry.z == b[index].z, "Seeded layout drift")
			local band = WorldGeometry.GetRevealBand(entry.revealLevel)
			local radius = math.sqrt(entry.x ^ 2 + entry.z ^ 2)
			assert(
				radius >= math.max(Config.CAMP_CLEARANCE_STUDS, band.innerRadius + Config.BOUNDARY_CLEARANCE_STUDS),
				"Inner clearance"
			)
			assert(radius <= band.outerRadius - Config.BOUNDARY_CLEARANCE_STUDS, "Outer clearance")
			for earlier = 1, index - 1 do
				local other = a[earlier]
				assert(
					math.sqrt((entry.x - other.x) ^ 2 + (entry.z - other.z) ^ 2) >= Config.MINIMUM_SPACING_STUDS,
					"Outcrop overlap"
				)
				cases += 1
			end
			cases += 3
		end
		for level, count in levels do
			assert(count == Config.COUNT_BY_LEVEL[level], "Region count drift")
			cases += 1
		end
	end
	return { casesTested = cases }
end
return table.freeze(Tests)

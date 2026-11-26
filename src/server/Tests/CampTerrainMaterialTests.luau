--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)

-- These checks describe the Terrain sampler, so they pin Terrain mode whatever GROUND_MODE ships
-- (docs/specs/flat-ground.md); the flat ground has its own tests.
local function inTerrainMode<T>(run: () -> T): T
	TerrainHeightmap.SetGroundModeOverrideForTests("Terrain")
	local ok, result = xpcall(run, debug.traceback)
	TerrainHeightmap.SetGroundModeOverrideForTests(nil)
	if not ok then
		error(result, 0)
	end
	return result
end
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)

local Tests = {}

local function makeManifest(center: Vector2): Types.WorldManifest
	return {
		worldSeed = 104729,
		center = center,
		formations = {
			{
				id = "CampMaterialBasin",
				archetype = "DarkBasin",
				materialFamily = "DarkBasalt",
				x = center.X,
				z = center.Y,
				yawRadians = 0,
				radius = 240,
				length = 0,
				width = 0,
				depth = 8,
				height = 0,
				rimHeight = 0,
				profileParameters = {},
			},
		},
		terrainFeatures = {},
		raidDirections = {},
		raidRoutes = {},
		decorationClusters = {},
		pois = {},
	} :: any
end

local function runTerrainChecks(): { checks: number }
	local checks = 0
	local cases = {
		{ offset = Vector2.zero, material = Enum.Material.Slate },
		{ offset = Vector2.new(96, 0), material = Enum.Material.Slate },
		{ offset = Vector2.new(-96, 0), material = Enum.Material.Slate },
		{ offset = Vector2.new(0, 96), material = Enum.Material.Slate },
		{ offset = Vector2.new(0, -96), material = Enum.Material.Slate },
		{ offset = Vector2.new(60, 60), material = Enum.Material.Slate },
		{ offset = Vector2.new(-60, -60), material = Enum.Material.Slate },
		{ offset = Vector2.new(96.01, 0), material = Enum.Material.Basalt },
		{ offset = Vector2.new(-96.01, 0), material = Enum.Material.Basalt },
		{ offset = Vector2.new(0, 96.01), material = Enum.Material.Basalt },
		{ offset = Vector2.new(0, -96.01), material = Enum.Material.Basalt },
		{ offset = Vector2.new(80, 80), material = Enum.Material.Basalt },
		{ offset = Vector2.new(160, 0), material = Enum.Material.Basalt },
	}
	for _, center in { Vector2.zero, Vector2.new(512, -384) } do
		local manifest = makeManifest(center)
		local indexed = TerrainHeightmap.new(manifest, false)
		local fullScan = TerrainHeightmap.new(manifest, false, false)
		for _, case in cases do
			local point = center + case.offset
			assert(
				indexed:GetMaterial(point.X, point.Y) == case.material,
				`Camp material must cover only the 96-stud disk at {center}; offset {case.offset}`
			)
			assert(
				fullScan:GetMaterial(point.X, point.Y) == case.material,
				"Camp material must match with and without the formation spatial index"
			)
			checks += 2
		end
		for _, offset in { Vector2.zero, Vector2.new(40, 0), Vector2.new(0, -40) } do
			local point = center + offset
			assert(
				indexed:GetSurfaceHeight(point.X, point.Y) == GameConfig.MAP_GENERATION.TERRAIN.BASE_SURFACE_Y,
				"The camp material must preserve the stable camp ground height"
			)
			assert(indexed:GetSlopeDegrees(point.X, point.Y) == 0, "Camp ground must remain flat")
			checks += 2
		end
	end
	return { checks = checks }
end

function Tests.Run(): { checks: number }
	return inTerrainMode(runTerrainChecks)
end

return table.freeze(Tests)

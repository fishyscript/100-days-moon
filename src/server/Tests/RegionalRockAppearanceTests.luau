--!strict

local ServerStorage = game:GetService("ServerStorage")
local ImportedRockPublisher = require(script.Parent.Parent.Modules.ImportedRockPublisher)
local RockAssetRegistry = require(script.Parent.Parent.Modules.RockAssetRegistry)

local Tests = {}

function Tests.Run(): { checks: number }
	local container = Instance.new("Folder")
	container.Name = "__RegionalRockAppearanceTests"
	container.Parent = ServerStorage
	local checks = 0
	local function expect(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local function folder(name: string, parent: Instance): Folder
		local result = Instance.new("Folder")
		result.Name = name
		result.Parent = parent
		return result
	end
	local ok, failure = xpcall(function()
		local assets = folder("Assets", container)
		local category = folder("Loose_Medium", folder("Loose", folder("Rocks", assets)))
		local function source(name: string, family: string): MeshPart
			local mesh = Instance.new("MeshPart")
			mesh.Name = name
			mesh.Size = Vector3.new(4, 3, 4)
			mesh.Color = Color3.fromRGB(90, 110, 130)
			mesh:SetAttribute("LunarSharedMaterial", true)
			mesh:SetAttribute("LunarMaterialFamily", family)
			local appearance = Instance.new("SurfaceAppearance")
			appearance.Color = Color3.fromRGB(80, 90, 100)
			appearance.Parent = mesh
			mesh.Parent = category
			return mesh
		end
		local basalt = source("A_Basalt", "basalt")
		local bedrock = source("B_Bedrock", "bedrock")
		local registry = RockAssetRegistry.BuildFromAssetsRoot(assets, false)
		local signature = registry.sourceSignature
		bedrock:SetAttribute("LunarMaterialFamily", "regolith")
		expect(
			RockAssetRegistry.BuildFromAssetsRoot(assets, false).sourceSignature ~= signature,
			"Material-family changes must invalidate cached publication"
		)
		bedrock:SetAttribute("LunarMaterialFamily", "bedrock")
		bedrock:SetAttribute("LunarSharedMaterial", false)
		expect(
			RockAssetRegistry.BuildFromAssetsRoot(assets, false).sourceSignature ~= signature,
			"Shared-material opt-in must invalidate cached publication"
		)
		bedrock:SetAttribute("LunarSharedMaterial", true)
		local sampler = {
			GetSurfaceHeight = function(_self: any, _x: number, _z: number): number
				return 100
			end,
			GetSurfaceNormal = function(_self: any, _x: number, _z: number, _distance: number?): Vector3
				return Vector3.yAxis
			end,
			GetMaterial = function(_self: any, _x: number, _z: number): Enum.Material
				return Enum.Material.Basalt
			end,
		}
		for seed = 1, 8 do
			for _, family in { "EjectaSlabs", "BasaltShards" } do
				local clusters: { ImportedRockPublisher.DecorationCluster } = {
					{
						id = "FamilyTest",
						assetFamily = family,
						revealLevel = 1,
						sectorId = "Sector_Test",
						collisionClass = "None",
						placements = {
							{
								placementMode = "Surface",
								x = 0,
								z = 0,
								yawRadians = 0,
								scale = 1.25,
								variantIndex = 1,
								rockCategory = "Loose_Medium",
							},
						},
					},
				}
				local output = folder(`Output{seed}_{family}`, container)
				local budget = ImportedRockPublisher.PreflightBudget({
					worldSeed = seed,
					clusters = clusters,
					registry = registry,
				})
				local report = ImportedRockPublisher.PublishLevel({
					parent = output,
					revealLevel = 1,
					manifestDigest = `test{seed}`,
					worldSeed = seed,
					clusters = clusters,
					registry = registry,
					sampler = sampler,
				})
				expect(
					report.placedCount == 1 and budget.maximumPublishedPartCount == report.partCount,
					"Preflight/publication must agree"
				)
				local generated: MeshPart? = output:FindFirstChildWhichIsA("MeshPart", true)
				assert(generated ~= nil)
				local wanted = if family == "EjectaSlabs" then "bedrock" else "basalt"
				expect(
					generated:GetAttribute("LunarMaterialFamily") == wanted,
					"Regional family chose the wrong texture"
				)
				expect(
					generated.Size == Vector3.new(4, 3, 4),
					"Shared material must retain authored 12-stud UV density"
				)
				expect(generated.Color == Color3.new(1, 1, 1), "Shared mesh tint must be white")
				local appearance = generated:FindFirstChildOfClass("SurfaceAppearance")
				expect(
					appearance ~= nil and appearance.Color == Color3.new(1, 1, 1),
					"Shared surface tint must be white"
				)
			end
		end
		expect(basalt.Color == Color3.fromRGB(90, 110, 130), "Source asset must not be recolored")
		expect(bedrock.Size == Vector3.new(4, 3, 4), "Source asset must not be scaled")
	end, debug.traceback)
	container:Destroy()
	assert(ok, tostring(failure))
	return { checks = checks }
end

return Tests

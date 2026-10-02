--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldDiagnosticsPublisher = require(script.Parent.Parent.Modules.WorldDiagnosticsPublisher)

export type TestReport = {
	expectationsChecked: number,
	partsPublished: number,
	rejectionMarkersPublished: number,
	terrainRegionsObserved: number,
	cleanupConfirmed: boolean,
}

local WorldDiagnosticsPublisherTests = {}

local TEST_CONTAINER_NAME = "__WorldDiagnosticsPublisherTests"
local EPSILON = 1e-4
local expectationsChecked = 0

local function expect(condition: boolean, message: string)
	expectationsChecked += 1
	if not condition then
		error(`[WorldDiagnosticsPublisherTests] {message}`, 3)
	end
end

local function findDiagnosticPart(root: Instance, category: string, attribute: string?, value: any?): BasePart?
	for _, descendant in root:GetDescendants() do
		if
			descendant:IsA("BasePart")
			and descendant:GetAttribute("DiagnosticCategory") == category
			and (attribute == nil or descendant:GetAttribute(attribute) == value)
		then
			return descendant
		end
	end
	return nil
end

local function makeRockRoot(parent: Instance): (Folder, Part)
	local root = Instance.new("Folder")
	root.Name = "ImportedRocks"
	root:SetAttribute("SourceSignature", "synthetic-assets-v1")
	root:SetAttribute("PlacedCount", 2)
	root.Parent = parent

	local model = Instance.new("Model")
	model.Name = "ModelRock"
	model:SetAttribute("GeneratedEnvironmentAsset", true)
	model:SetAttribute("SourceAssetName", "Formation_Source")
	model:SetAttribute("RockCategory", "Formation_Medium")
	model:SetAttribute("TerrainRegionType", "Slate")
	model:SetAttribute("PlacementX", 0)
	model:SetAttribute("PlacementZ", 0)
	model:SetAttribute("RockFootprintRadius", 4)
	model:SetAttribute("RockVisualFootprintRadius", 3.5)
	model.Parent = root
	local modelPart = Instance.new("Part")
	modelPart.Name = "Visual"
	modelPart.Size = Vector3.new(8, 5, 4)
	modelPart.CFrame = CFrame.new(0, 4, 0) * CFrame.Angles(0, math.rad(20), 0)
	modelPart.Parent = model

	local mesh = Instance.new("MeshPart")
	mesh.Name = "LooseRock"
	mesh.Size = Vector3.new(3, 2, 5)
	mesh.CFrame = CFrame.new(24, 2, -8)
	mesh:SetAttribute("GeneratedEnvironmentAsset", true)
	mesh:SetAttribute("SourceAssetName", "Loose_Source")
	mesh:SetAttribute("RockCategory", "Loose_Medium")
	mesh:SetAttribute("TerrainRegionType", "Basalt")
	mesh:SetAttribute("PlacementX", 24)
	mesh:SetAttribute("PlacementZ", -8)
	mesh:SetAttribute("RockFootprintRadius", 3)
	mesh:SetAttribute("RockVisualFootprintRadius", 2.5)
	mesh.Parent = root

	return root, modelPart
end

local function makeRequest(parent: Instance, rockRoot: Instance): WorldDiagnosticsPublisher.PublishRequest
	local poiRadius = Vector2.new(20, 40).Magnitude * 0.5
	local manifest = {
		worldSeed = 104729,
		digest = "diagnostic-test-manifest",
		center = Vector2.zero,
		formations = {},
		sectors = {},
		resources = {},
		caves = {},
		decorationClusters = {},
		raidRoutes = {},
		pois = {
			{
				instanceId = "TestPOI_01",
				poiId = "CrashedCargoLander",
				variantId = "A",
				assetName = "TestPOI",
				contentProfileId = "CrashedCargoLander",
				revealLevel = 2,
				localSeed = 1,
				x = 32,
				z = 48,
				yawRadians = math.rad(30),
				footprintSize = Vector2.new(20, 40),
				footprintRadius = poiRadius,
			},
		},
	} :: any
	local sampler = {
		GetSurfaceHeight = function(_self: any, x: number, z: number): number
			return 12 + math.sin(x * 0.01) + math.cos(z * 0.01)
		end,
		GetMaterial = function(_self: any, x: number, z: number): Enum.Material
			local selector = math.abs(math.floor(x / 96) + math.floor(z / 96)) % 3
			if selector == 0 then
				return Enum.Material.Slate
			elseif selector == 1 then
				return Enum.Material.Basalt
			end
			return Enum.Material.Rock
		end,
	} :: any
	local rejections: { WorldDiagnosticsPublisher.RejectedRockPlacement } = {}
	for index = 1, 50 do
		table.insert(rejections, {
			id = `L02/TestCluster/{index}`,
			reason = if index == 1 then "FutureReason" else "Overlap",
			x = 80 + index,
			z = -80 - index,
			y = if index % 2 == 0 then 14 else nil,
			radiusStuds = if index == 2 then 128 else 3,
		})
	end
	return {
		parent = parent,
		enabled = true,
		developerAuthorized = true,
		categories = {
			POIExclusionZones = true,
			RockPlacementBounds = true,
			RejectedRockPlacements = true,
			TerrainRegionTypes = true,
		},
		manifest = manifest,
		sampler = sampler,
		playableRadiusStuds = 272,
		rockRoot = rockRoot,
		rejectedRockPlacements = rejections,
	}
end

function WorldDiagnosticsPublisherTests.Run(): TestReport
	expectationsChecked = 0
	expect(
		GameConfig.MAP_GENERATION.DIAGNOSTICS.DEFAULT_ENABLED_IN_STUDIO == false,
		"diagnostics are not disabled by default"
	)

	local existing = ServerStorage:FindFirstChild(TEST_CONTAINER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = TEST_CONTAINER_NAME
	container.Parent = ServerStorage
	local parent = Instance.new("Folder")
	parent.Name = "GameMap"
	parent.Parent = container
	local rockRoot, modelPart = makeRockRoot(parent)
	local expectedModelBoundsCFrame, expectedModelBoundsSize = (modelPart.Parent :: Model):GetBoundingBox()
	local request = makeRequest(parent, rockRoot)

	local report: WorldDiagnosticsPublisher.PublishReport? = nil
	local ok, failure = xpcall(function()
		report = WorldDiagnosticsPublisher.Publish(request)
		local published = report :: WorldDiagnosticsPublisher.PublishReport
		expect(published.enabled and not published.reused, "initial diagnostics publication was not fresh")
		expect(published.categoryCounts.POIExclusionZones == 2, "POI footprint and exclusion were not both published")
		expect(published.categoryCounts.RockPlacementBounds == 2, "actual published rock roots were not bounded")
		expect(
			published.categoryCounts.RejectedRockPlacements
				== GameConfig.MAP_GENERATION.DIAGNOSTICS.MAXIMUM_REJECTION_MARKERS,
			"rejected-placement marker cap was not enforced"
		)
		expect(published.categoryCounts.TerrainRegionTypes == 73, "terrain-region polar lattice count is wrong")
		expect(published.droppedPartCount == 2, "rejected-placement drops were not reported")

		local diagnostics = parent:FindFirstChild("WorldDiagnostics")
		expect(diagnostics ~= nil, "diagnostic root was not published")
		local resolvedDiagnostics = diagnostics :: Instance
		local footprint =
			findDiagnosticPart(resolvedDiagnostics, "POIExclusionZones", "POIZoneKind", "OrientedFootprint")
		expect(footprint ~= nil, "oriented POI footprint marker is missing")
		local resolvedFootprint = footprint :: BasePart
		expect(resolvedFootprint.Size.X == 20 and resolvedFootprint.Size.Z == 40, "POI footprint size is not exact")
		expect(
			math.abs(resolvedFootprint.CFrame.LookVector:Dot(CFrame.Angles(0, math.rad(30), 0).LookVector) - 1)
				<= EPSILON,
			"POI footprint yaw is not exact"
		)
		local exclusion =
			findDiagnosticPart(resolvedDiagnostics, "POIExclusionZones", "POIZoneKind", "ConservativeExclusion")
		expect(exclusion ~= nil, "conservative POI exclusion marker is missing")
		local expectedRadius = Vector2.new(20, 40).Magnitude * 0.5
			+ GameConfig.MAP_GENERATION.DECOR.PLACEMENT.POI_CLEARANCE_STUDS
		expect(
			math.abs(((exclusion :: BasePart):GetAttribute("POIExclusionRadiusStuds") :: number) - expectedRadius)
				<= EPSILON,
			"POI exclusion radius does not include the configured rock clearance"
		)

		local modelBounds =
			findDiagnosticPart(resolvedDiagnostics, "RockPlacementBounds", "ObservedRockName", "ModelRock")
		expect(modelBounds ~= nil, "Model rock bounds are missing")
		expect(
			((modelBounds :: BasePart).Size - expectedModelBoundsSize).Magnitude <= EPSILON,
			"Model rock bound size does not match the captured live bounding box"
		)
		expect(
			((modelBounds :: BasePart).CFrame.Position - expectedModelBoundsCFrame.Position).Magnitude <= EPSILON,
			"Model rock bound center does not match the captured live bounding box"
		)
		expect(
			(modelBounds :: BasePart):GetAttribute("ObservedTerrainRegionType") == "Slate",
			"rock region attribute was not copied to its bound"
		)
		local cappedRejection = findDiagnosticPart(
			resolvedDiagnostics,
			"RejectedRockPlacements",
			"RejectedPlacementId",
			"L02/TestCluster/2"
		)
		expect(cappedRejection ~= nil, "bounded rejection marker is missing")
		expect(
			(cappedRejection :: BasePart):GetAttribute("AppliedRadiusStuds")
				== GameConfig.MAP_GENERATION.DIAGNOSTICS.MAXIMUM_REJECTION_RADIUS_STUDS,
			"oversized rejection marker was not radius-capped"
		)

		local regionsObserved: { [string]: boolean } = {}
		for _, descendant in resolvedDiagnostics:GetDescendants() do
			if descendant:IsA("BasePart") and descendant:GetAttribute("DiagnosticCategory") == "TerrainRegionTypes" then
				local regionId = descendant:GetAttribute("RegionId")
				expect(type(regionId) == "string", "terrain-region tile has no logical RegionId")
				expect(
					type(descendant:GetAttribute("SampledTerrainMaterial")) == "string",
					"tile has no Terrain material"
				)
				regionsObserved[regionId :: string] = true
			end
		end
		for _, regionId in GameConfig.MAP_GENERATION.REGIONS.ORDER do
			expect(regionsObserved[regionId] == true, `terrain lattice omitted logical region {regionId}`)
		end

		local reused = WorldDiagnosticsPublisher.Publish(request)
		expect(reused.reused, "identical diagnostics request was not reused")
		modelPart.CFrame += Vector3.new(10, 0, 0)
		local rebuilt = WorldDiagnosticsPublisher.Publish(request)
		expect(not rebuilt.reused, "changed live rock bounds reused stale diagnostics")
		local rebuiltRoot = parent:FindFirstChild("WorldDiagnostics") :: Instance
		local rebuiltBounds = findDiagnosticPart(rebuiltRoot, "RockPlacementBounds", "ObservedRockName", "ModelRock")
		expect(
			rebuiltBounds ~= nil and math.abs((rebuiltBounds :: BasePart).Position.X - 10) <= EPSILON,
			"rebuilt rock bound is stale"
		)

		local disabledRequest = table.clone(request)
		disabledRequest.enabled = false
		local disabled = WorldDiagnosticsPublisher.Publish(disabledRequest)
		expect(not disabled.enabled, "disabled diagnostics reported enabled")
		expect(parent:FindFirstChild("WorldDiagnostics") == nil, "disabled diagnostics remained in the world")
	end, debug.traceback)
	container:Destroy()
	if not ok then
		error(failure, 2)
	end
	expect(ServerStorage:FindFirstChild(TEST_CONTAINER_NAME) == nil, "test container cleanup failed")

	local finalReport = report :: WorldDiagnosticsPublisher.PublishReport
	local result = {
		expectationsChecked = expectationsChecked,
		partsPublished = finalReport.partCount,
		rejectionMarkersPublished = finalReport.categoryCounts.RejectedRockPlacements,
		terrainRegionsObserved = #GameConfig.MAP_GENERATION.REGIONS.ORDER,
		cleanupConfirmed = true,
	}
	print(
		`[WorldDiagnosticsPublisherTests] Passed {result.expectationsChecked} expectations across {result.partsPublished} diagnostic parts, {result.rejectionMarkersPublished} bounded rejection markers, and {result.terrainRegionsObserved} logical regions; cleanup confirmed`
	)
	return result
end

return table.freeze(WorldDiagnosticsPublisherTests)

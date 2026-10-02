--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local DecorCatalog = require(ReplicatedStorage.Shared.Config.DecorCatalog)
local ImportedRockPublisher = require(script.Parent.Parent.Modules.ImportedRockPublisher)
local RockAssetRegistry = require(script.Parent.Parent.Modules.RockAssetRegistry)

export type TestReport = {
	assetsPublished: number,
	budgetPreflights: number,
	deterministicComparisons: number,
	expectationsChecked: number,
	overlapRejections: number,
	visualEnvelopeRejections: number,
	cleanupConfirmed: boolean,
}

type RockAsset = Model | MeshPart
type Registry = RockAssetRegistry.Registry
type DecorationCluster = ImportedRockPublisher.DecorationCluster
type RejectedRockPlacement = ImportedRockPublisher.RejectedRockPlacement
type SourceLibrary = {
	assetsRoot: Folder,
	formationModel: Model,
	formationMesh: MeshPart,
	helperPart: Part,
	looseAlpha: MeshPart,
	looseZulu: MeshPart,
	registry: Registry,
}

type EnvelopeSourceLibrary = {
	assetsRoot: Folder,
	oversizedMesh: MeshPart,
	registry: Registry,
}

local ImportedRockPublisherTests = {}

local TEST_CONTAINER_NAME = "__ImportedRockPublisherTests"
local SURFACE_Y = 100
local EPSILON = 1e-4
local COLOR_STORAGE_TOLERANCE = 2 / 255
local TEXTURE_ID = "rbxasset://textures/white.png"

local expectationsChecked = 0

local function fail(message: string): never
	error(`[ImportedRockPublisherTests] {message}`, 3)
end

local function expect(condition: boolean, message: string)
	expectationsChecked += 1
	if not condition then
		fail(message)
	end
end

local function expectAlmostEqual(actual: number, expected: number, message: string)
	expect(math.abs(actual - expected) <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function expectFailureContains(label: string, callback: () -> (), expectedText: string)
	local success, failure = pcall(callback)
	expect(not success, `{label} unexpectedly succeeded`)
	expect(
		string.find(tostring(failure), expectedText, 1, true) ~= nil,
		`{label} did not report {expectedText}: {tostring(failure)}`
	)
end

local function expectColorAlmostEqual(actual: Color3, expected: Color3, message: string)
	expectAlmostEqual(actual.R, expected.R, `{message} red`)
	expectAlmostEqual(actual.G, expected.G, `{message} green`)
	expectAlmostEqual(actual.B, expected.B, `{message} blue`)
end

local function makeFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function ensureFolderPath(parent: Instance, path: { string }): Folder
	local current = parent
	for _, segment in path do
		local child = current:FindFirstChild(segment)
		if child == nil then
			child = makeFolder(segment, current)
		end
		if not child:IsA("Folder") then
			fail(`synthetic path segment {segment} is not a Folder`)
		end
		current = child
	end
	return current :: Folder
end

local function addSurfaceAppearance(mesh: MeshPart): SurfaceAppearance
	local appearance = Instance.new("SurfaceAppearance")
	appearance.Name = "PreservedSurface"
	appearance.Color = Color3.fromRGB(32, 64, 96)
	appearance.ColorMap = TEXTURE_ID
	appearance.MetalnessMap = TEXTURE_ID
	appearance.NormalMap = TEXTURE_ID
	appearance.RoughnessMap = TEXTURE_ID
	appearance.Parent = mesh
	return appearance
end

local function configureSourceMesh(mesh: MeshPart, color: Color3)
	mesh.Size = Vector3.new(10, 8, 6)
	mesh.Color = color
	mesh.Anchored = false
	mesh.CanCollide = true
	mesh.CanQuery = true
	mesh.CanTouch = true
	addSurfaceAppearance(mesh)
end

local function makeSourceLibrary(parent: Instance, name: string, reverseInsertion: boolean): SourceLibrary
	local assetsRoot = makeFolder(name, parent)
	local formationFolder = ensureFolderPath(assetsRoot, { "Rocks", "Formation", "Formation_Medium" })
	local looseFolder = ensureFolderPath(assetsRoot, { "Rocks", "Loose", "Loose_Medium" })

	local formationModel = Instance.new("Model")
	formationModel.Name = "ModelFormation"
	formationModel.Parent = formationFolder
	local formationMesh = Instance.new("MeshPart")
	formationMesh.Name = "VisualMesh"
	configureSourceMesh(formationMesh, Color3.fromRGB(185, 32, 44))
	formationMesh.CFrame = CFrame.new(310, 25, -470)
	formationMesh.Parent = formationModel
	local helperPart = Instance.new("Part")
	helperPart.Name = "InvisibleAuthoringHelper"
	helperPart.Size = Vector3.new(2, 2, 2)
	helperPart.CFrame = formationMesh.CFrame
	helperPart.Transparency = 1
	helperPart.CanCollide = true
	helperPart.CanQuery = true
	helperPart.Parent = formationModel

	local looseAlpha = Instance.new("MeshPart")
	looseAlpha.Name = "AlphaLoose"
	configureSourceMesh(looseAlpha, Color3.fromRGB(28, 185, 52))
	looseAlpha.CFrame = CFrame.new(-800, 18, 700) * CFrame.Angles(math.rad(11), math.rad(-17), math.rad(6))
	looseAlpha.PivotOffset = CFrame.new(4, 2, -2.5) * CFrame.Angles(math.rad(12), math.rad(23), math.rad(-7))
	local looseZulu = Instance.new("MeshPart")
	looseZulu.Name = "ZuluLoose"
	configureSourceMesh(looseZulu, Color3.fromRGB(38, 58, 205))
	looseZulu.CFrame = CFrame.new(900, 20, -650) * CFrame.Angles(math.rad(11), math.rad(-17), math.rad(6))
	looseZulu.PivotOffset = looseAlpha.PivotOffset
	if reverseInsertion then
		looseZulu.Parent = looseFolder
		looseAlpha.Parent = looseFolder
	else
		looseAlpha.Parent = looseFolder
		looseZulu.Parent = looseFolder
	end

	local registry = RockAssetRegistry.BuildFromAssetsRoot(assetsRoot, false)
	expect(registry.assetCount == 3, `{name} should register one Model and two MeshParts`)
	expect(registry.invalidAssetCount == 0, `{name} unexpectedly rejected a synthetic source`)
	expect(
		registry.assetsByCategory.Formation_Medium[1] == formationModel,
		`{name} did not register the Model formation source`
	)
	expect(
		registry.assetsByCategory.Loose_Medium[1] == looseAlpha
			and registry.assetsByCategory.Loose_Medium[2] == looseZulu,
		`{name} leaked source insertion order into its public registry`
	)

	return {
		assetsRoot = assetsRoot,
		formationModel = formationModel,
		formationMesh = formationMesh,
		helperPart = helperPart,
		looseAlpha = looseAlpha,
		looseZulu = looseZulu,
		registry = registry,
	}
end

local function makeEnvelopeSourceLibrary(parent: Instance, name: string): EnvelopeSourceLibrary
	local assetsRoot = makeFolder(name, parent)
	local looseFolder = ensureFolderPath(assetsRoot, { "Rocks", "Loose", "Loose_Medium" })
	local oversizedMesh = Instance.new("MeshPart")
	oversizedMesh.Name = "OversizedLoose"
	configureSourceMesh(oversizedMesh, Color3.fromRGB(80, 110, 140))
	oversizedMesh.Size = Vector3.new(30, 8, 6)
	oversizedMesh.CFrame = CFrame.new(750, 28, -620) * CFrame.Angles(math.rad(9), math.rad(-31), math.rad(5))
	oversizedMesh.PivotOffset = CFrame.new(3, 1.5, -2) * CFrame.Angles(math.rad(8), math.rad(17), math.rad(-6))
	oversizedMesh.Parent = looseFolder

	local registry = RockAssetRegistry.BuildFromAssetsRoot(assetsRoot, false)
	expect(registry.assetCount == 1, `{name} should register its oversized MeshPart`)
	expect(registry.invalidAssetCount == 0, `{name} unexpectedly rejected its oversized MeshPart`)
	expect(
		registry.assetsByCategory.Loose_Medium[1] == oversizedMesh,
		`{name} did not register its oversized MeshPart in Loose_Medium`
	)
	return {
		assetsRoot = assetsRoot,
		oversizedMesh = oversizedMesh,
		registry = registry,
	}
end

local function makePlacement(x: number, z: number, scale: number): ImportedRockPublisher.DecorationPlacement
	return {
		placementMode = "Surface",
		x = x,
		y = SURFACE_Y,
		z = z,
		normal = Vector3.yAxis,
		yawRadians = 0.37,
		scale = scale,
		variantIndex = 1,
		rockCategory = "Loose_Medium",
		assemblyType = "BoulderField",
		assemblyRole = "FieldAnchor",
	}
end

local function makeClusters(reverseOrder: boolean): { DecorationCluster }
	local clusters: { DecorationCluster } = {
		{
			id = "a_model",
			assetFamily = "RidgeOutcrops",
			formationId = "Formation_Test",
			revealLevel = 1,
			sectorId = "Sector_A",
			collisionClass = "Cover",
			placements = { makePlacement(0, 0, 1.1) },
		},
		{
			id = "b_mesh",
			assetFamily = "RegolithBoulders",
			formationId = "Formation_Test",
			revealLevel = 1,
			sectorId = "Sector_B",
			collisionClass = "Simplified",
			placements = { makePlacement(100, 0, 1) },
		},
		{
			id = "c_overlap",
			assetFamily = "RegolithBoulders",
			formationId = "Formation_Test",
			revealLevel = 1,
			sectorId = "Sector_C",
			collisionClass = "Simplified",
			placements = { makePlacement(100, 0, 1) },
		},
	}
	clusters[1].placements[1].rockCategory = "Formation_Medium"
	clusters[1].placements[1].assemblyType = "RidgeFeature"
	clusters[1].placements[1].assemblyRole = "Spine"
	if reverseOrder then
		return { clusters[3], clusters[2], clusters[1] }
	end
	return clusters
end

local function makeSightlinePriorityCluster(): DecorationCluster
	local foot = makePlacement(0, 0, 1)
	foot.rockCategory = "Formation_Medium"
	foot.assemblyType = "SightlineFormation"
	foot.assemblyRole = "SightlineFoot"
	local landmark = makePlacement(0, 0, 1)
	landmark.rockCategory = "Formation_Medium"
	landmark.assemblyType = "SightlineFormation"
	landmark.assemblyRole = "Landmark"
	return {
		id = "sightline_priority",
		assetFamily = "RidgeOutcrops",
		formationId = "Formation_Sightline_Test",
		revealLevel = 1,
		sectorId = "Sector_Sightline",
		collisionClass = "Cover",
		placements = { foot, landmark },
	}
end

local function makeCompleteRegistry(library: SourceLibrary): ImportedRockPublisher.Registry
	return {
		assetsByCategory = {
			Formation_Low = { library.formationModel },
			Formation_Medium = { library.formationModel },
			Formation_Tall = { library.formationModel },
			Loose_Small = { library.looseAlpha },
			Loose_Medium = { library.looseAlpha },
			Loose_Upright = { library.looseAlpha },
		},
		assetCount = 6,
		invalidAssetCount = 0,
		categoryCounts = {
			Formation_Low = 1,
			Formation_Medium = 1,
			Formation_Tall = 1,
			Loose_Small = 1,
			Loose_Medium = 1,
			Loose_Upright = 1,
		},
		sourceSignature = "synthetic-complete-core-registry",
	}
end

local function makeGenericCoreCluster(
	id: string,
	assemblyType: string,
	requiredCount: number,
	baseX: number,
	includeOverlappingOptional: boolean
): DecorationCluster
	local recipe = DecorCatalog.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType]
	local placements: { ImportedRockPublisher.DecorationPlacement } =
		table.create(requiredCount + if includeOverlappingOptional then 1 else 0)
	for ordinal = 1, requiredCount do
		local placement = makePlacement(baseX + (ordinal - 1) * 16, 0, 1)
		placement.rockCategory = recipe[ordinal].category
		placement.assemblyType = assemblyType
		placement.assemblyRole = recipe[ordinal].role
		table.insert(placements, placement)
	end
	if includeOverlappingOptional then
		local optionalOrdinal = requiredCount + 1
		local optional = makePlacement(baseX + (requiredCount - 1) * 16, 0, 1)
		optional.rockCategory = recipe[optionalOrdinal].category
		optional.assemblyType = assemblyType
		optional.assemblyRole = recipe[optionalOrdinal].role
		table.insert(placements, optional)
	end
	return {
		id = id,
		assetFamily = "RockfallClusters",
		formationId = "Formation_Core_Test",
		revealLevel = 1,
		sectorId = "Sector_Core",
		collisionClass = "Simplified",
		placements = placements,
	}
end

local function makeSightlineCoreCluster(): DecorationCluster
	local landmark = makePlacement(0, 200, 1)
	landmark.rockCategory = "Formation_Tall"
	landmark.assemblyType = "SightlineFormation"
	landmark.assemblyRole = "Landmark"
	local shoulder = makePlacement(16, 200, 1)
	shoulder.rockCategory = "Formation_Medium"
	shoulder.assemblyType = "SightlineFormation"
	shoulder.assemblyRole = "SightlineShoulder"
	local coreFoot = makePlacement(32, 200, 1)
	coreFoot.rockCategory = "Loose_Medium"
	coreFoot.assemblyType = "SightlineFormation"
	coreFoot.assemblyRole = "SightlineCoreFoot"
	local optionalFoot = makePlacement(32, 200, 1)
	optionalFoot.rockCategory = "Loose_Small"
	optionalFoot.assemblyType = "SightlineFormation"
	optionalFoot.assemblyRole = "SightlineFoot"
	return {
		id = "core_sightline",
		assetFamily = "RockfallClusters",
		formationId = "Formation_Sightline_Core_Test",
		revealLevel = 1,
		sectorId = "Sector_Core",
		collisionClass = "Simplified",
		placements = { optionalFoot, shoulder, landmark, coreFoot },
	}
end

local function makeRequiredCorePublicationClusters(): { DecorationCluster }
	local tooClose = makeGenericCoreCluster("core_too_close", "RidgeFeature", 2, 1_300, false)
	tooClose.placements[2].x = tooClose.placements[1].x
	local crossFirst = makeGenericCoreCluster("core_cross_a", "RidgeFeature", 1, 1_200, false)
	local crossSecond = makeGenericCoreCluster("core_cross_b", "RidgeFeature", 1, 1_200, false)
	crossFirst.placements[1].rockCategory = "Loose_Small"
	crossFirst.placements[1].assemblyRole = "Scree"
	crossSecond.placements[1].rockCategory = "Loose_Small"
	crossSecond.placements[1].assemblyRole = "Scree"
	crossSecond.placements[1].x += 3.5
	local earlyOptionalPlacement = makePlacement(1_400, 0, 1)
	earlyOptionalPlacement.rockCategory = "Loose_Small"
	earlyOptionalPlacement.assemblyType = "SightlineFormation"
	earlyOptionalPlacement.assemblyRole = "SightlineFoot"
	local earlyOptional: DecorationCluster = {
		id = "a_optional_before_later_core",
		assetFamily = "RockfallClusters",
		formationId = "Formation_Core_Test",
		revealLevel = 1,
		sectorId = "Sector_Core",
		collisionClass = "Simplified",
		placements = { earlyOptionalPlacement },
	}
	local laterCore = makeGenericCoreCluster("z_core_after_earlier_optional", "RidgeFeature", 1, 1_400, false)
	return {
		makeSightlineCoreCluster(),
		makeGenericCoreCluster("core_crater", "CraterEjecta", 4, 200, true),
		makeGenericCoreCluster("core_ridge", "RidgeFeature", 3, 400, true),
		makeGenericCoreCluster("core_local", "LocalOutcrop", 4, 600, true),
		makeGenericCoreCluster("core_boulder", "BoulderField", 6, 800, true),
		crossFirst,
		crossSecond,
		tooClose,
		earlyOptional,
		laterCore,
	}
end

local function makeEnvelopeGuardClusters(reverseOrder: boolean): { DecorationCluster }
	local clusters: { DecorationCluster } = {
		{
			id = "envelope_a",
			assetFamily = "RegolithBoulders",
			formationId = "Formation_Envelope_Test",
			revealLevel = 1,
			sectorId = "Sector_A",
			collisionClass = "None",
			placements = { makePlacement(-100, 0, 1) },
		},
		{
			id = "envelope_b",
			assetFamily = "RegolithBoulders",
			formationId = "Formation_Envelope_Test",
			revealLevel = 1,
			sectorId = "Sector_B",
			collisionClass = "None",
			placements = { makePlacement(100, 0, 1) },
		},
	}
	if reverseOrder then
		return { clusters[2], clusters[1] }
	end
	return clusters
end

local function makeSampler(): any
	return {
		GetSurfaceHeight = function(_self: any, _x: number, _z: number): number?
			return SURFACE_Y
		end,
		GetSurfaceNormal = function(_self: any, _x: number, _z: number, _distance: number?): Vector3
			return Vector3.yAxis
		end,
		GetMaterial = function(_self: any, x: number, _z: number): Enum.Material
			return if x < 50 then Enum.Material.Slate else Enum.Material.Basalt
		end,
	}
end

local function makeRejectionClusters(reverseOrder: boolean): { DecorationCluster }
	local missingCategory = makePlacement(-300, 0, 1)
	missingCategory.rockCategory = "Formation_Tall"
	local missingSurface = makePlacement(-200, 0, 1)
	missingSurface.rockCategory = "Formation_Medium"
	local visualEnvelope = makePlacement(-100, 0, 1)
	local overlapFirst = makePlacement(200, 0, 1)
	overlapFirst.rockCategory = "Formation_Medium"
	local overlapSecond = makePlacement(200, 0, 1)
	overlapSecond.rockCategory = "Formation_Medium"
	local clusters: { DecorationCluster } = {
		{
			id = "a_missing_category",
			assetFamily = "RidgeOutcrops",
			formationId = "Formation_Rejection_Test",
			revealLevel = 1,
			sectorId = "Sector_A",
			collisionClass = "Cover",
			placements = { missingCategory },
		},
		{
			id = "b_missing_surface",
			assetFamily = "RidgeOutcrops",
			formationId = "Formation_Rejection_Test",
			revealLevel = 1,
			sectorId = "Sector_B",
			collisionClass = "Cover",
			placements = { missingSurface },
		},
		{
			id = "c_visual_envelope",
			assetFamily = "RegolithBoulders",
			formationId = "Formation_Rejection_Test",
			revealLevel = 1,
			sectorId = "Sector_C",
			collisionClass = "None",
			placements = { visualEnvelope },
		},
		{
			id = "d_overlap_pair",
			assetFamily = "RidgeOutcrops",
			formationId = "Formation_Rejection_Test",
			revealLevel = 1,
			sectorId = "Sector_D",
			collisionClass = "Cover",
			placements = { overlapFirst, overlapSecond },
		},
	}
	if reverseOrder then
		return { clusters[4], clusters[3], clusters[2], clusters[1] }
	end
	return clusters
end

local function makeRejectionSampler(): any
	return {
		GetSurfaceHeight = function(_self: any, x: number, _z: number): number?
			return if x == -200 then nil else SURFACE_Y
		end,
		GetSurfaceNormal = function(_self: any, _x: number, _z: number, _distance: number?): Vector3
			return Vector3.yAxis
		end,
		GetMaterial = function(_self: any, _x: number, _z: number): Enum.Material
			return Enum.Material.Slate
		end,
	}
end

local function getLevelFolder(root: Folder): Folder
	local level = root:FindFirstChild("Level_01")
	if level == nil or not level:IsA("Folder") then
		fail("publisher did not create ImportedRocks.Level_01")
	end
	return level
end

local function getGeneratedAsset(root: Folder, clusterId: string): RockAsset
	local clusterFolder = getLevelFolder(root):FindFirstChild(clusterId)
	if clusterFolder == nil or not clusterFolder:IsA("Folder") then
		fail(`publisher did not create cluster folder {clusterId}`)
	end
	for _, child in clusterFolder:GetChildren() do
		if child:IsA("Model") or child:IsA("MeshPart") then
			return child
		end
	end
	fail(`publisher did not create a rock asset for {clusterId}`)
end

local function getGeneratedAssets(root: Folder, clusterId: string): { RockAsset }
	local clusterFolder = getLevelFolder(root):FindFirstChild(clusterId)
	if clusterFolder == nil or not clusterFolder:IsA("Folder") then
		return {}
	end
	local assets: { RockAsset } = {}
	for _, child in clusterFolder:GetChildren() do
		if child:IsA("Model") or child:IsA("MeshPart") then
			table.insert(assets, child)
		end
	end
	table.sort(assets, function(first, second)
		local firstIndex = first:GetAttribute("DecorationPlacementIndex")
		local secondIndex = second:GetAttribute("DecorationPlacementIndex")
		return (if type(firstIndex) == "number" then firstIndex else math.huge)
			< (if type(secondIndex) == "number" then secondIndex else math.huge)
	end)
	return assets
end

local function getBounds(root: RockAsset): (CFrame, Vector3)
	if root:IsA("Model") then
		return root:GetBoundingBox()
	end
	return root.CFrame, root.Size
end

local function getWorldVerticalHalfExtent(boundsCFrame: CFrame, boundsSize: Vector3): number
	local halfSize = boundsSize * 0.5
	return math.abs(boundsCFrame.RightVector.Y) * halfSize.X
		+ math.abs(boundsCFrame.UpVector.Y) * halfSize.Y
		+ math.abs(boundsCFrame.LookVector.Y) * halfSize.Z
end

local function getHorizontalBoundsRadius(boundsCFrame: CFrame, boundsSize: Vector3, anchor: Vector2): number
	local halfSize = boundsSize * 0.5
	local maximumRadius = 0
	for xSign = -1, 1, 2 do
		for ySign = -1, 1, 2 do
			for zSign = -1, 1, 2 do
				local corner = boundsCFrame:PointToWorldSpace(
					Vector3.new(halfSize.X * xSign, halfSize.Y * ySign, halfSize.Z * zSign)
				)
				local xOffset = corner.X - anchor.X
				local zOffset = corner.Z - anchor.Y
				maximumRadius = math.max(maximumRadius, math.sqrt(xOffset * xOffset + zOffset * zOffset))
			end
		end
	end
	return maximumRadius
end

local function getVisualMesh(root: RockAsset): MeshPart
	if root:IsA("MeshPart") then
		return root
	end
	local mesh = root:FindFirstChildWhichIsA("MeshPart", true)
	if mesh == nil then
		fail(`generated Model {root.Name} has no MeshPart`)
	end
	return mesh
end

local function getSurfaceAppearance(mesh: MeshPart): SurfaceAppearance
	local appearance = mesh:FindFirstChildWhichIsA("SurfaceAppearance")
	if appearance == nil then
		fail(`generated MeshPart {mesh.Name} lost its SurfaceAppearance`)
	end
	return appearance
end

local function getCollisionProxy(root: RockAsset): Part?
	local proxy = root:FindFirstChild("GeneratedRockCollisionProxy", true)
	if proxy ~= nil and proxy:IsA("Part") then
		return proxy
	end
	return nil
end

local function expectGrounded(root: RockAsset)
	local boundsCFrame, boundsSize = getBounds(root)
	local burialRatioValue = root:GetAttribute("BurialRatio")
	if type(burialRatioValue) ~= "number" then
		fail(`generated asset {root.Name} has no numeric BurialRatio`)
	end
	local verticalHalfExtent = getWorldVerticalHalfExtent(boundsCFrame, boundsSize)
	local bottomY = boundsCFrame.Position.Y - verticalHalfExtent
	local expectedBottomY = SURFACE_Y - verticalHalfExtent * 2 * burialRatioValue
	expectAlmostEqual(bottomY, expectedBottomY, `{root.Name} bounds-bottom grounding`)
end

local function expectTinted(root: RockAsset, paletteName: string)
	local mesh = getVisualMesh(root)
	local appearance = getSurfaceAppearance(mesh)
	local rockConfig: any = DecorCatalog.ROCK_ASSETS
	local baseColor: Color3 = rockConfig.PALETTE[paletteName]
	local brightnessRange = rockConfig.BRIGHTNESS_MULTIPLIER
	local multiplier = (mesh.Color.R / baseColor.R + mesh.Color.G / baseColor.G + mesh.Color.B / baseColor.B) / 3
	expect(
		multiplier >= brightnessRange.minimum - COLOR_STORAGE_TOLERANCE
			and multiplier <= brightnessRange.maximum + COLOR_STORAGE_TOLERANCE,
		`{root.Name} tint multiplier is outside the configured range`
	)
	expect(
		math.abs(mesh.Color.R - baseColor.R * multiplier) <= COLOR_STORAGE_TOLERANCE,
		`{root.Name} tint red channel is inconsistent`
	)
	expect(
		math.abs(mesh.Color.G - baseColor.G * multiplier) <= COLOR_STORAGE_TOLERANCE,
		`{root.Name} tint green channel is inconsistent`
	)
	expect(
		math.abs(mesh.Color.B - baseColor.B * multiplier) <= COLOR_STORAGE_TOLERANCE,
		`{root.Name} tint blue channel is inconsistent`
	)
	expect(
		math.abs(appearance.Color.R - mesh.Color.R) <= COLOR_STORAGE_TOLERANCE
			and math.abs(appearance.Color.G - mesh.Color.G) <= COLOR_STORAGE_TOLERANCE
			and math.abs(appearance.Color.B - mesh.Color.B) <= COLOR_STORAGE_TOLERANCE,
		`{root.Name} SurfaceAppearance tint does not match its mesh tint`
	)
	expect(appearance.ColorMap == TEXTURE_ID, `{root.Name} lost ColorMap`)
	expect(appearance.MetalnessMap == TEXTURE_ID, `{root.Name} lost MetalnessMap`)
	expect(appearance.NormalMap == TEXTURE_ID, `{root.Name} lost NormalMap`)
	expect(appearance.RoughnessMap == TEXTURE_ID, `{root.Name} lost RoughnessMap`)
end

local function expectCommonAttributes(root: RockAsset, categoryId: string, paletteName: string)
	expect(root:GetAttribute("GeneratedEnvironmentAsset") == true, `{root.Name} missing generated marker`)
	expect(type(root:GetAttribute("SourceAssetName")) == "string", `{root.Name} missing source name`)
	expect(root:GetAttribute("RockCategory") == categoryId, `{root.Name} has the wrong category`)
	expect(type(root:GetAttribute("RockAssemblyType")) == "string", `{root.Name} missing assembly type`)
	expect(type(root:GetAttribute("RockAssemblyRole")) == "string", `{root.Name} missing assembly role`)
	expect(type(root:GetAttribute("DecorationPlacementIndex")) == "number", `{root.Name} missing placement index`)
	expect(root:GetAttribute("GenerationSeed") == 47_129, `{root.Name} has the wrong seed`)
	expect(root:GetAttribute("TerrainRegionType") == paletteName, `{root.Name} has the wrong terrain palette`)
	expect(root:GetAttribute("FormationId") == "Formation_Test", `{root.Name} lost its formation id`)
	expect(root:GetAttribute("RequiredGeneratorLevel") == 1, `{root.Name} has the wrong reveal level`)
	expect(type(root:GetAttribute("SectorId")) == "string", `{root.Name} lost its sector id`)
	expect(type(root:GetAttribute("AppliedScale")) == "number", `{root.Name} missing applied scale`)
	expect(type(root:GetAttribute("BurialRatio")) == "number", `{root.Name} missing burial ratio`)
	expect(
		type(root:GetAttribute("RockVisualFootprintRadius")) == "number",
		`{root.Name} missing visual footprint radius`
	)
	expect(CollectionService:HasTag(root, "GeneratedRock"), `{root.Name} missing GeneratedRock tag`)
end

local function deterministicSignature(root: RockAsset): string
	return table.concat({
		tostring(root:GetAttribute("SourceAssetName")),
		tostring(root:GetAttribute("RockCategory")),
		tostring(root:GetAttribute("RockAssemblyType")),
		tostring(root:GetAttribute("RockAssemblyRole")),
		tostring(root:GetAttribute("AppliedScale")),
		tostring(root:GetAttribute("BurialRatio")),
		tostring(root:GetAttribute("RockFootprintRadius")),
		tostring(root:GetAttribute("RockVisualFootprintRadius")),
		tostring(root:GetAttribute("TerrainRegionType")),
	}, "|")
end

local function deterministicReportSignature(report: ImportedRockPublisher.PublishReport): string
	local categoryCounts: { string } = {}
	for _, categoryId in DecorCatalog.ROCK_ASSETS.CATEGORY_ORDER do
		table.insert(categoryCounts, `{categoryId}:{report.placedCountByCategory[categoryId] or 0}`)
	end
	local rejectionRecords: { string } = {}
	for _, rejection in report.rejectedPlacements do
		table.insert(
			rejectionRecords,
			table.concat({
				rejection.id,
				rejection.reason,
				tostring(rejection.x),
				tostring(rejection.z),
				tostring(rejection.y),
				tostring(rejection.radiusStuds),
			}, ":")
		)
	end
	return table.concat({
		tostring(report.placedCount),
		tostring(report.partCount),
		tostring(report.skippedMissingCategoryCount),
		tostring(report.visualEnvelopeRejectedCount),
		tostring(report.overlapRejectedCount),
		tostring(report.surfaceRejectedCount),
		table.concat(categoryCounts, ","),
		table.concat(rejectionRecords, ","),
	}, "|")
end

local function expectOptionalNumberEqual(actual: number?, expected: number?, message: string)
	if expected == nil then
		expect(actual == nil, `{message}: expected nil, got {tostring(actual)}`)
	elseif actual == nil then
		fail(`{message}: expected {expected}, got nil`)
	else
		expectAlmostEqual(actual, expected, message)
	end
end

local function expectRejectionRecordsEqual(
	actual: { RejectedRockPlacement },
	expected: { RejectedRockPlacement },
	message: string
)
	expect(#actual == #expected, `{message}: rejection count changed from {#expected} to {#actual}`)
	for index, expectedRecord in expected do
		local actualRecord = actual[index]
		if actualRecord == nil then
			fail(`{message}: missing rejection record {index}`)
		end
		expect(actualRecord.id == expectedRecord.id, `{message}: rejection {index} ID changed`)
		expect(actualRecord.reason == expectedRecord.reason, `{message}: rejection {index} reason changed`)
		expectAlmostEqual(actualRecord.x, expectedRecord.x, `{message}: rejection {index} X`)
		expectAlmostEqual(actualRecord.z, expectedRecord.z, `{message}: rejection {index} Z`)
		expectOptionalNumberEqual(actualRecord.y, expectedRecord.y, `{message}: rejection {index} Y`)
		expectOptionalNumberEqual(
			actualRecord.radiusStuds,
			expectedRecord.radiusStuds,
			`{message}: rejection {index} radius`
		)
	end
end

local function publish(
	parent: Instance,
	library: SourceLibrary,
	reverseClusters: boolean
): (Folder, ImportedRockPublisher.PublishReport)
	local root = ImportedRockPublisher.GetOrCreateRoot(parent)
	local report = ImportedRockPublisher.PublishLevel({
		parent = root,
		revealLevel = 1,
		manifestDigest = "synthetic-determinism",
		worldSeed = 47_129,
		clusters = makeClusters(reverseClusters),
		registry = library.registry,
		sampler = makeSampler(),
	})
	return root, report
end

local function makeBudgetClusters(count: number): { DecorationCluster }
	local clusters: { DecorationCluster } = table.create(count)
	for index = 1, count do
		local placement = makePlacement(index * 40, 0, 1)
		placement.rockCategory = "Formation_Medium"
		placement.assemblyType = "RidgeFeature"
		placement.assemblyRole = "Spine"
		table.insert(clusters, {
			id = `budget_{index}`,
			assetFamily = "RidgeOutcrops",
			formationId = "Formation_Budget",
			revealLevel = 1,
			sectorId = "Sector_Budget",
			collisionClass = "Cover",
			placements = { placement },
		})
	end
	return clusters
end

local function runBudgetPreflightTest(testContainer: Folder): number
	local sourcesParent = makeFolder("BudgetPreflightSources", testContainer)
	local library = makeSourceLibrary(sourcesParent, "BudgetPreflightAssets", false)
	local report = ImportedRockPublisher.PreflightBudget({
		worldSeed = 47_129,
		clusters = makeClusters(false),
		registry = library.registry,
	})
	expect(report.maximumPublishedInstanceCount == 3, "budget preflight did not count exact source instances")
	expect(report.maximumPublishedPartCount == 5, "budget preflight did not count source parts and proxy colliders")

	local reordered = ImportedRockPublisher.PreflightBudget({
		worldSeed = 47_129,
		clusters = makeClusters(true),
		registry = library.registry,
	})
	expect(
		reordered.maximumPublishedInstanceCount == report.maximumPublishedInstanceCount
			and reordered.maximumPublishedPartCount == report.maximumPublishedPartCount,
		"budget preflight changed with cluster order"
	)

	expectFailureContains("instance budget preflight", function()
		ImportedRockPublisher.PreflightBudget({
			worldSeed = 47_129,
			clusters = makeBudgetClusters(DecorCatalog.ROCK_ASSETS.MAXIMUM_GENERATED_INSTANCES + 1),
			registry = library.registry,
		})
	end, "Preflight instance budget exceeded")

	expectFailureContains("part budget preflight", function()
		ImportedRockPublisher.PreflightBudget({
			worldSeed = 47_129,
			clusters = makeBudgetClusters(math.floor(DecorCatalog.ROCK_ASSETS.MAXIMUM_GENERATED_PARTS / 3) + 1),
			registry = library.registry,
		})
	end, "Preflight part budget exceeded")

	local oversizedCluster = makeBudgetClusters(1)[1]
	for index = 2, DecorCatalog.FAMILIES.RidgeOutcrops.cluster.maximumCount + 1 do
		local placement = makePlacement(index * 40, 0, 1)
		placement.rockCategory = "Formation_Medium"
		placement.assemblyType = "RidgeFeature"
		placement.assemblyRole = "Spine"
		table.insert(oversizedCluster.placements, placement)
	end
	expectFailureContains("cluster count preflight", function()
		ImportedRockPublisher.PreflightBudget({
			worldSeed = 47_129,
			clusters = { oversizedCluster },
			registry = library.registry,
		})
	end, "invalid family placement count")

	for index = 1, 5 do
		local extraPart = Instance.new("Part")
		extraPart.Name = `OverBudgetPart{index}`
		extraPart.Parent = library.formationModel
	end
	expectFailureContains("family placement budget preflight", function()
		ImportedRockPublisher.PreflightBudget({
			worldSeed = 47_129,
			clusters = { makeClusters(false)[1] },
			registry = library.registry,
		})
	end, "above its 6-part placement budget")
	return 6
end

local function expectUnownedRefusals(parent: Instance)
	local rootCollisionParent = makeFolder("RootCollision", parent)
	local unownedRoot = makeFolder("ImportedRocks", rootCollisionParent)
	local rootOk, rootFailure = pcall(function()
		ImportedRockPublisher.GetOrCreateRoot(rootCollisionParent)
	end)
	expect(not rootOk, "GetOrCreateRoot accepted an unowned ImportedRocks folder")
	expect(string.find(tostring(rootFailure), "Refusing to reuse unowned", 1, true) ~= nil, "root refusal lost context")
	expect(unownedRoot.Parent == rootCollisionParent, "root refusal destroyed the unowned folder")

	local levelCollisionRoot = makeFolder("LevelCollision", parent)
	local unownedLevel = makeFolder("Level_01", levelCollisionRoot)
	local levelOk, levelFailure = pcall(function()
		ImportedRockPublisher.PublishLevel({
			parent = levelCollisionRoot,
			revealLevel = 1,
			manifestDigest = "unowned-test",
			worldSeed = 1,
			clusters = {},
			registry = {
				assetsByCategory = {},
				assetCount = 0,
				invalidAssetCount = 0,
				categoryCounts = {},
				sourceSignature = "empty-test-registry",
			},
			sampler = makeSampler(),
		})
	end)
	expect(not levelOk, "PublishLevel accepted an unowned Level_01 folder")
	expect(
		string.find(tostring(levelFailure), "Refusing to replace unowned", 1, true) ~= nil,
		"level refusal lost context"
	)
	expect(unownedLevel.Parent == levelCollisionRoot, "level refusal destroyed the unowned folder")
end

local function runRejectionRecordTest(testContainer: Folder): number
	local sourcesParent = makeFolder("RejectionRecordSources", testContainer)
	local normalLibrary = makeSourceLibrary(sourcesParent, "NormalAssets", false)
	local oversizedLibrary = makeEnvelopeSourceLibrary(sourcesParent, "OversizedAssets")
	local registry: ImportedRockPublisher.Registry = {
		assetsByCategory = {
			Formation_Medium = { normalLibrary.formationModel },
			Loose_Medium = { oversizedLibrary.oversizedMesh },
		},
		assetCount = 2,
		invalidAssetCount = 0,
		categoryCounts = {
			Formation_Medium = 1,
			Loose_Medium = 1,
		},
		sourceSignature = "synthetic-rejection-records",
	}
	local outputsParent = makeFolder("RejectionRecordOutputs", testContainer)
	local rootA = ImportedRockPublisher.GetOrCreateRoot(makeFolder("OutputA", outputsParent))
	local rootB = ImportedRockPublisher.GetOrCreateRoot(makeFolder("OutputB", outputsParent))
	local function publishRejections(root: Folder, reverseOrder: boolean): ImportedRockPublisher.PublishReport
		return ImportedRockPublisher.PublishLevel({
			parent = root,
			revealLevel = 1,
			manifestDigest = "synthetic-rejection-records",
			worldSeed = 92_017,
			clusters = makeRejectionClusters(reverseOrder),
			registry = registry,
			sampler = makeRejectionSampler(),
		})
	end

	local reportA = publishRejections(rootA, false)
	local reportB = publishRejections(rootB, true)
	expect(not reportA.reused and not reportB.reused, "fresh rejection-record publications reported reuse")
	expect(reportA.placedCount == 1 and reportB.placedCount == 1, "rejection-record setup did not place one anchor")
	expect(
		reportA.skippedMissingCategoryCount == 1 and reportB.skippedMissingCategoryCount == 1,
		"missing-category rejection count is wrong"
	)
	expect(
		reportA.surfaceRejectedCount == 1 and reportB.surfaceRejectedCount == 1,
		"missing-surface rejection count is wrong"
	)
	expect(
		reportA.visualEnvelopeRejectedCount == 1 and reportB.visualEnvelopeRejectedCount == 1,
		"visual-envelope rejection count is wrong"
	)
	expect(reportA.overlapRejectedCount == 1 and reportB.overlapRejectedCount == 1, "overlap rejection count is wrong")
	expect(table.isfrozen(reportA.rejectedPlacements), "fresh rejection-record array is not frozen")
	expect(table.isfrozen(reportB.rejectedPlacements), "reverse-order rejection-record array is not frozen")

	local expectedOrder = {
		{ id = "L01:a_missing_category:001", reason = "MissingCategory", x = -300, z = 0 },
		{ id = "L01:b_missing_surface:001", reason = "MissingSurface", x = -200, z = 0 },
		{ id = "L01:c_visual_envelope:001", reason = "VisualEnvelope", x = -100, z = 0 },
		{ id = "L01:d_overlap_pair:002", reason = "Overlap", x = 200, z = 0 },
	}
	expect(#reportA.rejectedPlacements == #expectedOrder, "fresh report did not contain all four rejection reasons")
	for index, expected in expectedOrder do
		local actual = reportA.rejectedPlacements[index]
		if actual == nil then
			fail(`fresh report is missing rejection record {index}`)
		end
		expect(actual.id == expected.id, `fresh rejection record {index} is out of deterministic order`)
		expect(actual.reason == expected.reason, `fresh rejection record {index} has the wrong reason`)
		expectAlmostEqual(actual.x, expected.x, `fresh rejection record {index} X`)
		expectAlmostEqual(actual.z, expected.z, `fresh rejection record {index} Z`)
		if actual.reason == "VisualEnvelope" or actual.reason == "Overlap" then
			expectAlmostEqual(actual.y or math.huge, SURFACE_Y, `fresh rejection record {index} surface Y`)
			expect(
				type(actual.radiusStuds) == "number" and actual.radiusStuds > 0,
				`fresh rejection record {index} is missing its positive radius`
			)
		else
			expect(actual.y == nil, `fresh rejection record {index} unexpectedly has a surface Y`)
			expect(actual.radiusStuds == nil, `fresh rejection record {index} unexpectedly has a radius`)
		end
	end
	expectRejectionRecordsEqual(
		reportB.rejectedPlacements,
		reportA.rejectedPlacements,
		"reversed cluster insertion order"
	)
	expect(
		deterministicReportSignature(reportB) == deterministicReportSignature(reportA),
		"rejection records or counters changed with cluster insertion order"
	)

	local level = getLevelFolder(rootA)
	expect(level:GetAttribute("RejectionRecordSchemaVersion") == 1, "rejection-record schema was not persisted")
	expect(
		type(level:GetAttribute("RejectedRockPlacementsJson")) == "string",
		"rejection records were not persisted as JSON"
	)
	local reused = publishRejections(rootA, true)
	expect(reused.reused, "matching rejection-record publication was not reused")
	expect(table.isfrozen(reused.rejectedPlacements), "reused rejection-record array is not frozen")
	expectRejectionRecordsEqual(reused.rejectedPlacements, reportA.rejectedPlacements, "persisted reuse")
	expect(
		deterministicReportSignature(reused) == deterministicReportSignature(reportA),
		"persisted reuse changed rejection records or counters"
	)
	return 3
end

local function runVisualEnvelopeGuardTest(testContainer: Folder): (number, number)
	local sourcesParent = makeFolder("EnvelopeSources", testContainer)
	local library = makeEnvelopeSourceLibrary(sourcesParent, "OversizedAssets")
	local sourceSizeBefore = library.oversizedMesh.Size
	local sourceCFrameBefore = library.oversizedMesh.CFrame
	local sourcePivotOffsetBefore = library.oversizedMesh.PivotOffset

	local outputsParent = makeFolder("EnvelopeOutputs", testContainer)
	local outputParentA = makeFolder("EnvelopeOutputA", outputsParent)
	local outputParentB = makeFolder("EnvelopeOutputB", outputsParent)
	local rootA = ImportedRockPublisher.GetOrCreateRoot(outputParentA)
	local rootB = ImportedRockPublisher.GetOrCreateRoot(outputParentB)
	local requestBase = {
		revealLevel = 1,
		manifestDigest = "synthetic-envelope-guard",
		worldSeed = 81_337,
		registry = library.registry,
		sampler = makeSampler(),
	}
	local reportA = ImportedRockPublisher.PublishLevel({
		parent = rootA,
		revealLevel = requestBase.revealLevel,
		manifestDigest = requestBase.manifestDigest,
		worldSeed = requestBase.worldSeed,
		clusters = makeEnvelopeGuardClusters(false),
		registry = requestBase.registry,
		sampler = requestBase.sampler,
	})
	local reportB = ImportedRockPublisher.PublishLevel({
		parent = rootB,
		revealLevel = requestBase.revealLevel,
		manifestDigest = requestBase.manifestDigest,
		worldSeed = requestBase.worldSeed,
		clusters = makeEnvelopeGuardClusters(true),
		registry = requestBase.registry,
		sampler = requestBase.sampler,
	})

	expect(not reportA.reused and not reportB.reused, "fresh envelope-guard runs reported reuse")
	expect(reportA.placedCount == 0 and reportB.placedCount == 0, "over-cap rocks were published")
	expect(
		reportA.visualEnvelopeRejectedCount == 2 and reportB.visualEnvelopeRejectedCount == 2,
		"over-cap rejection reports did not count both placements"
	)
	expect(
		reportA.overlapRejectedCount == 0 and reportB.overlapRejectedCount == 0,
		"over-cap placements leaked into overlap accounting"
	)
	expect(
		reportA.surfaceRejectedCount == 0 and reportB.surfaceRejectedCount == 0,
		"over-cap placements leaked into surface accounting"
	)
	expect(
		deterministicReportSignature(reportA) == deterministicReportSignature(reportB),
		"over-cap report changed with cluster insertion order"
	)
	expect(#getLevelFolder(rootA):GetChildren() == 0, "over-cap rejection retained an empty cluster folder")
	expect(#getLevelFolder(rootB):GetChildren() == 0, "reverse-order rejection retained an empty cluster folder")
	expect(getLevelFolder(rootA):GetAttribute("VisualEnvelopeRejectedCount") == 2, "level rejection metric is wrong")
	expect(rootA:GetAttribute("VisualEnvelopeRejectedCount") == 2, "root rejection aggregate is wrong")

	local reused = ImportedRockPublisher.PublishLevel({
		parent = rootA,
		revealLevel = requestBase.revealLevel,
		manifestDigest = requestBase.manifestDigest,
		worldSeed = requestBase.worldSeed,
		clusters = makeEnvelopeGuardClusters(true),
		registry = requestBase.registry,
		sampler = requestBase.sampler,
	})
	expect(reused.reused, "matching over-cap publication was not reused")
	expect(reused.visualEnvelopeRejectedCount == 2, "reused report lost its over-cap rejection count")
	expect(
		deterministicReportSignature(reused) == deterministicReportSignature(reportA),
		"reused over-cap report changed deterministic metrics"
	)
	expect(library.oversizedMesh.Size == sourceSizeBefore, "envelope guard resized its source MeshPart")
	expect(library.oversizedMesh.CFrame == sourceCFrameBefore, "envelope guard moved its source MeshPart")
	expect(
		library.oversizedMesh.PivotOffset == sourcePivotOffsetBefore,
		"envelope guard changed its source MeshPart pivot"
	)
	return 2, reportA.visualEnvelopeRejectedCount + reportB.visualEnvelopeRejectedCount
end

local function runRequiredCorePublicationTest(testContainer: Folder): (number, number)
	local sourcesParent = makeFolder("RequiredCoreSources", testContainer)
	local library = makeSourceLibrary(sourcesParent, "RequiredCoreAssets", false)
	-- Large formation sources make the 16-stud Ridge pair overlap under the
	-- ordinary separation rule while remaining below every formation envelope.
	library.formationMesh.Size = Vector3.new(20, 8, 18)
	-- The shared loose source must also fit the smallest Loose_Small envelope;
	-- the ordinary synthetic source intentionally exercises a translated pivot.
	library.looseAlpha.Size = Vector3.new(6, 5, 4)
	library.looseAlpha.PivotOffset = CFrame.identity
	local output = makeFolder("RequiredCoreOutput", testContainer)
	local root = ImportedRockPublisher.GetOrCreateRoot(output)
	local report = ImportedRockPublisher.PublishLevel({
		parent = root,
		revealLevel = 1,
		manifestDigest = "required-core-publication",
		worldSeed = 47_129,
		clusters = makeRequiredCorePublicationClusters(),
		registry = makeCompleteRegistry(library),
		sampler = makeSampler(),
	})
	expect(report.placedCount == 24, `required-core publication placed {report.placedCount} assets instead of 24`)
	expect(
		report.visualEnvelopeRejectedCount == 0,
		"required-core overlap fixture leaked into visual-envelope rejection"
	)
	expect(report.overlapRejectedCount == 7, "required-core publication did not reject every unsafe support/core")
	local expectedCoreCounts = {
		core_sightline = 3,
		core_crater = 4,
		core_ridge = 3,
		core_local = 4,
		core_boulder = 6,
	}
	for clusterId, expectedCount in expectedCoreCounts do
		local assets = getGeneratedAssets(root, clusterId)
		expect(#assets == expectedCount, `{clusterId} lost a required core during controlled-overlap publication`)
		for _, asset in assets do
			expect(asset:GetAttribute("RockAssemblyRequiredCore") == true, `{clusterId} published a non-core support`)
			expect(
				type(asset:GetAttribute("DecorationPlacementIndex")) == "number",
				`{clusterId} lost its exact manifest placement index`
			)
		end
	end
	local sightlineRoles: { [string]: boolean } = {}
	local sightlineFootprintRadiusByRole: { [string]: number } = {}
	for _, asset in getGeneratedAssets(root, "core_sightline") do
		local role = asset:GetAttribute("RockAssemblyRole")
		if type(role) == "string" then
			sightlineRoles[role] = true
			local footprintRadius = asset:GetAttribute("RockFootprintRadius")
			if type(footprintRadius) == "number" then
				sightlineFootprintRadiusByRole[role] = footprintRadius
			end
		end
	end
	expect(
		sightlineRoles.Landmark == true
			and sightlineRoles.SightlineShoulder == true
			and sightlineRoles.SightlineCoreFoot == true,
		"Sightline Tall/Medium/lower-support core did not survive controlled overlap"
	)
	expect(
		16 < (sightlineFootprintRadiusByRole.Landmark or 0) + (sightlineFootprintRadiusByRole.SightlineShoulder or 0),
		"required-core setup did not exercise controlled overlap inside ordinary separation"
	)
	expect(
		#getGeneratedAssets(root, "core_too_close") == 1,
		"severely intersecting same-cluster required cores were not rejected"
	)
	expect(
		#getGeneratedAssets(root, "core_cross_a") + #getGeneratedAssets(root, "core_cross_b") == 2,
		"cross-cluster required cores did not use controlled assembly overlap"
	)
	expect(
		#getGeneratedAssets(root, "a_optional_before_later_core") == 0
			and #getGeneratedAssets(root, "z_core_after_earlier_optional") == 1,
		"an earlier-cluster optional placement suppressed a later required core"
	)
	return report.placedCount, report.overlapRejectedCount
end

local function runSyntheticTest(testContainer: Folder): (number, number, number)
	local sourcesParent = makeFolder("Sources", testContainer)
	local libraryA = makeSourceLibrary(sourcesParent, "AssetsA", true)
	local libraryB = makeSourceLibrary(sourcesParent, "AssetsB", false)
	expect(
		libraryA.registry.sourceSignature == libraryB.registry.sourceSignature,
		"registry source signature changed with source insertion order or test-root name"
	)

	local modelPivotBefore = libraryA.formationModel:GetPivot()
	local modelBoundsBefore, modelSizeBefore = libraryA.formationModel:GetBoundingBox()
	local modelColorBefore = libraryA.formationMesh.Color
	local modelAppearanceColorBefore = getSurfaceAppearance(libraryA.formationMesh).Color
	local looseAlphaCFrameBefore = libraryA.looseAlpha.CFrame
	local looseAlphaSizeBefore = libraryA.looseAlpha.Size
	local looseAlphaColorBefore = libraryA.looseAlpha.Color
	local looseAlphaAppearanceColorBefore = getSurfaceAppearance(libraryA.looseAlpha).Color
	local looseZuluCFrameBefore = libraryA.looseZulu.CFrame
	local looseZuluSizeBefore = libraryA.looseZulu.Size
	local looseZuluColorBefore = libraryA.looseZulu.Color
	local looseZuluAppearanceColorBefore = getSurfaceAppearance(libraryA.looseZulu).Color

	local outputParentA = makeFolder("OutputA", testContainer)
	local outputParentB = makeFolder("OutputB", testContainer)
	local rootA, reportA = publish(outputParentA, libraryA, true)
	local rootB, reportB = publish(outputParentB, libraryB, false)
	local sightlineOutput = makeFolder("SightlinePriorityOutput", testContainer)
	local sightlineRoot = ImportedRockPublisher.GetOrCreateRoot(sightlineOutput)
	local sightlineReport = ImportedRockPublisher.PublishLevel({
		parent = sightlineRoot,
		revealLevel = 1,
		manifestDigest = "sightline-priority",
		worldSeed = 47_129,
		clusters = { makeSightlinePriorityCluster() },
		registry = libraryA.registry,
		sampler = makeSampler(),
	})
	expect(sightlineReport.placedCount == 1, "sightline-priority setup did not publish exactly one overlapping rock")
	local sightlineAsset = getGeneratedAsset(sightlineRoot, "sightline_priority")
	expect(
		sightlineAsset:GetAttribute("RockAssemblyRole") == "Landmark",
		"SightlineFoot occupied the cluster before its Landmark"
	)
	local missingCategoryOutput = makeFolder("MissingExactCategoryOutput", testContainer)
	local missingCategoryRoot = ImportedRockPublisher.GetOrCreateRoot(missingCategoryOutput)
	local missingCategoryPlacement = makePlacement(300, 0, 1)
	missingCategoryPlacement.rockCategory = "Formation_Tall"
	missingCategoryPlacement.assemblyType = "SightlineFormation"
	missingCategoryPlacement.assemblyRole = "Landmark"
	local missingCategoryReport = ImportedRockPublisher.PublishLevel({
		parent = missingCategoryRoot,
		revealLevel = 1,
		manifestDigest = "missing-exact-category",
		worldSeed = 47_129,
		clusters = {
			{
				id = "missing_exact_tall",
				assetFamily = "RidgeOutcrops",
				formationId = "Formation_Test",
				revealLevel = 1,
				sectorId = "Sector_Missing",
				collisionClass = "Cover",
				placements = { missingCategoryPlacement },
			},
		},
		registry = libraryA.registry,
		sampler = makeSampler(),
	})
	expect(missingCategoryReport.placedCount == 0, "missing exact category fell back to an available category")
	expect(missingCategoryReport.skippedMissingCategoryCount == 1, "missing exact category skip was not counted")
	expect(
		getLevelFolder(missingCategoryRoot):FindFirstChild("missing_exact_tall") == nil,
		"missing exact category retained an empty cluster"
	)

	expect(
		reportA.placedCount == 2 and reportB.placedCount == 2,
		`each deterministic run should publish two rocks (got {reportA.placedCount}/{reportB.placedCount})`
	)
	expect(
		reportA.overlapRejectedCount == 1 and reportB.overlapRejectedCount == 1,
		"each deterministic run should reject the overlapping third placement"
	)
	expect(
		reportA.partCount == 4 and reportB.partCount == 4,
		"part metrics should include two meshes, one helper, and one collision proxy"
	)
	expect(table.isfrozen(reportA.placedCountByCategory), "category metrics are not frozen")
	expect(rootA:GetAttribute("PlacedCount") == 2, "root placed-count aggregate is wrong")
	expect(rootA:GetAttribute("PartCount") == 4, "root part-count aggregate is wrong")
	expect(rootA:GetAttribute("OverlapRejectedCount") == 1, "root overlap metric is wrong")
	expect(rootA:GetAttribute("VisualEnvelopeRejectedCount") == 0, "root visual-envelope metric is wrong")
	expect(
		reportA.visualEnvelopeRejectedCount == 0 and reportB.visualEnvelopeRejectedCount == 0,
		"valid translated-pivot sources were rejected by the visual-envelope guard"
	)
	expect(rootA:GetAttribute("SourceAssetCount") == 3, "root source count is wrong")
	expect(rootA:GetAttribute("InvalidSourceAssetCount") == 0, "root invalid-source count is wrong")
	expect(rootA:GetAttribute("SourceSignature") == libraryA.registry.sourceSignature, "root source signature is wrong")
	expect(getLevelFolder(rootA):GetAttribute("ImportedRockPublicationComplete") == true, "level is not complete")

	local modelA = getGeneratedAsset(rootA, "a_model")
	local meshA = getGeneratedAsset(rootA, "b_mesh")
	local modelB = getGeneratedAsset(rootB, "a_model")
	local meshB = getGeneratedAsset(rootB, "b_mesh")
	expect(modelA:IsA("Model") and modelB:IsA("Model"), "Model source did not publish as a Model clone")
	expect(meshA:IsA("MeshPart") and meshB:IsA("MeshPart"), "MeshPart source did not publish as a MeshPart clone")
	expect(
		getLevelFolder(rootA):FindFirstChild("c_overlap") == nil,
		"empty overlap-rejected cluster folder was retained"
	)

	local deterministicComparisons = 0
	for _, pair in { { modelA, modelB }, { meshA, meshB } } do
		deterministicComparisons += 1
		expect(
			deterministicSignature(pair[1]) == deterministicSignature(pair[2]),
			"source or variation selection changed with source/cluster insertion order"
		)
	end

	expectCommonAttributes(modelA, "Formation_Medium", "Slate")
	expectCommonAttributes(meshA, "Loose_Medium", "Basalt")
	expect(CollectionService:HasTag(modelA, "GeneratedFormation"), "formation clone missing formation tag")
	expect(not CollectionService:HasTag(modelA, "GeneratedLooseRock"), "formation clone has loose-rock tag")
	expect(CollectionService:HasTag(meshA, "GeneratedLooseRock"), "loose clone missing loose-rock tag")
	expect(not CollectionService:HasTag(meshA, "GeneratedFormation"), "loose clone has formation tag")
	expectGrounded(modelA)
	expectGrounded(meshA)
	expectAlmostEqual(meshA:GetPivot().Position.X, 100, "direct MeshPart pivot X placement")
	expectAlmostEqual(meshA:GetPivot().Position.Z, 0, "direct MeshPart pivot Z placement")
	local appliedMeshScale = meshA:GetAttribute("AppliedScale")
	if type(appliedMeshScale) ~= "number" then
		fail("direct MeshPart is missing its applied scale")
	end
	expectAlmostEqual(
		meshA.PivotOffset.Position.Magnitude,
		libraryA.looseAlpha.PivotOffset.Position.Magnitude * appliedMeshScale,
		"direct MeshPart pivot-offset scaling"
	)
	local footprintRadius = meshA:GetAttribute("RockFootprintRadius")
	if type(footprintRadius) ~= "number" then
		fail("direct MeshPart is missing its numeric RockFootprintRadius")
	end
	local visualFootprintRadius = meshA:GetAttribute("RockVisualFootprintRadius")
	if type(visualFootprintRadius) ~= "number" then
		fail("direct MeshPart is missing its numeric RockVisualFootprintRadius")
	end
	local meshBoundsCFrame, meshBoundsSize = getBounds(meshA)
	local separationRatio = DecorCatalog.ROCK_ASSETS.CATEGORIES.Loose_Medium.minimumSeparationRatio
	local expectedVisualFootprintRadius =
		getHorizontalBoundsRadius(meshBoundsCFrame, meshBoundsSize, Vector2.new(100, 0))
	local expectedFootprintRadius = expectedVisualFootprintRadius * separationRatio
	expectAlmostEqual(
		visualFootprintRadius,
		expectedVisualFootprintRadius,
		"pivot-aware oriented-bounds visual footprint radius"
	)
	expectAlmostEqual(footprintRadius, expectedFootprintRadius, "pivot-aware oriented-bounds footprint radius")
	expectAlmostEqual(
		footprintRadius,
		visualFootprintRadius * separationRatio,
		"separation footprint remains derived from the full visual footprint"
	)
	expect(
		visualFootprintRadius
			<= DecorCatalog.ROCK_ASSETS.CATEGORIES.Loose_Medium.maximumPlacementFootprintRadiusStuds + EPSILON,
		"valid translated and rotated pivot exceeded the configured visual envelope"
	)
	local centeredFootprintRadius = math.max(meshBoundsSize.X, meshBoundsSize.Z) * 0.5 * separationRatio
	expect(
		footprintRadius > centeredFootprintRadius + EPSILON,
		"pivot-offset rotated source fell back to a centered-bounds footprint radius"
	)
	expectTinted(modelA, "Slate")
	expectTinted(meshA, "Basalt")

	local modelVisual = getVisualMesh(modelA)
	local looseVisual = getVisualMesh(meshA)
	expect(modelVisual.Anchored and not modelVisual.CanTouch, "formation MeshPart was not made static")
	expect(not modelVisual.CanCollide and not modelVisual.CanQuery, "formation visual mesh retained collision")
	local formationProxy = getCollisionProxy(modelA)
	expect(formationProxy ~= nil, "formation did not receive its simple collision proxy")
	expect(
		formationProxy ~= nil
			and formationProxy.Transparency == 1
			and formationProxy.Anchored
			and formationProxy.CanCollide
			and formationProxy.CanQuery
			and not formationProxy.CanTouch
			and not formationProxy.CastShadow,
		"formation collision proxy policy was not applied"
	)
	expect(
		formationProxy ~= nil and CollectionService:HasTag(formationProxy, "GeneratedRockCollisionProxy"),
		"formation collision proxy is not tagged"
	)
	expect(looseVisual.Anchored and not looseVisual.CanTouch, "loose MeshPart was not made static")
	expect(not looseVisual.CanCollide and not looseVisual.CanQuery, "non-colliding loose-rock policy was not applied")
	expect(getCollisionProxy(meshA) == nil, "non-colliding loose rock received a collision proxy")

	if not modelA:IsA("Model") then
		fail("formation clone stopped being a Model during validation")
	end
	local generatedHelper = modelA:FindFirstChild("InvisibleAuthoringHelper", true)
	if generatedHelper == nil or not generatedHelper:IsA("Part") then
		fail("formation clone lost its invisible authoring helper")
	end
	expect(generatedHelper.Transparency == 1, "ordinary helper Part became visible fallback geometry")
	expect(
		not generatedHelper.CanCollide and not generatedHelper.CanQuery and not generatedHelper.CastShadow,
		"ordinary helper Part became generated collision or shadow geometry"
	)
	for _, descendant in getLevelFolder(rootA):GetDescendants() do
		if descendant:IsA("BasePart") and not descendant:IsA("MeshPart") then
			expect(descendant.Transparency == 1, `visible ordinary Part fallback found at {descendant:GetFullName()}`)
		end
	end

	expect(libraryA.formationModel:GetPivot() == modelPivotBefore, "publisher moved the source Model")
	local modelBoundsAfter, modelSizeAfter = libraryA.formationModel:GetBoundingBox()
	expect(
		modelBoundsAfter == modelBoundsBefore and modelSizeAfter == modelSizeBefore,
		"publisher scaled the source Model"
	)
	expectColorAlmostEqual(libraryA.formationMesh.Color, modelColorBefore, "source Model mesh color")
	expectColorAlmostEqual(
		getSurfaceAppearance(libraryA.formationMesh).Color,
		modelAppearanceColorBefore,
		"source Model SurfaceAppearance color"
	)
	expect(libraryA.helperPart.CanCollide and libraryA.helperPart.CanQuery, "publisher mutated the source helper Part")
	expect(libraryA.looseAlpha.CFrame == looseAlphaCFrameBefore, "publisher moved the source MeshPart")
	expect(libraryA.looseAlpha.Size == looseAlphaSizeBefore, "publisher scaled the source MeshPart")
	expectColorAlmostEqual(libraryA.looseAlpha.Color, looseAlphaColorBefore, "source loose MeshPart color")
	expectColorAlmostEqual(
		getSurfaceAppearance(libraryA.looseAlpha).Color,
		looseAlphaAppearanceColorBefore,
		"source loose SurfaceAppearance color"
	)
	expect(libraryA.looseZulu.CFrame == looseZuluCFrameBefore, "publisher moved the alternate source MeshPart")
	expect(libraryA.looseZulu.Size == looseZuluSizeBefore, "publisher scaled the alternate source MeshPart")
	expectColorAlmostEqual(libraryA.looseZulu.Color, looseZuluColorBefore, "alternate source loose MeshPart color")
	expectColorAlmostEqual(
		getSurfaceAppearance(libraryA.looseZulu).Color,
		looseZuluAppearanceColorBefore,
		"alternate source loose SurfaceAppearance color"
	)
	expect(
		not CollectionService:HasTag(libraryA.formationModel, "GeneratedRock"),
		"source Model was tagged as generated"
	)
	expect(
		not CollectionService:HasTag(libraryA.looseAlpha, "GeneratedRock"),
		"source MeshPart was tagged as generated"
	)

	local sameRoot = ImportedRockPublisher.GetOrCreateRoot(outputParentA)
	expect(sameRoot == rootA, "GetOrCreateRoot did not reuse its owned root")
	modelA:SetAttribute("SyntheticReuseSentinel", true)
	local reused = ImportedRockPublisher.PublishLevel({
		parent = rootA,
		revealLevel = 1,
		manifestDigest = "synthetic-determinism",
		worldSeed = 47_129,
		clusters = makeClusters(false),
		registry = libraryA.registry,
		sampler = makeSampler(),
	})
	expect(reused.reused, "matching manifest digest did not reuse the owned level")
	expect(getGeneratedAsset(rootA, "a_model") == modelA, "idempotent reuse replaced a generated clone")
	expect(modelA:GetAttribute("SyntheticReuseSentinel") == true, "idempotent reuse rebuilt the generated clone")
	expect(reused.placedCount == reportA.placedCount, "reused report changed placed-count metrics")
	expect(reused.overlapRejectedCount == reportA.overlapRejectedCount, "reused report changed overlap metrics")
	expect(
		reused.visualEnvelopeRejectedCount == reportA.visualEnvelopeRejectedCount,
		"reused report changed visual-envelope metrics"
	)
	local manifestRebuilt = ImportedRockPublisher.PublishLevel({
		parent = rootA,
		revealLevel = 1,
		manifestDigest = "synthetic-determinism-v2",
		worldSeed = 47_129,
		clusters = makeClusters(false),
		registry = libraryA.registry,
		sampler = makeSampler(),
	})
	expect(not manifestRebuilt.reused, "manifest digest change reused stale generated clones")
	local modelAfterManifestChange = getGeneratedAsset(rootA, "a_model")
	expect(
		modelAfterManifestChange:GetAttribute("SyntheticReuseSentinel") == nil,
		"manifest digest change retained the stale generated level"
	)
	modelAfterManifestChange:SetAttribute("SyntheticReuseSentinel", true)

	libraryA.looseAlpha.Size += Vector3.new(1, 0, 0)
	local changedRegistry = RockAssetRegistry.BuildFromAssetsRoot(libraryA.assetsRoot, false)
	expect(
		changedRegistry.sourceSignature ~= libraryA.registry.sourceSignature,
		"authored source content change did not change the registry signature"
	)
	local rebuilt = ImportedRockPublisher.PublishLevel({
		parent = rootA,
		revealLevel = 1,
		manifestDigest = "synthetic-determinism-v2",
		worldSeed = 47_129,
		clusters = makeClusters(false),
		registry = changedRegistry,
		sampler = makeSampler(),
	})
	expect(not rebuilt.reused, "source-library change reused stale generated clones")
	expect(
		getGeneratedAsset(rootA, "a_model"):GetAttribute("SyntheticReuseSentinel") == nil,
		"source-library change retained the stale generated level"
	)

	expectUnownedRefusals(testContainer)
	return reportA.placedCount + reportB.placedCount, deterministicComparisons, reportA.overlapRejectedCount
end

function ImportedRockPublisherTests.Run(): TestReport
	expectationsChecked = 0
	expect(
		ServerStorage:FindFirstChild(TEST_CONTAINER_NAME) == nil,
		`ServerStorage.{TEST_CONTAINER_NAME} already exists; refusing to overwrite it`
	)
	local testContainer = makeFolder(TEST_CONTAINER_NAME, ServerStorage)
	local assetsPublished = 0
	local budgetPreflights = 0
	local deterministicComparisons = 0
	local overlapRejections = 0
	local visualEnvelopeRejections = 0
	local success, failure = xpcall(function()
		budgetPreflights = runBudgetPreflightTest(testContainer)
		assetsPublished, deterministicComparisons, overlapRejections = runSyntheticTest(testContainer)
		deterministicComparisons += runRejectionRecordTest(testContainer)
		local requiredCoreAssets: number
		local requiredCoreOverlapRejections: number
		requiredCoreAssets, requiredCoreOverlapRejections = runRequiredCorePublicationTest(testContainer)
		assetsPublished += requiredCoreAssets
		overlapRejections += requiredCoreOverlapRejections
		local envelopeComparisons: number
		envelopeComparisons, visualEnvelopeRejections = runVisualEnvelopeGuardTest(testContainer)
		deterministicComparisons += envelopeComparisons
	end, debug.traceback)
	testContainer:Destroy()
	local cleanupConfirmed = testContainer.Parent == nil
	if not success then
		error(tostring(failure), 2)
	end
	expect(cleanupConfirmed, "synthetic source and publication hierarchy was not destroyed")

	local report: TestReport = table.freeze({
		assetsPublished = assetsPublished,
		budgetPreflights = budgetPreflights,
		deterministicComparisons = deterministicComparisons,
		expectationsChecked = expectationsChecked,
		overlapRejections = overlapRejections,
		visualEnvelopeRejections = visualEnvelopeRejections,
		cleanupConfirmed = cleanupConfirmed,
	})
	print(
		`[ImportedRockPublisherTests] Passed {report.expectationsChecked} expectations across {report.budgetPreflights} budget preflights and {report.assetsPublished} published assets with {report.deterministicComparisons} deterministic comparisons, {report.overlapRejections} overlap rejection, {report.visualEnvelopeRejections} visual-envelope rejections, and cleanup confirmed`
	)
	return report
end

return table.freeze(ImportedRockPublisherTests)

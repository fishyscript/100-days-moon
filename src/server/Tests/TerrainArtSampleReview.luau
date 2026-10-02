--!strict

-- Explicit Studio Play fixture. This module is never loaded by the server bootstrap.
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local PLACE_ID = 114300851838412
local ASSET_FOLDER_NAME = "LunarTerrainArtSamples"
local V3_ASSET_FOLDER_NAME = "LunarTerrainArtSamplesV3"
local REVIEW_FOLDER_NAME = "TerrainArtSampleReview"
local OWNED_ATTRIBUTE = "TerrainArtSampleReviewOwned"
local COLLIDER_PREFIX = "COLLIDER_"
local REVEAL = require(ReplicatedStorage.Shared.Config.GameConfig).ORE_REVEAL

local TerrainArtSampleReview = {}

local function isVisualGroup(name: string, group: string): boolean
	return name:sub(1, #group) == group or name:find("__" .. group, 1, true) ~= nil
end

local function assertDisposableStudioPlay()
	assert(
		RunService:IsStudio() and RunService:IsRunning() and RunService:IsServer() and game.PlaceId == PLACE_ID,
		"[TerrainArtSampleReview] Run only from the Game place server during Studio Play"
	)
end

local function expectChild(parent: Instance, name: string, className: string): Instance
	local child = parent:FindFirstChild(name)
	assert(
		child ~= nil and child:IsA(className),
		`[TerrainArtSampleReview] Missing {parent:GetFullName()}.{name} ({className})`
	)
	return child
end

local function loadRecipe(assetFolderName: string?): (any, Instance, Vector3)
	local assets = expectChild(ServerStorage, assetFolderName or ASSET_FOLDER_NAME, "Folder")
	local encoded = assets:GetAttribute("LayoutJson")
	assert(type(encoded) == "string" and #encoded > 0, "[TerrainArtSampleReview] Missing LayoutJson attribute")
	local recipe = HttpService:JSONDecode(encoded) :: any
	assert(type(recipe) == "table" and recipe.voxelSize == 4, "[TerrainArtSampleReview] Invalid 4-stud layout recipe")
	local gameMap = Workspace:FindFirstChild("GameMap")
	assert(
		gameMap ~= nil and (gameMap:IsA("Model") or gameMap:IsA("Folder")),
		"[TerrainArtSampleReview] Missing Workspace.GameMap"
	)
	local marker = expectChild(gameMap, "GeneratorMarker", "BasePart") :: BasePart
	local center = marker:GetAttribute("ExplorationCenter")
	assert(typeof(center) == "Vector3", "[TerrainArtSampleReview] GeneratorMarker.ExplorationCenter is required")
	return recipe, assets, center :: Vector3
end

local function clamp01(value: number): number
	return math.clamp(value, 0, 1)
end

local function smoothstep(value: number): number
	local t = clamp01(value)
	return t * t * (3 - 2 * t)
end

local function pathHeight(recipe: any, x: number): number
	local path = recipe.path
	local progress = clamp01((x - path.startX) / (path.endX - path.startX))
	return path.startY + (path.endY - path.startY) * progress
end

local function desiredHeight(recipe: any, x: number, z: number): number
	local crater = recipe.crater
	local ridge = recipe.ridge
	local detail = recipe.detail
	local path = recipe.path
	local distance = math.sqrt((x - crater.x) ^ 2 + (z - crater.z) ^ 2)
	local bowl = 0
	if distance < crater.radius then
		local normalized = distance / crater.radius
		bowl = -crater.depth * (1 - normalized * normalized) ^ 2
	end
	local rim = 0
	if distance >= crater.radius and distance < crater.radius + crater.rimWidth then
		local phase = (distance - crater.radius) / crater.rimWidth
		rim = crater.rimHeight * math.sin(phase * math.pi) ^ 2
	end
	local ridgeProgress = smoothstep((x - ridge.startX) / (ridge.endX - ridge.startX))
	local shoulder = ridge.shoulderRise * ridgeProgress * smoothstep(math.abs(z) / ridge.shoulderFullZ)
	local noise = math.noise(x * detail.noiseScale, z * detail.noiseScale) * detail.noiseHeight
	local outsidePath =
		smoothstep((math.abs(z - path.z) - path.clearHalfWidth) / (path.blendHalfWidth - path.clearHalfWidth))
	return pathHeight(recipe, x)
		+ bowl * (crater.pathDepthFraction + (1 - crater.pathDepthFraction) * outsidePath)
		+ (rim + shoulder) * outsidePath
		+ noise * (detail.pathNoiseFraction + (1 - detail.pathNoiseFraction) * outsidePath)
end

local function terrainMaterial(recipe: any, x: number, z: number): Enum.Material
	local materials = recipe.materials
	local crater = recipe.crater
	local distance = math.sqrt((x - crater.x) ^ 2 + (z - crater.z) ^ 2)
	if x >= materials.basaltFromX or distance <= materials.craterBasaltRadius then
		return Enum.Material.Asphalt
	elseif x >= materials.bedrockFromX then
		return Enum.Material.Sandstone
	end
	return Enum.Material.Sand
end

local function validateAssets(recipe: any, assets: Instance, isV3: boolean)
	local materialSources = expectChild(assets, "Materials", "Folder")
	local prototypes = expectChild(assets, "Prototypes", "Folder")
	for _, assignment in
		{
			{ name = recipe.materials.regolith, material = Enum.Material.Sand },
			{ name = recipe.materials.bedrock, material = Enum.Material.Sandstone },
			{ name = recipe.materials.basalt, material = Enum.Material.Asphalt },
		}
	do
		local source = expectChild(materialSources, assignment.name, "MaterialVariant") :: MaterialVariant
		assert(
			source.BaseMaterial == assignment.material,
			`[TerrainArtSampleReview] Wrong base material for {assignment.name}`
		)
		local existing = MaterialService:FindFirstChild(assignment.name)
		assert(
			existing == nil or existing:GetAttribute(OWNED_ATTRIBUTE) == true,
			`[TerrainArtSampleReview] Material name already used: {assignment.name}`
		)
	end
	local existingReview = Workspace:FindFirstChild(REVIEW_FOLDER_NAME)
	assert(
		existingReview == nil or existingReview:GetAttribute(OWNED_ATTRIBUTE) == true,
		"[TerrainArtSampleReview] Review folder name already used"
	)
	for _, group in { recipe.art, recipe.ore } do
		for _, entry in group do
			local model = expectChild(prototypes, entry.prototype, "Model") :: Model
			local partCount = 0
			for _, descendant in model:GetDescendants() do
				assert(
					not descendant:IsA("Script") and not descendant:IsA("LocalScript"),
					"[TerrainArtSampleReview] Art prototypes must contain no scripts"
				)
				if descendant:IsA("BasePart") then
					partCount += 1
				end
			end
			assert(partCount > 0, `[TerrainArtSampleReview] Empty art prototype: {entry.prototype}`)
		end
	end
	if isV3 then
		for _, entry in recipe.ore do
			local model = expectChild(prototypes, entry.prototype, "Model") :: Model
			local hostCount = 0
			local mineralCount = 0
			for _, descendant in model:GetDescendants() do
				if descendant:IsA("MeshPart") then
					if isVisualGroup(descendant.Name, "HOST_") then
						hostCount += 1
						assert(
							descendant:FindFirstChildOfClass("SurfaceAppearance") ~= nil,
							"[TerrainArtSampleReview] V3 HOST_ mesh has no PBR appearance"
						)
					elseif isVisualGroup(descendant.Name, "MINERAL_") then
						mineralCount += 1
						assert(
							descendant:FindFirstChildOfClass("SurfaceAppearance") ~= nil,
							"[TerrainArtSampleReview] V3 MINERAL_ mesh has no PBR appearance"
						)
					end
				end
			end
			assert(
				hostCount == 1 and mineralCount == 1,
				"[TerrainArtSampleReview] Expected one V3 HOST_ and MINERAL_ mesh per ore"
			)
		end
	end
end

local function prepareMaterials(recipe: any, assets: Instance): ({ [string]: string }, { [string]: Color3 })
	local source = expectChild(assets, "Materials", "Folder")
	local names = recipe.materials
	local neutral = names.neutralTerrainColor
	local neutralColor = Color3.fromRGB(neutral[1], neutral[2], neutral[3])
	local assignments = {
		{ name = names.regolith, material = Enum.Material.Sand },
		{ name = names.bedrock, material = Enum.Material.Sandstone },
		{ name = names.basalt, material = Enum.Material.Asphalt },
	}
	local previousOverrides: { [string]: string } = {}
	local previousColors: { [string]: Color3 } = {}
	for _, assignment in assignments do
		local original = expectChild(source, assignment.name, "MaterialVariant") :: MaterialVariant
		assert(
			original.BaseMaterial == assignment.material,
			`[TerrainArtSampleReview] Wrong base material for {assignment.name}`
		)
		local existing = MaterialService:FindFirstChild(assignment.name)
		if existing ~= nil then
			assert(
				existing:GetAttribute(OWNED_ATTRIBUTE) == true,
				`[TerrainArtSampleReview] Material name already used: {assignment.name}`
			)
			existing:Destroy()
		end
		local clone = original:Clone()
		clone:SetAttribute(OWNED_ATTRIBUTE, true)
		clone.Parent = MaterialService
		previousOverrides[assignment.material.Name] = MaterialService:GetBaseMaterialOverride(assignment.material)
		previousColors[assignment.material.Name] = Workspace.Terrain:GetMaterialColor(assignment.material)
		MaterialService:SetBaseMaterialOverride(assignment.material, clone.Name)
		Workspace.Terrain:SetMaterialColor(assignment.material, neutralColor)
	end
	return previousOverrides, previousColors
end

local function writePatch(recipe: any, center: Vector3): (Region3, number)
	local patch = recipe.patch
	local resolution = recipe.voxelSize
	local region = Region3.new(
		Vector3.new(center.X + patch.minX, patch.minY, center.Z + patch.minZ),
		Vector3.new(center.X + patch.maxX, patch.maxY, center.Z + patch.maxZ)
	):ExpandToGrid(resolution)
	local materials, occupancies = Workspace.Terrain:ReadVoxels(region, resolution)
	local minimum = region.CFrame.Position - region.Size * 0.5
	local columns = 0
	for ix = 1, #materials do
		for iz = 1, #materials[ix][1] do
			local worldX = minimum.X + (ix - 0.5) * resolution
			local worldZ = minimum.Z + (iz - 0.5) * resolution
			local x = worldX - center.X
			local z = worldZ - center.Z
			local edgeDistance = math.min(x - patch.minX, patch.maxX - x, z - patch.minZ, patch.maxZ - z)
			local blend = smoothstep(edgeDistance / patch.edgeFeather)
			if blend > 0 then
				local oldHeight = patch.minY
				for iy = #materials[ix], 1, -1 do
					local occupancy = occupancies[ix][iy][iz]
					if occupancy > 0 then
						oldHeight = minimum.Y + (iy - 1 + occupancy) * resolution
						break
					end
				end
				local target = oldHeight + (desiredHeight(recipe, x, z) - oldHeight) * blend
				local material = terrainMaterial(recipe, x, z)
				for iy = 1, #materials[ix] do
					local cellBottom = minimum.Y + (iy - 1) * resolution
					local occupancy = clamp01((target - cellBottom) / resolution)
					local originalMaterial = materials[ix][iy][iz]
					local materialThreshold = clamp01(
						(
							math.noise(
								x * patch.materialNoiseScale,
								z * patch.materialNoiseScale,
								iy * patch.materialNoiseVerticalScale
							) + 1
						) * 0.5
					)
					occupancies[ix][iy][iz] = occupancy
					materials[ix][iy][iz] = if occupancy == 0
						then Enum.Material.Air
						elseif
							blend >= 1
							or originalMaterial == Enum.Material.Air
							or blend > materialThreshold
						then material
						else originalMaterial
				end
				columns += 1
			end
		end
	end
	Workspace.Terrain:WriteVoxels(region, resolution, materials, occupancies)
	-- Terrain collision rebuilds asynchronously after the voxel write.
	task.wait(patch.meshSettleSeconds)
	return region, columns
end

local function terrainHeight(recipe: any, worldX: number, worldZ: number, raycast: RaycastParams): number
	local patch = recipe.patch
	local rayHeight = recipe.path.teleportHeight
	local deadline = os.clock() + patch.rayTimeoutSeconds
	local hit = Workspace:Raycast(
		Vector3.new(worldX, patch.maxY + rayHeight, worldZ),
		Vector3.new(0, -(patch.maxY - patch.minY + rayHeight * 2), 0),
		raycast
	)
	while hit == nil and os.clock() < deadline do
		task.wait(patch.rayRetrySeconds)
		hit = Workspace:Raycast(
			Vector3.new(worldX, patch.maxY + rayHeight, worldZ),
			Vector3.new(0, -(patch.maxY - patch.minY + rayHeight * 2), 0),
			raycast
		)
	end
	assert(
		hit ~= nil and hit.Instance == Workspace.Terrain,
		`[TerrainArtSampleReview] Missing terrain at {worldX}, {worldZ}`
	)
	return hit.Position.Y
end

local function prepareOreReveal(model: Model, oreType: string, isV3: boolean): boolean
	local nearColor = REVEAL.PREVIEW.NEAR_COLORS[oreType]
	if not REVEAL.ENABLED or nearColor == nil then
		return false
	end
	if isV3 then
		local host: MeshPart? = nil
		local mineral: MeshPart? = nil
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("MeshPart") then
				if isVisualGroup(descendant.Name, "HOST_") then
					assert(host == nil, "[TerrainArtSampleReview] Expected one V3 HOST_ mesh")
					host = descendant
				elseif isVisualGroup(descendant.Name, "MINERAL_") then
					assert(mineral == nil, "[TerrainArtSampleReview] Expected one V3 MINERAL_ mesh")
					mineral = descendant
				end
			end
		end
		assert(host ~= nil and mineral ~= nil, "[TerrainArtSampleReview] V3 ore requires HOST_ and MINERAL_ meshes")
		local hostAppearance = host:FindFirstChildOfClass("SurfaceAppearance")
		local mineralAppearance = mineral:FindFirstChildOfClass("SurfaceAppearance")
		assert(
			hostAppearance ~= nil and mineralAppearance ~= nil,
			"[TerrainArtSampleReview] V3 ore requires both imported PBR appearances"
		)
		local far = mineral:Clone()
		far.Name = "OreRevealFarLayer"
		far.TextureID = ""
		far.CanCollide = false
		far.CanQuery = false
		far.CanTouch = false
		far.Transparency = 0
		local oldFarAppearance = far:FindFirstChildOfClass("SurfaceAppearance")
		if oldFarAppearance ~= nil then
			oldFarAppearance:Destroy()
		end
		local farAppearance = hostAppearance:Clone()
		farAppearance.Parent = far
		far:SetAttribute(REVEAL.MINERAL_ATTRIBUTE, true)
		far:SetAttribute(REVEAL.LAYER_ATTRIBUTE, "Far")
		far.Parent = model
		-- The original mineral maps remain untouched for the near view.
		mineral.Transparency = 1
		mineral:SetAttribute(REVEAL.MINERAL_ATTRIBUTE, true)
		mineral:SetAttribute(REVEAL.LAYER_ATTRIBUTE, "Near")
		model:SetAttribute("OreType", oreType)
		model:SetAttribute("NodeId", "Preview_" .. oreType)
		model:SetAttribute("Stage", "Large")
		return true
	end
	local hostAppearance: SurfaceAppearance? = nil
	for _, descendant in model:GetDescendants() do
		local parent = descendant.Parent
		if descendant:IsA("SurfaceAppearance") and parent and not parent.Name:find("MINERAL_", 1, true) then
			hostAppearance = descendant
			break
		end
	end
	assert(hostAppearance ~= nil, "[TerrainArtSampleReview] Missing host PBR appearance")
	local profile = REVEAL.PREVIEW.MINERAL_PROFILES[oreType]
	local mineralCount = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") and descendant.Name:find("MINERAL_", 1, true) then
			mineralCount += 1
			-- The imported mineral parts face along their local -Z, even after route yaw.
			local isolatedIronFacet = oreType == "Iron" and descendant.Name:find("Facet", 1, true) ~= nil
			if not isolatedIronFacet then
				descendant.Size *= profile.SCALE
				descendant.CFrame += descendant.CFrame.LookVector * profile.LIFT_STUDS
			end
			descendant.TextureID = ""
			-- V1's thin imported vein faces point inward; expose both faces for this preview.
			descendant.DoubleSided = true
			local previous = descendant:FindFirstChildOfClass("SurfaceAppearance")
			if previous then
				previous:Destroy()
			end
			local appearance = hostAppearance:Clone()
			appearance.Color = REVEAL.PREVIEW.FAR_COLOR
			appearance.Parent = descendant
			descendant:SetAttribute(REVEAL.MINERAL_ATTRIBUTE, true)
			descendant:SetAttribute(REVEAL.FAR_COLOR_ATTRIBUTE, REVEAL.PREVIEW.FAR_COLOR)
			descendant:SetAttribute(REVEAL.NEAR_COLOR_ATTRIBUTE, nearColor)
		end
	end
	assert(mineralCount > 0, "[TerrainArtSampleReview] Missing mineral MeshParts")
	model:SetAttribute("OreType", oreType)
	model:SetAttribute("NodeId", "Preview_" .. oreType)
	model:SetAttribute("Stage", "Large")
	return true
end

local function placeModels(recipe: any, assets: Instance, center: Vector3, isV3: boolean): (number, number, number)
	local prototypes = expectChild(assets, "Prototypes", "Folder")
	local old = Workspace:FindFirstChild(REVIEW_FOLDER_NAME)
	if old ~= nil then
		assert(old:GetAttribute(OWNED_ATTRIBUTE) == true, "[TerrainArtSampleReview] Review folder name already used")
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = REVIEW_FOLDER_NAME
	folder:SetAttribute(OWNED_ATTRIBUTE, true)
	folder.Parent = Workspace
	local neutral = recipe.models.neutralMeshColor
	local neutralColor = Color3.fromRGB(neutral[1], neutral[2], neutral[3])
	local tint = recipe.models.surfaceTint
	local surfaceTint = Color3.fromRGB(tint[1], tint[2], tint[3])
	local colliderCount = 0
	local raycast = RaycastParams.new()
	raycast.FilterType = Enum.RaycastFilterType.Include
	raycast.FilterDescendantsInstances = { Workspace.Terrain }
	local function add(entry: any)
		local original = expectChild(prototypes, entry.prototype, "Model") :: Model
		local clone = original:Clone()
		clone:ScaleTo(entry.scale)
		local sourcePivot = clone:GetPivot()
		clone:PivotTo(
			CFrame.new(sourcePivot.Position) * CFrame.Angles(0, math.rad(entry.yaw), 0) * sourcePivot.Rotation
		)
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("SurfaceAppearance") then
				descendant.Color = surfaceTint
			end
			if descendant:IsA("BasePart") then
				local isCollider = descendant.Name:sub(1, #COLLIDER_PREFIX) == COLLIDER_PREFIX
					and entry.prototype ~= "rubble_cluster"
				descendant.Anchored = true
				descendant.CanCollide = isCollider
				descendant.CanQuery = isCollider
				descendant.CanTouch = false
				if isCollider then
					descendant.Transparency = 1
					colliderCount += 1
				elseif descendant:IsA("MeshPart") then
					descendant.Color = neutralColor
				end
			end
		end
		local bounds, size = clone:GetBoundingBox()
		local worldX = center.X + entry.x
		local worldZ = center.Z + entry.z
		local groundY = terrainHeight(recipe, worldX, worldZ, raycast)
		local bottomY = bounds.Position.Y - size.Y * 0.5
		local offset = Vector3.new(
			worldX - bounds.Position.X,
			groundY - recipe.models.burialDepth - bottomY,
			worldZ - bounds.Position.Z
		)
		clone:PivotTo(clone:GetPivot() + offset)
		local revealEnabled = prepareOreReveal(clone, entry.prototype, isV3)
		clone.Name = entry.prototype
		clone.Parent = folder
		if revealEnabled then
			CollectionService:AddTag(clone, REVEAL.TAG)
		end
	end
	for _, entry in recipe.art do
		add(entry)
	end
	for _, entry in recipe.ore do
		add(entry)
	end
	return #recipe.art, #recipe.ore, colliderCount
end

local function measurePath(recipe: any, center: Vector3): (number, { any })
	local path = recipe.path
	local points = {}
	local maxSlope = 0
	local previousLaneYs: { number }? = nil
	local previousX: number? = nil
	local raycast = RaycastParams.new()
	raycast.FilterType = Enum.RaycastFilterType.Include
	raycast.FilterDescendantsInstances = { Workspace.Terrain }
	local lanes = { path.z - path.clearHalfWidth, path.z, path.z + path.clearHalfWidth }
	local x = path.startX
	while x <= path.endX do
		local worldX = center.X + x
		local laneYs = {}
		for laneIndex, z in lanes do
			local y = terrainHeight(recipe, worldX, center.Z + z, raycast)
			laneYs[laneIndex] = y
			if previousLaneYs ~= nil and previousX ~= nil then
				maxSlope =
					math.max(maxSlope, math.deg(math.atan(math.abs(y - previousLaneYs[laneIndex]) / (x - previousX))))
			end
			if laneIndex > 1 then
				maxSlope = math.max(
					maxSlope,
					math.deg(math.atan(math.abs(y - laneYs[laneIndex - 1]) / (z - lanes[laneIndex - 1])))
				)
			end
		end
		table.insert(points, { x = x, z = path.z, y = laneYs[2], leftY = laneYs[1], rightY = laneYs[3] })
		previousX = x
		previousLaneYs = laneYs
		x = math.min(path.endX, x + path.sampleStep)
		if x == previousX then
			break
		end
	end
	assert(
		maxSlope < path.maxSlopeDegrees,
		`[TerrainArtSampleReview] Path slope {maxSlope} exceeds {path.maxSlopeDegrees} degrees`
	)
	return maxSlope, points
end

local function buildReview(assetFolderName: string, isV3: boolean): { [string]: any }
	assertDisposableStudioPlay()
	local recipe, assets, center = loadRecipe(assetFolderName)
	if isV3 then
		assert(recipe.revision == "bold-v3", "[TerrainArtSampleReview] V3 layout revision must be bold-v3")
	end
	assert(
		recipe.patch.minX < recipe.path.startX and recipe.path.endX < recipe.patch.maxX,
		"[TerrainArtSampleReview] Path must stay inside patch"
	)
	assert(
		#recipe.art >= 12 and #recipe.art <= 20 and #recipe.ore == 3,
		"[TerrainArtSampleReview] Expected 12-20 art pieces and three ore specimens"
	)
	validateAssets(recipe, assets, isV3)
	local previousOverrides, previousColors = prepareMaterials(recipe, assets)
	local region, columns = writePatch(recipe, center)
	local artCount, oreCount, colliderCount = placeModels(recipe, assets, center, isV3)
	local maxSlopeDegrees, pathPoints = measurePath(recipe, center)
	return {
		center = center,
		patchMin = region.CFrame.Position - region.Size * 0.5,
		patchMax = region.CFrame.Position + region.Size * 0.5,
		modifiedColumns = columns,
		artCount = artCount,
		oreCount = oreCount,
		colliderCount = colliderCount,
		maxPathSlopeDegrees = maxSlopeDegrees,
		pathPoints = pathPoints,
		previousMaterialOverrides = previousOverrides,
		previousMaterialColors = previousColors,
		boundaryLocalX = recipe.boundaryLocalX,
	}
end

function TerrainArtSampleReview.Build(): { [string]: any }
	return buildReview(ASSET_FOLDER_NAME, false)
end

function TerrainArtSampleReview.BuildV3(): { [string]: any }
	return buildReview(V3_ASSET_FOLDER_NAME, true)
end

function TerrainArtSampleReview.Run(): { [string]: any }
	return TerrainArtSampleReview.Build()
end

-- Exercises the same destroy/recreate lifecycle as mining without changing production ores.
function TerrainArtSampleReview.ReplaceOreStage(oreType: string, stage: string): Model
	assertDisposableStudioPlay()
	local scale = REVEAL.PREVIEW.STAGE_SCALES[stage]
	assert(scale ~= nil, "[TerrainArtSampleReview] Invalid preview mining stage")
	local folder = expectChild(Workspace, REVIEW_FOLDER_NAME, "Folder")
	local old = expectChild(folder, oreType, "Model") :: Model
	assert(CollectionService:HasTag(old, REVEAL.TAG), "[TerrainArtSampleReview] Expected an ore preview")
	local previousStage = old:GetAttribute("Stage")
	assert(type(previousStage) == "string", "[TerrainArtSampleReview] Missing previous preview stage")
	local previousScale = REVEAL.PREVIEW.STAGE_SCALES[previousStage]
	assert(previousScale ~= nil, "[TerrainArtSampleReview] Invalid previous preview stage")
	local clone = old:Clone()
	CollectionService:RemoveTag(clone, REVEAL.TAG)
	-- Only mineral coverage changes. Host, collision, and the ground anchor stay exact.
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("MeshPart") and descendant:GetAttribute(REVEAL.MINERAL_ATTRIBUTE) == true then
			descendant.Size *= scale / previousScale
		end
	end
	clone:SetAttribute("Stage", stage)
	clone.Parent = folder
	CollectionService:AddTag(clone, REVEAL.TAG)
	CollectionService:RemoveTag(old, REVEAL.TAG)
	old:Destroy()
	return clone
end

function TerrainArtSampleReview.TeleportPlayer(player: Player, useV3: boolean?)
	assertDisposableStudioPlay()
	local recipe, _, center = loadRecipe(if useV3 then V3_ASSET_FOLDER_NAME else ASSET_FOLDER_NAME)
	if useV3 then
		assert(recipe.revision == "bold-v3", "[TerrainArtSampleReview] V3 layout revision must be bold-v3")
	end
	local character = player.Character
	assert(
		character ~= nil and character:FindFirstChild("HumanoidRootPart") ~= nil,
		"[TerrainArtSampleReview] Player has no character root"
	)
	local x = recipe.path.startX
	local z = recipe.path.z
	local raycast = RaycastParams.new()
	raycast.FilterType = Enum.RaycastFilterType.Include
	raycast.FilterDescendantsInstances = { Workspace.Terrain }
	local worldX = center.X + x
	local worldZ = center.Z + z
	character:PivotTo(
		CFrame.new(worldX, terrainHeight(recipe, worldX, worldZ, raycast) + recipe.path.teleportHeight, worldZ)
	)
end

return TerrainArtSampleReview

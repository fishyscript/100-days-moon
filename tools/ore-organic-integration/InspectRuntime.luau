--!strict

-- Read-only server Play inspection of the ores currently published in this world.
-- This file is intentionally not mapped into the game bootstrap.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local OrganicOreGeometry = require(ReplicatedStorage.Shared.Modules.OrganicOreGeometry)

local InspectRuntime = {}

local SIZE_TOLERANCE_STUDS = 0.001 -- Generated geometry stores six decimal places.
local Y_AXIS = Vector3.yAxis

local function finitePositive(value: number): boolean
	return value == value and value > 0 and value < math.huge
end

local function reportNumber(value: number): number | string
	return if value == value and math.abs(value) < math.huge then value else tostring(value)
end

local function content(value: any): string
	return tostring(value)
end

local function appearanceReport(part: BasePart): { [string]: any }
	local appearance = part:FindFirstChildOfClass("SurfaceAppearance")
	if appearance == nil then
		return { present = false }
	end
	return {
		present = true,
		colorMap = content(appearance.ColorMap),
		normalMap = content(appearance.NormalMap),
		roughnessMap = content(appearance.RoughnessMap),
		metalnessMap = content(appearance.MetalnessMap),
		emissiveMaskContent = content(appearance.EmissiveMaskContent),
		emissiveStrength = appearance.EmissiveStrength,
		glowReady = appearance:GetAttribute("OreGlowReady"),
	}
end

local function inspectNode(model: Model, raycastParams: RaycastParams): { [string]: any }
	local material = model:GetAttribute("OreType")
	local stage = model:GetAttribute("Stage")
	local geometry = if type(material) == "string" and type(stage) == "string"
		then OrganicOreGeometry.Get(material, stage)
		else nil
	local issues: { string } = {}
	local collider = model:FindFirstChild("GameplayCollider")
	local row: { [string]: any } = {
		nodeId = model:GetAttribute("NodeId"),
		material = material,
		stage = stage,
		originalSize = model:GetAttribute("OriginalSize"),
		revision = model:GetAttribute("LunarArtRevision"),
		bundleSha256 = model:GetAttribute("SourceBundleSha256"),
		depositId = model:GetAttribute("DepositId"),
		depositPlacementMode = model:GetAttribute("DepositPlacementMode"),
		guaranteedDeposit = model:GetAttribute("GuaranteedDeposit"),
		requiredGeneratorLevel = model:GetAttribute("RequiredGeneratorLevel"),
		worldBandReady = model:GetAttribute("WorldBandReady"),
		health = model:GetAttribute("Health"),
		targetRadius = model:GetAttribute("TargetRadius"),
		issues = issues,
	}
	if geometry == nil then
		table.insert(issues, "MissingV4GeometryForMaterialStage")
		return row
	end
	if model:GetAttribute("SourceBundleSha256") ~= OrganicOreGeometry.SourceBundleSha256 then
		table.insert(issues, "SourceBundleMismatch")
	end
	if collider == nil or not collider:IsA("BasePart") or collider.Parent ~= model then
		table.insert(issues, "MissingDirectGameplayCollider")
		return row
	end
	local anchor = collider.CFrame * CFrame.new(0, -collider.Size.Y / 2, 0)
	local sizeError = (collider.Size - geometry.colliderSize).Magnitude
	row.anchor = { x = anchor.Position.X, y = anchor.Position.Y, z = anchor.Position.Z }
	row.colliderSize = { collider.Size.X, collider.Size.Y, collider.Size.Z }
	row.colliderSizeErrorStuds = sizeError
	row.colliderTransparency = collider.Transparency
	row.colliderAnchored = collider.Anchored
	row.colliderCanCollide = collider.CanCollide
	row.colliderCanQuery = collider.CanQuery
	row.colliderCanTouch = collider.CanTouch
	row.primaryPartIsCollider = model.PrimaryPart == collider
	if sizeError > SIZE_TOLERANCE_STUDS then
		table.insert(issues, "ColliderSizeMismatch")
	end
	if
		model.PrimaryPart ~= collider
		or not collider.Anchored
		or not collider.CanCollide
		or not collider.CanQuery
		or collider.CanTouch
		or collider.Transparency < 1
	then
		table.insert(issues, "GameplayColliderContract")
	end
	local roles: { [string]: number } = { HostRock = 0, MineralNear = 0, MineralFar = 0 }
	local visuals: { [string]: any } = {}
	local otherCollidableOrQueryable: { string } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= collider then
			if descendant.CanCollide or descendant.CanQuery then
				table.insert(otherCollidableOrQueryable, descendant:GetFullName())
			end
			if roles[descendant.Name] ~= nil then
				roles[descendant.Name] += 1
				local meshSize: Vector3? = if descendant:IsA("MeshPart") then descendant.MeshSize else nil
				local meshSizeValid = meshSize ~= nil
					and finitePositive(meshSize.X)
					and finitePositive(meshSize.Y)
					and finitePositive(meshSize.Z)
				if not meshSizeValid then
					table.insert(issues, `InvalidMeshSize:{descendant.Name}`)
				end
				visuals[descendant.Name] = {
					className = descendant.ClassName,
					size = { descendant.Size.X, descendant.Size.Y, descendant.Size.Z },
					meshSize = if meshSize
						then {
							reportNumber(meshSize.X),
							reportNumber(meshSize.Y),
							reportNumber(meshSize.Z),
						}
						else nil,
					visualScale = if meshSizeValid
						then {
							descendant.Size.X / (meshSize :: Vector3).X,
							descendant.Size.Y / (meshSize :: Vector3).Y,
							descendant.Size.Z / (meshSize :: Vector3).Z,
						}
						else nil,
					transparency = descendant.Transparency,
					mineral = descendant:GetAttribute("OreRevealMineral"),
					layer = descendant:GetAttribute("OreRevealLayer"),
					appearance = appearanceReport(descendant),
				}
			end
		end
	end
	row.visuals = visuals
	row.visualRoleCounts = roles
	row.otherCollidableOrQueryable = otherCollidableOrQueryable
	if #otherCollidableOrQueryable > 0 then
		table.insert(issues, "VisualPartCollisionOrQuery")
	end
	for role, count in roles do
		if count ~= 1 then
			table.insert(issues, `ExpectedOne{role}`)
		end
	end
	if model:GetAttribute("DepositPlacementMode") == "Chamber" then
		-- This heightfield check is valid for surface deposits only.
		row.contact = { checked = false, reason = "ChamberAnchor" }
		return row
	end
	local terrain = GameConfig.MAP_GENERATION.TERRAIN
	local function sample(x: number, z: number): number?
		local hit = Workspace:Raycast(
			Vector3.new(x, terrain.TOP_Y, z),
			Vector3.new(0, terrain.BOTTOM_Y - terrain.TOP_Y, 0),
			raycastParams
		)
		return if hit then hit.Position.Y else nil
	end
	local centerHeight = sample(anchor.Position.X, anchor.Position.Z)
	if centerHeight == nil then
		table.insert(issues, "MissingCenterTerrain")
		row.contact = { checked = false, reason = "MissingCenterTerrain" }
		return row
	end
	local maxGap = math.max(0, anchor.Position.Y - centerHeight)
	local maxPenetration = math.max(0, centerHeight - anchor.Position.Y)
	local missingPoints = 0
	for _, localPoint in geometry.contactRingLocal do
		local worldPoint = anchor:PointToWorldSpace(localPoint)
		local groundY = sample(worldPoint.X, worldPoint.Z)
		if groundY == nil then
			missingPoints += 1
		else
			maxGap = math.max(maxGap, worldPoint.Y - groundY)
			maxPenetration = math.max(maxPenetration, groundY - worldPoint.Y)
		end
	end
	local cfg = GameConfig.MINING.ORGANIC_GROUNDING
	local sink = centerHeight - anchor.Position.Y
	local exposedHeight = geometry.hostTopLocalY * anchor.UpVector.Y - maxPenetration
	local maxSink = math.min(cfg.maximumSinkStuds, geometry.hostTopLocalY * cfg.maxSinkHeightRatio)
	local minExposure = geometry.hostTopLocalY * cfg.minExposedHeightRatio
	local tilt = math.deg(math.acos(math.clamp(anchor.UpVector:Dot(Y_AXIS), -1, 1)))
	row.contact = {
		checked = missingPoints == 0,
		contactRingPoints = #geometry.contactRingLocal,
		missingPoints = missingPoints,
		maxGapStuds = maxGap,
		maxPenetrationStuds = maxPenetration,
		sinkStuds = sink,
		maxSinkStuds = maxSink,
		exposedHeightStuds = exposedHeight,
		minimumExposedHeightStuds = minExposure,
		tiltDegrees = tilt,
		maxTiltDegrees = cfg.maxTiltDegrees,
	}
	if missingPoints > 0 then
		table.insert(issues, "MissingContactTerrain")
	end
	if maxGap > cfg.contactToleranceStuds then
		table.insert(issues, "FloatingContact")
	end
	if sink > maxSink + cfg.contactToleranceStuds then
		table.insert(issues, "SinkLimit")
	end
	if exposedHeight + cfg.contactToleranceStuds < minExposure then
		table.insert(issues, "ExposureLimit")
	end
	if tilt > cfg.maxTiltDegrees + 0.1 then
		table.insert(issues, "TiltLimit")
	end
	return row
end

function InspectRuntime.Run(): { [string]: any }
	assert(RunService:IsStudio() and RunService:IsServer() and RunService:IsRunning(), "Studio Play server required")
	local runtime = Workspace:FindFirstChild("Runtime")
	local nodes = if runtime then runtime:FindFirstChild("OreNodes") else nil
	assert(nodes ~= nil, "Workspace.Runtime.OreNodes is unavailable")
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local byMaterial: { [string]: number } = {}
	local byRevision: { [string]: number } = {}
	local rows: { { [string]: any } } = {}
	local nodeCount = 0
	local checkedCount = 0
	local issueCount = 0
	for _, child in nodes:GetChildren() do
		if not child:IsA("Model") then
			continue
		end
		nodeCount += 1
		local material = tostring(child:GetAttribute("OreType"))
		local revision = tostring(child:GetAttribute("LunarArtRevision"))
		byMaterial[material] = (byMaterial[material] or 0) + 1
		byRevision[revision] = (byRevision[revision] or 0) + 1
		if revision == OrganicOreGeometry.Revision then
			local ok, result = pcall(inspectNode, child, params)
			if ok then
				local row = result :: { [string]: any }
				table.insert(rows, row)
				checkedCount += 1
				if #row.issues > 0 then
					issueCount += 1
				end
			else
				table.insert(rows, {
					nodeId = child:GetAttribute("NodeId"),
					material = material,
					stage = child:GetAttribute("Stage"),
					issues = { `InspectionError: {tostring(result)}` },
				})
				checkedCount += 1
				issueCount += 1
			end
		end
	end
	table.sort(rows, function(a, b)
		return tostring(a.nodeId) < tostring(b.nodeId)
	end)
	return {
		worldSeed = Workspace:GetAttribute("WorldSeed"),
		runState = Workspace:GetAttribute("RunState"),
		revision = OrganicOreGeometry.Revision,
		nodeCount = nodeCount,
		byMaterial = byMaterial,
		byRevision = byRevision,
		v4CheckedCount = checkedCount,
		v4IssueNodeCount = issueCount,
		v4Pass = issueCount == 0 and checkedCount > 0,
		v4Nodes = rows,
	}
end

return table.freeze(InspectRuntime)

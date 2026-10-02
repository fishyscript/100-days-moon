--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RegionCatalog = require(ReplicatedStorage.Shared.Config.RegionCatalog)
local GeneratorRevealRules = require(ReplicatedStorage.Shared.Modules.GeneratorRevealRules)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local LevelBoundaryRules = require(script.Parent.Parent.Modules.LevelBoundaryRules)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local PlayerLifeSystem = require(script.Parent.PlayerLifeSystem)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type BoundaryDefinition = {
	center: Vector3,
	radius: number,
	baseY: number,
}

local MapRevealSystem = {
	Priority = 50,
}

local MAP_REVEAL = GameConfig.MAP_REVEAL
local MAP_GENERATION = GameConfig.MAP_GENERATION
local PLAYER_BOUNDARY = MAP_REVEAL.PLAYER_BOUNDARY
local BOUNDARY_COLLIDER = MAP_REVEAL.BOUNDARY_COLLIDER
local RUN_OPENING = GameConfig.RUN_OPENING
local OPENING_CONFINEMENT = RUN_OPENING.CONFINEMENT
local PLAYER_COLLISION_GROUP_NAME = GameConfig.ENEMIES.PLAYER_COLLISION_GROUP_NAME
local FIRST_REVEAL_LEVEL = GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local RUNTIME_FOLDER_NAME = "FogBoundary"
local RUNTIME_OWNED_ATTRIBUTE = "MapRevealOwned"
local PATHFINDING_MODIFIER_NAME = "BoundaryPathfindingPassThrough"
local MAX_BOUNDARY_SEGMENTS = 128
local highestRevealedLevel = FIRST_REVEAL_LEVEL
local activeBoundaryDefinition: BoundaryDefinition? = nil
local generatorMarker: BasePart? = nil
local runtimeFolder: Folder? = nil
local openingConfinementFolder: Folder? = nil
local openingConfinementDefinition: BoundaryDefinition? = nil
local runtimeParent: Instance? = nil
local pendingRevealLevel: number? = nil
local pendingRevealShouldNotify = false
local lastObservedGeneratorLevel = GameConfig.GENERATOR.STARTING_LEVEL

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[MapRevealSystem] Missing required instance {parent:GetFullName()}.{name}`, 2)
	end
	return child
end

local function expectBasePart(parent: Instance, name: string): BasePart
	local child = expectChild(parent, name)
	if not child:IsA("BasePart") then
		error(`[MapRevealSystem] Expected {child:GetFullName()} to be a BasePart, got {child.ClassName}`, 2)
	end
	return child
end

local function hideAuthoredGuide(root: Instance)
	if root:IsA("BasePart") then
		root.Transparency = 1
		root.CanCollide = false
		root.CanQuery = false
		root.CanTouch = false
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Transparency = 1
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		end
	end
end

local function validateConfig()
	if
		MAP_REVEAL.BOUNDARY_SEGMENTS < 3
		or MAP_REVEAL.BOUNDARY_SEGMENTS > MAX_BOUNDARY_SEGMENTS
		or MAP_REVEAL.BOUNDARY_SEGMENTS % 1 ~= 0
		or not isFiniteNumber(MAP_REVEAL.BOUNDARY_HEIGHT)
		or MAP_REVEAL.BOUNDARY_HEIGHT <= 0
		or not isFiniteNumber(MAP_REVEAL.BOUNDARY_BOTTOM_SINK)
		or MAP_REVEAL.BOUNDARY_BOTTOM_SINK < 0
		or not isFiniteNumber(MAP_REVEAL.BOUNDARY_OVERLAP)
		or MAP_REVEAL.BOUNDARY_OVERLAP < 1
		or type(MAP_REVEAL.LEVEL_INCREASED_NOTICE) ~= "string"
		or MAP_REVEAL.LEVEL_INCREASED_NOTICE == ""
		or not isFiniteNumber(BOUNDARY_COLLIDER.THICKNESS_STUDS)
		or BOUNDARY_COLLIDER.THICKNESS_STUDS <= 0
		or BOUNDARY_COLLIDER.THICKNESS_STUDS >= WorldGeometry.GetPhysicalShieldRadius(FIRST_REVEAL_LEVEL)
		or type(BOUNDARY_COLLIDER.FOLDER_NAME) ~= "string"
		or BOUNDARY_COLLIDER.FOLDER_NAME == ""
		or type(PLAYER_BOUNDARY.COLLISION_GROUP_NAME) ~= "string"
		or PLAYER_BOUNDARY.COLLISION_GROUP_NAME == ""
		or type(PLAYER_BOUNDARY.COLLIDER_ATTRIBUTE_NAME) ~= "string"
		or PLAYER_BOUNDARY.COLLIDER_ATTRIBUTE_NAME == ""
		or not isFiniteNumber(PLAYER_BOUNDARY.CHECK_INTERVAL_SECONDS)
		or PLAYER_BOUNDARY.CHECK_INTERVAL_SECONDS <= 0
		or not isFiniteNumber(PLAYER_BOUNDARY.SAFE_INSET_STUDS)
		or PLAYER_BOUNDARY.SAFE_INSET_STUDS < 0
		or PLAYER_BOUNDARY.SAFE_INSET_STUDS >= WorldGeometry.GetPhysicalShieldRadius(FIRST_REVEAL_LEVEL)
		or type(OPENING_CONFINEMENT.FOLDER_NAME) ~= "string"
		or OPENING_CONFINEMENT.FOLDER_NAME == ""
		or type(OPENING_CONFINEMENT.OWNED_ATTRIBUTE_NAME) ~= "string"
		or OPENING_CONFINEMENT.OWNED_ATTRIBUTE_NAME == ""
		or not isFiniteNumber(OPENING_CONFINEMENT.SAFE_INSET_STUDS)
		or OPENING_CONFINEMENT.SAFE_INSET_STUDS < 0
		or OPENING_CONFINEMENT.SAFE_INSET_STUDS >= WorldGeometry.GetPhysicalShieldRadius(FIRST_REVEAL_LEVEL)
	then
		error("[MapRevealSystem] Map reveal boundary configuration is invalid", 2)
	end
end

local function registerBoundaryCollisionGroup()
	if not PhysicsService:IsCollisionGroupRegistered(PLAYER_BOUNDARY.COLLISION_GROUP_NAME) then
		PhysicsService:RegisterCollisionGroup(PLAYER_BOUNDARY.COLLISION_GROUP_NAME)
	end
end

local function configureBoundaryCollisionGroup()
	registerBoundaryCollisionGroup()
	if not PhysicsService:IsCollisionGroupRegistered(PLAYER_COLLISION_GROUP_NAME) then
		error(`[MapRevealSystem] Missing required player collision group {PLAYER_COLLISION_GROUP_NAME}`, 2)
	end
	for _, collisionGroup in PhysicsService:GetRegisteredCollisionGroups() do
		PhysicsService:CollisionGroupSetCollidable(PLAYER_BOUNDARY.COLLISION_GROUP_NAME, collisionGroup.name, false)
	end
	PhysicsService:CollisionGroupSetCollidable(PLAYER_BOUNDARY.COLLISION_GROUP_NAME, PLAYER_COLLISION_GROUP_NAME, true)
end

local function createPlayerBoundaryCollider(targetCFrame: CFrame, targetSize: Vector3, index: number): BasePart
	local collider = Instance.new("Part")
	collider.Name = `PlayerBoundaryCollider{index}`
	collider.Anchored = true
	collider.CanCollide = true
	collider.CanQuery = false
	collider.CanTouch = false
	collider.CastShadow = false
	collider.Transparency = 1
	collider.Size = targetSize
	collider.CFrame = targetCFrame
	collider.CollisionGroup = PLAYER_BOUNDARY.COLLISION_GROUP_NAME
	collider:SetAttribute(PLAYER_BOUNDARY.COLLIDER_ATTRIBUTE_NAME, true)

	local modifier = Instance.new("PathfindingModifier")
	modifier.Name = PATHFINDING_MODIFIER_NAME
	modifier.PassThrough = true
	modifier.Parent = collider
	return collider
end

local function populatePlayerBoundaryRing(parent: Instance, definition: BoundaryDefinition)
	local count = MAP_REVEAL.BOUNDARY_SEGMENTS
	local segmentY = definition.baseY + MAP_REVEAL.BOUNDARY_HEIGHT * 0.5 - MAP_REVEAL.BOUNDARY_BOTTOM_SINK
	local colliderRadius =
		GeneratorRevealRules.GetBoundaryColliderRadius(definition.radius, BOUNDARY_COLLIDER.THICKNESS_STUDS)
	local colliderOuterRadius = colliderRadius + BOUNDARY_COLLIDER.THICKNESS_STUDS * 0.5
	local colliderSegmentWidth = GeneratorRevealRules.GetSegmentChordLength(colliderOuterRadius, count)
		* MAP_REVEAL.BOUNDARY_OVERLAP
	local colliderSegmentSize =
		Vector3.new(colliderSegmentWidth, MAP_REVEAL.BOUNDARY_HEIGHT, BOUNDARY_COLLIDER.THICKNESS_STUDS)
	for index = 1, count do
		local angle = (index - 1) / count * math.pi * 2
		local radialOffset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * colliderRadius
		local position =
			Vector3.new(definition.center.X + radialOffset.X, segmentY, definition.center.Z + radialOffset.Z)
		local lookAt = Vector3.new(definition.center.X, segmentY, definition.center.Z)
		local segmentCFrame = CFrame.lookAt(position, lookAt)
		local collider = createPlayerBoundaryCollider(segmentCFrame, colliderSegmentSize, index)
		collider.Parent = parent
	end
end

local function rebuildPlayerBoundaryRing(definition: BoundaryDefinition)
	local marker = generatorMarker
	local parent = runtimeParent
	if marker == nil or parent == nil then
		error("[MapRevealSystem] Init must bind the generator marker and runtime parent first", 2)
	end

	local previousFolder = runtimeFolder
	local folder = Instance.new("Folder")
	folder.Name = RUNTIME_FOLDER_NAME
	folder:SetAttribute(RUNTIME_OWNED_ATTRIBUTE, true)

	local builtSuccessfully, buildError = pcall(function()
		local collisionFolder = Instance.new("Folder")
		collisionFolder.Name = BOUNDARY_COLLIDER.FOLDER_NAME
		populatePlayerBoundaryRing(collisionFolder, definition)
		collisionFolder.Parent = folder
	end)
	if not builtSuccessfully then
		folder:Destroy()
		error(buildError, 0)
	end

	folder.Parent = parent
	runtimeFolder = folder
	activeBoundaryDefinition = definition
	marker:SetAttribute("ExplorationRadius", definition.radius)
	marker:SetAttribute("ExplorationCenter", Vector3.new(definition.center.X, marker.Position.Y, definition.center.Z))
	if previousFolder and previousFolder ~= folder then
		previousFolder:Destroy()
	end
	for _, child in parent:GetChildren() do
		if
			child ~= folder
			and child.Name == RUNTIME_FOLDER_NAME
			and child:GetAttribute(RUNTIME_OWNED_ATTRIBUTE) == true
		then
			child:Destroy()
		end
	end
end

local function clearOpeningConfinement()
	local folder = openingConfinementFolder
	openingConfinementFolder = nil
	openingConfinementDefinition = nil
	if folder and folder.Parent then
		folder:Destroy()
	end
	local parent = runtimeParent
	if parent then
		for _, child in parent:GetChildren() do
			if
				child.Name == OPENING_CONFINEMENT.FOLDER_NAME
				and child:GetAttribute(OPENING_CONFINEMENT.OWNED_ATTRIBUTE_NAME) == true
			then
				child:Destroy()
			end
		end
	end
end

local function buildOpeningConfinement()
	local marker = generatorMarker
	local parent = runtimeParent
	if marker == nil or parent == nil then
		error("[MapRevealSystem] Init must bind the generator marker before building opening confinement", 2)
	end

	local definition: BoundaryDefinition = {
		center = Vector3.new(marker.Position.X, 0, marker.Position.Z),
		radius = WorldGeometry.GetPhysicalShieldRadius(FIRST_REVEAL_LEVEL),
		baseY = marker.Position.Y,
	}
	local folder = Instance.new("Folder")
	folder.Name = OPENING_CONFINEMENT.FOLDER_NAME
	folder:SetAttribute(OPENING_CONFINEMENT.OWNED_ATTRIBUTE_NAME, true)
	local builtSuccessfully, buildError = pcall(function()
		populatePlayerBoundaryRing(folder, definition)
	end)
	if not builtSuccessfully then
		folder:Destroy()
		error(buildError, 0)
	end

	local previousFolder = openingConfinementFolder
	folder.Parent = parent
	openingConfinementFolder = folder
	openingConfinementDefinition = definition
	if previousFolder and previousFolder ~= folder then
		previousFolder:Destroy()
	end
	for _, child in parent:GetChildren() do
		if
			child ~= folder
			and child.Name == OPENING_CONFINEMENT.FOLDER_NAME
			and child:GetAttribute(OPENING_CONFINEMENT.OWNED_ATTRIBUTE_NAME) == true
		then
			child:Destroy()
		end
	end
end

local function refreshOpeningConfinement()
	local phase = Workspace:GetAttribute(RUN_OPENING.ATTRIBUTES.PHASE)
	local shouldConfine = Workspace:GetAttribute("RunState") == "Active"
		and RunOpeningRules.IsPhase(phase)
		and RunOpeningRules.ShouldConfineToStartupCamp(phase :: RunOpeningRules.Phase)
	if shouldConfine then
		if openingConfinementFolder == nil or openingConfinementFolder.Parent == nil then
			buildOpeningConfinement()
		end
	else
		clearOpeningConfinement()
	end
end

local function containAlivePlayers()
	local definition = openingConfinementDefinition or activeBoundaryDefinition
	if definition == nil then
		return
	end
	local safeInset = if openingConfinementDefinition ~= nil
		then OPENING_CONFINEMENT.SAFE_INSET_STUDS
		else PLAYER_BOUNDARY.SAFE_INSET_STUDS

	for _, player in PlayerLifeSystem.GetAlivePlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if
			character == nil
			or humanoid == nil
			or humanoid.Health <= 0
			or root == nil
			or not root:IsA("BasePart")
			or not root:IsDescendantOf(Workspace)
		then
			continue
		end

		local correction =
			LevelBoundaryRules.ResolveCorrection(root.Position, definition.center, definition.radius, safeInset)
		if correction == nil then
			continue
		end

		local correctedVelocity = LevelBoundaryRules.RemoveOutwardHorizontalVelocity(
			root.Position,
			definition.center,
			root.AssemblyLinearVelocity
		)
		character:PivotTo(character:GetPivot() + (correction - root.Position))
		root.AssemblyLinearVelocity = correctedVelocity
	end
end

local function applyRevealLevel(level: number)
	local nextLevel = math.max(highestRevealedLevel, math.clamp(level, FIRST_REVEAL_LEVEL, MAX_LEVEL))
	local marker = generatorMarker
	if marker == nil then
		error("[MapRevealSystem] Init must bind the generator marker before applying a reveal level", 2)
	end
	if nextLevel == highestRevealedLevel and runtimeFolder and runtimeFolder.Parent then
		return
	end
	local definition: BoundaryDefinition = {
		center = Vector3.new(marker.Position.X, 0, marker.Position.Z),
		radius = WorldGeometry.GetRevealRadius(nextLevel),
		baseY = marker.Position.Y,
	}
	rebuildPlayerBoundaryRing(definition)
	highestRevealedLevel = nextLevel
end

local function setRevealHint(level: number, preparing: boolean)
	local parent = runtimeParent
	if parent == nil then
		return
	end
	local attributes = MAP_GENERATION.ATTRIBUTES
	local regionId = RegionCatalog.BY_LEVEL[level]
	local definition = if regionId then RegionCatalog.DEFINITIONS[regionId] else nil
	local hint: string
	if definition ~= nil then
		hint = if preparing
			then `Preparing {definition.displayName}. {definition.revealHint}`
			else `{MAP_REVEAL.LEVEL_INCREASED_NOTICE}: {definition.displayName}`
	else
		hint = if preparing
			then `Preparing reveal level {level}.`
			else `{MAP_REVEAL.LEVEL_INCREASED_NOTICE}: LEVEL {level}`
	end
	parent:SetAttribute(attributes.REVEAL_HINT, hint)
	local revision = parent:GetAttribute(attributes.REVEAL_HINT_REVISION)
	parent:SetAttribute(attributes.REVEAL_HINT_REVISION, if type(revision) == "number" then revision + 1 else 1)
end

local function requestRevealLevel(level: number, shouldNotify: boolean)
	local requestedLevel = math.max(highestRevealedLevel, math.clamp(level, FIRST_REVEAL_LEVEL, MAX_LEVEL))
	if not MapGenerationSystem.IsLevelReady(requestedLevel) then
		pendingRevealLevel = math.max(pendingRevealLevel or requestedLevel, requestedLevel)
		pendingRevealShouldNotify = pendingRevealShouldNotify or shouldNotify
		if shouldNotify then
			setRevealHint(requestedLevel, true)
		end
		return
	end
	pendingRevealLevel = nil
	pendingRevealShouldNotify = false
	applyRevealLevel(requestedLevel)
	if shouldNotify then
		setRevealHint(requestedLevel, false)
	end
end

function MapRevealSystem.Init()
	validateConfig()
	registerBoundaryCollisionGroup()

	local gameMap = expectChild(Workspace, "GameMap")
	if not gameMap:IsA("Folder") and not gameMap:IsA("Model") then
		error(`[MapRevealSystem] Expected {gameMap:GetFullName()} to be a Folder or Model, got {gameMap.ClassName}`, 2)
	end
	runtimeParent = gameMap
	for _, guideName in { "RevealRegions", "MapBoundaries" } do
		local guideRoot = gameMap:FindFirstChild(guideName)
		if guideRoot ~= nil then
			hideAuthoredGuide(guideRoot)
		end
	end

	generatorMarker = expectBasePart(gameMap, "GeneratorMarker")
	highestRevealedLevel = FIRST_REVEAL_LEVEL
	lastObservedGeneratorLevel = ShieldGenerator.GetLevel()
	requestRevealLevel(lastObservedGeneratorLevel, false)
	ShieldGenerator.OnLevelChanged(function(level)
		local shouldNotify = level > lastObservedGeneratorLevel
		lastObservedGeneratorLevel = level
		requestRevealLevel(level, shouldNotify)
	end)
	MapGenerationSystem.OnLevelReady(function()
		local requestedLevel = pendingRevealLevel
		if requestedLevel ~= nil and MapGenerationSystem.IsLevelReady(requestedLevel) then
			local shouldNotify = pendingRevealShouldNotify
			pendingRevealLevel = nil
			pendingRevealShouldNotify = false
			requestRevealLevel(requestedLevel, shouldNotify)
		end
	end)
	Workspace:GetAttributeChangedSignal(RUN_OPENING.ATTRIBUTES.REVISION):Connect(refreshOpeningConfinement)
	Workspace:GetAttributeChangedSignal("RunState"):Connect(refreshOpeningConfinement)
	refreshOpeningConfinement()
end

function MapRevealSystem.Start()
	-- Every system has completed Init before Start runs, so this matrix includes
	-- NPC, item, and projectile groups registered later in bootstrap order.
	configureBoundaryCollisionGroup()
	while true do
		containAlivePlayers()
		task.wait(PLAYER_BOUNDARY.CHECK_INTERVAL_SECONDS)
	end
end

return MapRevealSystem
